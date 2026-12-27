import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openpagelex/data/models.dart';
import 'package:openpagelex/ink/ink_body.dart';
import 'package:openpagelex/ink/ink_stage.dart';
import 'package:openpagelex/screens/review.dart';
import 'package:openpagelex/theme/theme.dart';
import 'package:openpagelex/widgets/app_button.dart';
import 'package:openpagelex/widgets/speak_button.dart';
import 'package:openpagelex/widgets/voice_reason.dart';

import '../helpers.dart';

/// The answer under options in one column. Apart from the other tests of the review: a loaded font
/// stays until the file ends.
void main() {
  // The test font is much wider than a real one.
  setUpAll(() async {
    final font = rootBundle.load('assets/fonts/ShantellSans.ttf');
    for (final family in [
      'ShantellSans',
      'CupertinoSystemText',
      'CupertinoSystemDisplay',
    ]) {
      await (FontLoader(family)..addFont(font)).load();
    }
  });

  // All words are made up. The first one is asked.
  const oneLine = [
    ItemInput(
      'mirelosatodolanu',
      translations: {'yy': 'путешественник', 'zz-Aaaa': 'one who walks'},
    ),
    ItemInput('ibi', translations: {'yy': 'река', 'zz-Aaaa': 'river'}),
    ItemInput('obo', translations: {'yy': 'дом', 'zz-Aaaa': 'house'}),
    ItemInput('ulu', translations: {'yy': 'лес', 'zz-Aaaa': 'wood'}),
  ];
  const twoLines = [
    ItemInput(
      'mirelo sato dolanu vire kasomi tule',
      translations: {
        'yy': 'ждать под крышей, пока не кончится дождь',
        'zz-Aaaa': 'to wait under the roof until the rain is over',
      },
    ),
    ItemInput(
      'lumeta sirope dolanu mirako vasu',
      translations: {
        'yy': 'бежать за автобусом, который уже уехал',
        'zz-Aaaa': 'to run after a bus',
      },
    ),
    ItemInput(
      'ramuka ibidola sirope lumeta nori',
      translations: {
        'yy': 'сушить мокрую одежду на заднем дворе',
        'zz-Aaaa': 'to dry clothes',
      },
    ),
    ItemInput(
      'vasu nori mirako ramuka tule sato',
      translations: {
        'yy': 'переходить мост, держа в руке зонт',
        'zz-Aaaa': 'to cross a bridge',
      },
    ),
  ];

  final session = find.byType(ReviewScreen);
  final next = find.widgetWithText(AppButton, 'Next');
  Finder inSession(Finder finder) =>
      find.descendant(of: session, matching: finder);
  Finder text(String text) => inSession(find.text(text));
  String optionOf(ItemInput word, Direction direction) =>
      direction == Direction.recall ? word.term : word.translations['yy']!;
  Finder row(String option) => find
      .ancestor(of: text(option).first, matching: find.byType(Container))
      .first;
  ScrollPosition page(WidgetTester t) => t
      .state<ScrollableState>(inSession(find.byType(Scrollable)).first)
      .position;
  final blot = inSession(
    find.byWidgetPredicate(
      (widget) => widget is Blot && widget.who == Ink.blot,
    ),
  );

  /// Whether nothing makes it transparent.
  bool isDrawn(Element element) {
    var isDrawn = true;
    element.visitAncestorElements((parent) {
      final widget = parent.widget;
      if (widget is Opacity && widget.opacity == 0) isDrawn = false;
      return isDrawn;
    });
    return isDrawn;
  }

  /// The places where [words] are seen, wherever the page is scrolled.
  List<Rect> seen(WidgetTester t, String words) => [
    for (final element in text(words).evaluate())
      if (isDrawn(element)) t.getRect(find.byWidget(element.widget)),
  ];

  /// Opens the question about the first of [words], whose option stands at [place].
  Future<FakePhoneVoice> open(
    WidgetTester t,
    List<ItemInput> words,
    Direction direction, {
    int? place,
    double width = 393,
    double height = 852,
    double scale = 1,
    List<String> hints = const ['yy', 'zz-Aaaa'],
  }) async {
    final store = readyStore(hints: hints)..createLesson('Lesson 1', words);
    for (final card in store.today(canSpeak: true).cards) {
      if (card.direction != direction || card.item.term != words.first.term) {
        store.answer(card, correct: true, canSpeak: true);
      }
    }
    final voice = FakePhoneVoice();
    await pumpApp(
      t,
      store: store,
      voice: voice,
      width: width,
      height: height,
      textScale: scale,
    );
    if (width == 393) {
      const insets = FakeViewPadding(top: 59, bottom: 34);
      t.view
        ..padding = insets
        ..viewPadding = insets;
    }
    await tapOn(t, find.widgetWithText(AppButton, 'Review'));
    double top(ItemInput word) =>
        t.getTopLeft(row(optionOf(word, direction))).dy;
    // The order is random.
    while (place != null &&
        words.where((word) => top(word) < top(words.first)).length != place) {
      await tapOn(t, find.bySemanticsLabel('End session'));
      await tapOn(t, find.widgetWithText(AppButton, 'Review'));
    }
    if (direction == Direction.listen) await voice.finished('spoken');
    return voice;
  }

  /// The rows as they stand on the page, wherever it is scrolled.
  List<Rect> rows(WidgetTester t, List<ItemInput> words, Direction direction) =>
      [
        for (final word in words)
          t
              .getRect(row(optionOf(word, direction)))
              .shift(Offset(0, page(t).pixels)),
      ];

  for (final direction in Direction.values) {
    for (final words in [oneLine, twoLines]) {
      for (var place = 0; place < 4; place++) {
        final lines = words == oneLine ? 'one line' : 'two lines';
        testWidgets('${direction.name}, $lines, the right one is ${place + 1}: '
            'the whole answer is seen at once', (t) async {
          for (final (answer, title) in [
            (words[0], 'Correct!'),
            (words[1], 'Incorrect'),
            (null, 'Here it is'),
          ]) {
            final voice = await open(t, words, direction, place: place);
            final before = rows(t, words, direction);
            await t.tap(
              text(
                answer == null ? 'I don’t know' : optionOf(answer, direction),
              ),
            );
            await t.pumpAndSettle();

            expect(page(t).pixels, page(t).maxScrollExtent);
            for (final (i, row) in rows(t, words, direction).indexed) {
              expect(row, rectMoreOrLessEquals(before[i], epsilon: .01));
            }
            final bar = t.view.padding.top + Sizes.navBar;
            final button = t.getRect(next).top;
            final asked = words.first;
            for (final part in [
              title,
              asked.term,
              ...asked.translations.values,
              if (answer != asked) 'We’ll ask again',
            ]) {
              expect(
                seen(
                  t,
                  part,
                ).where((rect) => rect.top >= bar && rect.bottom <= button),
                hasLength(1),
                reason: '"$part" is seen once',
              );
            }
            expect(
              t.getRect(blot).top,
              greaterThan(
                rows(t, words, direction)
                    .map((row) => row.bottom - page(t).pixels)
                    .reduce((a, b) => a > b ? a : b),
              ),
            );
            await hearAnswer(t, voice);
            await t.pumpWidget(const SizedBox());
          }
        });
      }
    }
  }

  final extreme = [
    ItemInput(
      'Mirelo${longPhrase.substring(6)}',
      translations: {'yy': longPhrase, 'zz-Aaaa': longWord, 'phrase': 'short'},
      note: 'Rare$longPhrase',
    ),
    ItemInput(longWord, translations: {'yy': longWord}),
    ...oneLine.skip(1).take(2),
  ];
  for (final (width, height) in [
    (393.0, 852.0),
    (375.0, 667.0),
    (360.0, 800.0),
    (320.0, 568.0),
  ]) {
    for (final scale in [1.0, 1.35, 3.1]) {
      for (final direction in Direction.values) {
        testWidgets('$width x $height, x$scale, ${direction.name}: '
            'a long answer can be read to the end', (t) async {
          final hints = ['yy', 'zz-Aaaa', 'phrase'];
          for (final words in [twoLines, extreme]) {
            final voice = await open(
              t,
              words,
              direction,
              width: width,
              height: height,
              scale: scale,
              hints: hints,
            );
            await tapOn(t, text('I don’t know'));
            await hearAnswer(t, voice);
            final bar = t.view.padding.top + Sizes.navBar;
            final asked = words.first;
            final hasWord =
                seen(
                  t,
                  direction == Direction.recall
                      ? asked.translations['yy']!
                      : asked.term,
                ).first.top >=
                bar - .01;
            page(t).jumpTo(page(t).maxScrollExtent);
            await t.pump();
            final panel = t.getRect(text('Here it is')).top;
            final button = t.getRect(next).top;
            final inPanel = [
              if (!hasWord) ...[asked.term, ...asked.translations.values],
              if (hasWord && direction != Direction.recall)
                ...asked.translations.values.skip(1),
              if (asked.note.isNotEmpty) 'Note: ${asked.note}',
            ];
            for (final part in inPanel) {
              expect(
                seen(
                  t,
                  part,
                ).where((rect) => rect.top >= panel && rect.bottom <= button),
                hasLength(1),
                reason: '"$part"',
              );
            }
            expect(t.takeException(), isNull);
            await t.pumpWidget(const SizedBox());
          }
        });
      }
    }
  }

  for (final direction in Direction.values) {
    for (final height in [852.0, 480.0]) {
      testWidgets('a screen reader gets everything in the same order, '
          '${direction.name}, $height', (t) async {
        final semantics = t.ensureSemantics();
        const words = [
          ItemInput(
            'mirelosatodolanu',
            translations: {'yy': 'путешественник', 'zz-Aaaa': 'one who walks'},
            note: 'rare',
          ),
          ...[
            ItemInput('ibi', translations: {'yy': 'река'}),
            ItemInput('obo', translations: {'yy': 'дом'}),
          ],
        ];
        final voice = await open(t, words, direction, height: height);
        if (direction == Direction.listen) {
          expect(readingOrder(t).join(), isNot(contains(words.first.term)));
        }
        await tapOn(t, text('I don’t know'));
        await hearAnswer(t, voice);
        final isFull = height == 480;
        final nodes = t.semantics.simulatedAccessibilityTraversal().toList();
        final from = nodes.indexWhere((node) => node.label == 'Here it is');
        final read = nodes.skip(from).toList();
        expect(
          [
            for (final node in read)
              node.label.replaceAll(RegExp('[\u2066-\u2069]'), ''),
          ],
          [
            'Here it is',
            'This word will come back in this session.',
            'mirelosatodolanu',
            if (isFull || direction == Direction.recall)
              'Play: mirelosatodolanu',
            'Yoyo',
            'путешественник',
            'Zuzu',
            'one who walks',
            'Note: rare',
            'Next',
          ],
        );
        for (final (label, language) in [
          ('mirelosatodolanu', 'xx'),
          ('путешественник', 'yy'),
          ('one who walks', 'zz-Aaaa'),
        ]) {
          final node = read.firstWhere((node) => node.label == label);
          expect(
            node.attributedLabel.attributes
                .whereType<LocaleStringAttribute>()
                .single
                .locale
                .toLanguageTag(),
            language,
          );
          expect(node.rect.isEmpty, isFalse);
        }
        // In "Listen" the card has it now, as in "Recognize".
        expect(
          readingOrder(t).where((label) => label.startsWith('Play: ')),
          hasLength(isFull && direction != Direction.recall ? 2 : 1),
        );
        semantics.dispose();
      });
    }
  }

  testWidgets('the voice goes on when the panel becomes full', (t) async {
    final voice = await open(t, oneLine, Direction.recall, height: 480);
    // It may be under the button.
    Finder low(Finder finder) =>
        find.descendant(of: session, matching: finder, skipOffstage: false);
    final say = low(find.byType(SpeakButton, skipOffstage: false));
    final title = low(find.text('Here it is', skipOffstage: false));
    await t.tap(text('I don’t know'));
    await t.pump();
    final button = t.state(say);
    expect(t.getCenter(say).dy, closeTo(t.getCenter(title).dy, 8));
    await t.pump();
    await t.pump();
    expect(t.state(say), same(button));
    expect(t.getCenter(say).dy, greaterThan(t.getRect(title).bottom));
    await hearAnswer(t, voice);
  });

  for (final direction in Direction.values) {
    testWidgets('why the word is not heard is seen, ${direction.name}', (
      t,
    ) async {
      final voice = await open(t, twoLines, direction);
      await t.tap(text('I don’t know'));
      await t.pumpAndSettle();
      await hearAnswer(t, voice);
      await t.tap(inSession(find.byType(SpeakButton)).hitTestable());
      await t.pump();
      await voice.finished('failed');
      await t.pump();
      expect(find.byType(VoiceReason), findsOneWidget);
      final reason = t.getRect(
        find
            .descendant(
              of: find.byType(CustomMultiChildLayout).last,
              matching: find.byType(Container),
            )
            .last,
      );
      expect(
        const Rect.fromLTRB(0, 59, 393, 852).expandToInclude(reason),
        const Rect.fromLTRB(0, 59, 393, 852),
      );
      for (final translation in twoLines.first.translations.values) {
        for (final rect in seen(t, translation)) {
          expect(reason.overlaps(rect), isFalse, reason: translation);
        }
      }
      await t.pump(const Duration(seconds: 5));
    });
  }

  group('with motion', () {
    const frame = Duration(microseconds: 16667);
    Future<void> play(WidgetTester t, int ms) async {
      for (var past = Duration.zero; past.inMilliseconds < ms; past += frame) {
        await t.pump(frame);
      }
    }

    /// Two lines on a lower phone: the page has to move.
    Future<void> openLow(WidgetTester t) async {
      await open(t, twoLines, Direction.recognize, height: 780);
      reduceMotion(t, false);
      await t.pump();
      expect(page(t).pixels, 0);
    }

    testWidgets('the page goes with the panel and the rows together', (
      t,
    ) async {
      await openLow(t);
      final before = rows(t, twoLines, Direction.recognize);
      await t.tap(text('I don’t know'));
      await t.pump();
      final way = <double>[];
      for (var i = 0; i < 60; i++) {
        await t.pump(frame);
        way.add(page(t).pixels);
        expect(rows(t, twoLines, Direction.recognize), [
          for (final row in before) rectMoreOrLessEquals(row, epsilon: .01),
        ]);
      }
      expect(way.last, greaterThan(20));
      expect(way.toSet().length, greaterThan(10), reason: 'no jump');
      expect([...way]..sort(), way);
      expect(way[27], closeTo(way.last, .01), reason: 'over in 420 ms');
      await play(t, 1500);
      expect(t.takeException(), isNull);
    });

    testWidgets('a tap does not stop it, a drag does', (t) async {
      await openLow(t);
      await t.tap(text('I don’t know'));
      await play(t, 60);
      await t.tap(row(twoLines.first.translations['yy']!));
      await play(t, 1500);
      final end = page(t).pixels;
      expect(end, greaterThan(20));
      await t.pumpWidget(const SizedBox());

      await openLow(t);
      await t.tap(text('I don’t know'));
      await play(t, 60);
      await t.drag(
        inSession(find.byType(Scrollable)).first,
        const Offset(0, 300),
      );
      await play(t, 1500);
      expect(page(t).pixels, lessThan(end - 5));
    });

    testWidgets('"Next" on the way: the question is at the top, the panel '
        'leaves from where it was', (t) async {
      await openLow(t);
      await t.tap(text('I don’t know'));
      await play(t, 80);
      expect(page(t).pixels, greaterThan(0));
      double edge(Finder panel) {
        var top = double.nan;
        expect(
          t.renderObject(panel),
          paints..something((method, arguments) {
            if (method != #drawPath) return false;
            top = (arguments.first as Path).getBounds().top;
            return true;
          }),
        );
        return t.getTopLeft(panel).dy + top;
      }

      final from = edge(
        find.ancestor(of: blot, matching: find.byType(CustomPaint)).first,
      );
      await t.tap(next);
      await t.pump();
      expect(page(t).pixels, 0);
      expect(
        edge(
          find.descendant(
            of: inSession(find.byType(IgnorePointer)).first,
            matching: find.byType(CustomPaint),
          ),
        ),
        closeTo(from, 1),
      );
      await play(t, 1500);
      expect(page(t).pixels, 0);
      expect(t.takeException(), isNull);
    });

    testWidgets('reduced motion on the way: everything is in its place', (
      t,
    ) async {
      final ends = <double>[];
      for (final isReduced in [false, true]) {
        await openLow(t);
        await t.tap(text('I don’t know'));
        await play(t, 60);
        final way = page(t).pixels;
        if (isReduced) reduceMotion(t, true);
        await play(t, 1500);
        ends.add(page(t).pixels);
        expect(ends.last, greaterThan(way + 1));
        await t.pumpWidget(const SizedBox());
      }
      expect(ends.last, closeTo(ends.first, .01));
      expect(t.takeException(), isNull);
    });

    testWidgets('the label fades before the bar cuts it', (t) async {
      await openLow(t);
      final semantics = t.ensureSemantics();
      final label = text('What does this mean?');
      double opacity() => t
          .widget<FadeTransition>(
            find
                .ancestor(of: label, matching: find.byType(FadeTransition))
                .first,
          )
          .opacity
          .value;
      expect(opacity(), 1);
      await t.tap(text('I don’t know'));
      await play(t, 800);
      expect(opacity(), 0);
      expect(readingOrder(t).join(), contains('What does this mean?'));
      page(t).jumpTo(0);
      await play(t, 300);
      expect(opacity(), 1);
      semantics.dispose();
    });
  });
}
