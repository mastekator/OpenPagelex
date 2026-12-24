import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:openpagelex/ai/ai_client.dart';
import 'package:openpagelex/speech/voice_request.dart';

import '../helpers.dart';

// All words, languages and keys are made up. No test reaches a real provider.
void main() {
  late List<http.Request> sent;

  setUp(() => sent = []);

  http.Client answering(http.Response response) => testClient((request) async {
    sent.add(request);
    return response;
  });

  Future<List<int>> request(http.Response response) => requestVoice(
    answering(response),
    key: 'key-1',
    word: 'mirelo ñ',
    language: 'Xaxish',
  );

  Matcher fails(AiFailure failure) => throwsA(
    isA<AiException>().having((error) => error.failure, 'failure', failure),
  );

  test('gets only the word, the language and the instruction', () async {
    expect(await request(voiceAnswer()), testWav());
    final post = sent.single;
    expect(post.method, 'POST');
    expect(
      '${post.url}',
      'https://generativelanguage.googleapis.com/v1beta/interactions',
    );
    expect(post.headers, {
      'x-goog-api-key': 'key-1',
      'content-type': 'application/json',
    });
    expect(post.followRedirects, isFalse);
    expect(jsonDecode(post.body), {
      'model': 'gemini-3.8-flash-tts',
      'store': false,
      'input': [
        {
          'type': 'user_input',
          'content': [
            {
              'type': 'text',
              'text': 'mirelo ñ',
              'annotations': [
                {
                  'type': 'speech_metadata',
                  'style':
                      'The text is in Xaxish. Pronounce it clearly, '
                      'as a native speaker of Xaxish does.',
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
    });
  });

  test('a failure has only its kind', () async {
    for (final (status, body, failure) in [
      (400, 'API key not valid: key-1', AiFailure.wrongKey),
      (403, '', AiFailure.wrongKey),
      (429, '', AiFailure.limit),
      (500, '', AiFailure.noAnswer),
    ]) {
      await expectLater(request(http.Response(body, status)), fails(failure));
    }
  });

  test('anything but a whole WAV file is no answer', () async {
    final good = voiceAnswer().body;
    for (final body in [
      '',
      '[]',
      '{}',
      '{"status":"completed","steps":[]}',
      good.replaceFirst('completed', 'incomplete'),
      good.replaceFirst('model_output', 'thought'),
      good.replaceFirst('"data":"', '"data":"?'),
      voiceAnswer(testWav(44)).body,
      voiceAnswer(List.filled(60, 1)).body,
      voiceAnswer([]).body,
    ]) {
      await expectLater(
        request(http.Response(body, 200)),
        fails(AiFailure.noAnswer),
        reason: body,
      );
    }
  });

  test('checking a key sends nothing else', () async {
    await checkVoiceKey(answering(http.Response('{}', 200)), ' key-1\n');
    final get = sent.single;
    expect((get.method, get.body), ('GET', ''));
    expect(
      '${get.url}',
      'https://generativelanguage.googleapis.com/v1beta/models',
    );
    expect(get.headers, {'x-goog-api-key': 'key-1'});
    await expectLater(
      checkVoiceKey(answering(http.Response('', 403)), 'key-1'),
      fails(AiFailure.wrongKey),
    );
    await expectLater(
      checkVoiceKey(testClient(), 'two words'),
      fails(AiFailure.wrongKey),
    );
  });
}
