import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:openpagelex/ai/ai_keys.dart';
import 'package:openpagelex/data/models.dart';
import 'package:openpagelex/data/store.dart';
import 'package:openpagelex/speech/find_replies.dart';
import 'package:openpagelex/speech/speech.dart';

import '../helpers.dart';
import 'cut_recording_test.dart' show record, wavOf;

// All texts and keys are made up.
void main() {
  const lines = <TextLine>[
    (speaker: null, text: 'Aba ebe.'),
    (speaker: null, text: 'Ebe aba!'),
  ];
  const read = 'Aba ebe.\nEbe aba!';
  final wav = wavOf(record([0, 100], rate: 100), rate: 100);

  late Store store;
  late Directory folder;
  late int id;
  late List<http.Request> sent;
  late MockClientHandler respond;
  late DateTime now;
  late FakePhoneVoice phone;
  late Speech speech;

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({'voice': 'google+texts key-1'});
    store = readyStore();
    id = store.addText(
      store.createLesson('Lesson 1', const [
        ItemInput('aba'),
        ItemInput('ebe'),
      ]),
      testStory,
    );
    folder = newFolder();
    sent = [];
    respond = (_) async => voiceAnswer(wav);
    now = DateTime(2030);
  });

  /// Stops what is still being read at the end.
  void testText(String name, Future<void> Function(WidgetTester t) body) =>
      testWidgets(name, (t) async {
        await body(t);
        speech.stop();
      });

  File file() => File('${folder.path}/text-$id.wav');

  /// Gemini is on. [texts] is the decision about texts.
  Future<Speech> on(
    WidgetTester t, {
    bool voice = true,
    bool? texts = true,
  }) async {
    phone = FakePhoneVoice(voices: [if (voice) FakePhoneVoice.xaxa]);
    speech = testSpeech(
      store,
      folder: folder,
      now: () => now,
      respond: (request) {
        sent.add(request);
        return respond(request);
      },
    );
    await speech.setCloudOn(true);
    if (texts != null) await speech.setReadsTexts(texts);
    await t.pump();
    return speech;
  }

  /// What the screen is told, in order: a [SpeechResult] is the result, a [CloudFailure] is why the
  /// phone reads, a bool is whether the user waits.
  List<Object> say({Future<void>? pause}) {
    final told = <Object>[];
    speech
        .speakText(
          id,
          lines,
          onWait: told.add,
          onFailure: (failure) {
            told.add(failure);
            return pause;
          },
        )
        .then(told.add)
        .ignore();
    return told;
  }

  /// Checking and writing a recording need real time.
  Future<void> until(
    WidgetTester t,
    bool Function() isTrue, [
    Duration? step,
  ]) async {
    for (var i = 0; !isTrue(); i++) {
      expect(i, lessThan(5000), reason: 'it never happens');
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 1)),
      );
      await t.pump(step);
    }
  }

  /// Until the recording plays.
  Future<void> untilPlayed(WidgetTester t, [int count = 1]) =>
      until(t, () => phone.played.length == count);

  Future<void> sayWord(WidgetTester t, String word) async {
    final itemId = store.terms().entries.firstWhere((e) => e.value == word).key;
    speech.speak(word, itemId: itemId).ignore();
    await t.pump();
  }

  Future<void> changeState(
    WidgetTester t,
    List<AppLifecycleState> states,
  ) async {
    states.forEach(t.binding.handleAppLifecycleStateChanged);
    await t.pump();
  }

  Future<void> hide(WidgetTester t) => changeState(t, const [
    AppLifecycleState.inactive,
    AppLifecycleState.hidden,
    AppLifecycleState.paused,
  ]);

  Future<void> show(WidgetTester t) => changeState(t, const [
    AppLifecycleState.hidden,
    AppLifecycleState.inactive,
    AppLifecycleState.resumed,
  ]);

  testText('a text is requested once, then plays without a network', (t) async {
    await on(t);
    expect(speech.hasTextRecording(id), isFalse);
    final first = say();
    await t.pump(const Duration(milliseconds: 300));
    await untilPlayed(t);
    expect(file().readAsBytesSync(), wav);
    expect(speech.hasTextRecording(id), isTrue);
    await phone.started();
    await phone.finished('spoken');
    await t.pump();
    expect(first.last, SpeechResult.spoken);
    expect(first.whereType<CloudFailure>(), isEmpty);

    respond = (_) => throw http.ClientException('no network');
    say();
    await t.pump();
    expect((sent.length, phone.played.length), (1, 2));
    expect(phone.words, isEmpty);
  });

  for (final chosen in [null, 'gemini-3.8-flash-tts']) {
    testText('the model of a word and of a text, chosen: $chosen', (t) async {
      store.setSetting(Setting.voiceModel, chosen);
      await on(t);
      await sayWord(t, 'aba');
      say();
      await until(t, () => sent.length == 2);
      expect([
        for (final request in sent) (jsonDecode(request.body) as Map)['model'],
      ], List.filled(2, chosen ?? 'gemini-3.8-flash-lite-tts'));
    });
  }

  testText('waits for two minutes and tells about it', (t) async {
    respond = (_) => Completer<http.Response>().future;
    await on(t);
    final told = say();
    await t.pump(const Duration(milliseconds: 300));
    expect(told, [true]);
    await t.pump(const Duration(seconds: 119));
    expect((told.length, phone.words.length), (1, 0));
    await t.pump(const Duration(seconds: 1));
    expect(told.last, (reason: SpeechResult.noAnswer, at: now));
    expect(phone.words, [read]);
    await phone.started();
    expect(told.last, isFalse);
  });

  testText('a second tap waits for the same request', (t) async {
    final answer = Completer<http.Response>();
    respond = (_) => answer.future;
    await on(t);
    final first = say();
    await t.pump();
    final second = say();
    await t.pump();
    answer.complete(voiceAnswer(wav));
    await untilPlayed(t);
    expect(first, [SpeechResult.interrupted]);
    expect(second.whereType<SpeechResult>(), isEmpty);
    expect(sent, hasLength(1));
  });

  testText('cancelled: the recording is saved and does not sound', (t) async {
    final answer = Completer<http.Response>();
    respond = (_) => answer.future;
    await on(t);
    final told = say();
    await t.pump();
    speech.stop();
    await t.pump();
    expect(told, [SpeechResult.interrupted]);
    answer.complete(voiceAnswer(wav));
    await until(t, () => speech.hasTextRecording(id));
    await t.pump(const Duration(seconds: 1));
    expect([phone.played, phone.words], [isEmpty, isEmpty]);
    expect(told, [SpeechResult.interrupted]);
  });

  testText('read by the phone instead: a late recording does not interrupt', (
    t,
  ) async {
    final answer = Completer<http.Response>();
    respond = (_) => answer.future;
    await on(t);
    say();
    await t.pump();
    SpeechResult? result;
    speech.speak(read).then((r) => result = r).ignore();
    await t.pump();
    expect(phone.words, [read]);
    await phone.started();
    final stops = phone.count('stop');
    answer.complete(voiceAnswer(wav));
    await until(t, () => speech.hasTextRecording(id));
    await t.pump(const Duration(seconds: 1));
    expect([result, phone.played, phone.count('stop')], [null, isEmpty, stops]);
  });

  for (final (name, handler, reason)
      in <(String, MockClientHandler, SpeechResult)>[
        (
          'no network',
          (_) => throw http.ClientException('no network'),
          SpeechResult.noNetwork,
        ),
        ('429', (_) async => http.Response('', 429), SpeechResult.limit),
        ('403', (_) async => http.Response('', 403), SpeechResult.wrongKey),
        ('404', (_) async => http.Response('', 404), SpeechResult.unfitModel),
        ('504', (_) async => http.Response('', 504), SpeechResult.noAnswer),
        (
          'a recording that is too short',
          (_) async =>
              voiceAnswer(wavOf(record([0, 20], rate: 100), rate: 100)),
          SpeechResult.noAnswer,
        ),
      ]) {
    testText('$name: the reason is known before the phone ends', (t) async {
      respond = handler;
      await on(t);
      final told = say();
      await until(t, () => phone.words.isNotEmpty);
      expect(told, [(reason: reason, at: now)]);
      expect(speech.cloudFailure, (reason: reason, at: now));
      expect(
        [phone.words, file().existsSync()],
        [
          [read],
          false,
        ],
      );
      await phone.finished('spoken');
      await t.pump();
      expect(told.last, SpeechResult.spoken);
    });

    testText('$name and no voice on the phone', (t) async {
      respond = handler;
      await on(t, voice: false);
      final told = say();
      await until(t, () => told.length == 2);
      expect(told, [(reason: reason, at: now), reason]);
    });
  }

  group('no space:', () {
    const noSpace = SpeechResult.noSpace, noAnswer = SpeechResult.noAnswer;

    /// Until the recording plays from memory.
    Future<void> untilHeard(WidgetTester t, [int count = 1]) =>
        until(t, () => phone.playedFromMemory.length == count);

    testText('the recording plays once from memory', (t) async {
      await on(t);
      fillDisk();
      final told = say();
      await untilHeard(t);
      // Before the sound begins.
      expect(told, [(reason: noSpace, at: now)]);
      expect(phone.playedFromMemory, [wav]);
      expect([phone.words, phone.played], [isEmpty, isEmpty]);
      expect(speech.cloudFailure, isNull, reason: 'Google has answered');
      expect(speech.hasTextRecording(id), isFalse);
      expect(folder.listSync().map((f) => f.uri.pathSegments.last).toSet(), {
        'on',
        'texts',
      });
      await phone.started();
      await phone.finished('spoken');
      await t.pump();
      expect(told.last, SpeechResult.spoken);

      say();
      await untilHeard(t, 2);
      expect(sent, hasLength(2), reason: 'nothing is kept in memory');
      speech.stop();
      IOOverrides.global = null;
      say();
      await untilPlayed(t);
      expect((sent.length, file().existsSync()), (3, true));
    });

    testText('a second tap gets the recording of the same request', (t) async {
      final answer = Completer<http.Response>();
      respond = (_) => answer.future;
      await on(t);
      fillDisk();
      final first = say();
      await t.pump();
      final second = say();
      await t.pump();
      answer.complete(voiceAnswer(wav));
      await untilHeard(t);
      expect(first, [SpeechResult.interrupted]);
      expect(second, [(reason: noSpace, at: now)]);
      expect(sent, hasLength(1));
    });

    for (final (name, interrupt)
        in <(String, Future<void> Function(WidgetTester))>[
          ('a stop', (_) async => speech.stop()),
          ('a new word', (t) => sayWord(t, 'aba')),
          (
            'the background',
            (t) async {
              await hide(t);
              await show(t);
            },
          ),
        ]) {
      // A text that does not sound yet begins after the word, see below.
      if (name != 'a new word') {
        testText('$name before the answer: it does not sound', (t) async {
          final answer = Completer<http.Response>();
          respond = (_) => answer.future;
          await on(t);
          fillDisk();
          final told = say();
          await t.pump();
          await interrupt(t);
          var changes = 0;
          speech.addListener(() => changes++);
          answer.complete(voiceAnswer(wav));
          await until(t, () => changes > 0);
          await t.pump(const Duration(seconds: 1));
          expect(phone.playedFromMemory, isEmpty);
          expect(told, [SpeechResult.interrupted]);
        });

        testText('$name before the screen is ready: it does not sound', (
          t,
        ) async {
          await on(t);
          fillDisk();
          final pause = Completer<void>();
          final told = say(pause: pause.future);
          await until(t, () => told.isNotEmpty);
          await interrupt(t);
          pause.complete();
          await t.pump(const Duration(seconds: 1));
          expect(phone.playedFromMemory, isEmpty);
          expect(told, [(reason: noSpace, at: now), SpeechResult.interrupted]);
        });
      }

      testText('$name stops the sound', (t) async {
        await on(t);
        fillDisk();
        final told = say();
        await untilHeard(t);
        await phone.started();
        final stops = phone.count('stop');
        await interrupt(t);
        await t.pump();
        expect(phone.count('stop'), greaterThan(stops));
        expect(told.last, SpeechResult.interrupted);
        expect(phone.playedFromMemory, hasLength(1));
      });
    }

    testText('a phone call ends the reading', (t) async {
      await on(t);
      fillDisk();
      final told = say();
      await untilHeard(t);
      await phone.started();
      await phone.finished('interrupted');
      await t.pump();
      expect(told.last, SpeechResult.interrupted);
      expect(phone.words, isEmpty);
    });

    for (final (name, fail) in <(String, Future<void> Function(WidgetTester))>[
      ('damaged', (_) => phone.finished('damaged')),
      ('failed', (_) => phone.finished('failed')),
      (
        'silent for 4 seconds',
        (t) async {
          await t.pump(const Duration(seconds: 4));
          // The answer to the stop comes while the screen is not ready yet.
          await phone.finished('interrupted');
        },
      ),
    ]) {
      testText('$name: the screen is told again, then the phone reads', (
        t,
      ) async {
        await on(t);
        fillDisk();
        var pause = Completer<void>()..complete();
        final told = <Object>[];
        speech
            .speakText(
              id,
              lines,
              onFailure: (failure) {
                told.add(failure);
                return pause.future;
              },
            )
            .then(told.add)
            .ignore();
        await untilHeard(t);
        pause = Completer<void>();
        await fail(t);
        await t.pump(const Duration(seconds: 5));
        final both = [(reason: noSpace, at: now), (reason: noAnswer, at: now)];
        expect(told, both);
        expect(phone.words, isEmpty);
        pause.complete();
        await t.pump();
        expect(phone.words, [read]);
        expect(speech.cloudFailure, isNull);
        await phone.started();
        await phone.finished('spoken');
        await t.pump();
        expect(told, [...both, SpeechResult.spoken]);
      });

      testText('$name and no voice on the phone', (t) async {
        await on(t, voice: false);
        fillDisk();
        final told = say();
        await untilHeard(t);
        await fail(t);
        await t.pump();
        expect(told, [
          (reason: noSpace, at: now),
          (reason: noAnswer, at: now),
          noAnswer,
        ]);
      });
    }
  });

  testText('the phone waits for the screen, unless it is cancelled', (t) async {
    respond = (_) async => http.Response('', 504);
    await on(t);
    for (final isCancelled in [false, true]) {
      final pause = Completer<void>();
      final told = say(pause: pause.future);
      // Neither a sign of waiting nor the end of the silence comes in between.
      await t.pump(const Duration(seconds: 5));
      expect(told, [(reason: SpeechResult.noAnswer, at: now)]);
      expect(phone.words, isEmpty);
      if (isCancelled) speech.stop();
      pause.complete();
      await t.pump();
      expect(phone.words, isCancelled ? isEmpty : [read]);
      speech.stop();
      phone.calls.clear();
    }
  });

  testText('a damaged recording is deleted, that is no failure of Google', (
    t,
  ) async {
    await on(t);
    file().writeAsBytesSync(wav);
    final pause = Completer<void>();
    final told = say(pause: pause.future);
    await t.pump();
    await phone.finished('damaged');
    // The phone has not said that the recording has started.
    await t.pump(const Duration(seconds: 5));
    expect(told, [(reason: SpeechResult.noAnswer, at: now)]);
    expect([file().existsSync(), phone.words], [false, isEmpty]);
    pause.complete();
    await t.pump();
    expect(phone.words, [read]);
    expect([speech.cloudFailure, sent], [null, isEmpty]);
    say();
    await untilPlayed(t, 2);
    expect(sent, hasLength(1));
  });

  group('gives way to a word of a lesson:', () {
    final text = Object(), card = Object();

    List<Object> sayText({Future<void>? pause}) {
      final told = <Object>[];
      speech
          .speakText(
            id,
            lines,
            owner: text,
            onWait: told.add,
            onFailure: (failure) {
              told.add(failure);
              return pause;
            },
          )
          .then(told.add)
          .ignore();
      return told;
    }

    /// The phone reads the word, so nothing but the text is requested.
    Future<List<SpeechResult>> tapWord(
      WidgetTester t, [
      String word = 'aba',
    ]) async {
      final itemId = store
          .terms()
          .entries
          .firstWhere((e) => e.value == word)
          .key;
      final results = <SpeechResult>[];
      speech
          .speak(word, itemId: itemId, owner: card, isByPhone: true)
          .then(results.add)
          .ignore();
      await t.pump();
      expect(phone.words.last, word);
      await phone.started();
      return results;
    }

    /// The request of the text is on its way and a word sounds.
    Future<(List<Object>, Completer<http.Response>)> begin(
      WidgetTester t,
    ) async {
      final answer = Completer<http.Response>();
      respond = (_) => answer.future;
      await on(t);
      final told = sayText();
      await t.pump(const Duration(milliseconds: 300));
      await tapWord(t);
      return (told, answer);
    }

    Future<void> settle(WidgetTester t) async {
      // Checking a recording needs real time.
      for (var i = 0; i < 50; i++) {
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 1)),
        );
        await t.pump();
      }
    }

    testText('the word ends first: the same request goes on', (t) async {
      final (told, answer) = await begin(t);
      await phone.finished('spoken');
      await t.pump(const Duration(seconds: 1));
      expect(told, [true]);
      answer.complete(voiceAnswer(wav));
      await untilPlayed(t);
      await phone.started();
      await phone.finished('spoken');
      await t.pump();
      expect(told, [true, false, SpeechResult.spoken]);
      expect(sent, hasLength(1));
    });

    testText('the recording comes first: it begins after the word', (t) async {
      final (told, answer) = await begin(t);
      answer.complete(voiceAnswer(wav));
      await until(t, () => speech.hasTextRecording(id));
      await settle(t);
      expect(
        [told, phone.played],
        [
          [true],
          isEmpty,
        ],
      );
      await phone.finished('spoken');
      await untilPlayed(t);
      expect(sent, hasLength(1));
    });

    testText('a failure comes first: the screen is told after the word', (
      t,
    ) async {
      final (told, answer) = await begin(t);
      answer.complete(http.Response('', 429));
      await settle(t);
      expect(
        [told, phone.words],
        [
          [true],
          ['aba'],
        ],
      );
      await phone.finished('spoken');
      await t.pump();
      expect(told.last, (reason: SpeechResult.limit, at: now));
      expect(phone.words, ['aba', read]);
    });

    testText('no space: the recording plays from memory after the word', (
      t,
    ) async {
      final (told, answer) = await begin(t);
      fillDisk();
      answer.complete(voiceAnswer(wav));
      await settle(t);
      expect(
        [told, phone.playedFromMemory],
        [
          [true],
          isEmpty,
        ],
      );
      await phone.finished('spoken');
      await until(t, () => phone.playedFromMemory.isNotEmpty);
      expect(told.last, (reason: SpeechResult.noSpace, at: now));
    });

    testText('the screen is told of a failure: the phone begins after both', (
      t,
    ) async {
      respond = (_) async => http.Response('', 504);
      await on(t);
      final pause = Completer<void>();
      final told = sayText(pause: pause.future);
      await until(t, () => told.isNotEmpty);
      await tapWord(t);
      pause.complete();
      await t.pump();
      expect(phone.words, ['aba']);
      await phone.finished('spoken');
      await t.pump();
      expect(phone.words, ['aba', read]);
      expect(told, hasLength(1));
    });

    testText('the player has it but it does not sound yet: begins anew', (
      t,
    ) async {
      await on(t);
      file().writeAsBytesSync(wav);
      final told = sayText();
      await t.pump();
      expect(phone.played, hasLength(1));
      final first = phone.id;
      await tapWord(t);
      await phone.finished('interrupted', first);
      await t.pump(const Duration(seconds: 5));
      expect(told, isEmpty);
      await phone.finished('spoken');
      await t.pump();
      expect(phone.played, hasLength(2));
      await phone.started();
      await phone.finished('spoken');
      await t.pump();
      expect(told, [false, SpeechResult.spoken]);
    });

    testText('a second word right after the first one: not between them', (
      t,
    ) async {
      final (told, answer) = await begin(t);
      answer.complete(voiceAnswer(wav));
      await until(t, () => speech.hasTextRecording(id));
      await tapWord(t, 'ebe');
      await settle(t);
      expect(
        [told, phone.played],
        [
          [true],
          isEmpty,
        ],
      );
      await phone.finished('spoken');
      await untilPlayed(t);
    });

    testText('cancelled: the word sounds on, the text does not begin', (
      t,
    ) async {
      final (told, answer) = await begin(t);
      final stops = phone.count('stop');
      speech.stop(owner: text);
      await t.pump();
      expect(told, [true, SpeechResult.interrupted]);
      expect(phone.count('stop'), stops);
      answer.complete(voiceAnswer(wav));
      await until(t, () => speech.hasTextRecording(id));
      await phone.finished('spoken');
      await settle(t);
      expect((phone.played.length, sent.length), (0, 1));
    });

    testText('the card is closed: the text begins', (t) async {
      final (told, answer) = await begin(t);
      answer.complete(voiceAnswer(wav));
      await until(t, () => speech.hasTextRecording(id));
      speech.stop(owner: card);
      await untilPlayed(t);
      expect(phone.calls.last.method, 'play', reason: 'not stopped after it');
      expect(told, [true]);
    });

    for (final (name, end) in <(String, Future<void> Function(WidgetTester))>[
      ('a stop of everything', (_) async => speech.stop()),
      ('a phone call', (_) => phone.finished('interrupted')),
      ('another text', (_) async => speech.speak(read).ignore()),
      (
        'the background',
        (t) async {
          await hide(t);
          await show(t);
        },
      ),
    ]) {
      testText('$name ends both', (t) async {
        final (told, answer) = await begin(t);
        await end(t);
        await t.pump();
        expect(told, [true, SpeechResult.interrupted]);
        answer.complete(voiceAnswer(wav));
        await settle(t);
        expect(phone.played, isEmpty);
      });
    }

    testText('not when it already sounds', (t) async {
      await on(t);
      file().writeAsBytesSync(wav);
      final told = sayText();
      await t.pump();
      await phone.started();
      await tapWord(t);
      expect(told, [false, SpeechResult.interrupted]);
      await phone.finished('spoken');
      await t.pump();
      expect(phone.played, hasLength(1));
    });

    testText('a question about words does not touch it', (t) async {
      final answer = Completer<http.Response>();
      respond = (_) => answer.future;
      await on(t);
      final told = sayText();
      await t.pump(const Duration(milliseconds: 300));
      final MapEntry(key: itemId, value: word) = store.terms().entries.first;
      final result = await speech.speak(
        word,
        itemId: itemId,
        tappedIn: (lessonId: store.lessons().single.id, words: const []),
      );
      expect((result, told.length), (SpeechResult.needsAnswer, 1));
      answer.complete(voiceAnswer(wav));
      await untilPlayed(t);
      expect(sent, hasLength(1));
    });
  });

  group('without a consent or a decision', () {
    testText('texts are not sent, words are', (t) async {
      FlutterSecureStorage.setMockInitialValues({'voice': 'google key-1'});
      await on(t);
      expect(speech.readsTexts, isNull, reason: 'a decision alone is nothing');
      expect(say(), isEmpty);
      await t.pump();
      expect(
        [phone.words, sent],
        [
          [read],
          isEmpty,
        ],
      );
      respond = (_) async => voiceAnswer();
      await sayWord(t, 'aba');
      expect((phone.played.length, sent.length), (1, 1));

      await const AiKeys().agreeToTexts('google');
      var changes = 0;
      speech.addListener(() => changes++);
      await speech.setReadsTexts(true);
      expect((speech.readsTexts, changes), (true, 1));
    });

    for (final texts in [null, false]) {
      testText('$texts: the phone reads even if there is a recording', (
        t,
      ) async {
        await on(t, texts: texts);
        file().writeAsBytesSync(wav);
        say();
        await t.pump();
        expect(
          [speech.readsTexts, phone.words],
          [
            texts,
            [read],
          ],
        );
        expect([phone.played, sent], [isEmpty, isEmpty]);
        expect(file().existsSync(), isTrue);
      });
    }

    testText('Gemini is off: the phone reads, the decision stays', (t) async {
      await on(t);
      await speech.setCloudOn(false);
      say();
      await t.pump();
      expect(
        [speech.readsTexts, phone.words, sent],
        [
          true,
          [read],
          isEmpty,
        ],
      );
      speech.stop();
      // After a restart.
      expect((await on(t, texts: null)).readsTexts, isTrue);
    });

    testText('taken back right before the sending', (t) async {
      await on(t);
      await const AiKeys().delete(KeySlot.voice);
      await const AiKeys().writeVoice('google', 'key-1');
      final told = say();
      await t.pump();
      expect(
        [phone.words, sent, told],
        [
          [read],
          isEmpty,
          isEmpty,
        ],
      );
      expect((speech.readsTexts, speech.hasCloudVoice), (null, true));
    });

    testText('forgotten together with the key', (t) async {
      await on(t);
      await const AiKeys().delete(KeySlot.voice);
      speech.forgetChoices();
      expect(speech.readsTexts, isNull);
      expect(File('${folder.path}/texts').existsSync(), isFalse);
    });
  });

  group('shared with words:', () {
    for (final (status, reason) in [
      (429, SpeechResult.limit),
      (403, SpeechResult.wrongKey),
      (404, SpeechResult.unfitModel),
    ]) {
      testText('${reason.name} of a text', (t) async {
        respond = (_) async => http.Response('', status);
        await on(t);
        say();
        await t.pump();
        await sayWord(t, 'aba');
        expect(
          [sent.length, phone.words],
          [
            1,
            [read, 'aba'],
          ],
        );
        expect(speech.cloudFailure?.reason, reason);
      });

      testText('${reason.name} of a word', (t) async {
        respond = (_) async => http.Response('', status);
        await on(t);
        final at = now;
        await sayWord(t, 'aba');
        now = now.add(const Duration(minutes: 14));
        final told = say();
        await t.pump();
        expect(
          [sent.length, phone.words],
          [
            1,
            ['aba', read],
          ],
        );
        expect(told, [(reason: reason, at: at)], reason: 'the time is of then');
      });
    }

    testText('a text is asked again when the pause is over', (t) async {
      respond = (_) async => http.Response('', 429);
      await on(t);
      await sayWord(t, 'aba');
      now = now.add(Speech.limitPause);
      respond = (_) async => voiceAnswer(wav);
      say();
      await untilPlayed(t);
      expect((sent.length, speech.cloudFailure), (2, null));
    });

    testText('a new key on the way is asked instead', (t) async {
      final answer = Completer<http.Response>();
      respond = (_) => answer.future;
      await on(t);
      final told = say();
      await t.pump();
      await const AiKeys().writeVoice('google', 'key-2');
      await speech.readCloudKey();
      respond = (_) async => voiceAnswer(wav);
      answer.complete(http.Response('', 403));
      await untilPlayed(t);
      expect(sent.last.headers['x-goog-api-key'], 'key-2');
      expect(told.whereType<CloudFailure>(), isEmpty);
    });
  });

  testText('cut off in the background: no failure, the next tap asks again', (
    t,
  ) async {
    final answer = Completer<http.Response>();
    respond = (_) => answer.future;
    await on(t);
    final told = say();
    await t.pump();
    await hide(t);
    answer.completeError(http.ClientException('closed'));
    await t.pump();
    await show(t);
    expect(told, [SpeechResult.interrupted]);
    expect((speech.cloudFailure, sent.length), (null, 1));
    respond = (_) async => voiceAnswer(wav);
    say();
    await untilPlayed(t);
    expect(sent, hasLength(2));
  });

  testText('a text deleted on the way leaves no recording', (t) async {
    final answer = Completer<http.Response>();
    respond = (_) => answer.future;
    await on(t);
    say();
    await t.pump();
    speech.stop();
    store.deleteText(id);
    var changes = 0;
    speech.addListener(() => changes++);
    answer.complete(voiceAnswer(wav));
    await until(t, () => changes > 0);
    expect((file().existsSync(), speech.hasTextRecording(id)), (false, false));
  });

  group('replies:', () {
    const dialogue = <TextLine>[
      (speaker: Speaker.woman, text: 'Aba ebe aba ebe.'),
      (speaker: Speaker.man, text: 'Ebe!'),
      (speaker: Speaker.woman, text: 'Aba ebe aba, ebe aba.'),
    ];
    // They begin at 0, 1.6 and 2.5 s.
    final sure = wavOf(
      record([0, 100, 60, 30, 60, 75, 30, 55], rate: 100),
      rate: 100,
    );
    // Of two replies with one mark inside each, the second may be the second piece or the third.
    final unsure = wavOf(
      record([0, 100, 60, 100, 60, 100], rate: 100),
      rate: 100,
    );

    late List<int> replies;
    setUp(() => replies = []);

    Future<SpeechResult> sayDialogue([List<TextLine> lines = dialogue]) =>
        speech.speakText(id, lines, onReply: replies.add);

    /// Finding them needs real time, telling about them needs that of the test.
    Future<void> untilTold(WidgetTester t, int count) =>
        until(t, () => replies.length == count, Duration.zero);

    /// Long enough to read the file and to find the replies.
    Future<void> search(WidgetTester t) async {
      final texts = [for (final line in dialogue) line.text];
      for (var i = 0; i < 10; i++) {
        await t.runAsync(() => findReplies(sure, texts));
        await t.pump(Duration.zero);
      }
    }

    testText('of a recording that was saved before', (t) async {
      await on(t);
      file().writeAsBytesSync(sure);
      sayDialogue().ignore();
      await t.pump();
      expect(phone.played, hasLength(1), reason: 'the sound does not wait');
      await phone.started();
      expect(replies, isEmpty);
      await untilTold(t, 1);
      await t.pump(const Duration(milliseconds: 1590));
      expect(replies, [0]);
      await t.pump(const Duration(milliseconds: 10));
      expect(replies, [0, 1]);
      await t.pump(const Duration(milliseconds: 890));
      expect(replies, [0, 1]);
      await t.pump(const Duration(milliseconds: 10));
      expect(replies, [0, 1, 2]);
      expect(sent, isEmpty);
    });

    testText('found before the sound begins: wait for it', (t) async {
      await on(t);
      file().writeAsBytesSync(sure);
      sayDialogue().ignore();
      await search(t);
      await t.pump(const Duration(seconds: 3));
      expect(replies, isEmpty);
      await phone.started();
      await untilTold(t, 1);
      await t.pump(const Duration(milliseconds: 1600));
      expect(replies, [0, 1]);
    });

    testText('found late: those that have passed come at once', (t) async {
      await on(t);
      file().writeAsBytesSync(sure);
      sayDialogue().ignore();
      await t.pump();
      await phone.started();
      now = now.add(const Duration(seconds: 2));
      await untilTold(t, 2);
      await t.pump(const Duration(milliseconds: 490));
      expect(replies, [0, 1]);
      await t.pump(const Duration(milliseconds: 10));
      expect(replies, [0, 1, 2]);
    });

    testText('a doubt: none, and the recording plays on', (t) async {
      await on(t);
      file().writeAsBytesSync(unsure);
      SpeechResult? result;
      sayDialogue(const [
        (speaker: Speaker.woman, text: 'Aba. Ebe.'),
        (speaker: Speaker.man, text: 'Aba. Ebe.'),
      ]).then((r) => result = r).ignore();
      await t.pump();
      await phone.started();
      await search(t);
      await t.pump(const Duration(seconds: 5));
      expect((replies.length, phone.count('stop'), result), (0, 0, null));
      await phone.finished('spoken');
      await t.pump();
      expect(result, SpeechResult.spoken);
    });

    testText('a stop while they are being found', (t) async {
      await on(t);
      file().writeAsBytesSync(sure);
      sayDialogue().ignore();
      await t.pump();
      await phone.started();
      speech.stop();
      await search(t);
      await t.pump(const Duration(seconds: 5));
      expect(replies, isEmpty);
    });

    testText('a stop between them', (t) async {
      await on(t);
      file().writeAsBytesSync(sure);
      sayDialogue().ignore();
      await t.pump();
      await phone.started();
      await untilTold(t, 1);
      speech.stop();
      await t.pump(const Duration(seconds: 5));
      expect(replies, [0]);
    });

    testText('the phone reads after a damaged recording: from 0 again', (
      t,
    ) async {
      await on(t);
      file().writeAsBytesSync(sure);
      final pause = Completer<void>();
      speech
          .speakText(
            id,
            dialogue,
            onReply: replies.add,
            onFailure: (_) => pause.future,
          )
          .ignore();
      await t.pump();
      await phone.started();
      await untilTold(t, 1);
      await phone.finished('damaged');
      await t.pump(const Duration(seconds: 5));
      expect(replies, [0], reason: 'the screen is still telling about it');
      pause.complete();
      await t.pump();
      expect(phone.words, hasLength(1));
      await phone.started();
      for (var i = 0; i < 3; i++) {
        await phone.line(i);
      }
      expect(replies, [0, 0, 1, 2]);
    });

    testText('of a recording the phone has no space for', (t) async {
      respond = (_) async => voiceAnswer(sure);
      await on(t);
      fillDisk();
      sayDialogue().ignore();
      await until(t, () => phone.playedFromMemory.isNotEmpty);
      await phone.started();
      await untilTold(t, 1);
      await t.pump(const Duration(seconds: 3));
      expect(replies, [0, 1, 2]);
    });

    testText('the voice of the phone: a reply may take several lines', (
      t,
    ) async {
      await on(t, voice: true, texts: false);
      sayDialogue(const [
        (speaker: Speaker.woman, text: 'Aba.\n\nEbe.'),
        (speaker: Speaker.man, text: 'Aba.'),
      ]).ignore();
      await t.pump();
      expect(phone.words, ['Aba.\nEbe.\nAba.']);
      await phone.started();
      expect(replies, isEmpty);
      await phone.line(0);
      await phone.line(1);
      expect(replies, [0]);
      await phone.line(2);
      expect(replies, [0, 1]);
      speech.stop();
      await phone.line(2);
      expect(replies, [0, 1]);
    });

    testText('the voice of the phone instead of waiting', (t) async {
      await on(t);
      final told = <(int, int)>[];
      speech.speakParts([
        dialogue,
      ], onReply: (part, reply) => told.add((part, reply))).ignore();
      await t.pump();
      expect(phone.words, ['Aba ebe aba ebe.\nEbe!\nAba ebe aba, ebe aba.']);
      await phone.line(0);
      await phone.line(1);
      expect(told, [(0, 0), (0, 1)]);
      expect(sent, isEmpty);
    });

    testText('none of a story', (t) async {
      await on(t);
      file().writeAsBytesSync(sure);
      final story = [
        for (final line in dialogue) (speaker: null, text: line.text),
      ];
      sayDialogue(story).ignore();
      await t.pump();
      await phone.started();
      await search(t);
      await t.pump(const Duration(seconds: 5));
      await phone.finished('failed');
      await t.pump();
      expect(phone.words, hasLength(1));
      await phone.line(0);
      expect(replies, isEmpty);
    });
  });
}
