import 'dart:math';

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openpagelex/data/models.dart';
import 'package:openpagelex/ink/ink_body.dart';
import 'package:openpagelex/ink/ink_stage.dart';
import 'package:openpagelex/screens/review.dart';
import 'package:openpagelex/study/exercise.dart';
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
  final pink = find.descendant(
    of: session,
    matching: find.byWidgetPredicate(
      (widget) => widget is Blot && widget.who == Ink.pink,
    ),
  );

  /// The first is the word of the question, the answer below may repeat it.
  Finder text(String text) =>
      find.descendant(of: session, matching: find.text(text)).first;

  /// Asks about [word], which is a translation, or the word itself in [Direction.recognize].
  Future<void> open(
    WidgetTester t,
    String word, {
    required Direction direction,
    bool isTyped = false,
    required double width,
    required double scale,
  }) async {
    final store = readyStore();
    final isTerm = direction == Direction.recognize;
    final lesson = store.createLesson('Lesson 1', [
      ItemInput(
        isTerm ? word : 'mirelo',
        translations: {'yy': isTerm ? 'mirelo' : word},
      ),
      for (final other in ['aba', 'ebe', 'ibi'])
        ItemInput(other, translations: {'yy': other.toUpperCase()}),
    ]);
    final item = store.items(lesson).first;
    for (final card in store.today(canSpeak: true).cards) {
      if (card.direction != direction || card.item.id != item.id) {
        store.answer(card, correct: true, canSpeak: true);
      }
    }
    await pumpApp(
      t,
      store: store,
      home: isTyped
          ? ReviewScreen.exercise(
              Exercise.spelling,
              lessonId: lesson,
              cards: exerciseCards(Exercise.spelling, [
                item,
              ], mainLanguage: 'yy'),
            )
          : null,
      width: width,
      height: 852,
      textScale: scale,
    );
    if (!isTyped) await tapOn(t, find.widgetWithText(AppButton, 'Review'));
  }

  RenderParagraph paragraph(WidgetTester t, String word) =>
      t.renderObject<RenderParagraph>(text(word));

  double fontSize(WidgetTester t, String word) {
    final shown = paragraph(t, word);
    return shown.textScaler.scale(shown.text.style!.fontSize!);
  }

  int lines(WidgetTester t, String word) => {
    for (final box in paragraph(t, word).getBoxesForSelection(
      TextSelection(baseOffset: 0, extentOffset: word.length),
    ))
      box.top,
  }.length;

  for (final (name, word, direction, isTyped) in [
    ('typed', 'фонарик', Direction.recall, true),
    ('options', 'фонарик', Direction.recall, false),
    ('what it means', 'фонарик', Direction.recognize, false),
  ]) {
    for (final width in [320.0, 393.0]) {
      for (final scale in [2.0, 3.12]) {
        testWidgets('$name, $width, x$scale: a word is whole', (t) async {
          await open(
            t,
            word,
            direction: direction,
            isTyped: isTyped,
            width: width,
            scale: scale,
          );
          expect(lines(t, word), 1);
          final size = fontSize(t, word);
          expect(size, greaterThanOrEqualTo(AppText.wordXl.fontSize!));

          // The answer does not move it.
          final before = t.getRect(text(word)).shift(-t.getTopLeft(pink));
          await tapOn(t, text('I don’t know'));
          expect(fontSize(t, word), size);
          expect(t.getRect(text(word)).shift(-t.getTopLeft(pink)), before);
        });

        testWidgets('$name, $width, x$scale: 40 letters', (t) async {
          await open(
            t,
            longWord,
            direction: direction,
            isTyped: isTyped,
            width: width,
            scale: scale,
          );
          expect(lines(t, longWord), greaterThan(1));
          expect(
            fontSize(t, longWord),
            max(
              AppText.word(longWord).fontSize!,
              AppText.sub.fontSize! * scale,
            ),
          );
          expect(t.getRect(text(longWord)).right, lessThan(width - Space.s16));
        });
      }

      for (final word in [word, longWord]) {
        testWidgets('$name, $width, x1: $word keeps its size', (t) async {
          await open(
            t,
            word,
            direction: direction,
            isTyped: isTyped,
            width: width,
            scale: 1,
          );
          expect(fontSize(t, word), AppText.word(word).fontSize);
        });
      }
    }

    testWidgets('$name: a split word is not smaller than the hint', (t) async {
      const long = 'достопримечательность';
      await open(
        t,
        long,
        direction: direction,
        isTyped: isTyped,
        width: 320,
        scale: 3.12,
      );
      expect(lines(t, long), greaterThan(1));
      expect(fontSize(t, long), AppText.sub.fontSize! * 3.12);
      expect(t.getRect(text(long)).right, lessThan(320 - Space.s16));
    });
  }
}
