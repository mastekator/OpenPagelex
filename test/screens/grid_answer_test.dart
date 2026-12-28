import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openpagelex/data/models.dart';
import 'package:openpagelex/screens/review.dart';
import 'package:openpagelex/theme/theme.dart';
import 'package:openpagelex/widgets/app_button.dart';

import '../helpers.dart';

/// Options in two columns. Apart from the other tests of the review: a loaded font stays until the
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
  Finder text(String text) => find.descendant(
    of: session,
    matching: find.text(text, skipOffstage: false),
  );
  Finder cell(String option) => find
      .ancestor(of: text(option).first, matching: find.byType(Container))
      .first;

  /// Where [finder] stands on the page, wherever it is scrolled.
  Rect rect(WidgetTester t, Finder finder) => t
      .getRect(finder)
      .shift(
        Offset(
          0,
          t
              .state<ScrollableState>(
                find
                    .descendant(of: session, matching: find.byType(Scrollable))
                    .first,
              )
              .position
              .pixels,
        ),
      );

  /// Opens a question whose right answer is the first of [options] and stands at [place].
  Future<void> open(
    WidgetTester t,
    List<String> options, {
    int? place,
    String interface = 'en',
    double width = 393,
    double scale = 1,
  }) async {
    final store = readyStore()
      ..setSetting(Setting.interfaceLanguage, interface)
      ..createLesson('Lesson 1', [
        for (final (i, option) in options.indexed)
          ItemInput('mirelo$i', translations: {'yy': option}),
      ]);
    for (final card in store.today(canSpeak: true).cards) {
      if (card.direction != Direction.recognize ||
          card.item.term != 'mirelo0') {
        store.answer(card, correct: true, canSpeak: true);
      }
    }
    await pumpApp(t, store: store, width: width, textScale: scale);
    final isRussian = interface == 'ru';
    final review = find.widgetWithText(
      AppButton,
      isRussian ? 'Повторять' : 'Review',
    );
    await tapOn(t, review);
    int placeOf(String option) {
      final Offset(:dx, :dy) = t.getTopLeft(cell(option));
      return options.where((other) {
        final at = t.getTopLeft(cell(other));
        return at.dy < dy || at.dy == dy && at.dx < dx;
      }).length;
    }

    // The order is random.
    while (place != null && placeOf(options.first) != place) {
      await tapOn(
        t,
        find.bySemanticsLabel(isRussian ? 'Закончить' : 'End session'),
      );
      await tapOn(t, review);
    }
    expect({
      for (final option in options) t.getTopLeft(cell(option)).dx,
    }, hasLength(2));
  }

  const short = ['река', 'дом', 'лес', 'поле'];
  const long = [
    'тот, кто живёт у моря',
    'тот, кто ждёт у реки',
    'тот, кто спит у дома',
    'тот, кто поёт в лесу',
  ];

  for (final (width, scale) in [
    (393.0, 1.0),
    (393.0, 1.2),
    (375.0, 1.2),
    (320.0, 1.0),
  ]) {
    for (final (interface, dontKnow, right, yours) in [
      ('en', 'I don’t know', 'Correct answer', 'Your answer'),
      ('ru', 'Не знаю', 'Верный ответ', 'Ваш ответ'),
    ]) {
      for (final (name, options, places) in [
        ('a long right one', [long.first, ...short.skip(1)], [0, 1, 2, 3]),
        ('a long wrong one', [short.first, long[1], ...short.skip(2)], [0, 3]),
        ('four long', long, [0, 3]),
        ('four short', short, [0, 3]),
      ]) {
        for (final place in places) {
          testWidgets('$width, x$scale, $interface, $name, the right one is '
              '${place + 1}: nothing moves', (t) async {
            for (final answer in [options[0], options[1], null]) {
              await open(
                t,
                options,
                place: place,
                interface: interface,
                width: width,
                scale: scale,
              );
              final cells = [for (final o in options) rect(t, cell(o))];
              final words = [for (final o in options) rect(t, text(o).first)];
              await tapOn(t, text(answer ?? dontKnow));

              final marked = {options[0], ?answer};
              for (final (i, option) in options.indexed) {
                expect(
                  rect(t, cell(option)),
                  rectMoreOrLessEquals(cells[i], epsilon: .01),
                  reason: '"$option" after $answer',
                );
                if (!marked.contains(option)) {
                  expect(
                    rect(t, text(option).first),
                    rectMoreOrLessEquals(words[i], epsilon: .01),
                    reason: 'the text "$option" after $answer',
                  );
                }
              }
              for (final (mark, option, isSeen) in [
                (right, options[0], answer != options[0]),
                (yours, options[1], answer == options[1]),
              ]) {
                final label = find.descendant(
                  of: cell(option),
                  matching: find.text(mark),
                );
                expect(label, isSeen ? findsOneWidget : findsNothing);
                if (!isSeen) continue;
                final at = rect(t, label);
                expect(
                  rect(t, cell(option)).expandToInclude(at),
                  cells[options.indexOf(option)],
                );
                expect(
                  at.top,
                  greaterThanOrEqualTo(
                    rect(t, text(option).first).bottom - .01,
                  ),
                );
                expect(
                  t.renderObject<RenderParagraph>(label).didExceedMaxLines,
                  isFalse,
                );
              }
              expect(t.takeException(), isNull);
              await t.pumpWidget(const SizedBox());
            }
          });
        }
      }
    }
  }

  testWidgets('a short word has the usual cell and stands in its middle', (
    t,
  ) async {
    await open(t, short);
    for (final option in short) {
      final Rect(:top, :height) = t.getRect(cell(option));
      expect(height, Sizes.option);
      // Inside the border, which is thicker below.
      expect(
        t.getRect(text(option).first).center.dy - top,
        closeTo((2 + height - 6) / 2, .5),
      );
    }
  });
}
