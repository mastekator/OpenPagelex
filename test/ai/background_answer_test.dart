import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:openpagelex/ai/ai_answer.dart';
import 'package:openpagelex/ai/ai_client.dart';
import 'package:openpagelex/ai/ai_keys.dart';
import 'package:openpagelex/ai/providers.dart';
import 'package:openpagelex/data/models.dart';

// All words, keys and ids are made up. No test reaches a real provider.
const _url = 'https://generativelanguage.googleapis.com/v1beta/interactions';
const _key = 'key-of-google';
const _id = 'record/1';
const _secret = 'secret words of Google';

const _asked = 'POST ';
const _question = 'GET /record%2F1';
const _stopped = 'POST /record%2F1/cancel';
const _deleted = 'DELETE /record%2F1';

final _text = jsonEncode({
  'parts': [
    {
      'title': 'Sota',
      'lines': [
        {
          'sentences': [
            {
              'text': 'Mirelo ñ.',
              'translation': 'River.',
              'words': [1],
            },
          ],
        },
      ],
    },
  ],
});

http.Response _state(String status, {String? text, String? code}) =>
    http.Response.bytes(
      utf8.encode(
        jsonEncode({
          'id': _id,
          'status': status,
          'steps': [
            {
              'type': 'thought',
              'content': [
                {'type': 'text', 'text': 'Hm'},
              ],
            },
            if (text != null)
              {
                'type': 'model_output',
                'content': [
                  // The model may give its answer in pieces.
                  {'type': 'text', 'text': text.substring(0, 5)},
                  {'type': 'text', 'text': text.substring(5)},
                ],
              },
          ],
          if (code != null)
            'errors': [
              {'code': code, 'message': '$_secret $_key'},
            ],
        }),
      ),
      200,
    );

http.Response _working() => _state('in_progress');
http.Response _ready() => _state('completed', text: _text);
http.Response _offline() => throw const SocketException('Failed host lookup');

void main() {
  /// The method and what follows the address of the records.
  late List<String> calls;
  late List<http.Request> requests;

  /// What Google answers to the first request, to a question and to a request to stop or delete.
  late FutureOr<http.Response> Function() create, state, forget;

  /// How long the system has kept the app stopped together with its timers.
  late Duration asleep;

  late Completer<void> cancel;
  List<TextAnswer>? answers;
  Object? error;

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({KeySlot.google.name: _key});
    calls = [];
    requests = [];
    create = state = _working;
    forget = () => http.Response('{}', 200);
    asleep = Duration.zero;
    answers = error = null;
  });

  void write(WidgetTester t, {String? model, bool isCancelled = false}) {
    // Made here: a future of `setUp` does not obey the time of the test.
    cancel = Completer();
    if (isCancelled) cancel.complete();
    unawaited(
      AiClient(
            MockClient((request) async {
              final path = '${request.url}'.replaceFirst(_url, '');
              final call = '${request.method} $path';
              calls.add(call);
              requests.add(request);
              return switch (call) {
                _asked => create(),
                _question => state(),
                _ => forget(),
              };
            }),
            const AiKeys(),
            now: () => t.binding.clock.now().add(asleep),
          )
          .writeText(
            provider: AiProvider.google,
            model: model ?? AiProvider.google.models.first,
            items: const [
              Item(
                'mirelo',
                id: 700001,
                translations: {'aa': 'river', 'bb': 'rivero'},
                note: 'secret note',
              ),
            ],
            learning: 'Learnish',
            hint: (code: 'aa', name: 'Hintish'),
            length: TextLength.short,
            cancel: cancel.future,
          )
          .then((a) => answers = a, onError: (Object e) => error = e),
    );
  }

  /// Time goes on in steps as on a phone: every timer sees the clock of its own moment.
  Future<void> pass(WidgetTester t, Duration time) async {
    for (var i = 0; i < time.inSeconds; i++) {
      await t.pump(const Duration(seconds: 1));
    }
  }

  void hide(WidgetTester t) {
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]) {
      t.binding.handleAppLifecycleStateChanged(state);
    }
  }

  void show(WidgetTester t) {
    for (final state in [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      t.binding.handleAppLifecycleStateChanged(state);
    }
  }

  void expectFailure(AiFailure failure) {
    expect(answers, isNull);
    expect(
      error,
      isA<AiException>().having((e) => e.failure, 'failure', failure),
    );
  }

  void expectText() {
    expect(error, isNull);
    expect(answers!.single.text, 'Mirelo ñ.');
  }

  int count(String call) => calls.where((other) => other == call).length;

  for (final model in AiProvider.google.models) {
    testWidgets('$model: one request, questions, and the record is deleted', (
      t,
    ) async {
      write(t, model: model);
      await t.pump();
      expect(calls, [_asked]);
      expect(jsonDecode(requests.single.body), {
        'model': model,
        'system_instruction': textInstruction(
          'Learnish',
          'Hintish',
          TextLength.short,
        ),
        'input': '[{"number":1,"word":"mirelo","translation":"river"}]',
        'response_format': {
          'type': 'text',
          'mime_type': 'application/json',
          'schema': isA<Map<String, Object?>>()
              .having((s) => s['required'], 'required', ['parts'])
              .having((s) => s['additionalProperties'], 'others', false),
        },
        'background': true,
      });

      await t.pump(const Duration(seconds: 4));
      expect(calls, hasLength(1));
      await t.pump(const Duration(seconds: 1));
      expect(calls, [_asked, _question]);
      expect(answers, isNull);

      state = _ready;
      await t.pump(const Duration(seconds: 5));
      expectText();
      expect(answers!.single.sentences.single.words.single.id, 700001);
      expect(calls, [_asked, _question, _question, _deleted]);
      for (final request in requests) {
        expect(request.headers, {
          'x-goog-api-key': _key,
          if (request.body.isNotEmpty) 'content-type': 'application/json',
        });
        expect('${request.url}${request.body}', isNot(contains(_key)));
      }
      await pass(t, const Duration(minutes: 20));
      expect(calls, hasLength(4));
    });
  }

  testWidgets('a lost connection, a limit and bad answers are waited out', (
    t,
  ) async {
    write(t);
    for (final answer in <FutureOr<http.Response> Function()>[
      _offline,
      () => throw http.ClientException('closed'),
      () => http.Response('', 429),
      () => http.Response('', 500),
      () => http.Response('', 503),
      () => http.Response('', 504),
      () => http.Response('<html>', 200),
    ]) {
      state = answer;
      await t.pump(const Duration(seconds: 5));
      expect((answers, error), (null, null));
    }
    // A silent connection takes 10 seconds and not more.
    state = () => Completer<http.Response>().future;
    await t.pump(const Duration(seconds: 5));
    state = _ready;
    await t.pump(const Duration(seconds: 10));
    await t.pump(const Duration(seconds: 5));
    expectText();
    expect(count(_asked), 1);
    expect(count(_question), 9);
    expect(calls.last, _deleted);
  });

  testWidgets('the text is there although the record is not deleted', (
    t,
  ) async {
    final wait = Completer<http.Response>();
    state = _ready;
    forget = () => wait.future;
    write(t);
    await t.pump(const Duration(seconds: 5));
    expectText();
    expect(calls.last, _deleted);
    wait.completeError(http.ClientException('closed'));
    await t.pump();
    expect(count(_deleted), 1);
  });

  for (final (name, answer, failure)
      in <(String, http.Response Function(), AiFailure)>[
        for (final code in [
          'RESOURCE_EXHAUSTED',
          'https://example.com/errors/resource_exhausted',
        ])
          (code, () => _state('failed', code: code), AiFailure.limit),
        (
          'DEADLINE_EXCEEDED',
          () => _state('failed', code: 'DEADLINE_EXCEEDED'),
          AiFailure.timedOut,
        ),
        (
          'another failure',
          () => _state('failed', code: 'INTERNAL'),
          AiFailure.noAnswer,
        ),
        ('no reason', () => _state('failed'), AiFailure.noAnswer),
        for (final status in [
          'cancelled',
          'requires_action',
          'requires_continuation',
          'made_up',
        ])
          (status, () => _state(status, text: _text), AiFailure.noAnswer),
        ('an empty answer', () => _state('completed'), AiFailure.noAnswer),
        (
          'a cut answer',
          () => _state('incomplete', text: _text),
          AiFailure.brokenText,
        ),
        (
          'another text',
          () => _state('completed', text: 'not JSON'),
          AiFailure.brokenText,
        ),
        ('401', () => http.Response(_secret, 401), AiFailure.wrongKey),
        ('404', () => http.Response(_secret, 404), AiFailure.noAnswer),
      ]) {
    testWidgets('after the id, $name: $failure, the record is deleted', (
      t,
    ) async {
      final log = <String>[];
      await runZoned(
        () async {
          state = answer;
          write(t);
          await t.pump(const Duration(seconds: 5));
          await t.pump();
        },
        zoneSpecification: ZoneSpecification(
          print: (_, _, _, line) => log.add(line),
        ),
      );
      expectFailure(failure);
      expect(calls.last, _deleted);
      expect(count(_asked), 1);
      expect(count(_question), 1);
      for (final secret in [_key, _id, _secret]) {
        expect('$error', isNot(contains(secret)));
      }
      expect(log, isEmpty);
    });
  }

  for (final (name, answer, failure)
      in <(String, http.Response Function(), AiFailure)>[
        (
          'a lost connection',
          () => throw http.ClientException('closed'),
          AiFailure.connectionLost,
        ),
        ('no internet', _offline, AiFailure.noNetwork),
        ('400', () => http.Response('', 400), AiFailure.unfitModel),
        ('401', () => http.Response('', 401), AiFailure.wrongKey),
        ('429', () => http.Response('', 429), AiFailure.limit),
        ('503', () => http.Response('', 503), AiFailure.noAnswer),
        ('504', () => http.Response('', 504), AiFailure.timedOut),
        ('no id', () => http.Response('{}', 200), AiFailure.noAnswer),
      ]) {
    testWidgets('instead of the id, $name: $failure, nothing is repeated', (
      t,
    ) async {
      create = answer;
      write(t);
      await pass(t, const Duration(minutes: 11));
      expectFailure(failure);
      expect(calls, [_asked]);
    });
  }

  testWidgets('the id is waited for 2 minutes', (t) async {
    create = () => Completer<http.Response>().future;
    write(t);
    await pass(t, const Duration(seconds: 119));
    expect(error, isNull);
    await pass(t, const Duration(seconds: 1));
    expectFailure(AiFailure.connectionLost);
    expect(calls, [_asked]);
  });

  for (final (name, answer, failure)
      in <(String, http.Response Function(), AiFailure)>[
        ('no connection', _offline, AiFailure.connectionLost),
        ('the model is still writing', _working, AiFailure.timedOut),
        ('429', () => http.Response('', 429), AiFailure.timedOut),
        ('503', () => http.Response('', 503), AiFailure.timedOut),
      ]) {
    testWidgets('after 10 minutes, $name: $failure', (t) async {
      state = answer;
      write(t);
      await pass(t, const Duration(minutes: 9, seconds: 59));
      expect(error, isNull);
      await pass(t, const Duration(seconds: 1));
      expectFailure(failure);
      expect(calls.sublist(calls.length - 2), [_stopped, _deleted]);
      expect(count(_asked), 1);
    });
  }

  group('hidden for longer than the limit:', () {
    /// Until the app is shown nothing is asked and no failure comes.
    Future<void> stayHidden(WidgetTester t) async {
      write(t);
      await t.pump();
      hide(t);
      await pass(t, const Duration(minutes: 10));
      final before = calls.length;
      await pass(t, const Duration(hours: 1));
      expect(calls, hasLength(before));
      expect((answers, error), (null, null));
    }

    testWidgets('the text opens at once', (t) async {
      await stayHidden(t);
      state = _ready;
      show(t);
      await t.pump();
      expectText();
      expect(calls.last, _deleted);
    });

    testWidgets('the network is back only for the second question', (t) async {
      await stayHidden(t);
      state = _offline;
      show(t);
      await t.pump();
      expect((answers, error), (null, null));
      state = _ready;
      await t.pump(const Duration(seconds: 5));
      expectText();
    });

    testWidgets('without the network the failure comes in 30 seconds', (
      t,
    ) async {
      await stayHidden(t);
      state = _offline;
      show(t);
      await pass(t, const Duration(seconds: 29));
      expect(error, isNull);
      await pass(t, const Duration(seconds: 1));
      expectFailure(AiFailure.connectionLost);
    });

    testWidgets('an app that was stopped asks before it gives up', (t) async {
      write(t);
      await t.pump();
      hide(t);
      asleep = const Duration(hours: 1);
      state = _offline;
      // The timers of the app end only after it is shown.
      show(t);
      await t.pump(const Duration(seconds: 5));
      expect((answers, error), (null, null));
      state = _ready;
      await t.pump(const Duration(seconds: 5));
      expectText();
    });
  });

  group('a cancel', () {
    testWidgets('in advance sends nothing', (t) async {
      write(t, isCancelled: true);
      await pass(t, const Duration(minutes: 1));
      expectFailure(AiFailure.cancelled);
      expect(calls, isEmpty);
    });

    testWidgets('before the id works at once, the record is deleted later', (
      t,
    ) async {
      final wait = Completer<http.Response>();
      create = () => wait.future;
      write(t);
      await t.pump(const Duration(seconds: 1));
      cancel.complete();
      await t.pump();
      expectFailure(AiFailure.cancelled);
      expect(calls, [_asked]);
      wait.complete(_working());
      await t.pump();
      await t.pump();
      expect(calls, [_asked, _stopped, _deleted]);
    });

    testWidgets('between the questions stops the model at once', (t) async {
      write(t);
      await t.pump(const Duration(seconds: 7));
      cancel.complete();
      await t.pump();
      await t.pump();
      expectFailure(AiFailure.cancelled);
      expect(calls, [_asked, _question, _stopped, _deleted]);
      await pass(t, const Duration(minutes: 11));
      expect(calls, hasLength(4));
    });

    testWidgets('during a question does not wait for its answer', (t) async {
      state = () => Completer<http.Response>().future;
      write(t);
      await t.pump(const Duration(seconds: 5));
      cancel.complete();
      await t.pump();
      await t.pump();
      expectFailure(AiFailure.cancelled);
      expect(calls, [_asked, _question, _stopped, _deleted]);
    });

    testWidgets('that fails at Google does not prevent the deletion', (
      t,
    ) async {
      forget = () => http.Response('', 500);
      write(t);
      await t.pump();
      cancel.complete();
      await t.pump();
      await t.pump();
      expect(calls, [_asked, _stopped, _deleted]);
    });
  });
}
