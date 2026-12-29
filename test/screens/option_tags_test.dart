import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openpagelex/data/models.dart';
import 'package:openpagelex/ink/ink_stage.dart';
import 'package:openpagelex/screens/review.dart';
import 'package:openpagelex/theme/theme.dart';
import 'package:openpagelex/widgets/app_button.dart';

import '../helpers.dart';

/// Options in one column. Apart from the other tests of the review: a loaded font stays until the
/// file ends.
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
  final next = find.widgetWithText(AppButton, 'Next');
  Finder text(String text) => find.descendant(
    of: session,
    matching: find.text(text, skipOffstage: false),
  );
  Finder tag(String label) => find.byWidgetPredicate(
    (widget) => widget is Semantics && widget.properties.label == label,
  );
  Finder row(String option) => find
      .ancestor(of: text(option).first, matching: find.byType(Container))
      .first;
  ScrollPosition page(WidgetTester t) => t
      .state<ScrollableState>(
        find.descendant(of: session, matching: find.byType(Scrollable)).first,
      )
      .position;

  /// Opens a question whose right answer is the first of [options] and stands at [place].
  Future<FakePhoneVoice> open(
    WidgetTester t,
    List<String> options, {
    int? place,
    double width = 393,
    double height = 852,
    double scale = 1,
    Direction direction = Direction.recognize,
    String learning = 'xx',
    String word = 'mirelo0',
    bool isHeard = true,
  }) async {
    final isRecall = direction == Direction.recall;
    final store = newStore()..setUpLanguages(learning: learning, hints: ['yy']);
    store.createLesson('Lesson 1', [
      for (final (i, option) in options.indexed)
        ItemInput(
          isRecall ? option : (i == 0 ? word : 'mirelo$i'),
          translations: {'yy': isRecall ? 'mirelo$i' : option},
        ),
    ]);
    for (final card in store.today(canSpeak: true).cards) {
      if (card.direction != direction ||
          (isRecall ? card.item.term : card.item.translations['yy']) !=
              options.first) {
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
    // The order is random.
    while (place != null &&
        options
                .where(
                  (option) =>
                      t.getTopLeft(row(option)).dy <
                      t.getTopLeft(row(options.first)).dy,
                )
                .length !=
            place) {
      await tapOn(t, find.bySemanticsLabel('End session'));
      await tapOn(t, find.widgetWithText(AppButton, 'Review'));
    }
    if (direction == Direction.listen && isHeard) {
      await voice.finished('spoken');
    }
    return voice;
  }

  /// The rows as they stand on the page, wherever it is scrolled.
  List<Rect> rows(WidgetTester t, List<String> options) => [
    for (final option in options)
      t.getRect(row(option)).shift(Offset(0, page(t).pixels)),
  ];

  const usual = ['путешественник', 'река', 'дом', 'лес у дороги'];
  final long = [longPhrase, longWord, 'река', 'дом'];

  for (final (width, height) in [
    (393.0, 852.0),
    (375.0, 667.0),
    (320.0, 693.0),
    (320.0, 568.0),
  ]) {
    for (final scale in [1.0, 1.35, 3.1]) {
      for (final options in [usual, long]) {
        for (final (place, direction) in [
          (1, Direction.recognize),
          (3, Direction.recognize),
          (3, Direction.listen),
        ]) {
          final name =
              '${direction.name}, '
              '$width x $height, x$scale, ${options == long ? 'long, ' : ''}'
              'the right one is ${place + 1}';
          testWidgets('$name: nothing moves', (t) async {
            for (final answer in [null, options[0], options[1]]) {
              await open(
                t,
                options,
                place: place,
                width: width,
                height: height,
                scale: scale,
                direction: direction,
              );
              final before = rows(t, options);
              await tapOn(t, text(answer ?? 'I don’t know'));
              for (final (i, row) in rows(t, options).indexed) {
                expect(row, rectMoreOrLessEquals(before[i], epsilon: .01));
              }

              final bar = t.view.padding.top + Sizes.navBar;
              final button = t.getRect(next);
              final right = t.getRect(tag('Correct answer'));
              // A rounding error is not a cut.
              expect(right.top, greaterThan(bar + Space.s8 - .01));
              expect(right.bottom, lessThan(button.top));
              expect(
                tag('Your answer'),
                answer == options[1] ? findsOneWidget : findsNothing,
              );
              final title = text(
                answer == null
                    ? 'Here it is'
                    : answer == options[0]
                    ? 'Correct!'
                    : 'Incorrect',
              );
              if (width == 393 && scale == 1 && options == usual) {
                final asker = find.descendant(
                  of: session,
                  matching: find.byType(Blot),
                );
                expect(
                  t.getRect(asker.first).top,
                  greaterThan(bar - .01),
                  reason: 'the question is whole',
                );
                expect(t.getRect(title).bottom, lessThan(button.top));
              }

              // The answer can be read to the end.
              page(t).jumpTo(page(t).maxScrollExtent);
              await t.pump();
              expect(
                t.getRect(text(options.first).last).bottom,
                lessThan(t.getRect(next).top),
              );
              await t.pumpWidget(const SizedBox());
            }
          });
        }
      }
    }
  }

  for (final (width, scale) in [(393.0, 1.0), (320.0, 1.0), (320.0, 3.1)]) {
    for (final word in [longPhrase, longWord]) {
      testWidgets('$width, x$scale: a heard "$word" moves nothing', (t) async {
        for (final answer in [usual[0], usual[1], 'I don’t know']) {
          await open(
            t,
            usual,
            width: width,
            scale: scale,
            direction: Direction.listen,
            word: word,
          );
          expect(text(word), findsNothing, reason: 'it is a secret');
          final before = rows(t, usual);
          await tapOn(t, text(answer));
          for (final (i, row) in rows(t, usual).indexed) {
            expect(row, rectMoreOrLessEquals(before[i], epsilon: .01));
          }
          await t.pumpWidget(const SizedBox());
        }
      });
    }
  }

  testWidgets('a postponed card keeps the rows in place', (t) async {
    final voice = await open(
      t,
      usual,
      direction: Direction.listen,
      isHeard: false,
    );
    final before = rows(t, usual);
    await voice.finished('failed');
    await t.pumpAndSettle();
    expect(text('Next'), findsOneWidget);
    expect(rows(t, usual), before);
    expect(tag('Correct answer'), findsNothing);
  });

  testWidgets('one element for a screen reader: the word, then the mark', (
    t,
  ) async {
    final semantics = t.ensureSemantics();
    for (final (answer, labels) in [
      (usual[0], ['${usual[0]}\nCorrect answer']),
      (usual[1], ['${usual[0]}\nCorrect answer', '${usual[1]}\nYour answer']),
      ('I don’t know', ['${usual[0]}\nCorrect answer']),
    ]) {
      await open(t, usual);
      await tapOn(t, text(answer));
      final order = readingOrder(t);
      for (final label in labels) {
        expect(order.where((other) => other == label), hasLength(1));
      }
      expect(
        order.where((label) => label.contains(RegExp('answer'))),
        hasLength(labels.length),
      );
      // The words are not seen beside the tick of an answer that was right.
      expect(
        text('Correct answer'),
        answer == usual[0] ? findsNothing : findsOneWidget,
      );
      await t.pumpWidget(const SizedBox());
    }
    semantics.dispose();
  });

  testWidgets('the tag stands by the language of the app, not of the word', (
    t,
  ) async {
    await open(
      t,
      ['محطة القطار المركزية في المدينة', 'نافذة', 'ضيف', 'مظلة'],
      direction: Direction.recall,
      learning: 'zz-Aaaa',
    );
    await tapOn(t, text('نافذة'));
    for (final label in ['Correct answer', 'Your answer']) {
      expect(t.getTopLeft(tag(label)).dx, Space.s16 + Space.s20);
    }
  });

  testWidgets('words that do not fit are only read aloud', (t) async {
    await open(t, usual, width: 200, scale: 3.1);
    await tapOn(t, text('I don’t know'));
    expect(tag('Correct answer'), findsOneWidget);
    expect(text('Correct answer'), findsNothing);
    expect(t.takeException(), isNull);
  });

  group('the mark', () {
    final mark = find.descendant(
      of: tag('Correct answer'),
      matching: find.byType(CustomPaint),
    );
    double drawn(WidgetTester t) {
      var length = 0.0;
      expect(
        t.renderObject(mark),
        paints..something((method, arguments) {
          if (method != #drawPath) return false;
          length = (arguments.first as Path).computeMetrics().fold(
            0,
            (sum, line) => sum + line.length,
          );
          return true;
        }),
      );
      return length;
    }

    testWidgets('is drawn once', (t) async {
      await open(t, usual);
      reduceMotion(t, false);
      await t.pump();
      await t.tap(text('I don’t know'));
      await t.pump();
      await t.pump();
      await t.pump(const Duration(milliseconds: 100));
      final part = drawn(t);
      await t.pump(const Duration(milliseconds: 300));
      final whole = drawn(t);
      expect(part, inExclusiveRange(0, whole));
      // The page is built again.
      t.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
      await t.pump();
      expect(drawn(t), whole);
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('is there at once with reduced motion', (t) async {
      await open(t, usual);
      await t.tap(text('I don’t know'));
      await t.pump();
      final first = drawn(t);
      await t.pumpAndSettle();
      expect(first, greaterThan(19));
      expect(drawn(t), first);
    });
  });
}
