import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openpagelex/data/models.dart';
import 'package:openpagelex/screens/lesson_text.dart';
import 'package:openpagelex/speech/speech.dart';
import 'package:openpagelex/theme/theme.dart';
import 'package:openpagelex/widgets/app_page_route.dart';
import 'package:openpagelex/widgets/dialogs.dart';
import 'package:openpagelex/widgets/talk_drop.dart';

import '../helpers.dart';
import '../speech/cut_recording_test.dart' show record, wavOf;

/// A dialogue of [lines], where he and she talk in turn. All texts and names are made up.
LessonText dialogueOf(
  List<String> lines, {
  String translation = 'It rains.',
  String woman = 'Umu',
  String man = 'Oro',
}) => LessonText(
  title: 'Talk',
  body: lines.join('\n'),
  translation: List.filled(lines.length, translation).join('\n'),
  translationLanguage: 'yy',
  length: TextLength.short,
  used: 1,
  total: 1,
  dialogue: (
    woman: woman,
    man: man,
    speakers: [
      for (final i in Iterable<int>.generate(lines.length))
        i.isEven ? Speaker.man : Speaker.woman,
    ],
  ),
  // Who says a line of a saved text is kept with its sentences.
  sentences: [
    for (final (i, line) in lines.indexed)
      Sentence(
        line: i,
        speaker: i.isEven ? Speaker.man : Speaker.woman,
        body: line,
        translation: translation,
      ),
  ],
);

/// The first and the third line are the same.
final talk = dialogueOf(['Aba nor.', 'Nor!', 'Aba nor.']);

void main() {
  late Directory folder;
  late FakePhoneVoice phone;
  late Speech speech;

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({'voice': 'google+texts key-1'});
    folder = newFolder();
  });

  /// Long enough for every change to end. The drop that talks never rests.
  Future<void> settle(WidgetTester t) async {
    for (var i = 0; i < 16; i++) {
      await t.pump(const Duration(milliseconds: 50));
    }
  }

  Future<void> open(
    WidgetTester t,
    List<LessonText> texts, {
    bool isSaved = false,
    List<int>? recording,
    List<ItemInput> items = const [ItemInput('aba')],
    String learning = 'xx',
    String locale = 'en',
    TextDirection interface = TextDirection.ltr,
    double width = 375,
    double height = 900,
    double textScale = 1,
    Brightness brightness = Brightness.light,
  }) async {
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('openpagelex/screen'),
      (_) async => null,
    );
    final store = newStore()
      ..setUpLanguages(learning: learning, hints: ['yy'])
      ..setSetting(Setting.interfaceLanguage, locale);
    final lesson = store.createLesson('Lesson 1', items);
    if (isSaved) {
      final id = store.addText(lesson, texts.single);
      if (recording != null) {
        File('${folder.path}/text-$id.wav').writeAsBytesSync(recording);
      }
    }
    phone = FakePhoneVoice(
      voices: [
        {...FakePhoneVoice.xaxa, 'language': learning},
      ],
    );
    speech = testSpeech(store, folder: folder, now: t.binding.clock.now);
    if (recording != null) {
      await speech.setCloudOn(true);
      await speech.setReadsTexts(true);
    }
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
            builder: (_) => Directionality(
              textDirection: interface,
              child: LessonTextScreen(
                lesson,
                isSaved ? store.texts(lesson) : texts,
              ),
            ),
          ),
        )
        .ignore();
    await settle(t);
  }

  Finder play() =>
      find.bySemanticsLabel(RegExp('Play the text|Озвучить текст'));

  Future<void> read(WidgetTester t) async {
    await t.tap(play());
    await t.pump();
    await phone.started();
    await settle(t);
  }

  Future<void> begin(WidgetTester t, int line) async {
    await phone.line(line);
    await settle(t);
  }

  /// The outline of the bubble around [drop].
  Border outlineOf(WidgetTester t, Finder drop) => t
      .widgetList<DecoratedBox>(
        find.ancestor(of: drop, matching: find.byType(DecoratedBox)),
      )
      .map((box) => box.decoration)
      .whereType<BoxDecoration>()
      .map((look) => look.border)
      .whereType<Border>()
      .first;

  /// The numbers of the lines that sound on the whole screen. Every other one looks as usual, but
  /// the [stopped] one has the outline too.
  List<int> marked(WidgetTester t, {int? stopped}) {
    final c = AppTheme.of(t.element(find.byType(LessonTextScreen)));
    final drops = find.byType(TalkDrop);
    return [
      for (var i = 0; i < drops.evaluate().length; i++)
        if (t.widget<TalkDrop>(drops.at(i)).isSounding)
          () {
            final side = outlineOf(t, drops.at(i)).top;
            expect((side.color, side.width), (c.talkNow, 3));
            return i;
          }()
        else
          ...() {
            final side = outlineOf(t, drops.at(i)).top;
            expect((
              side.color,
              side.width,
            ), i == stopped ? (c.talkNow, 3) : (c.edge, 1.5));
            return const <int>[];
          }(),
    ];
  }

  /// Every text and every bubble.
  List<Rect> places(WidgetTester t) => [
    for (final type in [RichText, Container, TalkDrop])
      for (final element
          in find
              .descendant(
                of: find.byType(LessonTextScreen),
                matching: find.byType(type),
              )
              .evaluate())
        t.getRect(find.byWidget(element.widget)),
  ];

  for (final isSaved in [false, true]) {
    testWidgets('the voice of the phone, saved: $isSaved', (t) async {
      await open(t, [talk], isSaved: isSaved);
      expect(marked(t), isEmpty);
      await read(t);
      for (final line in [0, 1, 2]) {
        await begin(t, line);
        expect(marked(t), [line]);
        // In the pause too.
        await t.pump(const Duration(seconds: 5));
        expect(marked(t), [line]);
      }
      await phone.finished('spoken');
      // The drop rests again.
      await t.pumpAndSettle();
      expect(marked(t), isEmpty);
    });
  }

  for (final (name, stopped, end)
      in <(String, int?, Future<void> Function(WidgetTester))>[
        ('"Stop"', 0, (t) => t.tap(find.text('Stop'))),
        ('a call', 0, (_) => phone.finished('interrupted')),
        ('a failure', null, (_) => phone.finished('failed')),
        ('leaving the app', 0, (t) async => hideApp(t)),
        (
          'the panel of a word in the line that sounds',
          0,
          (t) async {
            final text = find.text('Aba nor.', findRichText: true).first;
            await t.tapAt(t.getTopLeft(text) + const Offset(8, 12));
            await settle(t);
            expect(find.byType(AppSheet), findsOne);
            await phone.started();
          },
        ),
      ]) {
    testWidgets('no line sounds after $name', (t) async {
      await open(t, [talk]);
      await read(t);
      await begin(t, 0);
      expect(marked(t), [0]);
      await end(t);
      await t.pumpAndSettle();
      expect(marked(t, stopped: stopped), isEmpty);
    });
  }

  testWidgets('a series: only in the part that sounds', (t) async {
    await open(t, [talk, talk]);
    await read(t);
    await begin(t, 2);
    expect(marked(t), [2]);
    await phone.finished('spoken');
    await settle(t);
    expect(marked(t), [2], reason: 'the pause between the parts');
    await phone.started();
    await begin(t, 0);
    expect(marked(t), [3]);
    await phone.finished('spoken');
    await t.pumpAndSettle();
    expect(marked(t), isEmpty);
  });

  group('the recording of Google', () {
    final lines = ['Aba ebe aba ebe.', 'Ebe!', 'Aba ebe aba, ebe aba.'];
    // They begin at 0, 1.6 and 2.5 s, see speech_text_test.dart.
    final sure = wavOf(
      record([0, 100, 60, 30, 60, 75, 30, 55], rate: 100),
      rate: 100,
    );

    /// Finding the lines needs real time.
    Future<void> search(WidgetTester t, bool Function() isFound) async {
      for (var i = 0; i < 200 && !isFound(); i++) {
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 5)),
        );
        await t.pump(Duration.zero);
      }
    }

    testWidgets('and then the phone, if it breaks', (t) async {
      await open(t, [dialogueOf(lines)], isSaved: true, recording: sure);
      await t.tap(play());
      await t.pump();
      expect(phone.played, hasLength(1));
      await phone.started();
      await search(
        t,
        () => t
            .widgetList<TalkDrop>(find.byType(TalkDrop))
            .any((drop) => drop.isSounding),
      );
      await t.pump(const Duration(milliseconds: 400));
      expect(marked(t), [0]);
      await t.pump(const Duration(milliseconds: 1300));
      await t.pump(const Duration(milliseconds: 300));
      expect(marked(t), [1]);

      await phone.finished('damaged');
      await settle(t);
      expect(phone.words, [lines.join('\n')]);
      expect(marked(t), isEmpty);
      await phone.started();
      await begin(t, 0);
      expect(marked(t), [0]);
      await phone.finished('spoken');
      await t.pump();
    });

    testWidgets('a doubt: the screen is as usual', (t) async {
      final unsure = wavOf(
        record([0, 100, 60, 100, 60, 100], rate: 100),
        rate: 100,
      );
      await open(
        t,
        [
          dialogueOf(['Aba. Ebe.', 'Aba. Ebe.']),
        ],
        isSaved: true,
        recording: unsure,
      );
      await t.tap(play());
      await t.pump();
      await phone.started();
      await search(t, () => false);
      await t.pump(const Duration(seconds: 5));
      expect(find.text('Stop'), findsOne);
      expect(marked(t), isEmpty);
      await phone.finished('spoken');
      await t.pump();
    });
  });

  testWidgets('the drop grows, talks and rests', (t) async {
    await open(t, [talk]);
    await read(t);
    await phone.line(0);
    await t.pump();
    final drop = find.byType(TalkDrop).first;
    expect(outlineOf(t, drop).top.width, 1.5);
    await t.pump(const Duration(milliseconds: 100));
    expect(outlineOf(t, drop).top.width, inExclusiveRange(1.5, 3));
    await settle(t);
    expect(t.hasRunningAnimations, isTrue);
    await phone.finished('spoken');
    await t.pumpAndSettle();
    expect(t.hasRunningAnimations, isFalse);
  });

  testWidgets('reduced motion: changes at once and stands still', (t) async {
    reduceMotion(t, true);
    await open(t, [talk]);
    await read(t);
    await phone.line(1);
    await t.pump();
    expect(marked(t), [1]);
    await t.pump();
    expect(t.hasRunningAnimations, isFalse);
    // The face: two eyes with pupils and an open mouth.
    expect(
      find.byType(TalkDrop).at(1),
      paints
        ..path()
        ..circle(radius: 2.1, color: FaceColors.shine)
        ..circle(radius: 1.05, color: FaceColors.ink)
        ..circle(radius: 2.1)
        ..circle(radius: 1.05),
    );
    expect(find.byType(TalkDrop).first, isNot(paints..circle()));

    // It is turned on in the middle of a line.
    reduceMotion(t, false);
    await t.pump();
    await t.pump();
    expect(t.hasRunningAnimations, isTrue);
    reduceMotion(t, true);
    await t.pump();
    await t.pump();
    expect(t.hasRunningAnimations, isFalse);
    await phone.finished('spoken');
    await t.pump();
    expect(marked(t), isEmpty);
  });

  test('the drop jumps for 0.72 s of 1.2, the mouth never closes', () {
    final talk = Talk();
    var highest = 0.0, least = 1.0, most = 0.0;
    for (var ms = 0; ms < 2400; ms += 10) {
      talk.advance(const Duration(milliseconds: 10));
      final (:up, :shape) = talk.poseOf(0);
      highest = up > highest ? up : highest;
      least = talk.mouth < least ? talk.mouth : least;
      most = talk.mouth > most ? talk.mouth : most;
      if ((ms + 10) % 1200 > 740) expect((up, shape), (0.0, const Size(1, 1)));
    }
    expect(highest, closeTo(5, .1));
    expect(least, closeTo(.35, .02));
    expect(most, closeTo(1, .02));
  });

  testWidgets('a screen reader notices nothing', (t) async {
    final semantics = t.ensureSemantics();
    await open(t, [talk]);
    await read(t);
    List<(int, String, bool)> nodes() => [
      for (final node in t.semantics.simulatedAccessibilityTraversal())
        (node.id, node.label, node.flagsCollection.isLiveRegion),
    ];
    final before = nodes();
    expect(before.map((node) => node.$2), containsAll(['Oro', 'Umu']));
    for (final line in [0, 1]) {
      await begin(t, line);
      expect(marked(t), [line]);
      expect(nodes(), before);
    }
    await phone.finished('spoken');
    await t.pump();
    semantics.dispose();
  });

  for (final brightness in Brightness.values) {
    for (final (locale, interface, learning) in [
      ('en', TextDirection.ltr, 'word'),
      ('ru', TextDirection.ltr, 'word'),
      ('en', TextDirection.rtl, 'zz-Aaaa'),
    ]) {
      for (final scale in [1.0, 1.5, 3.12]) {
        testWidgets('nothing moves at 320: ${brightness.name}, $locale, '
            '${interface.name}, x$scale', (t) async {
          reduceMotion(t, true);
          await open(
            t,
            [
              dialogueOf(
                [longPhrase, 'Nor $longWord.', 'Nor.'],
                translation: longPhrase,
                // A name spelled like the word would hide it.
                woman: longWord.toUpperCase(),
                man: longPhrase,
              ),
            ],
            items: [ItemInput(longWord)],
            learning: learning,
            locale: locale,
            interface: interface,
            width: 320,
            // The whole dialogue is on the screen.
            height: 12000,
            textScale: scale,
            brightness: brightness,
          );
          await read(t);
          final before = places(t);
          for (final line in [0, 1, 2]) {
            await begin(t, line);
            expect(marked(t), [line]);
            expect(places(t), before);
            expect(t.takeException(), isNull);
          }
          // The word is still marked and can be pressed.
          var words = 0;
          for (final text in t.widgetList<RichText>(find.byType(RichText))) {
            text.text.visitChildren((span) {
              if (span is TextSpan && span.recognizer is TapGestureRecognizer) {
                words++;
              }
              return true;
            });
          }
          expect(words, 1);
          await phone.finished('spoken');
          await t.pump();
          expect(places(t), isNotEmpty);
        });
      }
    }
  }
}
