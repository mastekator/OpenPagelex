import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../ai/ai_client.dart' show AiException, AiFailure, sendRequest;

// Everything about the provider of the cloud voice is in this file. To change the provider,
// rewrite it and the texts that name the provider.

/// Stored next to the key as the one the user has agreed to: another provider needs a new name,
/// a new key and a new consent.
const voiceProvider = 'google';

/// Names for the user: of the voice and of the company behind it.
const voiceTitle = 'Google Gemini', voiceCompany = 'Google';

const _url = 'https://generativelanguage.googleapis.com/v1beta';

/// Longer than anybody waits for a word: a late recording is still kept, because the request is
/// already spent.
const _timeLimit = Duration(seconds: 30);

/// A recording of many words takes the provider longer.
const _batchTimeLimit = Duration(minutes: 2);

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
  required String word,
  required String language,
}) async {
  final answer = await _send(
    client,
    key: key,
    text: word,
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
  required List<String> words,
  required String language,
}) async {
  final answer = await _send(
    client,
    key: key,
    text: [
      for (final word in words) _sentenceEnd.hasMatch(word) ? word : '$word.',
    ].join(' <long pause> '),
    style:
        'The text is in $language. It is a list of separate words and phrases. '
        'Pronounce each one clearly and on its own, '
        'as a native speaker of $language does.',
    timeLimit: _batchTimeLimit,
  );
  // With several recordings nobody knows which words are in which.
  return _parse(answer, single: true) ??
      (throw const AiException(AiFailure.noAnswer));
}

/// Asks to read [text]. The [style] goes apart, or it would be heard too.
Future<String> _send(
  http.Client client, {
  required String key,
  required String text,
  required String style,
  required Duration timeLimit,
}) => sendRequest(
  client,
  'POST',
  Uri.parse('$_url/interactions'),
  key: key,
  headers: {'x-goog-api-key': key},
  body: {
    'model': 'gemini-3.8-flash-tts',
    // Google keeps the request and the answer otherwise.
    'store': false,
    'input': [
      {
        'type': 'user_input',
        'content': [
          {
            'type': 'text',
            'text': text,
            'annotations': [
              {'type': 'speech_metadata', 'style': style},
            ],
          },
        ],
      },
    ],
    'response_format': {'type': 'audio'},
    'generation_config': {
      'speech_config': [
        {'voice': 'Kore'},
      ],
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

/// The sound of a finished answer, or null if it is not a WAV file. With [single] also null if
/// there are several sounds.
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
      final wav = base64Decode(sounds.lastOrNull ?? '');
      // The header alone is 44 bytes long.
      if (wav.length > 44 &&
          latin1.decode(wav.sublist(0, 4)) == 'RIFF' &&
          latin1.decode(wav.sublist(8, 12)) == 'WAVE') {
        return wav;
      }
    }
  } on FormatException {
    // Not JSON or not base64.
  }
  return null;
}
