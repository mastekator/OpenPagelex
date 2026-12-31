import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:openpagelex/data/models.dart';
import 'package:openpagelex/screens/lesson_text.dart';
import 'package:openpagelex/screens/text_voice_card.dart';
import 'package:openpagelex/speech/speech.dart';
import 'package:openpagelex/widgets/app_page_route.dart';
import 'package:openpagelex/widgets/dialogs.dart';
import 'package:openpagelex/widgets/line_button.dart';
import 'package:openpagelex/widgets/talk_drop.dart';

import '../helpers.dart';
import '../speech/cut_recording_test.dart' show record, wavOf;
import 'sounding_reply_test.dart' show dialogueOf;

/// All texts and names are made up.
final long = dialogueOf([for (var i = 0; i < 16; i++) 'Aba nor ebe $i.']);

final longer = dialogueOf([for (var i = 0; i < 40; i++) 'Aba nor ebe $i.']);

const story = LessonText(
  title: 'Story',
  body: 'Aba nor ebe.\n\nNor aba!\n\nEbe.\n\nNor.\n\nAba.\n\nEbe nor.\n\nAba nor.',
  translation: 'It rains.',
  translationLanguage: 'yy',
  length: TextLength.short,
  used: 1,
  total: 1,
);

void main() {
  late Directory folder;
  late FakePhoneVoice phone;
  late Speech speech;

  /// The answer of the cloud voice.
  late Completer<http.Response> answer;

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({'voice': 'google+texts key-1'});
    folder = newFolder();
    answer = Completer();
  });

  void testFollow(String name, Future<void> Function(WidgetTester t) body) =>
      testWidgets(name, (t) async {
        try {
          await body(t);
          expect(t.takeException(), isNull);
        } finally {
          speech.stop();
          if (!answer.isCompleted) answer.complete(http.Response('', 504));
          await t.pump();
          await t.pump(const Duration(seconds: 1));
        }
      });

  /// Long enough for every movement to end. The drop that talks never rests.
  Future<void> settle(WidgetTester t) async {
    for (var i = 0; i < 20; i++) {
      await t.pump(const Duration(milliseconds: 50));
    }
  }

  Future<void> open(
    WidgetTester t, {
    List<LessonText>? texts,
    bool isSaved = false,
    bool hasCloud = false,
    List<int>? recording,
    List<ItemInput> items = const [ItemInput('aba')],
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
      respond: (_) => answer.future,
    );
    if (hasCloud || recording != null) {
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

  /// The phone reads instead of the cloud voice. Files need real time.
  Future<void> failCloud(WidgetTester t) async {
    answer.complete(http.Response('', 504));
    for (var i = 0; phone.words.isEmpty; i++) {
      expect(i, lessThan(1000), reason: 'the phone does not read');
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 1)),
      );
      await t.pump();
    }
    await settle(t);
  }

  Finder play() =>
      find.bySemanticsLabel(RegExp('Play the text|Озвучить текст'));

  ScrollPosition page(WidgetTester t) => t
      .state<ScrollableState>(
        find
            .descendant(of: findPage.first, matching: find.byType(Scrollable))
            .first,
      )
      .position;

  Future<void> scroll(WidgetTester t, double offset) async {
    page(t).jumpTo(offset);
    await settle(t);
  }

  Future<void> begin(WidgetTester t, int line) async {
    await phone.line(line);
    await settle(t);
  }

  Future<void> read(WidgetTester t, {int? line = 0}) async {
    await t.tap(play());
    await t.pump();
    await phone.started();
    await settle(t);
    if (line != null) await begin(t, line);
  }

  Rect bubble(WidgetTester t, int line) => t.getRect(
    find
        .ancestor(
          of: find.byType(TalkDrop).at(line),
          matching: find.byType(Container),
        )
        .first,
  );

  /// What the bars leave free.
  (double, double) free(WidgetTester t) {
    final padding = MediaQuery.paddingOf(
      t.element(find.byType(TalkDrop).first),
    );
    final height = t.view.physicalSize.height;
    return (padding.top, height - padding.bottom);
  }

  void expectWhole(WidgetTester t, int line) {
    final (top, bottom) = free(t);
    final rect = bubble(t, line);
    expect(rect.top, greaterThanOrEqualTo(top), reason: 'line $line');
    expect(rect.bottom, lessThanOrEqualTo(bottom), reason: 'line $line');
  }

  final button = find.byType(LineButton);
  final drag = find.byType(LessonTextScreen);

  /// Slides a finger and lets go when it stands.
  Future<void> slide(WidgetTester t, double dy) async {
    final finger = await t.startGesture(t.getCenter(drag));
    for (var i = 0; i < 10; i++) {
      await finger.moveBy(Offset(0, dy / 10));
      await t.pump(const Duration(milliseconds: 30));
    }
    await t.pump(const Duration(milliseconds: 300));
    await finger.moveBy(Offset.zero);
    await finger.up();
    await settle(t);
  }

  group('the page', () {
    testFollow('follows to the end and stays there', (t) async {
      await open(t);
      await read(t);
      expect(page(t).pixels, 0);
      final (top, bottom) = free(t);
      var moves = 0;
      for (var line = 1; line < 16; line++) {
        final before = page(t).pixels, was = bubble(t, line);
        await begin(t, line);
        expectWhole(t, line);
        expect(button, findsNothing);
        if (was.top >= top && was.bottom <= bottom) {
          expect(page(t).pixels, before, reason: 'line $line was whole');
        } else {
          moves++;
          if (line < 15) expectWhole(t, line + 1);
          if (page(t).extentAfter > 1) {
            expect(bubble(t, line).top, closeTo(top + (bottom - top) * .2, 1));
          }
        }
      }
      expect(moves, inInclusiveRange(1, 6));
      final end = page(t).pixels;
      await phone.finished('spoken');
      await settle(t);
      expect(page(t).pixels, end);
    });

    testFollow('goes to the first line at once', (t) async {
      await open(t);
      await scroll(t, 700);
      await read(t);
      expectWhole(t, 0);
      expect(button, findsNothing);
    });

    testFollow('goes there also if it was still rolling', (t) async {
      await open(t);
      await t.fling(drag, const Offset(0, -300), 2500);
      await t.pump(const Duration(milliseconds: 30));
      expect(page(t).isScrollingNotifier.value, isTrue);
      await t.tap(play());
      await t.pump();
      await phone.started();
      await phone.line(0);
      await settle(t);
      expectWhole(t, 0);
      expect(button, findsNothing);
    });

    testFollow('moves for half a second, slow at both ends', (t) async {
      await open(t);
      await scroll(t, 700);
      await read(t, line: null);
      await phone.line(0);
      await t.pump();
      await t.pump();
      final places = <double>[page(t).pixels];
      for (var i = 0; i < 5; i++) {
        await t.pump(const Duration(milliseconds: 100));
        places.add(page(t).pixels);
      }
      final steps = [for (var i = 0; i < 5; i++) places[i] - places[i + 1]];
      expect(steps[2], greaterThan(steps[0] * 3));
      expect(steps[2], greaterThan(steps[4] * 3));
      final end = page(t).pixels;
      await settle(t);
      expect(page(t).pixels, closeTo(end, 1));
    });

    testFollow('stops where it is with the voice', (t) async {
      await open(t);
      await scroll(t, 700);
      await read(t, line: null);
      await phone.line(0);
      await t.pump();
      await t.pump();
      await t.pump(const Duration(milliseconds: 250));
      await phone.finished('interrupted');
      await t.pump();
      await t.pump();
      final place = page(t).pixels;
      expect(place, inExclusiveRange(0, 700));
      await settle(t);
      expect(page(t).pixels, place);
      expect(find.text('Go to current line'), findsNothing);
    });

    testFollow('gets a new goal on its way', (t) async {
      await open(t);
      await read(t);
      await phone.line(9);
      await t.pump();
      await t.pump(const Duration(milliseconds: 200));
      await phone.line(15);
      await settle(t);
      expectWhole(t, 15);
      expect(button, findsNothing);
    });

    testFollow('a line higher than the screen: its start, and a finger to '
        'its end', (t) async {
      await open(
        t,
        texts: [
          dialogueOf(['Aba.', 'Nor.', 'Aba nor ebe. ' * 60, 'Nor.']),
        ],
      );
      await read(t);
      await begin(t, 2);
      expect(bubble(t, 2).top, closeTo(free(t).$1 + 12, 1));
      while (bubble(t, 2).bottom > free(t).$2 - 40) {
        final before = page(t).pixels;
        await slide(t, -250);
        expect(page(t).pixels, greaterThan(before));
        expect(button, findsNothing);
      }
      await begin(t, 3);
      expectWhole(t, 3);
    });

    testFollow('a series: the title of the next part is seen too', (t) async {
      await open(t, texts: [long, long]);
      await read(t);
      await begin(t, 15);
      await phone.finished('spoken');
      await settle(t);
      await phone.started();
      await begin(t, 0);
      expectWhole(t, 16);
      expect(button, findsNothing);
      final title = find.text('Talk', findRichText: true).last;
      expect(t.getRect(title).top, greaterThan(free(t).$1));
      await phone.finished('spoken');
      await settle(t);
    });
  });

  group('the user', () {
    testFollow('leaves the line and comes back by the button', (t) async {
      await open(t);
      await read(t);
      await slide(t, -500);
      expect(button, findsOne);
      expect(t.widget<LineButton>(button).isUp, isTrue);
      final place = page(t).pixels;
      await begin(t, 1);
      expect(page(t).pixels, place);
      await t.tap(button);
      await settle(t);
      expectWhole(t, 1);
      expect(button, findsNothing);
      await begin(t, 9);
      expectWhole(t, 9);
      // The line may also be under the page.
      await slide(t, 600);
      expect(t.widget<LineButton>(button).isUp, isFalse);
    });

    testFollow('comes back alone, or the voice comes to them', (t) async {
      await open(t);
      await read(t);
      await slide(t, -500);
      expect(button, findsOne);
      await slide(t, 450);
      expect(button, findsNothing);
      await begin(t, 9);
      expectWhole(t, 9);
      await scroll(t, page(t).maxScrollExtent);
      await begin(t, 1);
      expect(button, findsOne);
      final place = page(t).pixels;
      await begin(t, 14);
      expect(button, findsNothing);
      expect(page(t).pixels, place);
    });

    testFollow('taps the button when the voice has just ended', (t) async {
      await open(t);
      await read(t);
      await scroll(t, page(t).maxScrollExtent);
      final place = page(t).pixels;
      await phone.finished('spoken');
      await t.tap(button);
      await settle(t);
      expect(page(t).pixels, place);
      expect(button, findsNothing);
    });

    testFollow('sees 24 points of the line, or less', (t) async {
      await open(t);
      await read(t);
      await begin(t, 1);
      final (top, _) = free(t);
      await scroll(t, page(t).pixels + bubble(t, 1).bottom - top - 25);
      expect(button, findsNothing);
      await scroll(t, page(t).pixels + 2);
      expect(button, findsOne);
    });

    testFollow('holds a finger on the page', (t) async {
      await open(t);
      await read(t);
      final finger = await t.startGesture(t.getCenter(drag));
      await begin(t, 1);
      // Only a part of this line is on the screen.
      final (_, bottom) = free(t);
      final next = [for (var i = 0; i < 16; i++) i]
          .firstWhere((i) => bubble(t, i).bottom > bottom);
      page(t).correctBy(bubble(t, next).top - bottom + 30);
      page(t).notifyListeners();
      await t.pump();
      final place = page(t).pixels;
      await begin(t, next);
      expect(page(t).pixels, place);
      await finger.up();
      await settle(t);
      expectWhole(t, next);
      expect(button, findsNothing);
    });

    testFollow('taps the status bar', (t) async {
      await open(t);
      await read(t);
      await begin(t, 15);
      final platform = t.binding.defaultBinaryMessenger;
      await platform.handlePlatformMessage(
        SystemChannels.statusBar.name,
        SystemChannels.statusBar.codec.encodeMethodCall(
          const MethodCall('handleScrollToTop'),
        ),
        (_) {},
      );
      await settle(t);
      expect(page(t).pixels, 0);
      expect(button, findsOne);
      await begin(t, 14);
      expect(page(t).pixels, 0);
    });

    testFollow('at the end: the button hides nothing of it, and nothing jumps '
        'when it leaves', (t) async {
      await open(t);
      await read(t);
      await scroll(t, page(t).maxScrollExtent);
      expect(button, findsOne);
      await scroll(t, page(t).maxScrollExtent);
      expect(bubble(t, 15).bottom, lessThan(t.getRect(button).top));
      final place = page(t).pixels, last = bubble(t, 15);
      await phone.finished('spoken');
      await settle(t);
      expect(button, findsNothing);
      expect((page(t).pixels, bubble(t, 15)), (place, last));
      // The room leaves when nobody sees that.
      await scroll(t, place - 300);
      expect(page(t).maxScrollExtent, lessThan(place - 40));
    });
  });

  group('while the recording is prepared', () {
    for (final isScrolled in [false, true]) {
      testFollow('scrolled: $isScrolled', (t) async {
        await open(
          t,
          texts: [longer],
          isSaved: true,
          hasCloud: true,
          height: 1400,
        );
        await scroll(t, 500);
        await t.tap(play());
        await settle(t);
        expect(find.text('Preparing the recording'), findsOne);
        if (isScrolled) await slide(t, -100);
        expect(button, findsNothing);
        final place = page(t).pixels;
        await failCloud(t);
        expect(find.byType(TextVoiceCard), findsWidgets);
        expect(button, findsNothing);
        await phone.started();
        await begin(t, 0);
        if (isScrolled) {
          expect(page(t).pixels, closeTo(place, .01));
          expect(button, findsOne);
          // Over the card.
          final cards = find.byType(TextVoiceCard).hitTestable();
          expect(
            t.getRect(button).bottom,
            lessThanOrEqualTo(t.getRect(cards).top - 8),
          );
        } else {
          expectWhole(t, 0);
          expect(button, findsNothing);
        }
      });
    }

    testFollow('the card under the title leaves the page to the line', (
      t,
    ) async {
      await open(
        t,
        texts: [longer],
        isSaved: true,
        hasCloud: true,
        height: 1000,
        textScale: 2,
      );
      await t.tap(play());
      await settle(t);
      await failCloud(t);
      expect(find.byType(TextVoiceCard).hitTestable(), findsOne);
      await phone.started();
      await begin(t, 0);
      expectWhole(t, 0);
      final place = page(t).pixels;
      await t.pump(const Duration(seconds: 2));
      expect(page(t).pixels, place);
      expect(button, findsNothing);
      await begin(t, 6);
      expectWhole(t, 6);
    });

    testFollow('under a panel the page stands, and does not jump after it', (
      t,
    ) async {
      await open(
        t,
        texts: [longer],
        isSaved: true,
        hasCloud: true,
        height: 1400,
      );
      await scroll(t, page(t).maxScrollExtent);
      await t.tap(play());
      await settle(t);
      await scroll(t, page(t).maxScrollExtent);
      final text = find.text('Aba nor ebe 38.', findRichText: true);
      await t.tapAt(t.getTopLeft(text) + const Offset(8, 12));
      await settle(t);
      expect(find.byType(AppSheet), findsOne);
      final place = page(t).pixels;
      await failCloud(t);
      // The word, and then the text.
      await phone.finished('spoken');
      await settle(t);
      await phone.started();
      await begin(t, 37);
      expect(page(t).pixels, place);
      expect(button, findsNothing, reason: 'the panel is open');
      final line = bubble(t, 37);
      Navigator.of(t.element(find.byType(AppSheet))).pop();
      await settle(t);
      expect(find.byType(AppSheet), findsNothing);
      expectWhole(t, 37);
      expect(bubble(t, 37).top, closeTo(line.top, .01));
      expect(button, findsNothing);
    });

    testFollow('the line is not seen after the panel', (t) async {
      await open(
        t,
        texts: [longer],
        isSaved: true,
        hasCloud: true,
        height: 1400,
      );
      await t.tap(play());
      await settle(t);
      await scroll(t, page(t).maxScrollExtent);
      final text = find.text('Aba nor ebe 38.', findRichText: true);
      await t.tapAt(t.getTopLeft(text) + const Offset(8, 12));
      await settle(t);
      await failCloud(t);
      // The word, and then the text.
      await phone.finished('spoken');
      await settle(t);
      await phone.started();
      await begin(t, 0);
      final place = page(t).pixels;
      Navigator.of(t.element(find.byType(AppSheet))).pop();
      await settle(t);
      expect(page(t).pixels, place);
      expect(button, findsOne);
      await scroll(t, page(t).maxScrollExtent);
      expect(bubble(t, 39).bottom, lessThan(t.getRect(button).top));
    });
  });

  group('the translation', () {
    for (final (name, line) in [('start', 1), ('middle', 8), ('end', 15)]) {
      testFollow('keeps the line in its place at the $name', (t) async {
        await open(t);
        await read(t);
        await begin(t, line);
        for (final label in ['Translation', 'Hide translation']) {
          final before = bubble(t, line).top;
          await t.tap(find.text(label));
          await t.pump();
          expect(bubble(t, line).top, closeTo(before, 1), reason: label);
          await settle(t);
          expect(bubble(t, line).top, closeTo(before, 1), reason: label);
          expect(button, findsNothing);
        }
      });
    }

    testFollow('does not stop the page on its way', (t) async {
      await open(t);
      await read(t);
      await phone.line(12);
      await t.pump();
      await t.pump(const Duration(milliseconds: 150));
      await t.tap(find.text('Translation'));
      await settle(t);
      expectWhole(t, 12);
      expect(button, findsNothing);
    });
  });

  testFollow('no line is known: no movement and no button', (t) async {
    await open(t);
    await scroll(t, 500);
    await read(t, line: null);
    await slide(t, -200);
    expect(button, findsNothing);
    final place = page(t).pixels;
    await phone.finished('spoken');
    await settle(t);
    expect(page(t).pixels, place);
  });

  for (final texts in [
    [story],
    [story, story, story],
  ]) {
    testFollow('stories: nothing moves, parts: ${texts.length}', (t) async {
      await open(t, texts: texts, height: 420);
      await scroll(t, 60);
      for (final _ in texts) {
        if (play().evaluate().isNotEmpty) await t.tap(play());
        await t.pump();
        await phone.started();
        await settle(t);
        expect((page(t).pixels, t.any(button)), (60, false));
        await phone.finished('spoken');
        await settle(t);
      }
      expect((page(t).pixels, t.any(button)), (60, false));
    });
  }

  testFollow('the recording of Google', (t) async {
    final lines = ['Aba ebe aba ebe.', 'Ebe!', 'Aba ebe aba, ebe aba.'];
    await open(
      t,
      texts: [dialogueOf(lines)],
      isSaved: true,
      height: 400,
      // They begin at 0, 1.6 and 2.5 s, see speech_text_test.dart.
      recording: wavOf(
        record([0, 100, 60, 30, 60, 75, 30, 55], rate: 100),
        rate: 100,
      ),
    );
    await t.tap(play());
    await t.pump();
    await phone.started();
    bool isFound() => t
        .widgetList<TalkDrop>(find.byType(TalkDrop))
        .any((drop) => drop.isSounding);
    for (var i = 0; i < 200 && !isFound(); i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)),
      );
      await t.pump(Duration.zero);
    }
    await t.pump(const Duration(milliseconds: 2700));
    await settle(t);
    expectWhole(t, 2);

    // It breaks off after a small move that has not left the line: the page follows the phone.
    await slide(t, 40);
    expect(bubble(t, 0).top, lessThan(free(t).$1));
    await phone.finished('failed');
    for (var i = 0; phone.words.isEmpty; i++) {
      expect(i, lessThan(1000), reason: 'the phone does not read');
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 1)),
      );
      await t.pump();
    }
    await phone.started();
    await begin(t, 0);
    expectWhole(t, 0);
    expect(button, findsNothing);
  });

  group('for everyone', () {
    testFollow('reduced motion: at once', (t) async {
      reduceMotion(t, true);
      await open(t);
      await read(t);
      await phone.line(9);
      await t.pump();
      await t.pump();
      expectWhole(t, 9);
      expect(button, findsNothing);
      page(t).jumpTo(0);
      await t.pump();
      await t.pump();
      final place = t.getRect(button);
      await settle(t);
      expect(t.getRect(button), place);
      await t.tap(button);
      await t.pump();
      await t.pump();
      expectWhole(t, 9);
      expect(button, findsNothing);
    });

    testFollow('a screen reader: only the button moves the page', (t) async {
      final semantics = t.ensureSemantics();
      t.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(accessibleNavigation: true);
      final focused = <int?>[];
      t.binding.defaultBinaryMessenger.setMockDecodedMessageHandler<Object?>(
        SystemChannels.accessibility,
        (message) async {
          if (message case {'type': 'focus', 'nodeId': final int id}) {
            focused.add(id);
          }
          return null;
        },
      );
      await open(t);
      await read(t);
      for (final line in [6, 12]) {
        await begin(t, line);
        expect(page(t).pixels, 0);
      }
      final nodes = [
        for (final node in t.semantics.simulatedAccessibilityTraversal())
          (node.label, node.flagsCollection.isLiveRegion),
      ];
      final labels = [for (final (label, _) in nodes) label];
      final index = labels.indexOf('Go to current line');
      expect(index, greaterThan(labels.lastIndexOf('Umu')));
      expect(index, lessThan(labels.indexOf('Translation')));
      expect(nodes[index].$2, isFalse);
      expect(focused, isEmpty);

      await t.tap(button);
      await settle(t);
      expectWhole(t, 12);
      expect(button, findsNothing);
      final name = find.text('Oro', findRichText: true).at(6);
      expect(focused, [t.getSemantics(name).id]);
      t.binding.defaultBinaryMessenger.setMockDecodedMessageHandler<Object?>(
        SystemChannels.accessibility,
        null,
      );
      semantics.dispose();
    });

    for (final (locale, interface, learning) in [
      ('en', TextDirection.ltr, 'word'),
      ('ru', TextDirection.ltr, 'word'),
      ('en', TextDirection.rtl, 'zz-Aaaa'),
    ]) {
      for (final scale in [1.0, 1.5, 3.12]) {
        testFollow('nothing is cut at 320: $locale, ${interface.name}, '
            'x$scale', (t) async {
          await open(
            t,
            texts: [
              dialogueOf(
                [longPhrase, 'Nor $longWord.', 'Nor.', 'Ebe.', longPhrase],
                translation: longPhrase,
                woman: longWord.toUpperCase(),
                man: longPhrase,
              ),
            ],
            items: [ItemInput(longWord)],
            learning: learning,
            locale: locale,
            interface: interface,
            width: 320,
            height: 568,
            textScale: scale,
          );
          await read(t);
          for (final line in [0, 1, 2, 3, 4]) {
            await begin(t, line);
            final (top, bottom) = free(t);
            final rect = bubble(t, line);
            expect(rect.top, greaterThanOrEqualTo(top));
            expect(rect.top, lessThan(bottom));
            expect(button, findsNothing);
          }
          await scroll(t, 0);
          expect(button, findsOne);
          final rect = t.getRect(button);
          expect(rect.left, greaterThanOrEqualTo(16));
          expect(rect.right, lessThanOrEqualTo(304));
          expect(rect.center.dx, closeTo(160, .1));
          expect(rect.height, inInclusiveRange(44, 48));
          expect(rect.bottom, closeTo(free(t).$2 - 8, .1));
          await t.tap(button);
          await settle(t);
          expect(button, findsNothing);
          expect(bubble(t, 4).top, greaterThanOrEqualTo(free(t).$1));
        });
      }
    }
  });
}
