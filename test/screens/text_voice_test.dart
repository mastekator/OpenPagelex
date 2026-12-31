import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:openpagelex/data/models.dart';
import 'package:openpagelex/data/store.dart';
import 'package:openpagelex/screens/lesson_text.dart';
import 'package:openpagelex/screens/text_voice_card.dart';
import 'package:openpagelex/screens/voice.dart';
import 'package:openpagelex/speech/speech.dart';
import 'package:openpagelex/widgets/app_button.dart';
import 'package:openpagelex/widgets/app_page.dart';
import 'package:openpagelex/widgets/app_page_route.dart';
import 'package:openpagelex/widgets/dialogs.dart';
import 'package:openpagelex/widgets/speak_button.dart';
import 'package:openpagelex/widgets/voice_reason.dart';
import 'package:openpagelex/widgets/wait_ring.dart';

import '../helpers.dart';
import '../speech/cut_recording_test.dart' show record, wavOf;
import '../speech/voice_download_test.dart' show wordsOf;

// All texts, names and keys are made up.
const story = LessonText(
  title: 'Old title',
  body: 'Aba nor ebe.\n\nNor aba!',
  translation: 'The old translation.',
  translationLanguage: 'yy',
  length: TextLength.short,
  used: 2,
  total: 2,
);

const dialogue = LessonText(
  title: 'Talk',
  body: 'Aba ebe!\nNor ebe.',
  translation: 'One.\nTwo.',
  translationLanguage: 'yy',
  length: TextLength.short,
  used: 2,
  total: 2,
  dialogue: (woman: 'Umu', man: 'Oro', speakers: [Speaker.man, Speaker.woman]),
  sentences: [
    Sentence(
      line: 0,
      speaker: Speaker.man,
      body: 'Aba ebe!',
      translation: 'One.',
    ),
    Sentence(
      line: 1,
      speaker: Speaker.woman,
      body: 'Nor ebe.',
      translation: 'Two.',
    ),
  ],
);

http.Response status(int code) => http.Response('', code);

void main() {
  final wav = wavOf(record([0, 200], rate: 100), rate: 100);

  late Store store;
  late Directory folder;
  late List<http.Request> sent;
  late MockClientHandler respond;
  late DateTime now;
  late FakePhoneVoice phone;
  late Speech speech;

  /// Whether the phone keeps its screen on, by every change.
  late List<Object?> screen;

  /// See [hold].
  Completer<http.Response>? held;

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({'voice': 'google+texts key-1'});
    folder = newFolder();
    sent = [];
    respond = (_) async => voiceAnswer(wav);
    now = DateTime(2030, 1, 1, 14, 20);
    screen = [];
    held = null;
  });

  /// Stops what is still being read or requested at the end.
  void testVoice(String name, Future<void> Function(WidgetTester t) body) =>
      testWidgets(name, (t) async {
        try {
          await body(t);
        } finally {
          speech.stop();
          if (held case final held? when !held.isCompleted) {
            held.complete(status(504));
          }
          await t.pump();
        }
      });

  /// The ring and the drop never rest, so there is nothing to settle.
  Future<void> settle(WidgetTester t) async {
    for (var i = 0; i < 16; i++) {
      await t.pump(const Duration(milliseconds: 50));
    }
  }

  /// Opens [texts], which are saved unless [isSaved] is false. [reads] is the decision about texts,
  /// [batches] about words that go together.
  Future<void> open(
    WidgetTester t, {
    List<LessonText> texts = const [story],
    bool isSaved = true,
    bool hasPhone = true,
    bool isCloudOn = true,
    bool? reads = true,
    bool? batches = false,
    List<ItemInput> items = const [ItemInput('aba'), ItemInput('ebe')],
    String? learning,
    String? language,
    double width = 375,
    double height = 700,
    double textScale = 1,
    Brightness brightness = Brightness.light,
  }) async {
    const channel = MethodChannel('openpagelex/screen');
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
      call,
    ) async {
      screen.add(call.arguments);
      return null;
    });
    store = learning == null
        ? readyStore()
        : (newStore()..setUpLanguages(learning: learning, hints: ['yy']));
    if (language != null) store.setSetting(Setting.interfaceLanguage, language);
    final lesson = store.createLesson('Lesson 1', items);
    if (isSaved) store.addText(lesson, texts.single);
    phone = FakePhoneVoice(
      voices: [
        if (hasPhone) {...FakePhoneVoice.xaxa, 'language': learning ?? 'xx'},
      ],
    );
    speech = testSpeech(
      store,
      folder: folder,
      now: () => now,
      respond: (request) {
        sent.add(request);
        return respond(request);
      },
    );
    if (isCloudOn) await speech.setCloudOn(true);
    if (reads != null) await speech.setReadsTexts(reads);
    if (batches != null) speech.setSendsBatches(batches);
    await pumpApp(
      t,
      home: const SizedBox(),
      store: store,
      voice: phone,
      speech: speech,
      width: width,
      height: height,
      textScale: textScale,
      brightness: brightness,
    );
    t
        .state<NavigatorState>(find.byType(Navigator).first)
        .push(
          AppPageRoute<void>(
            builder: (_) =>
                LessonTextScreen(lesson, isSaved ? store.texts(lesson) : texts),
          ),
        )
        .ignore();
    await settle(t);
    expect(find.byType(LessonTextScreen), findsOne);
  }

  int id() => store.texts(store.lessons().single.id).single.id!;
  File file() => File('${folder.path}/text-${id()}.wav');

  Finder say([String label = 'Play the text']) => find.bySemanticsLabel(label);
  final stop = find.text('Stop');
  final waiting = find.text('Preparing the recording');
  final ring = find.byType(WaitRing);
  final card = find.byType(TextVoiceCard);

  Future<void> tap(WidgetTester t, Finder finder) async {
    await t.tap(finder.hitTestable());
    await settle(t);
  }

  /// Checking and writing a recording need real time.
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
    await settle(t);
  }

  Future<void> back(WidgetTester t) async {
    await t.binding.handlePopRoute();
    await settle(t);
  }

  /// Google answers only when the result is completed.
  Completer<http.Response> hold() {
    final answer = held = Completer<http.Response>();
    respond = (_) => answer.future;
    return answer;
  }

  /// The [nth] marked word of the text.
  Future<void> tapWord(WidgetTester t, String word, {int nth = 0}) async {
    final found = <TapGestureRecognizer>[];
    for (final text in t.widgetList<RichText>(find.byType(RichText))) {
      text.text.visitChildren((span) {
        if (span
            case TextSpan(
              text: final it,
              :final TapGestureRecognizer recognizer,
            )
            when it == word) {
          found.add(recognizer);
        }
        return true;
      });
    }
    found[nth].onTap!();
    await settle(t);
  }

  String cardText(WidgetTester t) => t
      .widgetList<RichText>(
        find.descendant(of: card, matching: find.byType(RichText)),
      )
      .map((text) => text.text.toPlainText())
      .join('|');

  /// The voice may read on from where it was if it [isStopped].
  void expectQuiet({bool isStopped = false}) {
    final button = say(isStopped ? 'Play from the start' : 'Play the text');
    expect([button.evaluate().length, stop.evaluate().length], [1, 0]);
    expect([ring, card].map((f) => f.evaluate().length), [0, 0]);
    expect(screen, isNotEmpty);
    expect(screen.last, isFalse, reason: 'the screen may go off');
  }

  ScrollPosition pagePosition(WidgetTester t) => t
      .state<ScrollableState>(
        find
            .descendant(
              of: find.byType(AppPage),
              matching: find.byType(Scrollable),
            )
            .first,
      )
      .position;

  /// Scrolls down to [finder]: what is far from the screen is not built.
  Future<void> reveal(WidgetTester t, Finder finder) async {
    final scroll = pagePosition(t)..jumpTo(0);
    await t.pump();
    while (finder.hitTestable().evaluate().isEmpty && scroll.extentAfter > 0) {
      scroll.jumpTo(scroll.pixels + 60);
      await t.pump();
    }
    expect(finder.hitTestable(), findsWidgets);
  }

  /// Where the words are.
  Finder textWith(String start) => find.byWidgetPredicate(
    (w) => w is RichText && w.text.toPlainText().startsWith(start),
  );

  group('a text that is not saved', () {
    const hint = 'Save the text, and the Google voice will read it.';

    testVoice('is read by the phone, a hint tells how to change it', (t) async {
      await open(t, isSaved: false);
      expect(find.text(hint), findsOne);
      await tap(t, say());
      expect(phone.words, ['Aba nor ebe.\nNor aba!']);
      expect(stop, findsOne);
      expect(screen, [true]);
      await phone.started();
      await phone.finished('spoken');
      await settle(t);
      expectQuiet();
      await tap(t, find.text('Save to lesson'));
      expect(find.text(hint), findsNothing);
      expect(sent, isEmpty, reason: 'saving sends nothing');
    });

    for (final (name, isCloudOn, reads) in [
      ('without Gemini', false, null),
      ('while texts are not decided', true, null),
      ('after the phone was chosen', true, false),
    ]) {
      testVoice('has no hint $name', (t) async {
        await open(t, isSaved: false, isCloudOn: isCloudOn, reads: reads);
        expect(find.text(hint), findsNothing);
        await tap(t, say());
        expect((phone.words.length, sent.length), (1, 0));
        await tap(t, stop);
        expectQuiet();
      });
    }

    testVoice('a series has its own hint', (t) async {
      await open(t, isSaved: false, texts: const [story, dialogue]);
      expect(
        find.text('Save the series, and the Google voice will read it.'),
        findsOne,
      );
    });

    testVoice('has no button without a voice of the phone', (t) async {
      await open(t, isSaved: false, hasPhone: false);
      expect(say(), findsNothing);
    });
  });

  group('a saved text', () {
    testVoice('without Gemini is read by the phone, nobody is asked', (
      t,
    ) async {
      await open(t, isCloudOn: false, reads: null);
      await tap(t, say());
      expect(stop, findsOne);
      expect(phone.words, ['Aba nor ebe.\nNor aba!']);
      expect(sent, isEmpty);
    });

    testVoice('is read by the phone if that was chosen', (t) async {
      await open(t, reads: false);
      await tap(t, say());
      expect((phone.words.length, sent.length), (1, 0));
      expect(card, findsNothing);
    });

    testVoice('has no button if nobody may read it', (t) async {
      await open(t, reads: false, hasPhone: false);
      expect(say(), findsNothing);
      // The choice may change on another screen.
      await speech.setReadsTexts(true);
      await settle(t);
      expect(say(), findsOne);
    });

    testVoice('is prepared, sounds until "Stop", then plays at once', (
      t,
    ) async {
      final answer = hold();
      await open(t);
      await tap(t, find.text('Translation'));
      expect(sent, isEmpty, reason: 'only a tap on the speaker sends it');
      await t.tap(say());
      await t.pump(const Duration(milliseconds: 100));
      expect([ring, card].map((f) => f.evaluate().length), [0, 0]);
      await settle(t);
      expect([waiting, ring], [findsOne, findsOne]);
      expect(find.bySemanticsLabel('Preparing the recording'), findsWidgets);
      expect(find.text('The old translation.'), findsOne);
      expect(screen, [true]);
      // Quieter than the buttons of the page: the card leaves by itself.
      expect(find.byType(OutlinedAppButton), findsNWidgets(2));
      // The button does nothing meanwhile.
      await tap(t, ring);
      expect(waiting, findsOne);

      answer.complete(voiceAnswer(wav));
      await untilPlayed(t);
      expect([stop, card, ring], [findsOne, findsNothing, findsNothing]);
      expect(find.text('The old translation.'), findsOne);
      await tap(t, stop);
      expectQuiet(isStopped: true);

      respond = (_) => throw http.ClientException('no network');
      await t.tap(say('Play from the start'));
      await t.pump();
      expect(stop, findsOne, reason: 'at once');
      await untilPlayed(t, 2);
      await phone.finished('spoken');
      await settle(t);
      expectQuiet();
      expect((sent.length, phone.words.length), (1, 0));
    });

    testVoice('a dialogue goes with its speakers, without the names', (
      t,
    ) async {
      await open(t, texts: const [dialogue]);
      await tap(t, say());
      await untilPlayed(t);
      final body = jsonDecode(sent.single.body) as Map<String, Object?>;
      final input = (body['input']! as List).single as Map;
      final lines = input['content']! as List;
      expect(
        [
          for (final line in lines.cast<Map<String, Object?>>())
            (
              line['text'],
              ((line['annotations']! as List).single as Map)['speaker'],
            ),
        ],
        [('Aba ebe!', 'man'), ('Nor ebe.', 'woman')],
      );
      for (final name in ['Umu', 'Oro', 'Talk', 'One.', 'Lesson 1']) {
        expect(sent.single.body, isNot(contains(name)));
      }
    });
  });

  group('the first tap asks for the consent:', () {
    testVoice('"Turn on" sends this text at once', (t) async {
      FlutterSecureStorage.setMockInitialValues({'voice': 'google key-1'});
      hold();
      await open(t, reads: null);
      await tap(t, say());
      expect(find.text('Voice for texts'), findsWidgets);
      expect(sent, isEmpty);
      await scrollTo(t, find.text('Turn on'));
      await tap(t, find.text('Turn on'));
      await settle(t);
      expect((speech.readsTexts, sent.length), (true, 1));
      expect(waiting, findsOne);
      await tap(t, find.text('Cancel'));
      expectQuiet();
    });

    testVoice('"Use the phone’s voice" is remembered', (t) async {
      await open(t, reads: null);
      await tap(t, say());
      await scrollTo(t, find.text('Use the phone’s voice'));
      await tap(t, find.text('Use the phone’s voice'));
      expect((phone.words.length, stop.evaluate().length), (1, 1));
      await tap(t, stop);
      await tap(t, say());
      expect((phone.words.length, sent.length), (2, 0));
      expect(speech.readsTexts, isFalse);
    });

    testVoice('"back" decides nothing', (t) async {
      await open(t, reads: null);
      await tap(t, say());
      await back(t);
      expect(
        (speech.readsTexts, phone.words.length, sent.length),
        (null, 0, 0),
      );
      expect(screen, isEmpty);
      await tap(t, say());
      expect(find.text('Voice for texts'), findsWidgets);
    });
  });

  group('while the recording is prepared', () {
    /// The recording comes, nothing sounds, and the next tap plays it without a request.
    Future<void> expectSaved(
      WidgetTester t,
      Completer<http.Response> answer,
    ) async {
      final read = phone.words.length;
      answer.complete(voiceAnswer(wav));
      await until(t, () => speech.hasTextRecording(id()));
      await settle(t);
      expect((phone.played.length, phone.words.length), (0, read));
      await tap(t, say());
      expect((phone.played.length, sent.length), (1, 1));
    }

    testVoice('"Cancel" ends the waiting', (t) async {
      final answer = hold();
      await open(t);
      await tap(t, say());
      await tap(t, find.text('Cancel'));
      expectQuiet();
      await expectSaved(t, answer);
    });

    testVoice('the phone reads at once if it is asked to', (t) async {
      final answer = hold();
      await open(t);
      await tap(t, say());
      await tap(t, find.text('Use the phone’s voice'));
      expect([stop, card], [findsOne, findsNothing]);
      expect(phone.words, ['Aba nor ebe.\nNor aba!']);
      await phone.started();
      expect(speech.readsTexts, isTrue, reason: 'only this time');
      answer.complete(voiceAnswer(wav));
      await until(t, () => speech.hasTextRecording(id()));
      await settle(t);
      expect([stop, phone.played], [findsOne, isEmpty]);
      expect(screen, [true]);
      await phone.finished('spoken');
      await settle(t);
      expectQuiet();
    });

    testVoice('without a voice of the phone there is only "Cancel"', (t) async {
      hold();
      await open(t, hasPhone: false);
      await tap(t, say());
      expect(find.text('Cancel'), findsOne);
      expect(find.text('Use the phone’s voice'), findsNothing);
      await tap(t, find.text('Cancel'));
      expectQuiet();
    });

    testVoice('leaving the screen ends it, the recording stays', (t) async {
      final answer = hold();
      await open(t);
      await tap(t, say());
      await back(t);
      expect(find.byType(LessonTextScreen), findsNothing);
      expect(screen, [true, false]);
      answer.complete(voiceAnswer(wav));
      await until(t, () => speech.hasTextRecording(id()));
      await settle(t);
      expect([phone.played, phone.words], [isEmpty, isEmpty]);
      expect(screen, [true, false]);
    });

    testVoice('a hidden app ends it, the button works afterwards', (t) async {
      final answer = hold();
      await open(t);
      await tap(t, say());
      const down = [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
      ];
      down.forEach(t.binding.handleAppLifecycleStateChanged);
      await t.pump();
      for (final state in [
        ...down.reversed.skip(1),
        AppLifecycleState.resumed,
      ]) {
        t.binding.handleAppLifecycleStateChanged(state);
      }
      await settle(t);
      expectQuiet();
      await expectSaved(t, answer);
    });

    testVoice('words can be looked up, one request goes on', (t) async {
      final answer = hold();
      await open(t, height: 1200);
      await tap(t, find.text('Translation'));
      await tap(t, say());
      final place = t.getTopLeft(card);
      respond = (_) async => voiceAnswer();
      await tapWord(t, 'Aba');
      await untilPlayed(t);
      expect(find.bySemanticsLabel('Play: aba'), findsOne);
      expect([waiting, t.getTopLeft(card)], [findsOne, place]);
      // Another word in the open panel, then no word.
      await tapWord(t, 'ebe');
      await untilPlayed(t, 2);
      expect(find.bySemanticsLabel('Play: ebe'), findsOne);
      expect(waiting, findsOne);
      await back(t);
      expect(find.bySemanticsLabel('Play: ebe'), findsNothing);
      expect(waiting, findsOne);
      await tapWord(t, 'aba');
      expect(screen, [true], reason: 'on without a break');
      await untilPlayed(t, 3);
      await phone.finished('spoken');

      answer.complete(voiceAnswer(wav));
      await untilPlayed(t, 4);
      expect([stop, card], [findsOne, findsNothing]);
      expect(find.bySemanticsLabel('Play: aba'), findsOne);
      expect(find.text('The old translation.'), findsOne);
      expect(sent, hasLength(3), reason: 'the text and two words');
      // A text that sounds stops for another word, as ever.
      await tapWord(t, 'ebe');
      await untilPlayed(t, 5);
      expect(stop, findsNothing);
    });

    testVoice('waits for the end of a word that is read meanwhile', (t) async {
      final answer = hold();
      await open(t);
      await tap(t, say());
      respond = (_) async => voiceAnswer();
      await tapWord(t, 'Aba');
      await untilPlayed(t);
      expect(waiting, findsOne);
      answer.complete(voiceAnswer(wav));
      await until(t, () => file().existsSync());
      await settle(t);
      expect(waiting, findsOne);
      expect(phone.played, hasLength(1));

      await phone.finished('spoken');
      await untilPlayed(t, 2);
      expect(phone.played.last.path, file().path);
      expect([stop, card], [findsOne, findsNothing]);
      expect(sent, hasLength(2), reason: 'the text and the word');
    });

    testVoice('the question before deleting ends it', (t) async {
      hold();
      await open(t);
      await tap(t, say());
      await tap(t, find.text('Delete'));
      expect(find.textContaining('recording'), findsNothing);
      await tap(t, find.text('Cancel').last);
      expectQuiet();
    });
  });

  group('a tapped word', () {
    final panel = find.byType(AppSheet);
    final question = find.text('Send several words at\u00a0once?');
    final yes = find.text('Yes, up to 15 words');
    final no = find.text('No, one at a time');
    Finder play(String word) => find.bySemanticsLabel('Play: $word');
    Finder loading(String word) =>
        find.bySemanticsLabel('Loading the voice: $word');
    const four = [
      ItemInput('obo'),
      ItemInput('aba'),
      ItemInput('ibi'),
      ItemInput('ebe'),
    ];

    /// Answers every request for words, however many they are.
    void answerWords() => respond = (request) async {
      final count = wordsOf(request).length;
      return voiceAnswer(
        count == 1
            ? null
            : wavOf(
                record([
                  30,
                  for (var i = 0; i < count; i++) ...[40, 50],
                ], rate: 1000),
                rate: 1000,
              ),
      );
    };

    void close(WidgetTester t) => Navigator.of(
      t.element(find.byType(LessonTextScreen)),
      rootNavigator: true,
    ).pop();

    Future<void> turnReaderOn(WidgetTester t) async {
      t.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(accessibleNavigation: true);
      await t.pump();
    }

    /// The buttons of the question scroll with its text.
    Future<void> choose(WidgetTester t, Finder button) async {
      await t.ensureVisible(button);
      await settle(t);
      await tap(t, button);
    }

    for (final (name, texts, isSaved) in [
      ('a story', const [story], true),
      ('a story that is not saved', const [story], false),
      ('a dialogue', const [dialogue], true),
      ('a dialogue that is not saved', const [dialogue], false),
      ('a series', const [story, story], false),
    ]) {
      testVoice('sounds once in $name', (t) async {
        await open(t, texts: texts, isSaved: isSaved, isCloudOn: false);
        await tapWord(t, 'Aba', nth: texts.length - 1);
        expect(phone.words, ['aba']);
        expect(phone.quiet, [false], reason: 'as after a tap on the button');
        await phone.started();

        await tapWord(t, 'ebe');
        expect(phone.words, ['aba', 'ebe']);
        await phone.started();
        await tapWord(t, 'ebe');
        expect(phone.words, ['aba', 'ebe', 'ebe']);
        await phone.started();

        final stops = phone.count('stop');
        close(t);
        await settle(t);
        expect(phone.count('stop'), stops + 1);
        expect(phone.words, hasLength(3));
        expect(sent, isEmpty);
      });
    }

    testVoice('is silent if its panel has been closed at once', (t) async {
      await open(t, isCloudOn: false);
      final word = find.textContaining('Aba nor', findRichText: true);
      final spot = t.getTopLeft(word) + const Offset(8, 14);
      await t.tapAt(spot);
      close(t);
      await settle(t);
      expect([panel, phone.words], [findsNothing, isEmpty]);

      // The button is on the screen while the panel leaves.
      await t.tapAt(spot);
      await settle(t);
      await phone.started();
      expect(phone.words, ['aba']);
      await t.tapAt(spot);
      close(t);
      await t.pump();
      expect(panel, findsOne);
      await settle(t);
      expect(phone.words, ['aba']);
    });

    testVoice('is the first of several, each has a button', (t) async {
      await open(
        t,
        isCloudOn: false,
        items: const [ItemInput('aba'), ItemInput('Aba')],
      );
      await tapWord(t, 'Aba');
      expect(phone.words, ['aba']);
      await tap(t, play('Aba'));
      expect(phone.words, ['aba', 'Aba']);
    });

    testVoice('sounds only after its button with a screen reader', (t) async {
      final semantics = t.ensureSemantics();
      await open(t, batches: true);
      await turnReaderOn(t);
      await tapWord(t, 'Aba');
      await tapWord(t, 'Aba');
      await tapWord(t, 'ebe');
      await t.pump(const Duration(seconds: 5));
      expect([sent, phone.words, phone.played], everyElement(isEmpty));
      answerWords();
      await tap(t, play('ebe'));
      await untilPlayed(t);
      expect(sent.map(wordsOf), [
        ['ebe', 'aba'],
      ]);
      final stops = phone.count('stop');
      await tapWord(t, 'Aba');
      expect(phone.count('stop'), stops + 1);
      expect(phone.played, hasLength(1));
      semantics.dispose();
    });

    testVoice('without any voice has neither a sound nor a button', (t) async {
      await open(t, isCloudOn: false, hasPhone: false);
      await tapWord(t, 'Aba');
      expect([panel, play('aba')], [findsOne, findsNothing]);
      expect([sent, phone.words], everyElement(isEmpty));
    });

    testVoice('loads for 4 seconds, another tap does not add to them', (
      t,
    ) async {
      final answer = hold();
      await open(t);
      await tapWord(t, 'Aba');
      expect(loading('aba'), findsOne);
      await t.pump(const Duration(seconds: 2));
      await tapWord(t, 'Aba');
      expect(phone.words, isEmpty);
      await t.pump(const Duration(milliseconds: 500));
      expect(phone.words, ['aba']);
      await phone.started();
      await settle(t);
      expect(play('aba'), findsOne);

      // The recording is kept for the next time.
      answer.complete(voiceAnswer());
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await settle(t);
      expect(phone.played, isEmpty);
      await tapWord(t, 'Aba');
      await untilPlayed(t);
      expect(sent, hasLength(1));
    });

    testVoice('tells why it is silent', (t) async {
      respond = (_) async => status(429);
      await open(t, hasPhone: false);
      await tapWord(t, 'Aba');
      final reason = find.textContaining('limit', findRichText: true);
      await until(t, () => t.any(reason));
      expect(play('aba'), findsOne);
      await t.pump(const Duration(seconds: 10));
    });

    for (final byButton in [false, true]) {
      testVoice('goes with the words of its text first, by the button: '
          '$byButton', (t) async {
        await open(t, batches: true, items: four);
        if (byButton) await turnReaderOn(t);
        answerWords();
        await tapWord(t, 'ebe');
        if (byButton) await tap(t, play('ebe'));
        await untilPlayed(t);
        expect(sent.map(wordsOf), [
          ['ebe', 'aba', 'obo', 'ibi'],
        ]);
      });
    }

    testVoice('of a series goes with the words of its part first', (t) async {
      const other = LessonText(
        title: 'Other',
        body: 'Ibi nor aba.',
        translation: 'It rains.',
        translationLanguage: 'yy',
        length: TextLength.short,
        used: 2,
        total: 2,
      );
      answerWords();
      await open(
        t,
        texts: const [story, other],
        isSaved: false,
        batches: true,
        items: four,
      );
      await tapWord(t, 'Ibi');
      await untilPlayed(t);
      expect(sent.map(wordsOf), [
        ['ibi', 'aba', 'obo', 'ebe'],
      ]);
    });

    for (final (answer, button, words) in [
      ('yes', yes, ['aba', 'ebe']),
      ('no', no, ['aba']),
    ]) {
      testVoice('sounds after the answer "$answer"', (t) async {
        answerWords();
        await open(t, batches: null);
        await tapWord(t, 'Aba');
        expect([question, panel], [findsOne, findsNWidgets(2)]);
        expect([sent, phone.words], everyElement(isEmpty));
        await choose(t, button);
        expect([question, panel], [findsNothing, findsOne]);
        await untilPlayed(t);
        expect(sent.map(wordsOf), [words]);
        expect(phone.words, isEmpty);
        await tapWord(t, 'ebe');
        await untilPlayed(t, 2);
        expect(question, findsNothing);
      });
    }

    testVoice('is read by the phone after no answer, then asks again', (
      t,
    ) async {
      await open(t, batches: null);
      await tapWord(t, 'Aba');
      await back(t);
      expect([question, panel], [findsNothing, findsOne]);
      expect(phone.words, ['aba']);
      await phone.started();
      await tapWord(t, 'Aba');
      expect(question, findsOne);
      await back(t);
      await tap(t, play('aba'));
      expect(question, findsOne);
      await back(t);
      expect(sent, isEmpty);
    });

    testVoice('without a voice of the phone tells that after no answer', (
      t,
    ) async {
      await open(t, batches: null, hasPhone: false);
      await tapWord(t, 'Aba');
      await back(t);
      expect(find.byType(VoiceReason), findsOne);
      expect([sent, phone.words], everyElement(isEmpty));
      await t.pump(const Duration(seconds: 10));
    });

    testVoice('asks once after quick taps', (t) async {
      await open(t, batches: null);
      final word = find.textContaining('Aba nor', findRichText: true);
      final spot = t.getTopLeft(word) + const Offset(8, 14);
      await t.tapAt(spot);
      await t.tapAt(spot);
      await settle(t);
      expect(question, findsOne);
      await back(t);
      expect([question, panel], [findsNothing, findsOne]);
      // The question covers the button at once, so a second touch would not reach it.
      final button = t.state<SpeakButtonState>(find.byType(SpeakButton));
      unawaited(button.tap());
      unawaited(button.tap());
      await settle(t);
      expect(question, findsOne);
      await back(t);
      expect(question, findsNothing);
      expect(sent, isEmpty);
    });

    for (final isAnswered in [true, false]) {
      testVoice('asks while the recording is prepared, answered: '
          '$isAnswered', (t) async {
        final answer = hold();
        await open(t, batches: null);
        await tap(t, say());
        await tapWord(t, 'Aba');
        expect(question, findsOne);
        expect(waiting, findsOne);
        answerWords();
        if (isAnswered) {
          await choose(t, yes);
          await untilPlayed(t);
        } else {
          await back(t);
          expect(phone.words, ['aba']);
          await phone.started();
        }
        final before = phone.played.length;
        answer.complete(voiceAnswer(wav));
        await until(t, () => file().existsSync());
        await settle(t);
        expect(phone.played, hasLength(before), reason: 'the word sounds');
        await phone.finished('spoken');
        await untilPlayed(t, before + 1);
        expect(phone.played.last.path, file().path);
        expect(sent, hasLength(isAnswered ? 2 : 1));
      });
    }

    testVoice('is followed by the text that Google has refused', (t) async {
      final answer = hold();
      await open(t);
      await tap(t, say());
      answerWords();
      await tapWord(t, 'Aba');
      await untilPlayed(t);
      answer.complete(status(504));
      await settle(t);
      expect(phone.words, isEmpty);
      // Another word has its turn first too.
      await tapWord(t, 'ebe');
      await untilPlayed(t, 2);
      expect(phone.words, isEmpty);
      await phone.finished('spoken');
      await settle(t);
      expect(phone.words, ['Aba nor ebe.\nNor aba!']);
    });

    for (final (name, term, learning) in [
      ('80 characters', longPhrase, null),
      ('40 characters', longWord, null),
      ('from right to left', 'sala', 'zz-Aaaa'),
    ]) {
      testVoice('fits with the question, $name', (t) async {
        await open(
          t,
          texts: [
            LessonText(
              title: 'Old title',
              body: '$term nor.',
              translation: 'The old translation.',
              translationLanguage: 'yy',
              length: TextLength.short,
              used: 1,
              total: 2,
            ),
          ],
          items: [
            ItemInput(term, translations: {'yy': longPhrase}),
            const ItemInput('ebe'),
          ],
          learning: learning,
          batches: null,
          width: 320,
          textScale: 3.1,
        );
        final answer = hold();
        await tapWord(t, term);
        expect(question, findsOne);
        await choose(t, yes);
        expect(ring, findsOne);
        expect(t.takeException(), isNull);
        answer.complete(status(500));
        await settle(t);
        expect(phone.words, [term]);
        expect(t.takeException(), isNull);
      });
    }
  });

  testVoice('a text is deleted together with its recording', (t) async {
    await open(t);
    file().writeAsBytesSync(wav);
    await tap(t, find.text('Delete'));
    expect(
      find.text(
        'Its recording will be deleted too. The words of the lesson will stay.',
      ),
      findsOne,
    );
  });

  group('a dialogue', () {
    const body = 'Aba ebe!\nNor ebe.';
    Finder drops() => find.descendant(
      of: card,
      matching: find.byWidgetPredicate(
        (w) => w is CustomPaint && '${w.painter.runtimeType}' == '_DropPainter',
      ),
    );

    testVoice('that is not saved is read by the phone, with the hint', (
      t,
    ) async {
      await open(t, isSaved: false, texts: const [dialogue]);
      expect(
        find.text('Save the text, and the Google voice will read it.'),
        findsOne,
      );
      await tap(t, say());
      expect((phone.words.single, sent.length), (body, 0));
      await tap(t, stop);
      expectQuiet();
    });

    testVoice('has two drops while it is prepared, a story has one', (t) async {
      hold();
      await open(t);
      await tap(t, say());
      expect(drops(), findsOne);
      await tap(t, find.text('Cancel'));
      await open(t, texts: const [dialogue]);
      await tap(t, say());
      expect(drops(), findsNWidgets(2));
      final [first, second] = [
        for (final i in [0, 1]) t.getRect(drops().at(i)),
      ];
      expect(second.left - first.right, 3);
      expect(first.top, second.top);
    });

    testVoice('is prepared under an open translation and word, then plays '
        'until "Stop"', (t) async {
      final answer = hold();
      await open(t, texts: const [dialogue], height: 1200);
      await tap(t, find.text('Translation'));
      await tap(t, say());
      respond = (_) async => voiceAnswer();
      await tapWord(t, 'ebe', nth: 1);
      await untilPlayed(t);
      await phone.finished('spoken');
      expect([waiting, find.text('Two.')], [findsOne, findsOne]);
      answer.complete(voiceAnswer(wav));
      await untilPlayed(t, 2);
      expect([stop, card], [findsOne, findsNothing]);
      expect(find.bySemanticsLabel('Play: ebe'), findsOne);
      expect(find.text('Two.'), findsOne);
      await back(t);
      expect((sent.length, phone.words.length), (2, 0));
      await tap(t, stop);
      await tap(t, say('Play from the start'));
      await untilPlayed(t, 3);
      await tap(t, stop);
      expectQuiet(isStopped: true);
    });

    testVoice('is read by the phone if it is asked to', (t) async {
      hold();
      await open(t, texts: const [dialogue]);
      await tap(t, say());
      await tap(t, find.text('Use the phone’s voice'));
      expect([stop, card], [findsOne, findsNothing]);
      expect(phone.words, [body]);
    });

    for (final (name, code, reason) in [
      ('no answer', 504, 'Google did not answer.'),
      ('the limit', 429, 'Google limit reached.'),
      ('a wrong key', 403, 'Google rejected the voice key.'),
    ]) {
      testVoice('after $name is read by the phone', (t) async {
        respond = (_) async => status(code);
        await open(t, texts: const [dialogue]);
        await tap(t, say());
        await until(t, () => phone.words.isNotEmpty);
        await settle(t);
        expect(cardText(t), contains(reason));
        expect(phone.words, [body]);
        await tap(t, say('Hide the message'));
        expect([card, stop], [findsNothing, findsOne]);
        await tap(t, stop);
        expectQuiet();
      });
    }
  });

  group('a failure', () {
    final failures =
        <(String, http.Response Function(), String, String, String)>[
          (
            'no network',
            () => throw http.ClientException('no network'),
            'No internet.',
            'The phone’s voice is reading.',
            'Connect and press \uFFFC again.',
          ),
          (
            'the limit',
            () => status(429),
            'Google limit reached.',
            'The phone’s voice is reading. You can try Google again after '
                '2:35\u202fPM.',
            'Press \uFFFC again after 2:35\u202fPM.',
          ),
          (
            'the key',
            () => status(403),
            'Google rejected the voice key.',
            'The phone’s voice is reading.',
            '',
          ),
          (
            'the model',
            () => status(404),
            'This voice model doesn’t work.',
            'The phone’s voice is reading.',
            '',
          ),
          (
            'no answer',
            () => status(504),
            'Google did not answer.',
            'The phone’s voice is reading.',
            'Press \uFFFC again.',
          ),
          (
            'an incomplete recording',
            () => voiceAnswer(wavOf(record([0, 20], rate: 100), rate: 100)),
            'Google did not answer.',
            'The phone’s voice is reading.',
            'Press \uFFFC again.',
          ),
        ];
    for (final (name, answer, title, withPhone, alone) in failures) {
      for (final hasPhone in [true, false]) {
        testVoice('$name, phone: $hasPhone', (t) async {
          respond = (_) async => answer();
          await open(t, hasPhone: hasPhone);
          await tap(t, say());
          await until(t, () => card.evaluate().isNotEmpty && !t.any(waiting));
          await settle(t);
          expect(
            cardText(t),
            contains('$title ${hasPhone ? withPhone : alone}'),
          );
          expect(phone.words, hasLength(hasPhone ? 1 : 0));
          expect(
            [stop, say()],
            [
              hasPhone ? findsOne : findsNothing,
              hasPhone ? findsNothing : findsOne,
            ],
          );
          expect(screen.last, hasPhone);
          final settings = find.text('Open voice settings');
          final isFixedThere = name == 'the key' || name == 'the model';
          expect(settings, isFixedThere ? findsOne : findsNothing);
          if (isFixedThere) {
            expect(
              t.widget<Text>(settings).style!.decoration,
              TextDecoration.underline,
            );
            await tap(t, settings);
            expect(find.byType(VoiceScreen), findsOne);
            await back(t);
          } else {
            await tap(t, find.bySemanticsLabel('Hide the message'));
            expect(stop, hasPhone ? findsOne : findsNothing);
          }
          expect(card, findsNothing);
        });
      }
    }

    testVoice('leaves with the next tap', (t) async {
      respond = (_) async => status(504);
      await open(t, hasPhone: false);
      await tap(t, say());
      await until(t, () => t.any(card));
      hold();
      await t.tap(say());
      await t.pump();
      await t.pump();
      expect(card, findsNothing);
      await settle(t);
      expect(waiting, findsOne);
    });

    for (final hasPhone in [true, false]) {
      testVoice('no space, then a broken recording, phone: $hasPhone', (
        t,
      ) async {
        fillDisk();
        await open(t, hasPhone: hasPhone);
        await tap(t, say());
        await until(t, () => phone.playedFromMemory.isNotEmpty);
        await phone.started();
        await settle(t);
        const once = 'Google is reading now, but the recording won’t be saved.';
        expect(cardText(t), contains('No space on the phone. $once'));
        expect(stop, findsOne);
        await phone.finished('failed');
        await settle(t);
        expect(cardText(t), contains('Google did not answer.'));
        expect(cardText(t), isNot(contains(once)));
        expect(phone.words, hasLength(hasPhone ? 1 : 0));
        expect(stop, hasPhone ? findsOne : findsNothing);
      });
    }
  });

  group('a screen reader', () {
    void turnOn(WidgetTester t) =>
        t.platformDispatcher.accessibilityFeaturesTestValue =
            const FakeAccessibilityFeatures(accessibleNavigation: true);

    testVoice('announces the cards, the voice waits for that', (t) async {
      final semantics = t.ensureSemantics();
      final answer = hold();
      await open(t);
      turnOn(t);
      await t.pump();
      final button = t.getSemantics(say()).id;
      await tap(t, say());
      SemanticsNode news() => t.getSemantics(
        find
            .descendant(
              of: card,
              matching: find.byWidgetPredicate(
                (w) => w is Semantics && (w.properties.liveRegion ?? false),
              ),
            )
            .first,
      );
      expect(news().flagsCollection.isLiveRegion, isTrue);
      expect(news().label, startsWith('Preparing the recording\nYou can read'));
      expect(news().label, isNot(contains('Cancel')));
      expect(
        t
            .getSemantics(
              find
                  .ancestor(of: ring, matching: find.byType(GestureDetector))
                  .first,
            )
            .id,
        button,
        reason: 'the focus stays',
      );

      answer.complete(status(504));
      await until(t, () => !t.any(waiting));
      await settle(t);
      expect(
        news().label,
        'Google did not answer. The phone’s voice is reading.',
      );
      expect(phone.words, isEmpty);
      expect(t.getSemantics(stop).id, button);
      await t.pump(const Duration(seconds: 8));
      expect(phone.words, hasLength(1));
      expect(
        find.byWidgetPredicate(
          (w) => w is Semantics && (w.properties.liveRegion ?? false),
        ),
        findsNothing,
        reason: 'it is no news after a panel',
      );
      semantics.dispose();
    });

    testVoice('announces the same reason again after another tap', (t) async {
      respond = (_) async => status(429);
      await open(t, hasPhone: false);
      turnOn(t);
      await tap(t, say());
      await until(t, () => t.any(card));
      final news = find.byWidgetPredicate(
        (w) => w is Semantics && (w.properties.liveRegion ?? false),
      );
      await t.pump(const Duration(seconds: 3));
      expect(news, findsNothing);
      await tap(t, say());
      expect(sent, hasLength(1), reason: 'the limit is still used up');
      expect(find.descendant(of: card, matching: news), findsOne);
    });

    for (final isPanel in [false, true]) {
      testVoice('finds the buttons where they are after the card has left '
          'under a ${isPanel ? 'panel' : 'question'}', (t) async {
        final semantics = t.ensureSemantics();
        final answer = hold();
        await open(t, height: 1200);
        await tap(t, say());
        if (isPanel) {
          respond = (_) async => voiceAnswer();
          await tapWord(t, 'Aba');
          await untilPlayed(t);
          await phone.finished('spoken');
          answer.complete(voiceAnswer(wav));
          await untilPlayed(t, 2);
          expect(find.byType(AppSheet), findsOne);
        } else {
          await tap(t, find.text('Delete'));
        }
        if (isPanel) {
          await back(t);
        } else {
          await tap(t, find.text('Cancel').last);
        }
        await settle(t);
        expect(card, findsNothing);
        final button = find.ancestor(
          of: find.text('Translation'),
          matching: find.byType(GestureDetector),
        );
        SemanticsNode? node = t.getSemantics(button.first);
        var rect = node.rect;
        for (; node != null; node = node.parent) {
          rect = MatrixUtils.transformRect(
            node.transform ?? Matrix4.identity(),
            rect,
          );
        }
        expect(rect.top, closeTo(t.getRect(button.first).top, 1));
        semantics.dispose();
      });
    }

    testVoice('"Stop" cancels the voice before it begins', (t) async {
      respond = (_) async => status(504);
      await open(t);
      turnOn(t);
      await t.pump();
      await tap(t, say());
      await until(t, () => t.any(stop));
      await tap(t, stop);
      await t.pump(const Duration(seconds: 8));
      expect(phone.words, isEmpty);
      expect(say(), findsOne);
      expect(screen.last, isFalse);
    });

    testVoice('hears the button by its name in a failure', (t) async {
      final semantics = t.ensureSemantics();
      respond = (_) async => status(504);
      await open(t, hasPhone: false);
      await tap(t, say());
      await until(t, () => t.any(card));
      expect(
        find.bySemanticsLabel(
          'Google did not answer. Press the “Play the text” button again.',
        ),
        findsOne,
      );
      semantics.dispose();
    });
  });

  group('the place of the card:', () {
    LessonText longOf(String title) => LessonText(
      title: title,
      body: [for (var i = 0; i < 40; i++) 'Aba nor ebe $i, nor obo.']
          .join('\n\n'),
      translation: 'The old translation.',
      translationLanguage: 'yy',
      length: TextLength.medium,
      used: 2,
      total: 2,
    );
    final long = longOf('Old title');
    RenderParagraph paragraph(WidgetTester t) => t.renderObject(
      find.byWidgetPredicate(
        (w) => w is RichText && w.text.toPlainText().startsWith('Aba nor'),
      ),
    );
    double top(WidgetTester t) => paragraph(t).localToGlobal(Offset.zero).dy;
    for (final (name, height, isUnder) in [
      ('over the buttons', 1200.0, false),
      ('under the title', 460.0, true),
    ]) {
      for (final from in [if (!isUnder) 'the top', 'the middle', 'the end']) {
        testVoice('$name, the text does not jump at $from', (t) async {
          hold();
          await open(t, texts: [long], height: height);
          final scroll = pagePosition(t);
          scroll.jumpTo(switch (from) {
            'the top' => 0,
            'the middle' => 130,
            _ => scroll.maxScrollExtent,
          });
          await settle(t);
          final before = top(t);
          final seen = <double>{};
          Future<void> watch() async {
            for (var i = 0; i < 16; i++) {
              await t.pump(const Duration(milliseconds: 50));
              seen.add((top(t) - before).roundToDouble());
            }
          }

          await t.tap(say());
          await watch();
          final inList = find.descendant(
            of: find.byType(SliverList),
            matching: card,
          );
          // Far from the title the list does not even build it.
          if (from != 'the end') {
            expect(inList, isUnder ? findsOne : findsNothing);
          }
          expect(seen, {0.0}, reason: 'it comes');
          speech.stop();
          await watch();
          expect(card, findsNothing);
          expect(seen, {0.0}, reason: 'it leaves');
        });
      }
    }

    testVoice('the end of the text stays after the card over the buttons', (
      t,
    ) async {
      hold();
      await open(t, texts: [long], height: 1200);
      await tap(t, say());
      final scroll = pagePosition(t);
      scroll.jumpTo(scroll.maxScrollExtent);
      await settle(t);
      final before = top(t);
      await tap(t, find.text('Cancel'));
      expect(card, findsNothing);
      expect(top(t), before);
    });

    testVoice('a finger goes on moving the text', (t) async {
      hold();
      await open(t, texts: [long], height: 460);
      await t.tap(say());
      final finger = await t.startGesture(const Offset(150, 250));
      await finger.moveBy(const Offset(0, -40));
      await t.pump();
      final before = top(t);
      await settle(t);
      expect(card, findsOne);
      expect(top(t), closeTo(before, 1));
      await finger.moveBy(const Offset(0, -30));
      await t.pump();
      expect(top(t), closeTo(before - 30, 1));
      await finger.up();
      await settle(t);
    });

    /// Fails unless the start of the card is seen, between the top bar and the buttons.
    void expectStartSeen(WidgetTester t) {
      final page = MediaQuery.paddingOf(t.element(card));
      final height = t.view.physicalSize.height / t.view.devicePixelRatio;
      expect(t.getTopLeft(card).dy, greaterThanOrEqualTo(page.top));
      expect(t.getTopLeft(card).dy, lessThan(height - page.bottom));
    }

    for (final (width, height) in [
      (320.0, 568.0),
      (375.0, 667.0),
      (393.0, 852.0),
    ]) {
      for (final scale in [1.0, 1.35, 1.94, 3.12]) {
        for (final hasPhone in [true, false]) {
          testVoice('its start is seen at the beginning of the text: '
              '$width, x$scale, phone: $hasPhone', (t) async {
            final answer = hold();
            await open(
              t,
              texts: [longOf(longPhrase)],
              hasPhone: hasPhone,
              width: width,
              height: height,
              textScale: scale,
            );
            await tap(t, say());
            await settle(t);
            await settle(t);
            expect(waiting, findsOne);
            expectStartSeen(t);
            answer.complete(status(403));
            await until(t, () => t.any(card) && !t.any(waiting));
            await settle(t);
            await settle(t);
            expectStartSeen(t);
          });
        }
      }
    }

    for (final hasPhone in [true, false]) {
      testVoice('a failure far from the title, phone: $hasPhone', (t) async {
        final answer = hold();
        await open(t, texts: [long], height: 460, hasPhone: hasPhone);
        final scroll = pagePosition(t);
        scroll.jumpTo(scroll.maxScrollExtent);
        await tap(t, say());
        final before = top(t);
        answer.complete(status(403));
        await until(t, () => !t.any(ring));
        await settle(t);
        await settle(t);
        if (hasPhone) {
          expect(top(t), before, reason: 'the text is being read');
        } else {
          expectStartSeen(t);
        }
      });
    }

    testVoice('an open word stays while the phone reads', (t) async {
      final answer = hold();
      await open(t, texts: [long], height: 460);
      await tap(t, say());
      await reveal(t, textWith('Aba nor'));
      respond = (_) async => voiceAnswer();
      await tapWord(t, 'Aba');
      await untilPlayed(t);
      await phone.finished('spoken');
      final before = top(t);
      answer.complete(status(403));
      await until(t, () => !t.any(ring));
      await settle(t);
      expect(top(t), closeTo(before, 1));
    });

    testVoice('with less motion it is there at once', (t) async {
      hold();
      await open(t, texts: [long], height: 460, textScale: 1.94);
      reduceMotion(t, true);
      await t.pump();
      await t.tap(say());
      final seen = <double>{};
      for (var i = 0; i < 16; i++) {
        await t.pump(const Duration(milliseconds: 50));
        seen.add(pagePosition(t).pixels);
      }
      expectStartSeen(t);
      expect(seen, hasLength(2), reason: 'before and after');
    });

    testVoice('it waits until the finger has left the page', (t) async {
      hold();
      await open(t, texts: [long], height: 460);
      await t.tap(say());
      final finger = await t.startGesture(const Offset(150, 250));
      await finger.moveBy(const Offset(0, -40));
      await settle(t);
      final before = top(t);
      await settle(t);
      expect(top(t), before);
      await finger.up();
      await settle(t);
      expectStartSeen(t);
    });

    testVoice('it does not go back and forth', (t) async {
      hold();
      for (var height = 480.0; height < 620; height += 20) {
        await open(t, texts: [long], height: height);
        await tap(t, say());
        final places = <double>{};
        for (var i = 0; i < 12; i++) {
          await t.pump(const Duration(milliseconds: 50));
          places.add(t.getTopLeft(card).dy);
        }
        expect(places, hasLength(1), reason: '$height');
        speech.stop();
        await settle(t);
      }
    });

    testVoice('the end of the text can still stand above the panel', (t) async {
      final answer = hold();
      await open(
        t,
        texts: [long],
        height: 1200,
        items: [
          ItemInput('aba', translations: {'yy': longPhrase * 4}),
        ],
      );
      await tap(t, say());
      respond = (_) async => voiceAnswer();
      await tapWord(t, 'Aba');
      await untilPlayed(t);
      await phone.finished('spoken');
      answer.complete(
        voiceAnswer(wavOf(record([0, 8000], rate: 100), rate: 100)),
      );
      await untilPlayed(t, 2);
      expect(card, findsNothing);
      final scroll = pagePosition(t);
      scroll.jumpTo(scroll.maxScrollExtent);
      await settle(t);
      final text = paragraph(t);
      final end = text.localToGlobal(text.size.bottomLeft(Offset.zero)).dy;
      final panel = t.getTopLeft(find.byType(AppSheet)).dy;
      expect(end, lessThan(panel));
    });

    testVoice('a touch above the panel does not press its buttons', (t) async {
      hold();
      await open(t, texts: [long], height: 460);
      await tap(t, say());
      await reveal(t, textWith('Aba nor'));
      await tapWord(t, 'Aba');
      // Back to the card, which stands over the panel now.
      final scroll = pagePosition(t);
      final cancel = find.text('Cancel');
      while (!t.any(cancel) || t.getCenter(cancel).dy < 120) {
        scroll.jumpTo(scroll.pixels - 20);
        await t.pump();
      }
      await t.tapAt(t.getCenter(cancel));
      await settle(t);
      expect(find.bySemanticsLabel('Play: aba'), findsNothing);
      expect(waiting, findsOne);
    });
  });

  for (final language in ['en', 'ru']) {
    for (final brightness in Brightness.values) {
      for (final long in [longPhrase, longWord]) {
        for (final scale in [1.0, 1.5, 3.12]) {
          for (final kind in TextKind.values) {
            testVoice('no overflow: $language, ${brightness.name}, '
                '${long.length} characters, x$scale, ${kind.name}', (t) async {
              final isDialogue = kind == TextKind.dialogue;
              final end = isDialogue ? '\nNor.' : '';
              final answer = hold();
              await open(
                t,
                width: 320,
                height: 568,
                textScale: scale,
                brightness: brightness,
                language: language,
                learning: 'word',
                items: [ItemInput(long)],
                texts: [
                  LessonText(
                    title: long,
                    body: '$long. $long!$end',
                    translation: '$long$end',
                    translationLanguage: 'yy',
                    length: TextLength.short,
                    used: 1,
                    total: 1,
                    dialogue: isDialogue
                        ? (
                            woman: longWord.toUpperCase(),
                            man: 'Oro',
                            speakers: Speaker.values,
                          )
                        : null,
                    sentences: [
                      if (isDialogue)
                        for (final (i, speaker) in Speaker.values.indexed)
                          Sentence(
                            line: i,
                            speaker: speaker,
                            body: i == 0 ? '$long. $long!' : 'Nor.',
                            translation: i == 0 ? long : 'Nor.',
                          ),
                    ],
                  ),
                ],
              );
              final speaker = say(
                language == 'en' ? 'Play the text' : 'Озвучить текст',
              );
              await tap(t, speaker);
              await reveal(t, card);
              await reveal(t, textWith('$long. $long!'));
              await tapWord(t, long);
              await back(t);
              expect(t.takeException(), isNull);
              answer.complete(status(403));
              await until(t, () => phone.words.isNotEmpty);
              await settle(t);
              await reveal(t, card);
              expect(card, findsOne);
              final page = Offset.zero & const Size(320, 568);
              final rect = t.getRect(card);
              expect(rect.left, greaterThanOrEqualTo(page.left));
              expect(rect.right, lessThanOrEqualTo(page.right));
              expect(t.takeException(), isNull);
            });
          }
        }
      }
    }
  }
}
