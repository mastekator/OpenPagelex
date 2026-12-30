import 'dart:async';
import 'dart:io';

import 'package:flutter/semantics.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:openpagelex/ai/ai_keys.dart';
import 'package:openpagelex/data/models.dart';
import 'package:openpagelex/data/store.dart';
import 'package:openpagelex/ink/ink_body.dart';
import 'package:openpagelex/ink/ink_stage.dart';
import 'package:openpagelex/screens/lesson.dart';
import 'package:openpagelex/screens/voice.dart';
import 'package:openpagelex/screens/voice_download_card.dart';
import 'package:openpagelex/speech/speech.dart';
import 'package:openpagelex/widgets/app_button.dart';
import 'package:openpagelex/widgets/app_card.dart';
import 'package:openpagelex/widgets/dialogs.dart';
import 'package:openpagelex/widgets/ink_bars.dart';

import '../helpers.dart';
import '../speech/cut_recording_test.dart' show record, wavOf;
import '../speech/voice_download_test.dart' show wordsOf;

// All words are made up, all recordings are built here.
void main() {
  late Store store;
  late Directory folder;
  late FakePhoneVoice phone;
  late DateTime now;
  late Speech speech;
  late int lesson;
  late List<List<String>> sent;
  late MockClientHandler respond;

  /// [count] words that go one by one, because of the digits.
  List<String> numbered(int count, [String word = 'aba']) => [
    for (var i = 1; i <= count; i++) '$word $i',
  ];

  http.Response good(http.Request request) {
    final count = wordsOf(request).length;
    return count == 1
        ? voiceAnswer()
        : voiceAnswer(
            wavOf(
              record([
                30,
                for (var i = 0; i < count; i++) ...[40, 50],
              ], rate: 1000),
              rate: 1000,
            ),
          );
  }

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({'voice': 'google key-1'});
    folder = newFolder();
    now = DateTime(2030, 1, 1, 12);
    sent = [];
    respond = (request) async => good(request);
    store = readyStore(now: () => now);
    phone = FakePhoneVoice();
  });

  int addLesson(String title, List<String> words) => store.createLesson(title, [
    for (final word in words) ItemInput(word, translations: {'yy': 't $word'}),
  ]);

  /// Neither the bar nor the blot ever rests while a download runs.
  Future<void> settle(WidgetTester t) async {
    for (var i = 0; i < 12; i++) {
      await t.pump(const Duration(milliseconds: 50));
    }
  }

  Finder text(String part) => find.textContaining(part, findRichText: true);
  Finder button(String label) =>
      find.widgetWithText(AppButton, label).hitTestable();
  final card = find.byType(VoiceDownloadCard);
  final send = button('Send and download');

  /// As the button of the words to fix, not the flat one.
  void expectRaised(WidgetTester t, String label) {
    final AppButton(:kind, :isSmall) = t.widget(button(label));
    expect((kind, isSmall), (AppButtonKind.secondary, true), reason: label);
    expect(find.widgetWithText(OutlinedAppButton, label), findsNothing);
  }

  Future<void> tap(WidgetTester t, Finder finder) async {
    if (finder.hitTestable().evaluate().isEmpty) {
      await t.ensureVisible(finder);
      await settle(t);
    }
    await t.tap(finder.hitTestable());
    await settle(t);
  }

  /// Ends what the test has left: a word that sounds, a download, a request without an answer.
  void testCard(String name, Future<void> Function(WidgetTester t) body) =>
      testWidgets(name, (t) async {
        await body(t);
        speech
          ..stop()
          ..closeDownload();
        await t.pump(const Duration(minutes: 2));
      });

  /// Opens the lesson of [words] in the real app. Motion is reduced there.
  Future<void> open(
    WidgetTester t,
    List<String> words, {
    bool isOn = true,
    Widget Function(int lesson)? home,
  }) async {
    lesson = addLesson('Lesson 1', words);
    speech = testSpeech(
      store,
      folder: folder,
      now: () => now,
      respond: (request) async {
        // A check of the key has no words.
        if (!request.body.contains('"text"')) return http.Response('{}', 200);
        sent.add(wordsOf(request));
        return respond(request);
      },
    );
    if (isOn) await speech.setCloudOn(true);
    await pumpApp(
      t,
      store: store,
      speech: speech,
      voice: phone,
      now: () => now,
      width: 393,
      height: 1000,
      home: home?.call(lesson),
    );
    if (home != null) return;
    await tap(t, find.text('Lessons').last);
    await tap(t, find.text('Lesson 1'));
  }

  /// Agrees to send the words, from any button that asks for that.
  Future<void> start(WidgetTester t, [String label = 'Download audio']) async {
    await tap(t, find.text(label));
    await tap(t, send);
  }

  /// Cutting works in an isolate, which needs real time.
  Future<void> untilEnd(WidgetTester t) async {
    for (var i = 0; speech.download!.isRunning; i++) {
      expect(i, lessThan(5000), reason: 'it never ends');
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 1)),
      );
      await t.pump();
    }
    await settle(t);
  }

  /// The next answers wait to be completed by the test.
  List<Completer<http.Response>> hold() {
    final answers = <Completer<http.Response>>[];
    respond = (_) => (answers..add(Completer())).last.future;
    return answers;
  }

  http.Response status(int code) => http.Response('', code);

  /// What the screen reader is told by itself.
  List<String> news(WidgetTester t) {
    final found = <String>[];
    void visit(SemanticsNode node) {
      if (node.flagsCollection.isLiveRegion) found.add(node.label);
      node.visitChildren((child) {
        visit(child);
        return true;
      });
    }

    visit(
      t.binding.rootPipelineOwner.semanticsOwner?.rootSemanticsNode ??
          t.getSemantics(find.byType(View).first),
    );
    return found;
  }

  group('there is no card', () {
    testCard('without Gemini', (t) async {
      await open(t, ['aba'], isOn: false);
      expect(text('Download audio'), findsNothing);
      await speech.setCloudOn(true);
      await settle(t);
      expect(text('Download audio'), findsOneWidget);
      await const AiKeys().delete(KeySlot.voice);
      await speech.readCloudKey();
      await settle(t);
      expect(text('Download audio'), findsNothing);
    });

    testCard('without words, and it comes with the first one', (t) async {
      await open(t, []);
      expect(text('Download audio'), findsNothing);
      store.addItems(lesson, const [ItemInput('aba')]);
      await settle(t);
      expect(text('0\u00a0of\u00a01 ready'), findsOneWidget);
    });

    testCard('when every word is recorded', (t) async {
      await open(t, ['aba 1']);
      await tap(t, find.bySemanticsLabel('Play: aba 1'));
      expect(speech.recordingsOf(lesson), (recorded: 1, all: 1));
      expect(text('Download audio'), findsNothing);
      expect(text('Audio downloaded'), findsNothing);
      // Another word brings it back.
      store.addItems(lesson, const [ItemInput('aba 2')]);
      await settle(t);
      expect(text('1\u00a0of\u00a02 ready'), findsOneWidget);
    });
  });

  group('nothing is sent without the consent', () {
    testCard('to the first download', (t) async {
      await open(t, numbered(2));
      for (final leave in <Future<void> Function()>[
        () => tap(t, button('Cancel')),
        () => t.tapAt(const Offset(200, 45)),
        () => t.binding.handlePopRoute(),
      ]) {
        await tap(t, find.text('Download audio'));
        expect(send, findsOneWidget);
        await leave();
        await settle(t);
        expect(send, findsNothing);
      }
      expect(sent, isEmpty);
      expect(speech.download, isNull);
      await start(t);
      expect(sent, [
        ['aba 1'],
        ['aba 2'],
      ]);
    });

    testCard('to go on, nor to the rest', (t) async {
      await open(t, numbered(3));
      respond = (_) async => status(500);
      await start(t);
      expect(text('Google does not answer'), findsOneWidget);
      sent.clear();
      await tap(t, button('Continue'));
      expect(text('Send 3\u00a0words'), findsOneWidget);
      await tap(t, button('Cancel'));
      expect(sent, isEmpty);

      respond = (request) async =>
          wordsOf(request).single == 'aba 2' ? status(500) : good(request);
      await start(t, 'Continue');
      expect(text('Some audio is missing'), findsOneWidget);
      sent.clear();
      await tap(t, button('Download the rest'));
      expect(text('Send 1\u00a0word '), findsOneWidget);
      await tap(t, button('Cancel'));
      expect(sent, isEmpty);
    });
  });

  group('the consent', () {
    testCard('says what goes and what does not', (t) async {
      await open(t, numbered(21));
      await tap(t, find.text('Download audio'));
      expect(text('Send 21\u00a0words to\u00a0Google?'), findsOneWidget);
      expect(
        text('Words without a recording: 21, up to 15 at a time'),
        findsOneWidget,
      );
      expect(text('The language: Xaxish'), findsOneWidget);
      expect(text('about 1\u00a0MB'), findsOneWidget);
      expect(text('Google processes the data'), findsOneWidget);
      expect(text('Words that already have'), findsNothing);
    });

    testCard('names the only word', (t) async {
      await open(t, ['aba 1']);
      await tap(t, find.text('Download audio'));
      expect(text('One word or phrase: \u2066aba 1'), findsOneWidget);
      expect(text('about 50\u00a0KB'), findsOneWidget);
    });

    testCard('counts megabytes from 20 words', (t) async {
      await open(t, numbered(20));
      await tap(t, find.bySemanticsLabel('Play: aba 1'));
      await tap(t, find.text('Download audio'));
      expect(text('about 950\u00a0KB'), findsOneWidget);
      expect(text('Words that already have a recording'), findsOneWidget);
    });

    testCard('follows the recordings that come meanwhile', (t) async {
      final answers = hold();
      await open(t, numbered(2));
      await tap(t, find.bySemanticsLabel('Play: aba 1'));
      await tap(t, find.text('Download audio'));
      expect(text('Send 2\u00a0words'), findsOneWidget);
      answers.single.complete(voiceAnswer());
      await settle(t);
      expect(text('Send 1\u00a0word '), findsOneWidget);
      await tap(t, send);
      expect(sent, [
        ['aba 1'],
        ['aba 2'],
      ]);
    });

    testCard('closes when nothing is left to send', (t) async {
      final answers = hold();
      await open(t, ['aba 1']);
      await tap(t, find.bySemanticsLabel('Play: aba 1'));
      await tap(t, find.text('Download audio'));
      answers.single.complete(voiceAnswer());
      await settle(t);
      expect(send, findsNothing);
      expect(find.byType(LessonScreen), findsOneWidget);
      expect(speech.download, isNull);
    });
  });

  group('the download', () {
    testCard('shows one number from the start to the end', (t) async {
      final answers = hold();
      await open(t, numbered(3));
      await start(t);
      expect(text('Downloading audio'), findsOneWidget);
      for (var i = 0; i < 3; i++) {
        expect(text('$i\u00a0of\u00a03. You can leave'), findsOneWidget);
        expect(speech.recordingsOf(lesson), (recorded: i, all: 3));
        answers[i].complete(voiceAnswer());
        await settle(t);
      }
      expect(text('Audio downloaded'), findsOneWidget);
      expect(text('Words one at a time: 3.'), findsOneWidget);
      await tap(t, find.bySemanticsLabel('Close'));
      expect(
        find.descendant(of: card, matching: find.byType(AppCard)),
        findsNothing,
      );
      expect(speech.download, isNull);
    });

    testCard('goes on without the screen', (t) async {
      final answers = hold();
      await open(t, numbered(2));
      await start(t);
      await t.binding.handlePopRoute();
      await settle(t);
      expect(card, findsNothing);
      answers[0].complete(voiceAnswer());
      await settle(t);
      await tap(t, find.text('Lesson 1'));
      expect(text('Downloading audio'), findsOneWidget);
      expect(text('1\u00a0of\u00a02. You can leave'), findsOneWidget);
      answers[1].complete(voiceAnswer());
      await settle(t);
      expect(text('Audio downloaded'), findsOneWidget);
    });

    testCard('is seen in another lesson, which leads to it', (t) async {
      hold();
      await open(t, numbered(2));
      final other = addLesson('Lesson 2', ['ebe 1']);
      await settle(t);
      await start(t);
      await t.binding.handlePopRoute();
      await settle(t);
      await tap(t, find.text('Lesson 2'));
      expect(text('Another lesson is downloading'), findsOneWidget);
      expect(text('“\u2068Lesson 1\u2069”, 0\u00a0of\u00a02.'), findsOneWidget);
      store.renameLesson(lesson, 'Lesson one');
      await settle(t);
      expect(text('“\u2068Lesson one\u2069”'), findsOneWidget);

      await tap(t, text('Another lesson is downloading'));
      expect(text('Downloading audio'), findsOneWidget);
      expect(t.widget<LessonScreen>(find.byType(LessonScreen)).id, lesson);
      await t.binding.handlePopRoute();
      await settle(t);
      expect(find.byType(LessonScreen), findsNothing);
      expect(other, isNot(lesson));
    });

    testCard('can be cancelled, the answer on its way is kept', (t) async {
      final answers = hold();
      await open(t, numbered(3));
      await start(t);
      await tap(t, find.text('Cancel'));
      expect(text('0\u00a0of\u00a03 ready'), findsOneWidget);
      answers.single.complete(voiceAnswer());
      await settle(t);
      expect(text('1\u00a0of\u00a03 ready'), findsOneWidget);
      expect(sent, hasLength(1));
    });

    testCard('waits for the limit and counts the seconds', (t) async {
      final answers = hold();
      await open(t, numbered(2));
      await start(t);
      answers.single.complete(status(429));
      await settle(t);
      expect(text('Waiting for Google'), findsOneWidget);
      expect(text('going on in 1:00.'), findsOneWidget);
      now = now.add(const Duration(seconds: 12));
      await t.pump(const Duration(seconds: 1));
      expect(text('going on in 0:48.'), findsOneWidget);
      respond = (request) async => good(request);
      now = now.add(const Duration(seconds: 48));
      await t.pump(const Duration(seconds: 60));
      await untilEnd(t);
      expect(text('Audio downloaded'), findsOneWidget);
    });
  });

  testCard('the ink of the bar comes to rest when nothing is on its way', (
    t,
  ) async {
    final bar = find.byType(FillBar);
    (int, int?, bool) shown() {
      final FillBar(:done, :requested, :asks) = t.widget(bar);
      return (done, requested, asks);
    }

    final answers = hold();
    await open(t, numbered(3));
    reduceMotion(t, false);
    await start(t);
    expect(shown(), (0, 1, true));
    final state = t.state(bar);
    answers[0].complete(voiceAnswer());
    await settle(t);
    expect(shown(), (1, 1, true));

    answers[1].complete(status(429));
    await settle(t);
    expect(text('Waiting for Google'), findsOneWidget);
    expect(shown().$3, isFalse);
    now = now.add(const Duration(minutes: 1));
    await t.pump(const Duration(minutes: 1));
    await settle(t);
    expect(shown(), (1, 1, true));

    answers[2].complete(status(403));
    await settle(t);
    expect(text('Google rejected the key'), findsOneWidget);
    expect(shown(), (1, 0, false));
    expect(t.state(bar), same(state), reason: 'its ink does not jump');
  });

  group('the end', () {
    for (final (code, title, advice) in [
      (500, 'Google does not answer', 'Continue a little later.'),
      (403, 'Google rejected the key', 'Paste it again in the voice settings.'),
      (
        404,
        'This voice model doesn’t work',
        'Choose another one in the voice settings.',
      ),
      (0, 'No internet', 'Continue when you are back online.'),
    ]) {
      testCard(title, (t) async {
        await open(t, numbered(5));
        respond = (request) async => wordsOf(request).single == 'aba 1'
            ? good(request)
            : code == 0
            ? throw http.ClientException('no network')
            : status(code);
        await start(t);
        await untilEnd(t);
        expect(text(title), findsOneWidget);
        expect(text('1\u00a0of\u00a05. $advice'), findsOneWidget);
        expect(text('Words one at a time: 1.'), findsOneWidget);
        expect(button('Continue'), findsOneWidget);
        final settings = button('Open voice settings');
        if (code != 403 && code != 404) {
          expectRaised(t, 'Continue');
          return expect(settings, findsNothing);
        }
        expectRaised(t, 'Open voice settings');
        expect(
          t.widget<AppButton>(button('Continue')).kind,
          AppButtonKind.quiet,
        );

        expect(
          t.getTopLeft(settings).dy,
          lessThan(t.getTopLeft(button('Continue')).dy),
        );
        await tap(t, settings);
        expect(find.byType(VoiceScreen), findsOneWidget);
        await tap(t, find.text('Lesson').hitTestable());
        expect(find.byType(VoiceScreen), findsNothing);
        expect(text(title), findsOneWidget);
      });
    }

    testCard('another model is chosen: the plain card again', (t) async {
      await open(t, numbered(5));
      respond = (request) async =>
          wordsOf(request).single == 'aba 1' ? good(request) : status(404);
      await start(t);
      await untilEnd(t);
      expect(text('This voice model'), findsOneWidget);
      sent.clear();

      store.setSetting(Setting.voiceModel, 'made-up-tts');
      await settle(t);
      expect(text('This voice model'), findsNothing);
      expect(button('Continue'), findsNothing);
      expect(text('1\u00a0of\u00a05 ready'), findsOneWidget);
      await tap(t, find.text('Download audio'));
      expect(text('Send 4\u00a0words to\u00a0Google?'), findsOneWidget);
      expect(sent, isEmpty);
    });

    testCard('the limit is used up', (t) async {
      respond = (_) async => status(429);
      await open(t, numbered(2));
      await start(t);
      now = now.add(const Duration(minutes: 1));
      await t.pump(const Duration(minutes: 1));
      await untilEnd(t);
      expect(text('Google limit reached'), findsOneWidget);
      // Nothing has come.
      expect(text('one at a time:'), findsNothing);
      expect(text('Words one'), findsNothing);
    });

    testCard('there is no space', (t) async {
      await open(t, numbered(3));
      fillDisk();
      await start(t);
      expect(text('No space left on the phone'), findsOneWidget);
      expect(text('Free up about 150\u00a0KB and continue.'), findsOneWidget);
    });

    testCard('some words are missing: three of them by name', (t) async {
      final bad = {
        for (final i in [1, 3, 5, 7, 9]) 'aba $i',
      };
      respond = (request) async =>
          bad.contains(wordsOf(request).single) ? status(500) : good(request);
      await open(t, numbered(10));
      await start(t);
      await untilEnd(t);
      expect(text('Some audio is missing'), findsOneWidget);
      expect(text('5\u00a0of\u00a010'), findsOneWidget);
      expect(text('aba 5\u2069 and 2 more.'), findsOneWidget);
      expectRaised(t, 'Download the rest');

      // Heard one by one, they need no download.
      respond = (request) async => good(request);
      for (final word in bad) {
        speech
            .speak(
              word,
              itemId: store
                  .terms()
                  .entries
                  .firstWhere((e) => e.value == word)
                  .key,
            )
            .ignore();
        await settle(t);
      }
      expect(text('Audio downloaded'), findsOneWidget);
    });

    testCard('batches are counted', (t) async {
      await open(t, ['aba', 'ebe', 'ibi', 'aba 1']);
      await start(t);
      await untilEnd(t);
      expect(
        text('Words in batches: 3 (1 of 1 worked), one at a time:\u00a01.'),
        findsOneWidget,
      );
    });

    testCard('a word added meanwhile is not missing', (t) async {
      final answers = hold();
      await open(t, ['aba 1']);
      await start(t);
      store.addItems(lesson, const [ItemInput('aba 2')]);
      answers.single.complete(voiceAnswer());
      await settle(t);
      expect(speech.download!.isRunning, isFalse);
      expect(text('1\u00a0of\u00a02 ready'), findsOneWidget);
      expect(text('Some audio'), findsNothing);
    });

    testCard('after a stop the words were heard one by one', (t) async {
      respond = (_) async => throw http.ClientException('no network');
      await open(t, ['aba 1']);
      await start(t);
      expect(text('No internet'), findsWidgets);
      respond = (request) async => good(request);
      await tap(t, find.bySemanticsLabel('Play: aba 1'));
      expect(speech.recordingsOf(lesson).recorded, 1);
      expect(text('Audio downloaded'), findsNothing);
      expect(text('Continue'), findsNothing);
    });
  });

  testCard('without internet every word sounds after it', (t) async {
    await open(t, ['aba 1', 'ebe 2']);
    await start(t);
    await untilEnd(t);
    respond = (_) async => throw http.ClientException('no network');
    sent.clear();
    await tap(t, find.bySemanticsLabel('Close'));

    await tap(t, find.bySemanticsLabel('Play: aba 1'));
    expect(phone.played, hasLength(1));
    await phone.finished('spoken');

    await tap(t, find.text('Exercises'));
    await tap(t, startOf('Dictation'));
    expect(phone.played, hasLength(2));
    await phone.finished('spoken');
    await t.binding.handlePopRoute();
    await settle(t);
    while (find.byType(LessonScreen).hitTestable().evaluate().isEmpty) {
      await t.binding.handlePopRoute();
      await settle(t);
    }

    // Answers until a card that is heard.
    await tap(t, text('Review '));
    for (var i = 0; i < 12 && phone.played.length < 3; i++) {
      final next = [
        'I don’t know',
        'Next',
        'Show answer',
      ].map((label) => button(label)).where((b) => b.evaluate().isNotEmpty);
      if (next.isEmpty) break;
      await tap(t, next.first);
    }
    expect(phone.played.length, greaterThanOrEqualTo(3));
    expect(sent, isEmpty);
    expect(phone.words, isEmpty);
  });

  group('read aloud', () {
    testCard('by itself: the start, the wait, the end, once each', (t) async {
      final semantics = t.ensureSemantics();
      Future<void> later() => t.pump(const Duration(seconds: 3));
      final answers = hold();
      await open(t, numbered(2));
      expect(news(t), isEmpty);
      await start(t);
      expect(news(t), ['Downloading audio']);
      await later();
      expect(
        find.bySemanticsLabel(
          RegExp('^Downloading audio\n0\u00a0of\u00a02. You can leave.*\$'),
        ),
        findsOneWidget,
      );
      expect(news(t), isEmpty);

      answers[0].complete(status(429));
      await settle(t);
      expect(news(t), ['Waiting for Google, about a minute']);
      await later();
      expect(news(t), isEmpty);

      now = now.add(const Duration(minutes: 1));
      await t.pump(const Duration(minutes: 1));
      await settle(t);
      expect(text('Downloading audio'), findsOneWidget);
      expect(news(t), isEmpty);
      answers[1].complete(voiceAnswer());
      await settle(t);
      // The number is not news.
      expect(news(t), isEmpty);
      answers[2].complete(voiceAnswer());
      await settle(t);
      expect(news(t), ['Audio downloaded']);

      // The whole card is one thing to read, and its button is another.
      await later();
      expect(
        find.bySemanticsLabel(RegExp('^Audio downloaded\nEvery word.*\nWords')),
        findsOneWidget,
      );
      // An old state is no news.
      await t.binding.handlePopRoute();
      await settle(t);
      await tap(t, find.text('Lesson 1'));
      expect(text('Audio downloaded'), findsOneWidget);
      expect(news(t), isEmpty);
      semantics.dispose();
    });

    testCard('why it has stopped, also the second time', (t) async {
      final semantics = t.ensureSemantics();
      respond = (_) async => throw http.ClientException('no network');
      await open(t, ['aba 1']);
      for (final label in ['Download audio', 'Continue']) {
        await start(t, label);
        expect(news(t), ['No internet']);
        await t.pump(const Duration(seconds: 3));
        expect(news(t), isEmpty);
      }
      semantics.dispose();
    });
  });

  group('the blot', () {
    Blot blot(WidgetTester t) =>
        t.widget<Blot>(find.descendant(of: card, matching: find.byType(Blot)));

    testCard('is the same all the way and is glad at the end', (t) async {
      final answers = hold();
      await open(t, ['aba 1'], home: (id) => LessonScreen(id));
      await start(t);
      final state = t.state(
        find.descendant(of: card, matching: find.byType(Blot)),
      );
      expect((blot(t).who, blot(t).pose), (Ink.amber, InkPose.calm));
      answers.single.complete(voiceAnswer());
      await settle(t);
      expect(blot(t).pose, InkPose.good);
      expect(blot(t).scene, isNotNull);
      expect(
        t.state(find.descendant(of: card, matching: find.byType(Blot))),
        same(state),
      );
    });

    testCard('is calm if the end was not seen', (t) async {
      final answers = hold();
      await open(t, ['aba 1']);
      await start(t);
      await tap(t, find.text('Today').last);
      answers.single.complete(voiceAnswer());
      await settle(t);
      await tap(t, find.text('Lessons').last);
      expect(text('Audio downloaded'), findsOneWidget);
      expect((blot(t).pose, blot(t).scene), (InkPose.calm, null));
    });
  });

  group('the end is felt', () {
    late FakeMotor motor;
    setUp(() => motor = FakeMotor());
    void pass(int seconds) => now = now.add(Duration(seconds: seconds));

    testCard('as a right answer when all is downloaded', (t) async {
      final answers = hold();
      await open(t, numbered(2));
      await start(t);
      pass(3);
      answers[0].complete(voiceAnswer());
      await settle(t);
      expect(motor.touches, isEmpty);
      answers[1].complete(voiceAnswer());
      await settle(t);
      expect(text('Audio downloaded'), findsOneWidget);
      expect(motor.strengths, [.6]);
      store.renameLesson(lesson, 'Lesson one');
      await settle(t);
      expect(motor.strengths, [.6], reason: 'once');
    });

    testCard('not after a short wait', (t) async {
      final answers = hold();
      await open(t, numbered(1));
      await start(t);
      now = now.add(const Duration(milliseconds: 2999));
      answers.single.complete(voiceAnswer());
      await settle(t);
      expect(text('Audio downloaded'), findsOneWidget);
      expect(motor.touches, isEmpty);
    });

    testCard('when it has stopped, and "Continue" is a new wait', (t) async {
      final answers = hold();
      await open(t, numbered(1));
      await start(t);
      pass(3);
      answers[0].completeError(http.ClientException('no network'));
      await settle(t);
      expect(text('No internet'), findsWidgets);
      expect(motor.strengths, [.8]);
      await tap(t, button('Continue'));
      await tap(t, send);
      expect(answers, hasLength(2));
      answers[1].completeError(http.ClientException('no network'));
      await settle(t);
      expect(motor.strengths, [.8]);
    });

    testCard('when some words are missing, not when they are heard later', (
      t,
    ) async {
      final answers = hold();
      await open(t, numbered(2));
      await start(t);
      pass(3);
      answers[0].complete(status(500));
      await settle(t);
      answers[1].complete(voiceAnswer());
      await settle(t);
      expect(text('Some audio is missing'), findsOneWidget);
      expect(motor.strengths, [.8]);
      respond = (request) async => good(request);
      final item = store.items(lesson).firstWhere((i) => i.term == 'aba 1');
      speech.speak(item.term, itemId: item.id).ignore();
      await settle(t);
      expect(text('Audio downloaded'), findsOneWidget);
      expect(motor.strengths, [.8]);
    });

    testCard('when a word was added meanwhile', (t) async {
      final answers = hold();
      await open(t, numbered(1));
      await start(t);
      store.addItems(lesson, const [ItemInput('ebe 1')]);
      pass(3);
      answers.single.complete(voiceAnswer());
      await settle(t);
      expect(text('1\u00a0of\u00a02 ready'), findsOneWidget);
      expect(motor.strengths, [.8]);
    });

    testCard('not when it is cancelled, also with failed words', (t) async {
      final answers = hold();
      await open(t, numbered(2));
      await start(t);
      answers[0].complete(status(500));
      await settle(t);
      expect(speech.failedWords, ['aba 1']);
      pass(3);
      await tap(t, find.text('Cancel'));
      expect(text('0\u00a0of\u00a02 ready'), findsOneWidget);
      answers[1].complete(voiceAnswer());
      await settle(t);
      expect(motor.touches, isEmpty);
    });

    testCard('not the pause for the limit, but the end after it', (t) async {
      final answers = hold();
      await open(t, numbered(1));
      await start(t);
      pass(3);
      answers[0].complete(status(429));
      await settle(t);
      expect(text('Waiting for Google'), findsOneWidget);
      expect(motor.touches, isEmpty);
      pass(60);
      await t.pump(const Duration(seconds: 60));
      await settle(t);
      expect(motor.touches, isEmpty);
      answers[1].complete(voiceAnswer());
      await settle(t);
      expect(motor.strengths, [.6]);
    });

    testCard('counted from the start, not from when the screen was opened', (
      t,
    ) async {
      final answers = hold();
      await open(t, numbered(1));
      await start(t);
      pass(3);
      await t.binding.handlePopRoute();
      await settle(t);
      await tap(t, find.text('Lesson 1'));
      answers.single.complete(voiceAnswer());
      await settle(t);
      expect(motor.strengths, [.6]);
    });

    for (final (name, hide, show)
        in <
          (
            String,
            Future<void> Function(WidgetTester),
            Future<void> Function(WidgetTester),
          )
        >[
          (
            'on another tab',
            (t) => t.tap(find.text('Today').last),
            (t) => t.tap(find.text('Lessons').last),
          ),
          (
            'under another screen',
            (t) async => unawaited(
              Navigator.of(t.element(card)).push(
                PageRouteBuilder<void>(
                  pageBuilder: (_, _, _) => const SizedBox.expand(),
                ),
              ),
            ),
            (t) => t.binding.handlePopRoute(),
          ),
          (
            'under a panel over the tabs',
            (t) async => unawaited(
              showAppSheet<void>(
                t.element(card),
                title: 'Panel',
                builder: (_) => const SizedBox(height: 100),
              ),
            ),
            (t) => t.binding.handlePopRoute(),
          ),
          (
            'in the background',
            (t) async => [
              AppLifecycleState.inactive,
              AppLifecycleState.hidden,
              AppLifecycleState.paused,
            ].forEach(t.binding.handleAppLifecycleStateChanged),
            (t) async => [
              AppLifecycleState.hidden,
              AppLifecycleState.inactive,
              AppLifecycleState.resumed,
            ].forEach(t.binding.handleAppLifecycleStateChanged),
          ),
        ]) {
      testCard('not $name, nor after the return', (t) async {
        final answers = hold();
        await open(t, numbered(1));
        await start(t);
        await hide(t);
        await settle(t);
        pass(3);
        answers.single.complete(voiceAnswer());
        await settle(t);
        expect(speech.download!.isRunning, isFalse);
        await show(t);
        await settle(t);
        expect(text('Audio downloaded'), findsOneWidget);
        expect(motor.touches, isEmpty);
      });
    }

    testCard('only while the card is between the bar and the tabs', (t) async {
      final answers = hold();
      await open(t, numbered(40));
      await start(t);
      final page = t
          .state<ScrollableState>(
            find.ancestor(of: card, matching: find.byType(Scrollable)).first,
          )
          .position;
      final bottom = t.getRect(card).bottom;
      final covered = MediaQuery.paddingOf(t.element(card)).top;

      // One point of it is seen under the bar, then none.
      for (final (offset, strengths) in [
        (bottom - covered - 1, [.8]),
        (bottom - covered + 1, [.8]),
      ]) {
        page.jumpTo(offset);
        await settle(t);
        expect(card, findsOneWidget);
        pass(3);
        answers.last.completeError(http.ClientException('no network'));
        await settle(t);
        expect(speech.download!.isRunning, isFalse);
        expect(motor.strengths, strengths);
        speech
          ..closeDownload()
          ..downloadLesson(lesson);
        await settle(t);
      }
    });

    testCard('not while the card is behind the tabs', (t) async {
      final answers = hold();
      await open(t, numbered(1));
      await start(t);
      final top = t.getRect(card).top;
      final covered = MediaQuery.paddingOf(t.element(card)).bottom;

      // One point of it is seen over the tabs, then none.
      for (final height in [top + covered + 1, top + covered - 1]) {
        t.view.physicalSize = Size(t.view.physicalSize.width, height);
        await settle(t);
        expect(t.getRect(card).top, top);
        pass(3);
        answers.last.completeError(http.ClientException('no network'));
        await settle(t);
        expect(speech.download!.isRunning, isFalse);
        expect(motor.strengths, [.8]);
        speech
          ..closeDownload()
          ..downloadLesson(lesson);
        await settle(t);
      }
    });
  });

  testCard('200 words are looked for only when something changes', (t) async {
    respond = (_) async => status(429);
    await open(t, numbered(200));
    final watch = Stopwatch()..start();
    for (var i = 0; i < 100; i++) {
      speech.recordingsOf(lesson);
    }
    debugPrint('200 words: ${watch.elapsedMicroseconds / 100} us');
    await start(t);
    expect(text('Waiting for Google'), findsOneWidget);
    final looks = _Looks();
    await IOOverrides.runWithIOOverrides(
      () => t.pump(const Duration(seconds: 1)),
      looks,
    );
    expect(looks.count, 0);
  });
}

base class _Looks extends IOOverrides {
  int count = 0;

  @override
  File createFile(String path) {
    count++;
    return super.createFile(path);
  }
}
