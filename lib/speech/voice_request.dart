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
  final answer = await sendRequest(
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
              // Read as it is. The language goes apart, or it would be heard too.
              'text': word,
              'annotations': [
                {
                  'type': 'speech_metadata',
                  'style':
                      'The text is in $language. Pronounce it clearly, '
                      'as a native speaker of $language does.',
                },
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
    timeLimit: _timeLimit,
  );
  return _parse(answer) ?? (throw const AiException(AiFailure.noAnswer));
}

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

/// The sound of a finished answer, or null if it is not a WAV file.
Uint8List? _parse(String answer) {
  try {
    if (jsonDecode(answer) case {
      'status': 'completed',
      'steps': final List<Object?> steps,
    }) {
      final data = [
        for (final step in steps)
          if (step case {
            'type': 'model_output',
            'content': final List<Object?> parts,
          })
            for (final part in parts)
              if (part case {'type': 'audio', 'data': final String data}) data,
      ].lastOrNull;
      final wav = base64Decode(data ?? '');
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
