import 'dart:async';
import 'dart:io';

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:openpagelex/data/models.dart';
import 'package:openpagelex/screens/lesson_text.dart';
import 'package:openpagelex/speech/speech.dart';
import 'package:openpagelex/theme/theme.dart';
import 'package:openpagelex/widgets/app_button.dart';
import 'package:openpagelex/widgets/app_page_route.dart';
import 'package:openpagelex/widgets/dialogs.dart';
import 'package:openpagelex/widgets/line_button.dart';
import 'package:openpagelex/widgets/nav_bar.dart';
import 'package:openpagelex/widgets/speak_button.dart';
import 'package:openpagelex/widgets/talk_drop.dart';

import '../helpers.dart';
import '../speech/cut_recording_test.dart' show record, wavOf;
import 'follow_voice_test.dart' show long, longer, story;
import 'sounding_reply_test.dart' show dialogueOf;

/// "Continue" on the screen of a text and in the panel of a word. All texts are made up.
void main() {
  late Directory folder;
  late FakePhoneVoice phone;
  late Speech speech;
  late List<http.Request> sent;
  late Future<http.Response> Function() respond;

  // The lines begin at 0, 1.6 and 2.5 s, see speech_text_test.dart.
  final spoken = dialogueOf([
    'Aba ebe aba ebe.',
    'Ebe!',
    'Aba ebe aba, ebe aba.',
  ]);
  final samples = record([0, 100, 60, 30, 60, 75, 30, 55], rate: 100);
  final wav = wavOf(samples, rate: 100);

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({'voice': 'google+texts key-1'});
    folder = newFolder();
    sent = [];
    respond = () async => http.Response('', 504);
  });

  /// Long enough for every movement to end. The drop that talks never rests.
  Future<void> settle(WidgetTester t) async {
    for (var i = 0; i < 20; i++) {
      await t.pump(const Duration(milliseconds: 50));
    }
  }

  void testContinue(String name, Future<void> Function(WidgetTester t) body) =>
      testWidgets(name, (t) async {
        try {
          await body(t);
          expect(t.takeException(), isNull);
        } finally {
          speech.stop();
          await t.pump();
          await t.pump(const Duration(seconds: 1));
        }
      });

  Future<void> open(
    WidgetTester t, {
    List<LessonText>? texts,
    bool isSaved = false,
    bool hasCloud = false,
    List<int>? recording,
    List<ItemInput> items = const [ItemInput('aba'), ItemInput('ebe')],
    String learning = 'xx',
    String locale = 'en',
    TextDirection interface = TextDirection.ltr,
    double width = 375,
    double height = 700,
    double textScale = 1,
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
      final id = store.addText(lesson, (texts ?? [long]).single);
      if (recording != null) {
        File('${folder.path}/text-$id.wav').writeAsBytesSync(recording);
      }
    }
    phone = FakePhoneVoice(
      voices: [
        {...FakePhoneVoice.xaxa, 'language': learning},
      ],
    );
    speech = testSpeech(
      store,
      folder: folder,
      now: t.binding.clock.now,
      respond: (request) {
        sent.add(request);
        return respond();
      },
    );
    if (hasCloud || recording != null) {
      await speech.setCloudOn(true);
      await speech.setReadsTexts(true);
      speech.setSendsBatches(false);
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
    );
    t
        .state<NavigatorState>(find.byType(Navigator).first)
        .push(
          AppPageRoute<void>(
            builder: (_) => Directionality(
              textDirection: interface,
              child: LessonTextScreen(
                lesson,
                isSaved ? store.texts(lesson) : texts ?? [long],
              ),
            ),
          ),
        )
        .ignore();
    await settle(t);
  }

  final pill = find.byType(LineButton);
  final sheet = find.byType(AppSheet);

  /// Where the soft edge over the button begins.
  double fade(WidgetTester t) => t.getRect(pill).top - Sizes.lineButtonFade;
  final inPanel = find.descendant(of: sheet, matching: find.byType(AppButton));
  final back = find.text('Go to current line');
  Finder fromStart() => find.byWidgetPredicate(
    (widget) =>
        widget is NavButton &&
        ['Play from the start', 'Озвучить с начала'].contains(widget.label),
  );
  Finder play() =>
      find.bySemanticsLabel(RegExp('Play the text|Озвучить текст'));
  Finder text(String value) => find.text(value, findRichText: true);

  List<int> sounding(WidgetTester t) => [
    for (final (i, drop)
        in t.widgetList<TalkDrop>(find.byType(TalkDrop)).indexed)
      if (drop.isSounding) i,
  ];

  /// The lines with an outline.
  List<int> outlined(WidgetTester t) {
    final c = AppTheme.of(t.element(find.byType(LessonTextScreen)));
    final drops = find.byType(TalkDrop);
    return [
      for (var i = 0; i < drops.evaluate().length; i++)
        if (t
            .widgetList<DecoratedBox>(
              find.ancestor(
                of: drops.at(i),
                matching: find.byType(DecoratedBox),
              ),
            )
            .map((box) => box.decoration)
            .whereType<BoxDecoration>()
            .any((look) => look.border?.top.color == c.talkNow))
          i,
    ];
  }

  Rect bubble(WidgetTester t, int line) => t.getRect(
    find
        .ancestor(
          of: find.byType(TalkDrop).at(line),
          matching: find.byType(Container),
        )
        .first,
  );

  void expectWhole(WidgetTester t, int line) {
    final padding = MediaQuery.paddingOf(
      t.element(find.byType(TalkDrop).first),
    );
    final rect = bubble(t, line);
    expect(rect.top, greaterThanOrEqualTo(padding.top));
    expect(
      rect.bottom,
      lessThanOrEqualTo(t.view.physicalSize.height - padding.bottom),
    );
  }

  ScrollPosition page(WidgetTester t) => t
      .state<ScrollableState>(
        find
            .descendant(of: findPage.first, matching: find.byType(Scrollable))
            .first,
      )
      .position;

  Future<void> begin(WidgetTester t, int line) async {
    await phone.line(line);
    await settle(t);
  }

  /// Reads up to the [line] with the voice of the phone.
  Future<void> read(WidgetTester t, {int line = 0}) async {
    await t.tap(play());
    await t.pump();
    await phone.started();
    await settle(t);
    for (var i = 0; i <= line; i++) {
      await phone.line(i);
    }
    await settle(t);
  }

  Future<void> tapWord(WidgetTester t, Finder text) async {
    await t.tapAt(t.getTopLeft(text) + const Offset(8, 12));
    await settle(t);
    expect(sheet, findsOne);
  }

  Future<void> closePanel(WidgetTester t) async {
    await t.tap(
      find.descendant(
        of: sheet,
        matching: find.byWidgetPredicate(
          (widget) => widget is NavButton && widget.label == 'Close',
        ),
      ),
    );
    await settle(t);
    expect(sheet, findsNothing);
  }

  /// Files and isolates need real time.
  Future<void> until(WidgetTester t, bool Function() isTrue) async {
    for (var i = 0; !isTrue(); i++) {
      expect(i, lessThan(1000), reason: 'it never happens');
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 1)),
      );
      await t.pump(Duration.zero);
    }
  }

  String lines(LessonText text, int from) =>
      text.body.split('\n').skip(from).join('\n');

  group('is on the page after', () {
    for (final (name, end) in <(String, Future<void> Function(WidgetTester))>[
      ('"Stop"', (t) => t.tap(find.text('Stop'))),
      ('a call', (_) => phone.finished('interrupted')),
      ('leaving the app', (t) async => hideApp(t)),
    ]) {
      testContinue(name, (t) async {
        await open(t);
        expect([pill, fromStart()], [findsNothing, findsNothing]);
        await read(t, line: 2);
        expect(pill, findsNothing);
        await end(t);
        await settle(t);
        expect(find.text('Continue'), findsOne);
        expect(fromStart(), findsOne);
        expect(
          [sounding(t), outlined(t)],
          [
            isEmpty,
            [2],
          ],
        );

        await t.tap(pill);
        await t.pump();
        expect(phone.words.last, lines(long, 2));
        expect(find.text('Stop'), findsOne);
        expect(
          [sounding(t), outlined(t)],
          [
            isEmpty,
            [2],
          ],
        );
        await phone.started();
        await begin(t, 0);
        expect(
          [sounding(t), outlined(t)],
          [
            [2],
            [2],
          ],
        );
        expect(pill, findsNothing);
        await phone.finished('spoken');
        await settle(t);
        expect(
          [pill, fromStart(), play()],
          [findsNothing, findsNothing, findsOne],
        );
        expect(outlined(t), isEmpty);
      });
    }
  });

  testContinue('leaves when the text is read from the start or fails', (
    t,
  ) async {
    await open(t);
    await read(t, line: 1);
    await phone.finished('interrupted');
    await settle(t);
    await t.tap(fromStart());
    await t.pump();
    expect(phone.words.last, long.body);
    expect(outlined(t), isNot(contains(0)));
    await phone.started();
    await begin(t, 0);
    expect(outlined(t), [0]);
    expect(pill, findsNothing);
    await phone.finished('failed');
    await settle(t);
    expect([pill, fromStart()], [findsNothing, findsNothing]);
  });

  testContinue('two taps in a row read once', (t) async {
    await open(t);
    await read(t);
    await phone.finished('interrupted');
    await settle(t);
    final place = t.getCenter(pill);
    await t.tapAt(place);
    await t.tapAt(place);
    await settle(t);
    expect(phone.words, hasLength(2));
  });

  group('the panel of a word', () {
    testContinue('has it instead of the page, and many words change nothing', (
      t,
    ) async {
      await open(t);
      await read(t, line: 1);
      await tapWord(t, text('Aba nor ebe 2.'));
      expect(phone.words.last, 'aba');
      expect([inPanel, pill, fromStart()], [findsOne, findsNothing, findsOne]);
      expect(
        t.getTopLeft(inPanel).dy,
        greaterThan(t.getBottomLeft(find.byType(SpeakButton)).dy),
      );
      await phone.started();
      await phone.finished('spoken');
      for (final line in [0, 3]) {
        await tapWord(t, text('Aba nor ebe $line.'));
        await phone.started();
        await settle(t);
      }
      final before = phone.words.length;
      await closePanel(t);
      expect(phone.words, hasLength(before), reason: 'nothing by itself');
      expect(pill, findsOne);
      expect(outlined(t), [1]);
      await t.tap(pill);
      await t.pump();
      expect(phone.words.last, lines(long, 1));
    });

    testContinue('closes and reads on, once', (t) async {
      await open(t, texts: [longer]);
      await read(t, line: 5);
      // The page is far from the line.
      page(t).jumpTo(1500);
      await settle(t);
      expect(back, findsOne);
      final seen = [
        for (var i = 0; i < 40; i++)
          if (text('Aba nor ebe $i.').hitTestable().evaluate().isNotEmpty) i,
      ];
      await tapWord(t, text('Aba nor ebe ${seen[seen.length ~/ 2]}.'));
      expect(pill, findsNothing);
      final before = phone.words.length;
      final place = t.getCenter(inPanel);
      await t.tapAt(place);
      await t.tapAt(place);
      await t.pump();
      expect(phone.words.skip(before), [lines(longer, 5)]);
      await phone.started();
      await phone.line(0);
      await settle(t);
      expect(sheet, findsNothing);
      expect(sounding(t), [5]);
      expectWhole(t, 5);
      expect(pill, findsNothing);
    });

    testContinue('at the end of the text: the page keeps room for the button', (
      t,
    ) async {
      await open(t);
      await read(t);
      page(t).jumpTo(page(t).maxScrollExtent);
      await settle(t);
      page(t).jumpTo(page(t).maxScrollExtent);
      await settle(t);
      await tapWord(t, text('Aba nor ebe 15.'));
      await closePanel(t);
      expect(page(t).pixels, lessThanOrEqualTo(page(t).maxScrollExtent));
      page(t).jumpTo(page(t).maxScrollExtent);
      await settle(t);
      expect(bubble(t, 15).bottom, lessThanOrEqualTo(fade(t)));
      expect(
        t.getRect(pill).top - bubble(t, 15).bottom,
        lessThan(60),
        reason: 'the room of the panel has left',
      );
    });

    testContinue('has none if nothing was read', (t) async {
      await open(t);
      await tapWord(t, text('Aba nor ebe 2.'));
      expect(inPanel, findsNothing);
    });

    testContinue('gets it when another word stops the text', (t) async {
      final answer = Completer<http.Response>();
      respond = () => answer.future;
      await open(
        t,
        texts: [spoken],
        isSaved: true,
        hasCloud: true,
        height: 1200,
      );
      await t.tap(play());
      await settle(t);
      expect(sent, hasLength(1));
      respond = () async => http.Response('', 504);
      await tapWord(t, text('Ebe!'));
      await until(t, () => phone.words.isNotEmpty);
      await phone.started();
      await phone.finished('spoken');
      await settle(t);
      expect(inPanel, findsNothing);

      // The recording has come and sounds under the panel.
      answer.complete(voiceAnswer(wav));
      await until(t, () => phone.count('play') > 0);
      await phone.started();
      await until(t, () => sounding(t).isNotEmpty);
      await t.pump(const Duration(milliseconds: 700));
      await settle(t);
      expect(sounding(t), [1]);
      final height = t.getSize(sheet).height;
      expect(inPanel, findsNothing);
      await tapWord(t, text('Aba ebe aba, ebe aba.'));
      expect(inPanel, findsOne);
      expect(t.getSize(sheet).height, greaterThan(height));
      expect(outlined(t), [1]);
    });
  });

  group('the recording of Google', () {
    testContinue('of a dialogue goes on with its line, without requests', (
      t,
    ) async {
      await open(t, texts: [spoken], isSaved: true, recording: wav);
      await t.tap(play());
      await t.pump();
      await phone.started();
      await until(t, () => sounding(t).isNotEmpty);
      await t.pump(const Duration(milliseconds: 1900));
      await settle(t);
      expect(sounding(t), [2]);
      await t.tap(find.text('Stop'));
      await settle(t);
      expect(outlined(t), [2]);
      await t.tap(pill);
      await until(t, () => phone.playedFromMemory.isNotEmpty);
      await phone.started();
      await until(t, () => sounding(t).isNotEmpty);
      expect(sounding(t), [2]);
      expect([sent, phone.words], [isEmpty, isEmpty]);
    });

    testContinue('of a story goes on a bit earlier, then nothing is left', (
      t,
    ) async {
      final recording = wavOf(record([0, 900], rate: 100), rate: 100);
      await open(t, texts: [story], isSaved: true, recording: recording);
      await t.tap(play());
      await t.pump();
      await phone.started();
      await t.pump(const Duration(seconds: 5));
      await tapWord(t, text(story.body));
      final before = sent.length;
      await t.tap(inPanel);
      await until(t, () => phone.playedFromMemory.isNotEmpty);
      final rest = phone.playedFromMemory.single! as Uint8List;
      // It has played for 5 seconds and a bit, and goes on 3 seconds earlier.
      expect((recording.length - rest.length) / 200, closeTo(2, .5));
      await phone.started();
      await settle(t);
      expect(sheet, findsNothing);
      await phone.finished('spoken');
      await settle(t);
      expect([pill, fromStart()], [findsNothing, findsNothing]);
      expect(sent, hasLength(before));
    });

    testContinue('of a story: the button hides nothing of the end', (t) async {
      await open(
        t,
        texts: [story],
        isSaved: true,
        recording: wavOf(record([0, 900], rate: 100), rate: 100),
        height: 400,
      );
      await t.tap(play());
      await t.pump();
      await phone.started();
      await settle(t);
      await phone.finished('interrupted');
      await settle(t);
      page(t).jumpTo(page(t).maxScrollExtent);
      await settle(t);
      expect(t.getRect(text(story.body)).bottom, lessThanOrEqualTo(fade(t)));
    });

    testContinue('a word right after "Continue" sends no text', (t) async {
      await open(t, isSaved: true);
      await read(t, line: 3);
      await phone.finished('interrupted');
      await settle(t);
      // The user has turned the voice of Google on meanwhile.
      await speech.setCloudOn(true);
      await speech.setReadsTexts(true);
      speech.setSendsBatches(false);
      await settle(t);
      await t.tap(pill);
      await t.pump();
      expect(find.text('Preparing the recording'), findsNothing);
      await tapWord(t, text('Aba nor ebe 2.'));
      await until(t, () => phone.words.last == 'aba');
      await settle(t);
      expect(sent, hasLength(1), reason: 'only the word');
      expect(outlined(t), [3]);
      await t.tap(inPanel);
      await settle(t);
      expect(phone.words.last, lines(long, 3));
      expect(sent, hasLength(1));
    });
  });

  testContinue('a story in the voice of the phone has none', (t) async {
    await open(t, texts: [story], isSaved: true);
    await t.tap(play());
    await t.pump();
    await phone.started();
    await settle(t);
    await tapWord(t, text(story.body));
    expect(inPanel, findsNothing);
    await closePanel(t);
    expect([pill, fromStart(), play()], [findsNothing, findsNothing, findsOne]);
  });

  testContinue('a series goes on in its part to the end', (t) async {
    final parts = [
      for (final part in ['one', 'two', 'six'])
        dialogueOf(['Aba $part.', 'Nor $part.']),
    ];
    await open(t, texts: parts);
    await read(t, line: 1);
    await phone.finished('spoken');
    await settle(t);
    await phone.started();
    await begin(t, 0);
    await begin(t, 1);
    await t.tap(find.text('Stop'));
    await settle(t);
    expect(outlined(t), [3]);
    await t.tap(pill);
    await t.pump();
    expect(phone.words.last, 'Nor two.');
    await phone.started();
    await phone.finished('spoken');
    await settle(t);
    expect(phone.words.last, parts[2].body);
  });

  testContinue('goes to its line, however far the page is', (t) async {
    await open(t, texts: [longer]);
    await read(t, line: 1);
    await t.tap(find.text('Stop'));
    await settle(t);
    await t.fling(find.byType(LessonTextScreen), const Offset(0, -300), 2500);
    await settle(t);
    await settle(t);
    expect(bubble(t, 1).bottom, lessThan(0));
    expect(pill, findsOne);
    await t.tap(pill);
    await phone.started();
    await phone.line(0);
    // Never together with the way back.
    for (var i = 0; i < 20; i++) {
      await t.pump(const Duration(milliseconds: 50));
      expect(back, findsNothing);
    }
    expectWhole(t, 1);
  });

  testContinue('takes the place of the way back to the line', (t) async {
    await open(t);
    await read(t);
    page(t).jumpTo(page(t).maxScrollExtent);
    await settle(t);
    expect(back, findsOne);
    await t.tap(find.text('Stop'));
    await t.pump();
    expect([back, find.text('Continue')], [findsNothing, findsOne]);
    // On the way out it looks as before.
    await t.tap(pill);
    await t.pump(const Duration(milliseconds: 100));
    expect([back, find.text('Continue')], [findsNothing, findsOne]);
  });

  testContinue('the label at the top is seen if there is room', (t) async {
    await open(t, width: 700);
    await read(t);
    expect(find.text('From the start'), findsNothing);
    await t.tap(find.text('Stop'));
    await settle(t);
    expect(find.text('From the start'), findsOne);
    expect(t.getSize(fromStart()).height, 44);
  });

  testContinue('comes at once if motion is reduced', (t) async {
    reduceMotion(t, true);
    await open(t);
    await read(t);
    await t.tap(find.text('Stop'));
    await t.pump();
    await t.pump();
    final place = t.getRect(pill);
    await settle(t);
    expect(t.getRect(pill), place);
  });

  for (final isKnown in [true, false]) {
    testContinue('a screen reader, the line is known: $isKnown', (t) async {
      final semantics = t.ensureSemantics();
      final messenger = t.binding.defaultBinaryMessenger;
      t.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(accessibleNavigation: true);
      addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
      final focused = <int?>[];
      messenger.setMockDecodedMessageHandler<Object?>(
        SystemChannels.accessibility,
        (message) async {
          if (message case {'type': 'focus', 'nodeId': final int id}) {
            focused.add(id);
          }
          return null;
        },
      );
      List<String> labels() => [
        for (final node in t.semantics.simulatedAccessibilityTraversal())
          node.label,
      ];
      if (isKnown) {
        await open(t);
        await read(t, line: 4);
      } else {
        await open(
          t,
          texts: [story],
          isSaved: true,
          recording: wavOf(record([0, 900], rate: 100), rate: 100),
        );
        await t.tap(play());
        await t.pump();
        await phone.started();
        await settle(t);
      }
      final node = t.getSemantics(find.bySemanticsLabel('Stop')).id;
      await t.tap(find.text('Stop'));
      await settle(t);
      expect(t.getSemantics(fromStart()).id, node, reason: 'the focus stays');
      expect(focused, isEmpty);
      final order = labels();
      final index = order.indexOf('Continue reading');
      expect(index, lessThan(order.indexOf('Translation')));
      expect(
        index,
        greaterThan(
          order.lastIndexWhere((label) => label.toLowerCase().contains('nor')),
        ),
      );
      expect(order, isNot(contains('Continue')));
      expect(order, isNot(contains('From the start')));

      if (isKnown) {
        page(t).jumpTo(page(t).maxScrollExtent);
        await settle(t);
      }
      await tapWord(t, text(isKnown ? 'Aba nor ebe 15.' : story.body));
      focused.clear();
      expect(labels(), contains('Continue reading'));
      await t.tap(inPanel);
      await settle(t);
      await settle(t);
      if (isKnown) {
        expectWhole(t, 4);
        final name = find.text('Oro', findRichText: true).at(2);
        expect(focused.last, t.getSemantics(name).id);
      } else {
        expect(focused.last, t.getSemantics(find.bySemanticsLabel('Stop')).id);
      }
      messenger.setMockDecodedMessageHandler<Object?>(
        SystemChannels.accessibility,
        null,
      );
      semantics.dispose();
    });
  }

  for (final (locale, interface, learning) in [
    ('en', TextDirection.ltr, 'word'),
    ('ru', TextDirection.ltr, 'word'),
    ('en', TextDirection.rtl, 'zz-Aaaa'),
  ]) {
    for (final scale in [1.0, 1.5, 3.12]) {
      testContinue('nothing is cut at 320: $locale, ${interface.name}, '
          'x$scale', (t) async {
        await open(
          t,
          texts: [
            dialogueOf(
              ['Nor $longWord.', longPhrase, 'Nor.'],
              translation: longPhrase,
              woman: longWord.toUpperCase(),
              man: longPhrase,
            ),
          ],
          items: [
            ItemInput(longWord, translations: {'yy': longPhrase}),
          ],
          learning: learning,
          locale: locale,
          interface: interface,
          width: 320,
          textScale: scale,
        );
        await read(t);
        await phone.finished('interrupted');
        await settle(t);
        expect(t.takeException(), isNull);
        final rect = t.getRect(pill);
        expect(rect.left, greaterThanOrEqualTo(16));
        expect(rect.right, lessThanOrEqualTo(304));
        expect(rect.height, greaterThanOrEqualTo(44));
        for (final button in find.byType(AppButton).hitTestable().evaluate()) {
          final other = t.getRect(find.byWidget(button.widget));
          expect(rect.overlaps(other), isFalse);
        }
        final top = t.getRect(fromStart());
        expect(top.width, lessThanOrEqualTo(128));
        final words = find.text(locale == 'ru' ? 'С начала' : 'From the start');
        // Whole or not at all.
        for (final paragraph in words.evaluate()) {
          final box = paragraph.renderObject! as RenderBox;
          expect(box.size.width, box.getMaxIntrinsicWidth(double.infinity));
        }
        if (scale > 2) expect(words, findsNothing);

        page(t).jumpTo(
          (page(t).pixels +
                  t
                      .getTopLeft(
                        find.textContaining(longWord, findRichText: true).first,
                      )
                      .dy -
                  100)
              .clamp(0, page(t).maxScrollExtent),
        );
        await settle(t);
        final word = find.byWidgetPredicate(
          (widget) =>
              widget is RichText &&
              widget.text.toPlainText() == 'Nor $longWord.',
        );
        // In large text the word is on lines of its own.
        final render = t.renderObject<RenderParagraph>(word);
        final letters = render.getBoxesForSelection(
          TextSelection(baseOffset: 4, extentOffset: 4 + longWord.length),
        );
        await t.tapAt(render.localToGlobal(letters.first.toRect().center));
        await settle(t);
        expect(inPanel, findsOne);
        final panel = t.getRect(inPanel);
        expect(panel.left, 16);
        expect(panel.right, 304);
      });
    }
  }
}
