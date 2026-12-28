import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:openpagelex/ai/ai_client.dart';
import 'package:openpagelex/data/models.dart';
import 'package:openpagelex/speech/voice_request.dart';

import '../helpers.dart';
import 'cut_recording_test.dart' show record, wavOf;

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
    model: 'made-up-tts',
    word: 'mirelo ñ',
    language: 'Xaxish',
  );

  Future<List<int>> requestBatch(http.Response response, List<String> words) =>
      requestVoices(
        answering(response),
        key: 'key-1',
        model: 'made-up-tts',
        words: words,
        language: 'Xaxish',
      );

  Matcher fails(AiFailure failure) => throwsA(
    isA<AiException>().having((error) => error.failure, 'failure', failure),
  );

  test(
    'gets only the word, the language, the instruction and the model',
    () async {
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
        'model': 'made-up-tts',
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
    },
  );

  test('a failure has only its kind', () async {
    for (final (status, body, failure) in [
      (400, 'API key not valid: key-1', AiFailure.wrongKey),
      (403, '', AiFailure.wrongKey),
      (429, '', AiFailure.limit),
      (500, '', AiFailure.noAnswer),
      (400, '{"status":"FAILED_PRECONDITION"}', AiFailure.noAnswer),
      (404, '', AiFailure.unfitModel),
      (403, '{"code":"model_not_found"}', AiFailure.unfitModel),
      (400, '{"status":"INVALID_ARGUMENT"}', AiFailure.unfitModel),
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
      voiceAnswer([]).body,
    ]) {
      await expectLater(
        request(http.Response(body, 200)),
        fails(AiFailure.noAnswer),
        reason: body,
      );
    }
  });

  test(
    'a finished sound that is not a WAV file: the model does not fit',
    () async {
      for (final sound in [
        List.filled(60, 1),
        [1],
        [...latin1.encode('RIFF1234AVI '), ...List.filled(60, 0)],
      ]) {
        final answer = voiceAnswer(sound);
        await expectLater(request(answer), fails(AiFailure.unfitModel));
        await expectLater(
          requestBatch(answer, ['mire', 'solu']),
          fails(AiFailure.unfitModel),
        );
        // It may have been cut short.
        await expectLater(
          request(
            http.Response(
              answer.body.replaceFirst('completed', 'incomplete'),
              200,
            ),
          ),
          fails(AiFailure.noAnswer),
        );
      }
    },
  );

  test('several words go in one request, each with a stop of its own', () async {
    await request(voiceAnswer());
    expect(
      await requestBatch(voiceAnswer(), ['mirelo ñ', 'solu?', 'tavi', 'ري؟']),
      testWav(),
    );
    final [one, batch] = sent;
    expect((batch.method, batch.url), (one.method, one.url));
    expect(batch.headers, one.headers);
    // Everything but the text and the instruction is the same.
    final body = jsonDecode(one.body) as Map<String, Object?>;
    expect(jsonDecode(batch.body), {
      ...body,
      'input': [
        {
          'type': 'user_input',
          'content': [
            {
              'type': 'text',
              'text':
                  'mirelo ñ. <long pause> solu? <long pause> tavi. '
                  '<long pause> ري؟',
              'annotations': [
                {
                  'type': 'speech_metadata',
                  'style':
                      'The text is in Xaxish. It is a list of separate words '
                      'and phrases. Pronounce each one clearly and on its own, '
                      'as a native speaker of Xaxish does.',
                },
              ],
            },
          ],
        },
      ],
    });
  });

  test('several words need exactly one finished recording', () async {
    final good = voiceAnswer().body;
    final sound = {'type': 'audio', 'data': base64Encode(testWav())};
    final two = jsonEncode({
      'status': 'completed',
      'steps': [
        {
          'type': 'model_output',
          'content': [sound, sound],
        },
      ],
    });
    for (final body in [
      '',
      '{"status":"completed","steps":[]}',
      good.replaceFirst('completed', 'incomplete'),
      two,
    ]) {
      await expectLater(
        requestBatch(http.Response(body, 200), ['mire', 'solu']),
        fails(AiFailure.noAnswer),
        reason: body,
      );
    }
    // One word takes the last recording.
    expect(await request(http.Response(two, 200)), testWav());
    await expectLater(
      requestBatch(http.Response('', 429), ['mire', 'solu']),
      fails(AiFailure.limit),
    );
  });

  for (final (name, limit, ask)
      in <(String, Duration, Future<void> Function(http.Client))>[
        (
          'one word',
          const Duration(seconds: 30),
          (client) => requestVoice(
            client,
            key: 'key-1',
            model: 'made-up-tts',
            word: 'mire',
            language: 'Xaxish',
          ),
        ),
        (
          'several words',
          const Duration(minutes: 2),
          (client) => requestVoices(
            client,
            key: 'key-1',
            model: 'made-up-tts',
            words: ['mire', 'solu'],
            language: 'Xaxish',
          ),
        ),
        (
          'a text',
          const Duration(minutes: 2),
          (client) => requestText(
            client,
            key: 'key-1',
            model: 'made-up-tts',
            lines: [(speaker: null, text: 'Mire solu.')],
            language: 'Xaxish',
          ),
        ),
      ]) {
    testWidgets('$name: waits for ${limit.inSeconds} seconds and no longer', (
      tester,
    ) async {
      Object? error;
      unawaited(
        ask(testClient((_) => Completer<http.Response>().future))
            .then((_) {}, onError: (Object e) => error = e),
      );
      await tester.pump(limit - const Duration(seconds: 1));
      expect(error, isNull);
      await tester.pump(const Duration(seconds: 1));
      expect((error! as AiException).failure, AiFailure.timedOut);
    });
  }

  group('a text', () {
    const story = <TextLine>[
      (speaker: null, text: 'Mire solu. Tavi ña!'),
      (speaker: null, text: 'Solu mire.'),
    ];
    const dialogue = <TextLine>[
      (speaker: Speaker.woman, text: 'Mire solu?'),
      (speaker: Speaker.man, text: 'Tavi, mire.'),
      (speaker: Speaker.woman, text: 'Ña!'),
    ];
    const style =
        'The text is in Xaxish. Read it at a calm, natural pace, '
        'as a native speaker of Xaxish does.';
    // Two seconds: enough for 50 letters.
    final whole = wavOf(record([0, 200], rate: 100), rate: 100);

    Future<List<int>> read(http.Response response, List<TextLine> lines) =>
        requestText(
          answering(response),
          key: 'key-1',
          model: 'made-up-tts',
          lines: lines,
          language: 'Xaxish',
        );

    Map<String, Object> body(List<Object> content, Object voices) => {
      'model': 'made-up-tts',
      'store': false,
      'input': [
        {'type': 'user_input', 'content': content},
      ],
      'response_format': {'type': 'audio'},
      'generation_config': {'speech_config': voices},
    };

    test('a story goes as one piece without a speaker', () async {
      expect(await read(voiceAnswer(whole), story), whole);
      expect(
        jsonDecode(sent.single.body),
        body(
          [
            {
              'type': 'text',
              'text': 'Mire solu. Tavi ña!\n\nSolu mire.',
              'annotations': [
                {'type': 'speech_metadata', 'style': style},
              ],
            },
          ],
          [
            {'voice': 'Kore'},
          ],
        ),
      );
    });

    test('every line of a dialogue is a piece with its speaker', () async {
      expect(await read(voiceAnswer(whole), dialogue), whole);
      Map<String, Object> piece(String speaker, String text) => {
        'type': 'text',
        'text': text,
        'annotations': [
          {'type': 'speech_metadata', 'speaker': speaker, 'style': style},
        ],
      };
      expect(
        jsonDecode(sent.single.body),
        body(
          [
            piece('woman', 'Mire solu?'),
            piece('man', 'Tavi, mire.'),
            piece('woman', 'Ña!'),
          ],
          {
            'speakers': [
              {'speaker': 'woman', 'voice': 'Aoede'},
              {'speaker': 'man', 'voice': 'Charon'},
            ],
          },
        ),
      );
    });

    test('a recording that is not whole is no answer', () async {
      final good = voiceAnswer(whole).body;
      final answer = jsonDecode(good) as Map<String, Object?>;
      final steps = answer['steps']! as List<Object?>;
      for (final (name, body) in [
        ('not finished', good.replaceFirst('completed', 'incomplete')),
        (
          'two sounds',
          jsonEncode({
            ...answer,
            'steps': [...steps, steps.last],
          }),
        ),
        ('no sound', jsonEncode({...answer, 'steps': <Object>[]})),
        ('cut short', voiceAnswer(whole.sublist(0, whole.length - 2)).body),
        (
          'silence',
          voiceAnswer(wavOf(record([200], rate: 100), rate: 100)).body,
        ),
        (
          'too short',
          voiceAnswer(wavOf(record([0, 50], rate: 100), rate: 100)).body,
        ),
      ]) {
        await expectLater(
          read(http.Response(body, 200), story),
          fails(AiFailure.noAnswer),
          reason: name,
        );
      }
    });

    test('not a WAV file: the model does not fit', () async {
      await expectLater(
        read(voiceAnswer(List.filled(60, 1)), story),
        fails(AiFailure.unfitModel),
      );
    });
  });

  group('batches', () {
    Map<int, String> numbered(int count) => {
      for (var i = 0; i < count; i++) 100 + i: 'mire solu',
    };

    test('hold up to 15 words in the same order', () {
      for (final (count, sizes) in [
        (0, <int>[]),
        (1, [1]),
        (15, [15]),
        (16, [15, 1]),
        (31, [15, 15, 1]),
      ]) {
        final batches = voiceBatches(numbered(count));
        expect(batches.map((batch) => batch.length), sizes);
        expect(batches.expand((batch) => batch.keys), numbered(count).keys);
      }
    });

    test('words with a pause inside, digits or a tag go last, one by one', () {
      const alone = [
        'mi, re', 'a.m.i', 'mi: re', 'mi; re', 'mi! re', 'mi? re', //
        'mi/re', 'mi (re)', '[mi] re', 'mi… re', 'mi... re', 'mire,', 'mire:',
        'مي، ري', 'مي؛ ري', 'مي؟ ري', '見、本', '見。本', '見，本', '見：本',
        '見；本', '見！本', '見？本', '見（本）', '見／本', 'मि। रे',
        'mi 1945', 'mi ٣', 'mi<re', '<long pause>', 'mi > re',
      ];
      final batches = voiceBatches({
        for (final (i, word) in alone.indexed) i: word,
        100: 'mire',
        101: 'solu',
      });
      expect(batches, [
        {100: 'mire', 101: 'solu'},
        for (final (i, word) in alone.indexed) {i: word},
      ]);
    });

    test('a stop at the very end is no pause inside', () {
      final words = {
        for (final (i, word) in [
          'mi re?', 'mire!', 'mire.', 'mire…', 'mire...', 'mire?!', //
          'ري؟', '見本。', '見本？', 'मिरे।', 'mi-re', "mi're",
        ].indexed)
          i: word,
      };
      expect(voiceBatches(words), [words]);
    });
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

  test(
    'the list has every model with the word "tts", nothing else is sent',
    () async {
      final list = await listVoiceModels(
        answering(
          http.Response(
            jsonEncode({
              'models': [
                for (final (name, method) in [
                  ('gemini-2-tts-preview', 'generateContent'),
                  // The voice is asked in another way, so the methods do not matter.
                  ('gemini-3-tts', 'countTokens'),
                  ('gemini-3', 'generateContent'),
                  ('gemini-3-ttsx', 'generateContent'),
                ])
                  {
                    'name': 'models/$name',
                    'supportedGenerationMethods': [method],
                  },
                {'name': 'models/tts-1'},
              ],
            }),
            200,
          ),
        ),
        'key-1',
      );
      expect(list.fit, ['gemini-3-tts', 'gemini-2-tts-preview', 'tts-1']);
      expect(list.all, hasLength(5));
      final get = sent.single;
      expect((get.method, get.body), ('GET', ''));
      expect(
        '${get.url}',
        'https://generativelanguage.googleapis.com/v1beta/models?pageSize=1000',
      );
      expect(get.headers, {'x-goog-api-key': 'key-1'});
      for (final (status, failure) in [
        (200, AiFailure.noAnswer),
        (403, AiFailure.wrongKey),
        // Not about a model: none is named.
        (404, AiFailure.noAnswer),
      ]) {
        await expectLater(
          listVoiceModels(answering(http.Response('{}', status)), 'key-1'),
          fails(failure),
        );
      }
    },
  );
}
