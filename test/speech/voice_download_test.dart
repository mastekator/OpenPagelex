import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:openpagelex/ai/ai_keys.dart';
import 'package:openpagelex/data/models.dart';
import 'package:openpagelex/data/schema.dart';
import 'package:openpagelex/data/store.dart';
import 'package:openpagelex/keep_screen_on.dart';
import 'package:openpagelex/speech/cut_recording.dart';
import 'package:openpagelex/speech/speech.dart';
import 'package:openpagelex/speech/voice_download.dart';

import '../helpers.dart';
import 'cut_recording_test.dart' show record, wavOf;

// All words are made up, all recordings are built here.
void main() {
  late Store store;
  late Directory folder;
  late FakePhoneVoice phone;
  late DateTime now;
  late int lesson;

  /// What was sent: the words of each request.
  late List<List<String>> sent;
  late MockClientHandler respond;

  /// Requests on their way: now, and at most.
  late int open, mostOpen;

  /// What the phone was told about its screen.
  late List<Object?> screen;

  /// [count] words that go in batches.
  List<String> plain(int count) => [
    for (var i = 0; i < count; i++)
      String.fromCharCodes([97 + i ~/ 26, 110, 97 + i % 26]),
  ];

  /// [count] words that go one by one, because of the digits.
  List<String> numbered(int count) => [
    for (var i = 1; i <= count; i++) 'aba $i',
  ];

  Uint8List batchWav(int count) => wavOf(
    record([
      30,
      for (var i = 0; i < count; i++) ...[40, 50],
    ], rate: 1000),
    rate: 1000,
  );

  http.Response good(http.Request request) {
    final count = wordsOf(request).length;
    return count == 1 ? voiceAnswer() : voiceAnswer(batchWav(count));
  }

  Future<http.Response> Function(http.Request) status(int code) =>
      (_) async => http.Response('', code);

  Never offline(http.Request _) => throw http.ClientException('no network');

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({'voice': 'google key-1'});
    store = readyStore();
    folder = newFolder();
    now = DateTime(2030);
    sent = [];
    open = mostOpen = 0;
    respond = (request) async => good(request);
    screen = [];
    const channel = MethodChannel('openpagelex/screen');
    final messenger =
        TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger
          ..setMockMethodCallHandler(channel, (call) async {
            screen.add(call.arguments);
            return null;
          });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
  });

  /// The cloud voice is on, and there is a [lesson] of [words].
  Future<Speech> on(
    WidgetTester t,
    List<String> words, {
    bool voice = true,
  }) async {
    lesson = store.createLesson('Lesson 1', [
      for (final word in words) ItemInput(word),
    ]);
    phone = FakePhoneVoice(voices: [if (voice) FakePhoneVoice.xaxa]);
    final speech = testSpeech(
      store,
      folder: folder,
      now: () => now,
      respond: (request) async {
        sent.add(wordsOf(request));
        mostOpen = max(mostOpen, ++open);
        try {
          return await respond(request);
        } finally {
          open--;
        }
      },
    );
    await speech.setCloudOn(true);
    await t.pump();
    return speech;
  }

  int idOf(String term) =>
      store.terms().entries.firstWhere((e) => e.value == term).key;

  bool isRecorded(Speech speech, String term) =>
      speech.hasRecording(idOf(term), term);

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

  Future<void> untilEnd(WidgetTester t, Speech speech) =>
      until(t, () => !speech.download!.isRunning);

  /// Both clocks: of timers and of the phone.
  Future<void> pass(WidgetTester t, Duration time) async {
    now = now.add(time);
    await t.pump(time);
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

  /// The next answers wait to be completed by the test.
  List<Completer<http.Response>> hold() {
    final answers = <Completer<http.Response>>[];
    respond = (_) => (answers..add(Completer())).last.future;
    return answers;
  }

  /// The result of [word], filled in when it comes. Adds to [waits] what is told about waiting.
  List<SpeechResult?> say(Speech speech, String word, [List<bool>? waits]) {
    final result = <SpeechResult?>[null];
    speech
        .speak(word, itemId: idOf(word), onWait: waits?.add)
        .then((r) => result[0] = r)
        .ignore();
    return result;
  }

  Future<void> hear(WidgetTester t, Speech speech, String word) async {
    say(speech, word);
    await t.pump();
    await phone.finished('spoken');
    await t.pump();
  }

  group('what is sent', () {
    testWidgets('only words without a recording, one request after another', (
      t,
    ) async {
      final words = plain(18);
      final speech = await on(t, [...words, 'aba, ebe']);
      final other = store.createLesson('Lesson 2', const [ItemInput('other')]);
      await hear(t, speech, words[3]);
      final ready = phone.played.single..setLastModifiedSync(DateTime(2020));
      sent.clear();
      expect(speech.recordingsOf(lesson), (recorded: 1, all: 19));

      speech.downloadLesson(lesson);
      expect(speech.download!.isRunning, isTrue);
      speech
        ..downloadLesson(other)
        ..downloadLesson(lesson);
      expect(speech.download!.lessonId, lesson);
      final counts = <int>{};
      final requested = <int>{};
      speech.addListener(() {
        counts.add(speech.recordingsOf(lesson).recorded);
        requested.add(speech.download?.requested.length ?? 0);
      });
      await untilEnd(t, speech);

      final rest = [...words]..removeAt(3);
      expect(sent, [
        rest.sublist(0, 15),
        rest.sublist(15),
        ['aba, ebe'],
      ]);
      expect(mostOpen, 1);
      expect(counts, {16, 18, 19});
      expect(requested, {15, 2, 1, 0});
      expect(ready.lastModifiedSync(), DateTime(2020));
      expect([speech.download!.stoppedBy, speech.failedWords], [null, isEmpty]);

      speech.closeDownload();
      expect(speech.download, isNull);
      speech.downloadLesson(other);
      await untilEnd(t, speech);
      expect(sent.last, ['other']);
    });

    testWidgets('each word gets its own piece', (t) async {
      final words = plain(3);
      final speech = await on(t, words);
      speech.downloadLesson(lesson);
      await untilEnd(t, speech);
      final pieces = await t.runAsync(() => cutRecording(batchWav(3), words));
      for (final (i, word) in words.indexed) {
        await hear(t, speech, word);
        expect(phone.played.last.readAsBytesSync(), pieces![i]);
      }
      expect(sent, hasLength(1));
    });

    testWidgets('nothing without the cloud voice or after a restart', (
      t,
    ) async {
      final speech = await on(t, numbered(2));
      await speech.setCloudOn(false);
      speech.downloadLesson(lesson);
      expect(speech.download, isNull);
      await speech.setCloudOn(true);
      respond = offline;
      speech.downloadLesson(lesson);
      await t.pump();
      expect(sent, hasLength(1));

      final next = testSpeech(store, folder: folder);
      await t.pump();
      expect((next.hasCloudVoice, next.download), (true, null));
    });
  });

  group('a batch that is not cut', () {
    testWidgets('saves nothing, its words go one by one after the rest', (
      t,
    ) async {
      final words = plain(17);
      final speech = await on(t, words);
      // One word too few.
      respond = (request) async => wordsOf(request).length == 15
          ? voiceAnswer(batchWav(14))
          : good(request);
      speech.downloadLesson(lesson);
      await until(t, () => sent.length == 2);
      expect(speech.recordingsOf(lesson).recorded, 0);
      expect(speech.cloudFailure, isNull);
      await untilEnd(t, speech);
      expect(sent.skip(1), [
        words.sublist(15),
        for (final word in words.take(15)) [word],
      ]);
      expect(speech.recordingsOf(lesson).recorded, 17);
    });

    testWidgets('two in a row: no more batches until the next download', (
      t,
    ) async {
      final speech = await on(t, plain(33));
      respond = (request) async => switch (wordsOf(request).length) {
        1 => good(request),
        // No answer at all counts too.
        _ => sent.length == 1 ? voiceAnswer() : http.Response('', 500),
      };
      speech.downloadLesson(lesson);
      await untilEnd(t, speech);
      expect(
        [for (final words in sent) words.length],
        [15, 15, ...List.filled(33, 1)],
      );

      sent.clear();
      respond = (request) async => good(request);
      final next = store.createLesson('Lesson 2', const [
        ItemInput('one'),
        ItemInput('two'),
      ]);
      speech.downloadLesson(next);
      await untilEnd(t, speech);
      expect(sent.single, ['one', 'two']);
    });

    testWidgets('two with a good one between them: batches go on', (t) async {
      final speech = await on(t, plain(48));
      respond = (request) async =>
          const {1, 3}.contains(sent.length) ? voiceAnswer() : good(request);
      speech.downloadLesson(lesson);
      await untilEnd(t, speech);
      expect(
        [for (final words in sent) words.length],
        [15, 15, 15, 3, ...List.filled(30, 1)],
      );
      expect(speech.recordingsOf(lesson).recorded, 48);
    });
  });

  group('the limit', () {
    testWidgets('a minute of waiting, then the same request again', (t) async {
      final speech = await on(t, numbered(3));
      // Of the first word and of the second one.
      respond = (request) async => const {1, 3}.contains(sent.length)
          ? http.Response('', 429)
          : good(request);
      speech.downloadLesson(lesson);
      await t.pump();
      final download = speech.download!;
      expect(download.waitsUntil, now.add(const Duration(minutes: 1)));
      expect(download.requested, {idOf('aba 1')});
      await pass(t, const Duration(seconds: 59));
      expect(sent, hasLength(1));
      await pass(t, const Duration(seconds: 1));
      expect(sent, [
        ['aba 1'],
        ['aba 1'],
        ['aba 2'],
      ]);
      expect(download.waitsUntil, now.add(const Duration(minutes: 1)));
      await pass(t, const Duration(minutes: 1));
      expect((download.isRunning, download.stoppedBy), (false, null));
      expect(speech.recordingsOf(lesson), (recorded: 3, all: 3));
    });

    testWidgets('twice: it stops, and goes on without 15 minutes of waiting', (
      t,
    ) async {
      final speech = await on(t, numbered(3));
      respond = status(429);
      speech.downloadLesson(lesson);
      await t.pump();
      await pass(t, const Duration(minutes: 1));
      final download = speech.download!;
      expect(
        (download.isRunning, download.stoppedBy, download.waitsUntil),
        (false, SpeechResult.limit, null),
      );
      expect([sent.length, download.requested], [2, isEmpty]);

      // A tap on a word still waits.
      await hear(t, speech, 'aba 1');
      expect(
        [sent.length, phone.words],
        [
          2,
          ['aba 1'],
        ],
      );

      final answers = hold();
      speech.downloadLesson(lesson);
      await t.pump();
      expect(sent, hasLength(3));
      // Unless the word is on its way: then the user is told about the waiting.
      final waits = <bool>[];
      say(speech, 'aba 1', waits);
      await t.pump(const Duration(milliseconds: 300));
      expect(waits, [true]);
      answers.last.complete(voiceAnswer());
      await t.pump();
      expect((phone.played.length, phone.words.length), (1, 1));
      await phone.finished('spoken');

      // The limit is not used up after all, also for taps.
      expect(speech.cloudFailure, isNull);
      speech.closeDownload();
      answers.last.complete(voiceAnswer());
      await t.pump();
      respond = (request) async => good(request);
      await hear(t, speech, 'aba 3');
      expect(
        [sent.last, phone.played.length],
        [
          ['aba 3'],
          2,
        ],
      );
    });

    testWidgets('a tap during the minute is read by the phone at once', (
      t,
    ) async {
      final speech = await on(t, numbered(1));
      respond = status(429);
      speech.downloadLesson(lesson);
      await t.pump();
      final waits = <bool>[];
      say(speech, 'aba 1', waits);
      await t.pump();
      expect(
        [phone.words, sent.length],
        [
          ['aba 1'],
          1,
        ],
      );
      await t.pump(const Duration(seconds: 1));
      expect(waits, isNot(contains(true)));
      await phone.finished('spoken');
      speech.closeDownload();
      await t.pump();
    });
  });

  group('stops', () {
    for (final (reason, handler) in <(SpeechResult, MockClientHandler)>[
      (SpeechResult.noNetwork, offline),
      (SpeechResult.wrongKey, status(403)),
      (SpeechResult.unfitModel, status(404)),
      (SpeechResult.unfitModel, (_) async => voiceAnswer(List.filled(60, 1))),
    ]) {
      testWidgets('at once: ${reason.name}, $handler', (t) async {
        final speech = await on(t, plain(20));
        respond = handler;
        speech.downloadLesson(lesson);
        await t.pump();
        final download = speech.download!;
        expect((download.isRunning, download.stoppedBy), (false, reason));
        expect(sent, hasLength(1));
        expect(speech.cloudFailure?.reason, reason);
      });
    }

    testWidgets('after three words in a row without an answer', (t) async {
      final speech = await on(t, numbered(7));
      respond = (request) async =>
          sent.length == 3 ? good(request) : http.Response('', 500);
      speech.downloadLesson(lesson);
      await t.pump();
      expect(sent, hasLength(6));
      expect(speech.download!.stoppedBy, SpeechResult.noAnswer);
      expect(speech.failedWords, ['aba 1', 'aba 2', 'aba 4', 'aba 5', 'aba 6']);

      respond = (request) async => good(request);
      speech.downloadLesson(lesson);
      await t.pump();
      expect([sent.length, speech.failedWords], [12, isEmpty]);
      expect(speech.recordingsOf(lesson).recorded, 7);
    });

    testWidgets('when there is no space', (t) async {
      final speech = await on(t, plain(20));
      fillDisk();
      speech.downloadLesson(lesson);
      await untilEnd(t, speech);
      expect(sent, hasLength(1));
      expect(speech.download!.stoppedBy, SpeechResult.noSpace);
      expect(speech.recordingsOf(lesson).recorded, 0);
      expect(speech.cloudFailure, isNull, reason: 'the voice is well');
    });

    testWidgets('a tap on a word does not tell about the space', (t) async {
      final speech = await on(t, numbered(1), voice: false);
      fillDisk();
      final result = say(speech, 'aba 1');
      await t.pump();
      expect((result.single, speech.cloudFailure), (SpeechResult.failed, null));
    });
  });

  testWidgets('a word with a silent file is not recorded', (t) async {
    final speech = await on(t, numbered(3));
    respond = (request) async =>
        sent.length == 2 ? voiceAnswer(wavOf(record([50]))) : good(request);
    speech.downloadLesson(lesson);
    await t.pump();
    expect(speech.failedWords, ['aba 2']);
    expect(speech.recordingsOf(lesson).recorded, 2);
  });

  testWidgets('words that failed leave the list when they are not missing', (
    t,
  ) async {
    final speech = await on(t, numbered(6));
    respond = (request) async =>
        sent.length.isOdd ? http.Response('', 500) : good(request);
    speech.downloadLesson(lesson);
    await t.pump();
    expect(speech.download!.stoppedBy, isNull);
    expect(speech.failedWords, ['aba 1', 'aba 3', 'aba 5']);
    respond = (request) async => good(request);
    var changes = 0;
    speech.addListener(() => changes++);
    await hear(t, speech, 'aba 1');
    expect(changes, greaterThan(0));
    store
      ..updateItem(idOf('aba 3'), const ItemInput('abb'))
      ..deleteItem(idOf('aba 5'));
    expect(speech.failedWords, isEmpty);
  });

  group('cancelled', () {
    testWidgets('the answer on its way is saved and not asked for again', (
      t,
    ) async {
      final words = plain(17);
      final speech = await on(t, words);
      final answers = hold();
      speech.downloadLesson(lesson);
      await t.pump();
      speech.closeDownload();
      expect(speech.download, isNull);

      speech.downloadLesson(lesson);
      await t.pump();
      expect(sent, hasLength(1));
      expect(speech.download!.requested, hasLength(15));
      respond = (request) async => good(request);
      answers.single.complete(voiceAnswer(batchWav(15)));
      await untilEnd(t, speech);
      expect(sent, [words.sublist(0, 15), words.sublist(15)]);
      expect(speech.recordingsOf(lesson).recorded, 17);
    });

    testWidgets('nothing more is sent, the number still grows', (t) async {
      final speech = await on(t, numbered(3));
      final answers = hold();
      speech.downloadLesson(lesson);
      await t.pump();
      speech.closeDownload();
      final counts = <int>[];
      speech.addListener(
        () => counts.add(speech.recordingsOf(lesson).recorded),
      );
      answers.single.complete(voiceAnswer());
      await t.pump();
      expect(
        [sent.length, counts],
        [
          1,
          [1],
        ],
      );
    });

    testWidgets('before anything is sent', (t) async {
      final speech = await on(t, numbered(3));
      speech
        ..downloadLesson(lesson)
        ..closeDownload();
      await t.pump();
      expect(sent, isEmpty);
    });

    testWidgets('during the minute: the next one starts at once', (t) async {
      final speech = await on(t, numbered(1));
      respond = status(429);
      speech.downloadLesson(lesson);
      await t.pump();
      speech.closeDownload();
      respond = (request) async => good(request);
      speech.downloadLesson(lesson);
      await t.pump();
      expect((sent.length, speech.recordingsOf(lesson).recorded), (2, 1));
      await pass(t, const Duration(minutes: 2));
      expect(sent, hasLength(2));
    });

    testWidgets('by the end of the app: no requests and no timers', (t) async {
      lesson = store.createLesson('Lesson 1', const [ItemInput('aba 1')]);
      phone = FakePhoneVoice();
      final requests = <http.Request>[];
      final answer = Completer<http.Response>();
      for (final pumps in [0, 1, 2]) {
        final speech = Speech(
          store,
          testLanguages,
          keys: const AiKeys(),
          client: testClient((request) {
            requests.add(request);
            return pumps == 1
                ? Future.value(http.Response('', 429))
                : answer.future;
          }),
          folder: folder,
          now: () => now,
        );
        await speech.setCloudOn(true);
        speech.downloadLesson(lesson);
        for (var i = 0; i < pumps; i++) {
          await t.pump();
        }
        expect(requests, hasLength(pumps));
        speech.dispose();
      }
      answer.complete(voiceAnswer());
      await t.pump(const Duration(minutes: 2));
      expect(requests, hasLength(2));
    });
  });

  testWidgets('a tap waits for the batch, 4 seconds at most', (t) async {
    final words = plain(2);
    final speech = await on(t, words);
    final answers = hold();
    speech.downloadLesson(lesson);
    await t.pump();
    say(speech, words[0]);
    await t.pump(const Duration(milliseconds: 3900));
    expect(phone.words, isEmpty);
    await t.pump(const Duration(milliseconds: 100));
    expect(phone.words, [words[0]]);
    expect(speech.cloudFailure, isNull, reason: 'a batch takes longer');
    await phone.finished('spoken');

    say(speech, words[1]);
    await t.pump();
    answers.single.complete(voiceAnswer(batchWav(2)));
    await until(t, () => phone.played.isNotEmpty);
    await phone.finished('spoken');
    expect(sent, hasLength(1));
  });

  group('changed meanwhile', () {
    testWidgets('words edited, deleted and added', (t) async {
      final words = plain(3);
      final speech = await on(t, [...words, ...numbered(3)]);
      final answers = hold();
      speech.downloadLesson(lesson);
      await t.pump();
      store
        ..updateItem(idOf(words[0]), const ItemInput('new'))
        ..deleteItem(idOf(words[1]))
        ..updateItem(idOf('aba 1'), const ItemInput('newer'))
        ..deleteItem(idOf('aba 2'))
        ..addItems(lesson, const [ItemInput('newest')]);
      respond = (request) async => good(request);
      answers.single.complete(voiceAnswer(batchWav(3)));
      await untilEnd(t, speech);
      expect(sent, [
        words,
        ['aba 3'],
      ]);
      expect(
        folder.listSync().where((file) => file.path.endsWith('.wav')),
        hasLength(2),
      );
      expect(isRecorded(speech, words[2]), isTrue);
      expect(speech.failedWords, isEmpty);
    });

    for (final (name, change) in <(String, Future<void> Function(Speech))>[
      ('the voice is off', (speech) => speech.setCloudOn(false)),
      (
        'the key is deleted',
        (speech) async {
          await const AiKeys().delete(KeySlot.voice);
          await speech.readCloudKey();
        },
      ),
      // The settings are not open: the next request notices.
      ('the key is lost', (speech) => const AiKeys().delete(KeySlot.voice)),
      ('the lesson is deleted', (_) async => store.deleteLesson(lesson)),
    ]) {
      testWidgets('$name: it ends', (t) async {
        final speech = await on(t, numbered(3));
        final answers = hold();
        speech.downloadLesson(lesson);
        await t.pump();
        await change(speech);
        answers.single.complete(voiceAnswer());
        await t.pump();
        expect((sent.length, speech.download), (1, null));
        expect(screen, [true, false]);
      });
    }

    testWidgets('another copy of the data takes its place', (t) async {
      final files = newFolder();
      final old = File('${files.path}/old.sqlite');
      store = Store(openDatabase(old.path), now: testNow)
        ..setUpLanguages(learning: 'xx', hints: const ['yy']);
      addTearDown(store.dispose);
      final speech = await on(t, numbered(3));
      final answers = hold();
      speech.downloadLesson(lesson);
      await t.pump();
      // With the same ids.
      store.replaceWith(old.copySync('${files.path}/next.sqlite'));
      expect(store.lessons().single.id, lesson);
      expect(speech.download, isNull);
      answers.single.complete(voiceAnswer());
      await t.pump();
      expect(sent, hasLength(1));
    });
  });

  group('in the background', () {
    testWidgets('nothing is sent, a lost request is no failure', (t) async {
      final words = plain(3);
      final speech = await on(t, [...words, 'aba 1']);
      final answers = hold();
      speech.downloadLesson(lesson);
      await t.pump();
      await hide(t);
      answers.single.completeError(http.ClientException('closed'));
      await t.pump();
      await pass(t, const Duration(minutes: 5));
      expect((sent.length, speech.download!.isRunning), (1, true));
      expect(speech.cloudFailure, isNull);
      respond = (request) async => good(request);
      await show(t);
      await untilEnd(t, speech);
      expect(sent, [
        words,
        words,
        ['aba 1'],
      ]);
    });

    testWidgets('a request that ran out of time there is sent again', (
      t,
    ) async {
      final speech = await on(t, numbered(1));
      hold();
      speech.downloadLesson(lesson);
      await t.pump();
      await hide(t);
      await show(t);
      expect(sent, hasLength(1));
      respond = (request) async => good(request);
      await pass(t, const Duration(seconds: 30));
      expect((sent.length, speech.recordingsOf(lesson).recorded), (2, 1));
      expect(speech.failedWords, isEmpty);
    });

    testWidgets('an answer that came there is saved', (t) async {
      final speech = await on(t, numbered(2));
      final answers = hold();
      speech.downloadLesson(lesson);
      await t.pump();
      await hide(t);
      answers.single.complete(voiceAnswer());
      await t.pump();
      expect(isRecorded(speech, 'aba 1'), isTrue);
      expect(sent, hasLength(1));
      respond = (request) async => good(request);
      await show(t);
      expect((sent.length, speech.recordingsOf(lesson).recorded), (2, 2));
    });

    testWidgets('the end is known at once, not after the return', (t) async {
      final speech = await on(t, numbered(2));
      final answers = hold();
      speech.downloadLesson(lesson);
      await t.pump();
      answers[0].complete(voiceAnswer());
      await t.pump();
      await hide(t);
      answers[1].complete(voiceAnswer());
      await t.pump();
      expect(isRecorded(speech, 'aba 2'), isTrue);
      expect(speech.download!.isRunning, isFalse);
      expect(sent, hasLength(2));
    });

    testWidgets('the minute goes on by the clock', (t) async {
      final speech = await on(t, numbered(1));
      respond = status(429);
      speech.downloadLesson(lesson);
      await t.pump();
      await hide(t);
      // Timers stand still while the phone sleeps.
      now = now.add(const Duration(seconds: 20));
      await show(t);
      expect(sent, hasLength(1));
      await hide(t);
      now = now.add(const Duration(seconds: 40));
      respond = (request) async => good(request);
      await show(t);
      expect((sent.length, speech.recordingsOf(lesson).recorded), (2, 1));
    });

    testWidgets('the minute ends there: the request waits for the return', (
      t,
    ) async {
      final speech = await on(t, numbered(1));
      respond = status(429);
      speech.downloadLesson(lesson);
      await t.pump();
      await hide(t);
      await pass(t, const Duration(minutes: 2));
      expect(sent, hasLength(1));
      respond = (request) async => good(request);
      await show(t);
      expect(sent, hasLength(2));
    });
  });

  group('a new key', () {
    Future<void> change(Speech speech) async {
      await const AiKeys().writeVoice('google', 'key-2');
      await speech.readCloudKey();
    }

    for (final code in [429, 401]) {
      testWidgets('the old one gets $code: the word is sent again', (t) async {
        final speech = await on(t, numbered(1));
        final answers = hold();
        speech.downloadLesson(lesson);
        await t.pump();
        await change(speech);
        respond = (request) async => good(request);
        answers.single.complete(http.Response('', code));
        await t.pump();
        expect((sent.length, speech.recordingsOf(lesson).recorded), (2, 1));
        expect(speech.cloudFailure, isNull);
      });
    }

    testWidgets('ends the minute of the old one and has its own', (t) async {
      final speech = await on(t, numbered(1));
      respond = status(429);
      speech.downloadLesson(lesson);
      await t.pump();
      await change(speech);
      await t.pump();
      expect((sent.length, speech.download!.isRunning), (2, true));
      expect(speech.download!.waitsUntil, isNotNull);
      await pass(t, const Duration(minutes: 1));
      expect(
        (sent.length, speech.download!.stoppedBy),
        (3, SpeechResult.limit),
      );
    });

    testWidgets('a wrong one is not sent twice', (t) async {
      final speech = await on(t, numbered(1));
      respond = status(401);
      for (var i = 0; i < 2; i++) {
        speech.downloadLesson(lesson);
        await t.pump();
        expect(speech.download!.stoppedBy, SpeechResult.wrongKey);
        expect(sent, hasLength(1));
      }
      await change(speech);
      respond = (request) async => good(request);
      speech.downloadLesson(lesson);
      await t.pump();
      expect((sent.length, speech.recordingsOf(lesson).recorded), (2, 1));
    });
  });

  testWidgets('the model of a batch: the default one, then the chosen one', (
    t,
  ) async {
    final models = <Object?>[];
    final speech = await on(t, plain(2));
    respond = (request) async {
      models.add((jsonDecode(request.body) as Map)['model']);
      return good(request);
    };
    speech.downloadLesson(lesson);
    await untilEnd(t, speech);
    store.setSetting(Setting.voiceModel, 'gemini-3.8-flash-tts');
    speech.downloadLesson(
      store.createLesson('Lesson 2', const [
        ItemInput('one'),
        ItemInput('two'),
      ]),
    );
    await untilEnd(t, speech);
    expect(models, ['gemini-3.8-flash-lite-tts', 'gemini-3.8-flash-tts']);
  });

  testWidgets(
    'recordings of the former default model are not asked for again',
    (t) async {
      store.setSetting(Setting.voiceModel, 'gemini-3.8-flash-tts');
      final before = await on(t, ['aba', 'ebe', 'ibi']);
      await hear(t, before, 'aba');
      expect(sent, [
        ['aba'],
      ]);

      // As after an update: nothing was chosen, and the default is another one.
      store.setSetting(Setting.voiceModel, null);
      final speech = testSpeech(
        store,
        folder: folder,
        respond: (request) {
          sent.add(wordsOf(request));
          return respond(request);
        },
      );
      await t.pump();
      expect(speech.cloudModel, 'gemini-3.8-flash-lite-tts');
      await hear(t, speech, 'aba');
      expect((sent.length, phone.played.length), (1, 2));
      speech.downloadLesson(lesson);
      await untilEnd(t, speech);
      expect(sent.last, ['ebe', 'ibi']);
      expect(sent, hasLength(2));
    },
  );

  group('a new model', () {
    void change() => store.setSetting(Setting.voiceModel, 'made-up-tts');

    for (final code in [404, 429, 500]) {
      testWidgets('the old one gets $code: the batch is sent again', (t) async {
        final speech = await on(t, plain(3));
        final answers = hold();
        speech.downloadLesson(lesson);
        await t.pump();
        change();
        respond = (request) async => good(request);
        answers.single.complete(http.Response('', code));
        await untilEnd(t, speech);
        expect(sent, [plain(3), plain(3)]);
        expect(speech.download!.stoppedBy, isNull);
        expect(speech.recordingsOf(lesson).recorded, 3);
        expect(speech.cloudFailure, isNull);
      });
    }

    testWidgets('ends the minute of the old one and has its own', (t) async {
      final speech = await on(t, numbered(1));
      respond = status(429);
      speech.downloadLesson(lesson);
      await t.pump();
      change();
      await t.pump();
      expect((sent.length, speech.download!.isRunning), (2, true));
      expect(speech.download!.waitsUntil, isNotNull);
      await pass(t, const Duration(minutes: 1));
      expect(
        (sent.length, speech.download!.stoppedBy),
        (3, SpeechResult.limit),
      );
    });

    testWidgets('is needed after one that does not fit', (t) async {
      final speech = await on(t, numbered(1));
      respond = status(404);
      for (var i = 0; i < 2; i++) {
        speech.downloadLesson(lesson);
        await t.pump();
        expect(speech.download!.stoppedBy, SpeechResult.unfitModel);
        expect(sent, hasLength(1));
      }
      change();
      respond = (request) async => good(request);
      speech.downloadLesson(lesson);
      await t.pump();
      expect((sent.length, speech.recordingsOf(lesson).recorded), (2, 1));
    });
  });

  group('a download that has stopped', () {
    Future<void> setKey(Speech speech, String key) async {
      await const AiKeys().writeVoice('google', key);
      await speech.readCloudKey();
    }

    void setModel(String model) => store.setSetting(Setting.voiceModel, model);

    /// Stops the download of six words by [reason], null for words that failed.
    Future<Speech> stopped(WidgetTester t, SpeechResult? reason) async {
      final speech = await on(t, numbered(6));
      respond = switch (reason) {
        SpeechResult.wrongKey => status(403),
        SpeechResult.unfitModel => status(404),
        SpeechResult.limit => status(429),
        SpeechResult.noNetwork => offline,
        SpeechResult.noAnswer => status(500),
        null => (
          request,
        ) async => sent.length.isOdd ? http.Response('', 500) : good(request),
        _ => (request) async => good(request),
      };
      if (reason == SpeechResult.noSpace) fillDisk();
      speech.downloadLesson(lesson);
      await t.pump();
      if (reason == SpeechResult.limit) {
        await pass(t, const Duration(minutes: 1));
      }
      final download = speech.download!;
      expect((download.isRunning, download.stoppedBy), (false, reason));
      respond = (request) async => good(request);
      sent.clear();
      return speech;
    }

    for (final (reason, forgetsKey, forgetsModel) in [
      (SpeechResult.wrongKey, true, false),
      (SpeechResult.unfitModel, true, true),
      (SpeechResult.limit, true, true),
      (SpeechResult.noNetwork, false, false),
      (SpeechResult.noAnswer, false, false),
      (SpeechResult.noSpace, false, false),
      (null, false, false),
    ]) {
      for (final (name, change, forgets) in [
        ('key', (Speech speech) => setKey(speech, 'key-2'), forgetsKey),
        ('model', (Speech _) async => setModel('made-up-tts'), forgetsModel),
      ]) {
        testWidgets('${reason?.name ?? 'words failed'}, a new $name: '
            '${forgets ? 'forgotten' : 'stays'}', (t) async {
          final speech = await stopped(t, reason);
          final download = speech.download;
          final failed = speech.failedWords;
          // What the listeners see when they are told, see the card.
          VoiceDownload? seen = download;
          speech.addListener(() => seen = speech.download);
          await change(speech);
          await t.pump();
          expect(speech.download, forgets ? isNull : same(download));
          expect(seen, speech.download);
          expect(download!.stoppedBy, reason);
          expect(speech.failedWords, failed);
          expect(sent, isEmpty, reason: 'nothing starts by itself');
        });
      }

      testWidgets('${reason?.name ?? 'words failed'}, the same key and model: '
          'stays', (t) async {
        setModel('made-up-tts');
        final speech = await stopped(t, reason);
        final download = speech.download;
        await setKey(speech, 'key-1');
        setModel('made-up-tts');
        await t.pump();
        expect(speech.download, same(download));
        expect(sent, isEmpty);
      });
    }

    testWidgets('by a wrong key: a new model, then a new key', (t) async {
      final speech = await stopped(t, SpeechResult.wrongKey);
      setModel('made-up-tts');
      await t.pump();
      expect(speech.download?.stoppedBy, SpeechResult.wrongKey);
      await setKey(speech, 'key-2');
      expect(speech.download, isNull);
      expect(sent, isEmpty);
    });
  });

  group('the screen of the phone stays on', () {
    testWidgets('until the download ends', (t) async {
      final speech = await on(t, numbered(1));
      final answers = hold();
      speech.downloadLesson(lesson);
      await t.pump();
      expect(screen, [true]);
      answers.single.complete(voiceAnswer());
      await t.pump();
      expect(screen, [true, false]);
      speech.closeDownload();
      expect(screen, hasLength(2));
    });

    for (final isDownloadLonger in [true, false]) {
      testWidgets(
        'until the last of two ends, ${isDownloadLonger ? 'the download' : 'another user'}',
        (t) async {
          final speech = await on(t, numbered(1));
          hold();
          keepScreenOn(true);
          speech.downloadLesson(lesson);
          await t.pump();
          void endOther() => keepScreenOn(false);
          final ends = [endOther, speech.closeDownload];
          for (final end in isDownloadLonger ? ends : ends.reversed) {
            expect(screen, [true]);
            end();
          }
          expect(screen, [true, false]);
          await t.pump(const Duration(seconds: 30));
        },
      );
    }
  });
}

/// The words that a request asks to read.
List<String> wordsOf(http.Request request) {
  final text = RegExp('"text":("(?:[^"\\\\]|\\\\.)*")')
      .firstMatch(request.body);
  final words = (jsonDecode(text![1]!) as String).split(' <long pause> ');
  return words.length == 1
      ? words
      : [for (final word in words) word.substring(0, word.length - 1)];
}
