import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:openpagelex/ai/ai_keys.dart';
import 'package:openpagelex/data/models.dart';
import 'package:openpagelex/data/schema.dart';
import 'package:openpagelex/data/store.dart';
import 'package:openpagelex/speech/speech.dart';

import '../helpers.dart';
import 'cut_recording_test.dart' show record, wavOf;
import 'voice_download_test.dart' show wordsOf;

// A word tapped in a text and the words that are recorded with it. All of them are made up.
void main() {
  late Store store;
  late Directory folder;
  late FakePhoneVoice phone;
  late DateTime now;
  late int lesson;
  late Speech speech;

  /// What was sent: the words of each request.
  late List<List<String>> sent;
  late List<http.Request> requests;
  late MockClientHandler respond;

  /// [count] words that go in batches.
  List<String> plain(int count, [String middle = 'n']) => [
    for (var i = 0; i < count; i++) '${String.fromCharCode(97 + i)}${middle}a',
  ];

  Uint8List batchWav(int count) => wavOf(
    record([
      30,
      for (var i = 0; i < count; i++) ...[40, 50],
    ], rate: 1000),
    rate: 1000,
  );

  http.Response good(int count) =>
      voiceAnswer(count == 1 ? null : batchWav(count));

  /// A recording that cannot be cut.
  http.Response uncut() => voiceAnswer(batchWav(1));

  int idOf(String term) =>
      store.terms().entries.firstWhere((e) => e.value == term).key;

  bool isRecorded(String term) => speech.hasRecording(idOf(term), term);

  List<String> recorded() => [
    for (final term in store.terms().values)
      if (isRecorded(term)) term,
  ]..sort();

  int addLesson(List<String> words) => store.createLesson('Lesson title', [
    for (final word in words)
      ItemInput(word, translations: const {'yy': 'meaning'}, note: 'remark'),
  ]);

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({'voice': 'google+texts key-1'});
    store = readyStore();
    folder = newFolder();
    now = DateTime(2030);
    sent = [];
    requests = [];
    respond = (request) async => good(wordsOf(request).length);
  });

  /// The app starts with Gemini on. [batches] is the decision, null leaves it as it is.
  Future<void> start(
    WidgetTester t, {
    bool voice = true,
    bool? batches = true,
  }) async {
    phone = FakePhoneVoice(voices: [if (voice) FakePhoneVoice.xaxa]);
    speech = testSpeech(
      store,
      folder: folder,
      now: () => now,
      respond: (request) {
        requests.add(request);
        sent.add(wordsOf(request));
        return respond(request);
      },
    );
    await speech.setCloudOn(true);
    if (batches != null) speech.setSendsBatches(batches);
    await t.pump();
  }

  /// The same with a [lesson] of [words].
  Future<void> on(
    WidgetTester t,
    List<String> words, {
    bool voice = true,
    bool? batches = true,
  }) {
    lesson = addLesson(words);
    return start(t, voice: voice, batches: batches);
  }

  /// Taps [word] in a text of [inLesson] that has the words [text]. The list gets what the screen
  /// is told: whether the user waits, and then the result.
  List<Object> tap(
    String word, {
    List<String> text = const [],
    int? inLesson,
    Object? owner,
  }) {
    final told = <Object>[];
    speech
        .speak(
          word,
          itemId: idOf(word),
          tappedIn: (
            lessonId: inLesson ?? lesson,
            words: [for (final term in text) idOf(term)],
          ),
          owner: owner,
          onWait: told.add,
        )
        .then(told.add)
        .ignore();
    return told;
  }

  /// The next answers wait to be completed by the test.
  List<Completer<http.Response>> hold() {
    final answers = <Completer<http.Response>>[];
    respond = (_) => (answers..add(Completer())).last.future;
    return answers;
  }

  /// Cutting works in an isolate, which needs real time.
  Future<void> until(WidgetTester t, bool Function() isTrue) async {
    for (var i = 0; !isTrue(); i++) {
      expect(i, lessThan(5000), reason: 'it never happens');
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 1)),
      );
      await t.pump();
    }
  }

  Future<void> untilPlayed(WidgetTester t, [int count = 1]) async {
    await until(t, () => phone.played.length == count);
    await phone.started();
    await phone.finished('spoken');
    await t.pump();
  }

  /// The phone has read the last word it was asked for.
  Future<void> spoken(WidgetTester t) async {
    await phone.started();
    await phone.finished('spoken');
    await t.pump();
  }

  Future<void> hide(WidgetTester t) async {
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]) {
      t.binding.handleAppLifecycleStateChanged(state);
    }
    await t.pump();
  }

  Future<void> show(WidgetTester t) async {
    for (final state in [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      t.binding.handleAppLifecycleStateChanged(state);
    }
    await t.pump();
    await t.pump();
  }

  File choice() => File('${folder.path}/batches');

  group('what is sent', () {
    testWidgets('the word, those of the text in order, the others', (t) async {
      final words = plain(20);
      await on(t, words);
      final told = tap(words[9], text: [words[12], words[9], words[3]]);
      await untilPlayed(t);
      final rest = [...words]
        ..removeWhere([words[9], words[12], words[3]].contains);
      final batch = [words[9], words[12], words[3], ...rest.take(12)];
      expect(sent, [batch]);
      expect(recorded(), [...batch]..sort());
      expect(told.last, SpeechResult.spoken);

      // Those with a recording are not sent again.
      tap(words[19]);
      await untilPlayed(t, 2);
      expect(sent.last, [words[19], ...rest.sublist(12)..remove(words[19])]);
      expect(sent, hasLength(2));
      tap(words[3]);
      await untilPlayed(t, 3);
      expect(sent, hasLength(2));
    });

    testWidgets('a word with signs goes alone and never with others', (
      t,
    ) async {
      await on(t, ['ana', 'aba, ebe', 'ena', 'aba 2']);
      tap('aba, ebe', text: ['ana']);
      await untilPlayed(t);
      tap('ena', text: ['aba 2', 'ana']);
      await untilPlayed(t, 2);
      expect(sent, [
        ['aba, ebe'],
        ['ena', 'ana'],
      ]);
    });

    testWidgets('one word if it is not tapped in a text', (t) async {
      await on(t, plain(3));
      speech.speak('bna', itemId: idOf('bna')).ignore();
      await untilPlayed(t);
      expect(sent, [
        ['bna'],
      ]);
    });

    testWidgets('words that are on their way are left out', (t) async {
      await on(t, plain(4), batches: false);
      final answers = hold();
      tap('bna');
      await t.pump();
      speech.setSendsBatches(true);
      tap('ana');
      await t.pump();
      expect(sent, [
        ['bna'],
        ['ana', 'cna', 'dna'],
      ]);
      answers[0].complete(good(1));
      answers[1].complete(good(3));
      await until(t, () => recorded().length == 4);
      speech.stop();
    });

    testWidgets('nothing but words, the language and an instruction', (
      t,
    ) async {
      await on(t, plain(2));
      tap('ana');
      await untilPlayed(t);
      final body = requests.single.body;
      expect(body, contains('ana. <long pause> bna.'));
      expect(body, contains(testLanguages['xx'].englishName));
      for (final secret in ['meaning', 'remark', 'Lesson title']) {
        expect(body, isNot(contains(secret)));
      }
    });
  });

  for (final voice in [true, false]) {
    group(
      voice ? 'on its way, a voice on the phone:' : 'on its way, none:',
      () {
        testWidgets('a batch with the word: the same answer', (t) async {
          await on(t, plain(3), voice: voice);
          final answers = hold();
          tap('ana');
          await t.pump();
          final told = tap('bna');
          await t.pump(const Duration(seconds: 1));
          expect(
            [told, phone.words],
            [
              [true],
              isEmpty,
            ],
          );
          answers.single.complete(good(3));
          await untilPlayed(t);
          expect(phone.played.single.path, contains('/${idOf('bna')}-'));
          expect((sent.length, told.last), (1, SpeechResult.spoken));
        });

        for (final (name, begin)
            in <(String, FutureOr<void> Function(WidgetTester, int))>[
              ('another batch', (_, other) => tap('axa', inLesson: other)),
              ('a download', (_, other) => speech.downloadLesson(other)),
              (
                'a word of a cancelled download',
                (t, other) async {
                  store
                    ..deleteItem(idOf('bxa'))
                    ..deleteItem(idOf('cxa'));
                  speech.downloadLesson(other);
                  await t.pump();
                  speech.closeDownload();
                },
              ),
            ]) {
          testWidgets(name, (t) async {
            final other = addLesson(plain(3, 'x'));
            await on(t, plain(2), voice: voice);
            final answers = hold();
            await begin(t, other);
            await t.pump();
            final told = tap('ana');
            await t.pump(const Duration(seconds: 1));
            expect(sent, hasLength(1));
            if (voice) {
              expect(phone.words, ['ana']);
              await spoken(t);
              expect(told, [false, SpeechResult.spoken]);
              expect(speech.cloudFailure, isNull);
            } else {
              // Longer than a word is usually waited for.
              await t.pump(const Duration(seconds: 20));
              expect(told, [true]);
            }
            respond = (request) async => good(wordsOf(request).length);
            answers.single.complete(good(sent.single.length));
            if (voice) {
              await until(t, () => isRecorded('axa'));
              await t.pump(const Duration(seconds: 1));
              expect((sent.length, phone.played.length), (1, 0));
            } else {
              await untilPlayed(t);
              expect(sent.skip(1), [
                ['ana', 'bna'],
              ]);
              expect(told.last, SpeechResult.spoken);
            }
          });
        }

        testWidgets('another single word: does not matter', (t) async {
          addLesson(['axa']);
          await on(t, plain(2), voice: voice);
          final answers = hold();
          speech.speak('axa', itemId: idOf('axa')).ignore();
          await t.pump();
          tap('ana');
          await t.pump();
          expect(sent, [
            ['axa'],
            ['ana', 'bna'],
          ]);
          answers.last.complete(good(2));
          await untilPlayed(t);
          answers.first.complete(good(1));
          await t.pump();
        });

        testWidgets('the recording of a text: does not matter', (t) async {
          await on(t, plain(2), voice: voice);
          await speech.setReadsTexts(true);
          final id = store.addText(lesson, testStory);
          final answers = hold();
          speech.speakText(id, testStory.lines).ignore();
          await t.pump();
          tap('ana');
          await t.pump();
          expect(sent, hasLength(2));
          expect(sent.last, ['ana', 'bna']);
          answers.last.complete(good(2));
          await untilPlayed(t);
          speech.stop();
          answers.first.complete(http.Response('', 504));
          await t.pump();
        });
      },
    );
  }

  group('no voice on the phone, a download:', () {
    testWidgets('the word sounds before the end of it', (t) async {
      final words = plain(17);
      await on(t, words, voice: false);
      final answers = hold();
      speech.downloadLesson(lesson);
      await t.pump();
      final told = tap(words[16]);
      answers[0].complete(good(15));
      await until(t, () => answers.length == 2);
      expect(phone.played, isEmpty);
      // The one after it is still to be downloaded.
      answers[1].complete(good(2));
      await untilPlayed(t);
      expect((told.last, sent.length), (SpeechResult.spoken, 2));
    });

    testWidgets('waits for the minute after the limit too', (t) async {
      await on(t, plain(2), voice: false);
      final other = addLesson(['axa 1']);
      respond = (_) async => http.Response('', 429);
      speech.downloadLesson(other);
      await t.pump();
      expect(speech.download!.waitsUntil, isNotNull);
      final told = tap('ana');
      await t.pump(const Duration(seconds: 30));
      expect((told.length, sent.length), (1, 1));
      respond = (request) async => good(wordsOf(request).length);
      now = now.add(const Duration(minutes: 1));
      await t.pump(const Duration(seconds: 30));
      await untilPlayed(t);
      expect(sent.skip(1), [
        ['axa 1'],
        ['ana', 'bna'],
      ]);
    });

    testWidgets('the word is edited during the wait: nothing is sent', (
      t,
    ) async {
      final other = addLesson(['axa']);
      await on(t, plain(2), voice: false);
      final answers = hold();
      speech.downloadLesson(other);
      await t.pump();
      final told = tap('ana');
      await t.pump();
      store.updateItem(idOf('ana'), const ItemInput('abb'));
      answers.single.complete(good(1));
      await until(t, () => told.isNotEmpty);
      await t.pump();
      expect((told.last, sent.length), (SpeechResult.failed, 1));
    });

    testWidgets('closed during the wait: nothing is sent', (t) async {
      final other = addLesson(['axa']);
      await on(t, plain(2), voice: false);
      final answers = hold();
      speech.downloadLesson(other);
      await t.pump();
      final told = tap('ana');
      await t.pump();
      speech.stop();
      answers.single.complete(good(1));
      await until(t, () => !speech.download!.isRunning);
      await t.pump();
      expect((told.single, sent.length), (SpeechResult.interrupted, 1));
    });
  });

  group('the wait:', () {
    testWidgets('4 seconds, then the phone; a late recording is kept', (
      t,
    ) async {
      await on(t, plain(3));
      final answers = hold();
      final told = tap('ana');
      await t.pump(const Duration(milliseconds: 3900));
      expect(phone.words, isEmpty);
      await t.pump(const Duration(milliseconds: 100));
      expect(phone.words, ['ana']);
      expect(speech.cloudFailure, isNull, reason: 'a batch takes longer');
      await spoken(t);
      answers.single.complete(good(3));
      await until(t, () => recorded().length == 3);
      await t.pump(const Duration(seconds: 1));
      expect(phone.played, isEmpty);
      expect(told, [true, false, SpeechResult.spoken]);
    });

    for (final (batches, seconds) in [(true, 120), (false, 30)]) {
      testWidgets('no voice on the phone: $seconds seconds', (t) async {
        await on(t, plain(3), voice: false, batches: batches);
        hold();
        final told = tap('ana');
        await t.pump(Duration(seconds: seconds - 1));
        expect(told, [true]);
        await t.pump(const Duration(seconds: 1));
        await t.pump();
        expect(told, [true, SpeechResult.noAnswer]);
        expect(sent, hasLength(1));
      });
    }

    testWidgets('one word that is late is a failure of the voice', (t) async {
      await on(t, plain(2), batches: false);
      final answers = hold();
      tap('ana');
      await t.pump(const Duration(seconds: 4));
      expect(speech.cloudFailure?.reason, SpeechResult.noAnswer);
      await spoken(t);
      answers.single.complete(good(1));
      await t.pump();
    });
  });

  testWidgets('closed: the answer is saved and does not sound', (t) async {
    await on(t, plain(3));
    final answers = hold();
    final owner = Object();
    final told = tap('ana', owner: owner);
    await t.pump();
    speech.stop(owner: owner);
    answers.single.complete(good(3));
    await until(t, () => recorded().length == 3);
    expect(
      [told, phone.played],
      [
        [SpeechResult.interrupted],
        isEmpty,
      ],
    );
  });

  testWidgets('a word edited or deleted on the way is not saved', (t) async {
    final words = plain(4);
    await on(t, words);
    final answers = hold();
    tap(words[0]);
    await t.pump();
    store
      ..updateItem(idOf(words[1]), const ItemInput('abb'))
      ..deleteItem(idOf(words[2]));
    answers.single.complete(good(4));
    await untilPlayed(t);
    expect(recorded(), [words[0], words[3]]);
    expect(
      folder.listSync().where((file) => file.path.endsWith('.wav')),
      hasLength(2),
    );
  });

  group('a batch that is not cut:', () {
    testWidgets('its words go alone until a restart', (t) async {
      await on(t, plain(3));
      respond = (_) async => uncut();
      final told = tap('ana');
      await until(t, () => phone.words.isNotEmpty);
      await spoken(t);
      await t.pump(const Duration(seconds: 5));
      expect((told.last, sent.length), (SpeechResult.spoken, 1));
      expect(recorded(), isEmpty);

      respond = (request) async => good(wordsOf(request).length);
      store.addItems(lesson, const [ItemInput('axa'), ItemInput('bxa')]);
      tap('bna', text: ['ana', 'axa']);
      await untilPlayed(t);
      tap('axa', text: ['ana']);
      await untilPlayed(t, 2);
      expect(sent.skip(1), [
        ['bna'],
        ['axa', 'bxa'],
      ]);
      // It is another word now.
      store
        ..updateItem(idOf('cna'), const ItemInput('cnb'))
        ..addItems(lesson, const [ItemInput('cxa')]);
      tap('cxa');
      await untilPlayed(t, 3);
      expect(sent.last, ['cxa', 'cnb']);

      store.addItems(lesson, const [ItemInput('dxa')]);
      await start(t);
      tap('dxa');
      await untilPlayed(t);
      expect(sent.last, ['dxa', 'ana']);
    });

    testWidgets('a download sends them one by one after the rest', (t) async {
      await on(t, plain(2));
      respond = (_) async => uncut();
      tap('ana');
      await until(t, () => phone.words.isNotEmpty);
      await spoken(t);
      respond = (request) async => good(wordsOf(request).length);
      store.addItems(lesson, const [ItemInput('axa'), ItemInput('bxa')]);
      speech.downloadLesson(lesson);
      await until(t, () => !speech.download!.isRunning);
      expect(sent.skip(1), [
        ['axa', 'bxa'],
        ['ana'],
        ['bna'],
      ]);
    });

    testWidgets('no voice on the phone: Gemini did not answer', (t) async {
      await on(t, plain(2), voice: false);
      respond = (_) async => uncut();
      final told = tap('ana');
      await until(t, () => told.isNotEmpty);
      expect((told.last, sent.length), (SpeechResult.noAnswer, 1));
    });

    for (final (reason, handler) in <(SpeechResult, MockClientHandler)>[
      (SpeechResult.limit, (_) async => http.Response('', 429)),
      (SpeechResult.wrongKey, (_) async => http.Response('', 403)),
      (SpeechResult.unfitModel, (_) async => http.Response('', 404)),
      (SpeechResult.noNetwork, (_) => throw http.ClientException('no')),
    ]) {
      testWidgets('not so after ${reason.name}', (t) async {
        await on(t, plain(2));
        respond = handler;
        tap('ana');
        await t.pump();
        await spoken(t);
        expect(speech.cloudFailure?.reason, reason);
        if (reason == SpeechResult.wrongKey) {
          await const AiKeys().writeVoice('google', 'key-2');
          await speech.readCloudKey();
        }
        store.setSetting(Setting.voiceModel, 'other-tts');
        respond = (request) async => good(wordsOf(request).length);
        tap('bna');
        await untilPlayed(t);
        expect(sent.last, ['bna', 'ana']);
      });
    }

    testWidgets('not so when it is cut off in the background', (t) async {
      await on(t, plain(2));
      final answers = hold();
      tap('ana');
      await t.pump();
      await hide(t);
      answers.single.completeError(http.ClientException('closed'));
      await t.pump();
      await show(t);
      expect((speech.cloudFailure, sent.length), (null, 1));
      respond = (request) async => good(wordsOf(request).length);
      tap('ana');
      await untilPlayed(t);
      expect(sent.last, ['ana', 'bna']);
    });

    testWidgets('not so when it runs out of time in the background', (t) async {
      await on(t, plain(2));
      hold();
      tap('ana');
      await t.pump();
      await hide(t);
      await t.pump(const Duration(minutes: 2));
      await show(t);
      respond = (request) async => good(wordsOf(request).length);
      tap('ana');
      await untilPlayed(t);
      expect(sent.last, ['ana', 'bna']);
    });
  });

  testWidgets('after the limit nothing is sent for 15 minutes', (t) async {
    await on(t, plain(2));
    respond = (_) async => http.Response('', 429);
    tap('ana');
    await t.pump();
    await spoken(t);
    now = now.add(const Duration(minutes: 14));
    final told = tap('bna');
    await t.pump();
    expect((phone.words.last, sent.length), ('bna', 1));
    await spoken(t);
    expect(told, [false, SpeechResult.spoken]);
    now = now.add(const Duration(minutes: 1));
    respond = (request) async => good(wordsOf(request).length);
    tap('bna');
    await untilPlayed(t);
    expect(sent, hasLength(2));
  });

  group('the decision:', () {
    /// Taps a word that would take others with it.
    Future<void> isAsked(WidgetTester t) async {
      final before = sent.length;
      final told = tap('ana');
      await t.pump(const Duration(seconds: 5));
      expect(told, [SpeechResult.needsAnswer]);
      expect(sent, hasLength(before));
      expect(speech.cloudFailure, isNull);
    }

    // Turned on before the update, or the app was installed again and the key has stayed.
    testWidgets('none: nothing is sent or read', (t) async {
      await on(t, plain(3), batches: null);
      expect((speech.sendsBatches, choice().existsSync()), (null, false));
      await isAsked(t);
      expect([phone.words, phone.played], [isEmpty, isEmpty]);
    });

    testWidgets('yes and no are kept after a restart', (t) async {
      await on(t, plain(3), batches: null);
      var changes = 0;
      speech.addListener(() => changes++);
      speech.setSendsBatches(false);
      expect((changes, choice().readAsStringSync()), (1, 'no'));
      await start(t, batches: null);
      tap('ana');
      await untilPlayed(t);
      speech.setSendsBatches(true);
      await start(t, batches: null);
      tap('bna');
      await untilPlayed(t);
      expect(sent, [
        ['ana'],
        ['bna', 'cna'],
      ]);
    });

    testWidgets('closed without an answer: the phone reads, then asks again', (
      t,
    ) async {
      await on(t, plain(3), batches: null);
      await isAsked(t);
      speech
          .speak(
            'ana',
            itemId: idOf('ana'),
            tappedIn: (lessonId: lesson, words: const []),
            isByPhone: true,
          )
          .ignore();
      await t.pump();
      expect(
        [phone.words, sent],
        [
          ['ana'],
          isEmpty,
        ],
      );
      await spoken(t);
      expect(choice().existsSync(), isFalse);
      await isAsked(t);
    });

    testWidgets('a restored copy does not change it', (t) async {
      final files = newFolder();
      final old = File('${files.path}/old.sqlite');
      store = Store(openDatabase(old.path), now: testNow)
        ..setUpLanguages(learning: 'xx', hints: const ['yy']);
      addTearDown(store.dispose);
      await on(t, plain(3), batches: false);
      final copy = old.copySync('${files.path}/next.sqlite');
      store.addItems(lesson, const [ItemInput('axa')]);
      store.replaceWith(copy);
      expect((speech.sendsBatches, choice().readAsStringSync()), (false, 'no'));
      await start(t, batches: null);
      expect(speech.sendsBatches, isFalse);
    });

    testWidgets('another key does not change it', (t) async {
      await on(t, plain(3));
      await const AiKeys().writeVoice('google', 'key-2');
      await speech.readCloudKey();
      expect((speech.sendsBatches, choice().readAsStringSync()), (true, 'yes'));
    });

    testWidgets('goes away with the key', (t) async {
      await on(t, plain(3));
      await speech.setReadsTexts(true);
      await speech.setCloudOn(false);
      expect(speech.sendsBatches, isTrue, reason: 'the key is still there');
      await const AiKeys().delete(KeySlot.voice);
      speech.forgetChoices();
      expect((speech.sendsBatches, choice().existsSync()), (null, false));
      await const AiKeys().writeVoice('google', 'key-2');
      await start(t, batches: null);
      await isAsked(t);
    });

    testWidgets('goes away even if the one about texts cannot', (t) async {
      await on(t, plain(3));
      final overrides = _NoDelete('texts');
      await speech.setReadsTexts(true);
      IOOverrides.global = overrides;
      addTearDown(() => IOOverrides.global = null);
      expect(speech.forgetChoices, throwsA(isA<FileSystemException>()));
      expect((speech.sendsBatches, speech.readsTexts), (null, null));
      expect(choice().existsSync(), isFalse);
    });

    testWidgets('no space: no is in force until a restart, yes is not', (
      t,
    ) async {
      await on(t, plain(3), batches: null);
      // A folder in place of the file makes writing fail.
      final block = Directory(choice().path)..createSync();
      expect(
        () => speech.setSendsBatches(true),
        throwsA(isA<FileSystemException>()),
      );
      expect(speech.sendsBatches, isNull);
      await isAsked(t);
      expect(
        () => speech.setSendsBatches(false),
        throwsA(isA<FileSystemException>()),
      );
      tap('ana');
      await untilPlayed(t);
      expect(sent, [
        ['ana'],
      ]);
      block.deleteSync();
      await start(t, batches: null);
      final told = tap('bna');
      await t.pump();
      expect(told, [SpeechResult.needsAnswer]);
    });

    testWidgets('no space for a new one: the old one does not come back', (
      t,
    ) async {
      await on(t, plain(3));
      IOOverrides.global = _NoWrite('batches');
      addTearDown(() => IOOverrides.global = null);
      expect(
        () => speech.setSendsBatches(false),
        throwsA(isA<FileSystemException>()),
      );
      expect(speech.sendsBatches, isFalse);
      IOOverrides.global = null;
      await start(t, batches: null);
      expect(speech.sendsBatches, isNull);
    });

    testWidgets('is not needed for the last word without a recording', (
      t,
    ) async {
      await on(t, plain(2), batches: false);
      tap('ana');
      await untilPlayed(t);
      await speech.setCloudOn(true);
      choice().deleteSync();
      await start(t, batches: null);
      tap('bna');
      await untilPlayed(t);
      expect(sent.last, ['bna']);
      // Nor for a recording.
      final told = tap('bna');
      await untilPlayed(t, 2);
      expect(told.last, SpeechResult.spoken);
    });

    for (final (reason, status) in [
      (SpeechResult.limit, 429),
      (SpeechResult.wrongKey, 403),
      (SpeechResult.unfitModel, 404),
    ]) {
      testWidgets('is not asked for after ${reason.name}', (t) async {
        await on(t, plain(2), batches: null);
        respond = (_) async => http.Response('', status);
        speech.speak('bna', itemId: idOf('bna')).ignore();
        await t.pump();
        await spoken(t);
        final told = tap('ana');
        await t.pump();
        await spoken(t);
        expect((told.last, sent.length), (SpeechResult.spoken, 1));
        expect(speech.cloudFailure?.reason, reason);
      });
    }

    testWidgets('is not asked for while other words are on their way', (
      t,
    ) async {
      final other = addLesson(['axa']);
      await on(t, plain(2), batches: null);
      final answers = hold();
      speech.downloadLesson(other);
      await t.pump();
      tap('ana');
      await t.pump();
      expect(phone.words, ['ana']);
      await spoken(t);
      answers.single.complete(good(1));
      await until(t, () => !speech.download!.isRunning);
      await isAsked(t);
    });

    testWidgets('no voice on the phone: is asked for after the wait', (
      t,
    ) async {
      final other = addLesson(['axa']);
      await on(t, plain(2), voice: false, batches: null);
      final answers = hold();
      speech.downloadLesson(other);
      await t.pump();
      final told = tap('ana');
      await t.pump(const Duration(seconds: 1));
      answers.single.complete(good(1));
      await until(t, () => told.length == 2);
      expect((told.last, sent.length), (SpeechResult.needsAnswer, 1));
    });

    testWidgets('no right before the sending: one word goes', (t) async {
      await on(t, plain(2));
      tap('ana');
      speech.setSendsBatches(false);
      await untilPlayed(t);
      expect(sent, [
        ['ana'],
      ]);
    });

    testWidgets('taken back right before the sending: nothing goes', (t) async {
      await on(t, plain(2));
      final told = tap('ana');
      speech.forgetChoices();
      await t.pump(const Duration(seconds: 1));
      expect(
        [told, sent, phone.words],
        [
          [SpeechResult.needsAnswer],
          isEmpty,
          isEmpty,
        ],
      );
    });
  });
}

base class _NoDelete extends IOOverrides {
  _NoDelete(this.name);

  final String name;

  @override
  File createFile(String path) =>
      path.endsWith('/$name') ? _BadFile() : super.createFile(path);
}

/// Deletes the file, then has no space for it.
base class _NoWrite extends IOOverrides {
  _NoWrite(this.name);

  final String name;

  @override
  File createFile(String path) => path.endsWith('/$name')
      ? _BadFile(super.createFile(path))
      : super.createFile(path);
}

class _BadFile extends Fake implements File {
  _BadFile([this.file]);

  /// Null if it cannot be deleted.
  final File? file;

  @override
  bool existsSync() => file?.existsSync() ?? true;

  @override
  void deleteSync({bool recursive = false}) => file == null
      ? throw const FileSystemException('cannot delete')
      : file!.deleteSync();

  @override
  void writeAsStringSync(
    String contents, {
    FileMode mode = FileMode.write,
    Object? encoding,
    bool flush = false,
  }) => throw const FileSystemException('no space');
}
