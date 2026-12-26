import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openpagelex/data/models.dart';
import 'package:openpagelex/screens/review.dart';
import 'package:openpagelex/theme/theme.dart';
import 'package:openpagelex/widgets/app_button.dart';

import '../helpers.dart';

/// Apart from the other tests of the review: a loaded font stays until the file ends.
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

  final session = find.byType(ReviewScreen);
  Finder text(String text) =>
      find.descendant(of: session, matching: find.text(text));

  /// Opens a question whose right answer is the first of [options].
  Future<void> open(
    WidgetTester t,
    List<String> options, {
    required double width,
    double height = 852,
    double scale = 1,
    bool isBold = false,
  }) async {
    final store = readyStore();
    store.createLesson('Lesson 1', [
      for (final (i, option) in options.indexed)
        ItemInput('mirelo$i', translations: {'yy': option}),
    ]);
    for (final card in store.today(canSpeak: true).cards) {
      if (card.direction != Direction.recognize ||
          card.item.term != 'mirelo0') {
        store.answer(card, correct: true, canSpeak: true);
      }
    }
    await pumpApp(
      t,
      store: store,
      width: width,
      height: height,
      textScale: scale,
    );
    t.platformDispatcher.accessibilityFeaturesTestValue =
        FakeAccessibilityFeatures(reduceMotion: true, boldText: isBold);
    await t.pumpAndSettle();
    await tapOn(t, find.widgetWithText(AppButton, 'Review'));
  }

  Finder plate(String option) => find
      .ancestor(of: text(option).first, matching: find.byType(Container))
      .first;

  /// Left edges and widths of the options.
  List<(double, double)> places(WidgetTester t, List<String> options) => [
    for (final option in options)
      (t.getRect(plate(option)).left, t.getSize(plate(option)).width),
  ];

  int columns(WidgetTester t, List<String> options) =>
      {for (final (left, _) in places(t, options)) left}.length;

  RenderParagraph paragraph(WidgetTester t, String option) =>
      t.renderObject<RenderParagraph>(text(option).first);

  void expectWhole(WidgetTester t, String option) {
    for (final word in RegExp(r'\S+').allMatches(option)) {
      final boxes = paragraph(t, option).getBoxesForSelection(
        TextSelection(baseOffset: word.start, extentOffset: word.end),
      );
      expect({for (final box in boxes) box.top}, hasLength(1), reason: option);
    }
  }

  const short = ['река', 'дом', 'лес', 'поле'];
  // 11, 12, 13 and 14 letters.
  const long = [
    'путешествие',
    'велосипедист',
    'собеседование',
    'электростанция',
  ];

  // The largest sizes with two columns on each phone, then those with one.
  for (final (width, scale, isGrid) in [
    (320.0, 1.0, true),
    (375.0, 1.0, true),
    (375.0, 1.2, true),
    (393.0, 1.0, true),
    (393.0, 1.25, true),
    (440.0, 1.0, true),
    (440.0, 1.4, true),
    (320.0, 1.5, false),
    (375.0, 1.5, false),
    (393.0, 1.5, false),
    (440.0, 1.5, false),
    (320.0, 3.1, false),
    (440.0, 3.1, false),
  ]) {
    for (final isBold in [false, true]) {
      final phone = '$width, x$scale${isBold ? ', bold' : ''}';

      for (final word in long) {
        testWidgets('$phone: “$word” is not split', (t) async {
          final options = [word, ...short.skip(1)];
          await open(t, options, width: width, scale: scale, isBold: isBold);
          final line = width - 2 * Space.s16 - 2 * Space.s16 - 4;
          final need = paragraph(t, word).getMinIntrinsicWidth(double.infinity);
          if (scale < 2) expect(need, lessThanOrEqualTo(line));
          if (need <= line) expectWhole(t, word);

          final cell = (width - 2 * Space.s16 - Space.s12) / 2 - 36;
          expect(columns(t, options), isGrid && need <= cell ? 2 : 1);
          if (!isGrid) {
            for (final option in options) {
              expect(
                t.getSize(plate(option)).height,
                greaterThanOrEqualTo(Sizes.optionLow),
              );
            }
          }
        });
      }

      testWidgets('$phone: short options', (t) async {
        await open(t, short, width: width, scale: scale, isBold: isBold);
        expect(columns(t, short), isGrid ? 2 : 1);
      });

      for (final options in [
        short,
        ['велосипедист', ...short.skip(1)],
      ]) {
        for (final (picked, result) in [(0, 'Correct!'), (1, 'Incorrect')]) {
          testWidgets('$phone, ${options.first}, $result: options stay', (
            t,
          ) async {
            await open(t, options, width: width, scale: scale, isBold: isBold);
            final before = places(t, options);
            await tapOn(t, text(options[picked]));
            expect(text(result), findsOneWidget);
            expect(places(t, options), before);
          });
        }
      }
    }
  }

  testWidgets('bold text of the system is wider', (t) async {
    final widths = <double>[];
    for (final isBold in [false, true]) {
      await open(t, long, width: 393, isBold: isBold);
      widths.add(
        paragraph(t, long.first).getMinIntrinsicWidth(double.infinity),
      );
      await t.pumpWidget(const SizedBox());
    }
    expect(widths.last, greaterThan(widths.first));
  });

  for (final width in [320.0, 375.0, 393.0, 440.0]) {
    for (final scale in [1.0, 1.5, 3.1]) {
      testWidgets('$width, x$scale: four in a column are seen whole', (
        t,
      ) async {
        final options = [long[1], 'ж' * 40, ...long.skip(2)];
        await open(t, options, width: width, height: 568, scale: scale);
        expect(columns(t, options), 1);

        void expectSeen(String option) {
          final all = paragraph(t, option);
          expect(all.didExceedMaxLines, isFalse);
          for (final box in all.getBoxesForSelection(
            TextSelection(baseOffset: 0, extentOffset: option.length),
          )) {
            expect(box.left, greaterThanOrEqualTo(-.01));
            expect(box.right, lessThanOrEqualTo(all.size.width + .01));
            // Of a line, as letters may go a little over its height.
            final middle = (box.top + box.bottom) / 2;
            expect(middle, inInclusiveRange(0, all.size.height));
          }
        }

        for (final option in options) {
          await scrollTo(t, text(option));
          expectSeen(option);
        }
        final page = find.descendant(
          of: session,
          matching: find.byType(Scrollable),
        );
        final position = t.state<ScrollableState>(page.first).position;
        position.jumpTo(position.maxScrollExtent);
        await t.pumpAndSettle();
        final button = t.getRect(
          find.widgetWithText(AppButton, 'I don’t know'),
        );
        for (final option in options) {
          expect(t.getRect(plate(option)).bottom, lessThan(button.top));
        }
        await tapOn(t, text(options[1]));
        // The answer below repeats the right one.
        for (final option in options.skip(1)) {
          await scrollTo(t, text(option));
          expectSeen(option);
        }
        await scrollTo(t, text('Incorrect'));
        await tapOn(t, text('Next'));
        expect(text('Incorrect'), findsNothing);
      });
    }
  }
}
