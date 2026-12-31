import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../ai/ai_client.dart' show AiException, AiFailure, sendRequest;
import '../ai/model_list.dart';
import '../data/models.dart' show Speaker, TextLine;
import 'cut_recording.dart' show isWholeReading;

// Everything about the provider of the cloud voice is in this file. To change the provider,
// rewrite it and the texts that name the provider.

/// Stored next to the key as the one the user has agreed to: another provider needs a new name,
/// a new key and a new consent.
const voiceProvider = 'google';

/// Names for the user: of the voice and of the company behind it.
const voiceTitle = 'Google Gemini', voiceCompany = 'Google';

/// Recommended ones. The first one is used until the user chooses another one.
const voiceModels = ['gemini-3.8-flash-lite-tts'];

const _url = 'https://generativelanguage.googleapis.com/v1beta';

/// Longer than anybody waits for a word: a late recording is still kept, because the request is
/// already spent.
const _timeLimit = Duration(seconds: 30);

/// A recording of many words or of a text takes the provider longer.
const _longTimeLimit = Duration(minutes: 2);

/// The voices of a story, which are those of words too, and of the two in a dialogue.
const _storyVoice = 'Kore',
    _voices = {Speaker.woman: 'Aoede', Speaker.man: 'Charon'};

/// More words in one request save requests, but a doubtful recording loses them all.
const voiceBatchSize = 15;

/// The end of a sentence in any script.
final _sentenceEnd = RegExp(r'[\p{Sentence_Terminal}…‥⋯]+$', unicode: true);

/// What makes the voice stop inside a word, digits, which take long to read and have no letters to
/// tell how long, and the signs of a tag.
final _readAlone = RegExp(
  r'[\p{Terminal_Punctuation}\p{Ps}\p{Pe}\p{N}…‥⋯/／⁄<>]',
  unicode: true,
);

/// [words] by their ids, divided into requests in the order to send them. A batch of one word is
/// for [requestVoice], a longer one for [requestVoices].
List<Map<int, String>> voiceBatches(Map<int, String> words) {
  final batches = <Map<int, String>>[], alone = <Map<int, String>>[];
  for (final word in words.entries) {
    // A stop at the very end is no pause inside the word.
    if (_readAlone.hasMatch(word.value.replaceFirst(_sentenceEnd, ''))) {
      alone.add({word.key: word.value});
    } else {
      if (batches.isEmpty || batches.last.length == voiceBatchSize) {
        batches.add({});
      }
      batches.last[word.key] = word.value;
    }
  }
  // Batches go first: more words are there if the limit runs out.
  return [...batches, ...alone];
}

/// [word] read aloud, as the bytes of a WAV file. Sends the word, the name of its [language] and
/// an instruction, nothing else.
///
/// Throws an [AiException].
Future<Uint8List> requestVoice(
  http.Client client, {
  required String key,
  required String model,
  required String word,
  required String language,
}) async {
  final answer = await _send(
    client,
    key: key,
    model: model,
    lines: [(speaker: null, text: word)],
    style:
        'The text is in $language. Pronounce it clearly, '
        'as a native speaker of $language does.',
    timeLimit: _timeLimit,
  );
  return _parse(answer) ?? (throw const AiException(AiFailure.noAnswer));
}

/// All [words] read aloud one after another, as the bytes of one WAV file with a pause after each
/// word. Sends the same as [requestVoice]. The words are those of one batch of [voiceBatches].
///
/// Throws an [AiException].
Future<Uint8List> requestVoices(
  http.Client client, {
  required String key,
  required String model,
  required List<String> words,
  required String language,
}) async {
  final answer = await _send(
    client,
    key: key,
    model: model,
    lines: [
      (
        speaker: null,
        text: [
          for (final word in words)
            _sentenceEnd.hasMatch(word) ? word : '$word.',
        ].join(' <long pause> '),
      ),
    ],
    style:
        'The text is in $language. It is a list of separate words and phrases. '
        'Pronounce each one clearly and on its own, '
        'as a native speaker of $language does.',
    timeLimit: _longTimeLimit,
  );
  // With several recordings nobody knows which words are in which.
  return _parse(answer, single: true) ??
      (throw const AiException(AiFailure.noAnswer));
}

/// A whole text read aloud, as the bytes of a WAV file. The [lines] are those of a story, all
/// without a speaker, or those of a dialogue, all with one. Sends them, the name of their
/// [language] and an instruction, nothing else.
///
/// Throws an [AiException], also if a part of the text is missing in the recording.
Future<Uint8List> requestText(
  http.Client client, {
  required String key,
  required String model,
  required List<TextLine> lines,
  required String language,
}) async {
  final isDialogue = lines.first.speaker != null;
  final answer = await _send(
    client,
    key: key,
    model: model,
    lines: isDialogue
        ? lines
        : [
            (
              speaker: null,
              text: [for (final line in lines) line.text].join('\n\n'),
            ),
          ],
    // The same as in tool/reading_check.py, which has measured it with the live voice.
    style:
        'The text is in $language. Read it at a calm, natural pace, '
        'as a native speaker of $language does.',
    timeLimit: _longTimeLimit,
  );
  // Megabytes: the screen would freeze meanwhile.
  return compute(_parseText, (
    answer: answer,
    text: [for (final line in lines) line.text].join('\n'),
  ));
}

Uint8List _parseText(({String answer, String text}) it) {
  final sound = _parse(it.answer, single: true);
  if (sound == null || !isWholeReading(sound, it.text)) {
    throw const AiException(AiFailure.noAnswer);
  }
  return sound;
}

/// Asks to read [lines]. The [style] goes apart, or it would be heard too.
Future<String> _send(
  http.Client client, {
  required String key,
  required String model,
  required List<TextLine> lines,
  required String style,
  required Duration timeLimit,
}) => sendRequest(
  client,
  'POST',
  Uri.parse('$_url/interactions'),
  key: key,
  headers: {'x-goog-api-key': key},
  body: {
    'model': model,
    // Google keeps the request and the answer otherwise.
    'store': false,
    'input': [
      {
        'type': 'user_input',
        'content': [
          for (final (:speaker, :text) in lines)
            {
              'type': 'text',
              'text': text,
              'annotations': [
                {
                  'type': 'speech_metadata',
                  'speaker': ?speaker?.name,
                  'style': style,
                },
              ],
            },
        ],
      },
    ],
    'response_format': {'type': 'audio'},
    'generation_config': {
      'speech_config': lines.first.speaker == null
          ? [
              {'voice': _storyVoice},
            ]
          : {
              'speakers': [
                for (final MapEntry(:key, :value) in _voices.entries)
                  {'speaker': key.name, 'voice': value},
              ],
            },
    },
  },
  timeLimit: timeLimit,
);

/// Completes if the provider accepts [key]. Sends nothing else and costs nothing.
Future<void> checkVoiceKey(
  http.Client client,
  String key, {
  Future<void>? cancel,
}) async {
  key = key.trim();
  await sendRequest(
    client,
    'GET',
    Uri.parse('$_url/models'),
    key: key,
    headers: {'x-goog-api-key': key},
    timeLimit: _timeLimit,
    cancel: cancel,
  );
}

/// Asks for the names of all models of the voice. Sends nothing but the [key] and costs nothing.
///
/// Throws an [AiException].
Future<ModelList> listVoiceModels(
  http.Client client,
  String key, {
  Future<void>? cancel,
}) async {
  final body = await sendRequest(
    client,
    'GET',
    Uri.parse('$_url/models?pageSize=1000'),
    key: key,
    headers: {'x-goog-api-key': key},
    timeLimit: _timeLimit,
    cancel: cancel,
  );
  // The methods in the list are not those of the request above, so only the name counts.
  return parseModelList(body, (_, name) => hasPart(name, 'tts')) ??
      (throw const AiException(AiFailure.noAnswer));
}

/// The sound of a finished answer, or null if there is none. With [single] also null if there are
/// several sounds.
///
/// Throws an [AiException] if the sound is not a WAV file: the model answers in its own way.
Uint8List? _parse(String answer, {bool single = false}) {
  try {
    if (jsonDecode(answer) case {
      'status': 'completed',
      'steps': final List<Object?> steps,
    }) {
      final sounds = [
        for (final step in steps)
          if (step case {
            'type': 'model_output',
            'content': final List<Object?> parts,
          })
            for (final part in parts)
              if (part case {'type': 'audio', 'data': final String data}) data,
      ];
      if (single && sounds.length > 1) return null;
      final sound = base64Decode(sounds.lastOrNull ?? '');
      if (sound.isEmpty) return null;
      if (!_wavStart.hasMatch(latin1.decode(sound.take(12).toList()))) {
        throw const AiException(AiFailure.unfitModel);
      }
      // The header alone is 44 bytes long.
      if (sound.length > 44) return sound;
    }
  } on FormatException {
    // Not JSON or not base64.
  }
  return null;
}

final _wavStart = RegExp('^RIFF.{4}WAVE', dotAll: true);
