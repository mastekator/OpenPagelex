import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openpagelex/data/models.dart';
import 'package:openpagelex/screens/check.dart';
import 'package:openpagelex/screens/exercise_words.dart';
import 'package:openpagelex/screens/lesson.dart';
import 'package:openpagelex/study/exercise.dart';
import 'package:openpagelex/theme/theme.dart';
import 'package:openpagelex/widgets/language_text.dart';

import '../helpers.dart';

/// Words of the user and their translations in the lists of words. Apart from the other tests of
/// these screens: a loaded font stays until the file ends. All words are made up.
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

  /// Opens [list] with [words], each with the translation of the same number.
  Future<void> open(
    WidgetTester t,
    String list,
    Map<String, String> words, {
    required double width,
    required double scale,
    bool isBold = false,
  }) async {
    final store = readyStore();
    final items = [
      for (final MapEntry(:key, :value) in words.entries)
        ItemInput(key, translations: {'yy': value}),
    ];
    final Widget home;
    if (list == 'check') {
      final draft = store.createDraft();
      store.saveDraftWords(
        draft,
        WordsAnswer(
          title: 'Rain',
          isComplete: true,
          words: [
            for (final item in items)
              FoundWord(
                item.term,
                translations: item.translations,
                note: '',
                otherTranslations: const {},
                doubt: null,
              ),
          ],
        ),
      );
      home = CheckScreen(draft);
    } else {
      final lesson = store.createLesson('Rain', items);
      home = list == 'lesson'
          ? LessonScreen(lesson)
          : ExerciseWordsScreen(Exercise.spelling, lessonId: lesson);
    }
    reduceMotion(t, true);
    await pumpApp(
      t,
      home: home,
      store: store,
      width: width,
      // All rows are built.
      height: 9000,
      textScale: scale,
    );
    t.platformDispatcher.accessibilityFeaturesTestValue =
        FakeAccessibilityFeatures(reduceMotion: true, boldText: isBold);
    await t.pumpAndSettle();
  }

  RenderParagraph textOf(WidgetTester t, String text) =>
      t.renderObject<RenderParagraph>(
        find.descendant(
          of: find.descendant(
            of: find.byType(WordSummary),
            matching: find.byWidgetPredicate(
              (w) => w is LanguageText && w.text == text,
            ),
          ),
          matching: find.byType(RichText),
        ),
      );

  /// The part of the chosen size that is left.
  double partOf(RenderParagraph p, double scale) =>
      p.textScaler.scale(1) / scale;

  bool isWhole(RenderParagraph p) =>
      RegExp(r'\S+').allMatches(p.text.toPlainText()).every((word) {
        final boxes = p.getBoxesForSelection(
          TextSelection(baseOffset: word.start, extentOffset: word.end),
        );
        return {for (final box in boxes) box.top.round()}.length == 1;
      });

  for (final list in ['lesson', 'check', 'exercise']) {
    for (final width in [320.0, 375.0, 402.0]) {
      for (final isBold in [false, true]) {
        testWidgets('$list: words stay whole at 60 % of the size or more, '
            '$width pt, x3.12, bold: $isBold', (t) async {
          const words = {
            'kalimor': 'dolanuvi',
            'aba kalimor ebe': 'ibi dolanuvi obo',
            'aba': 'ebe',
          };
          await open(t, list, words, width: width, scale: 3.12, isBold: isBold);
          final parts = <double>[];
          for (final text in words.entries.expand((e) => [e.key, e.value])) {
            final p = textOf(t, text);
            expect(isWhole(p), isTrue, reason: text);
            parts.add(partOf(p, 3.12));
            expect(parts.last, inInclusiveRange(.6, 1), reason: text);
          }
          // The short ones have room.
          expect(parts.sublist(4), [1, 1]);
          if (width == 320) expect(parts.first, lessThan(1));
          expect(t.takeException(), isNull);
        });
      }

      testWidgets('$list: what does not fit at 60 % keeps its size and is seen '
          'whole, $width pt, x3.12', (t) async {
        final words = {
          longWord: '${longWord}k',
          longPhrase: '$longPhrase.',
          // One word of an expression is enough.
          'aba $longWord': 'ebe $longWord',
        };
        await open(t, list, words, width: width, scale: 3.12);
        for (final text in words.entries.expand((e) => [e.key, e.value])) {
          final p = textOf(t, text);
          expect(partOf(p, 3.12), 1, reason: text);
          expect(p.didExceedMaxLines, isFalse, reason: text);
          expect(p.size.width, lessThanOrEqualTo(p.constraints.maxWidth));
        }
        expect(t.takeException(), isNull);
      });

      testWidgets('$list: what fits looks as before, $width pt, x1', (t) async {
        final words = {
          'kalimor': 'dolanuvi',
          longPhrase: '$longPhrase.',
          longWord: '${longWord}k',
        };
        await open(t, list, words, width: width, scale: 1);
        for (final text in words.entries.expand((e) => [e.key, e.value])) {
          final p = textOf(t, text);
          if (text.contains(longWord)) {
            expect(
              p.textScaler.scale(p.text.style!.fontSize!),
              greaterThanOrEqualTo(AppText.minSize),
            );
          } else {
            expect(partOf(p, 1), 1, reason: text);
          }
        }
        expect(t.takeException(), isNull);
      });
    }
  }

  for (final (scale, share, word, translation) in [
    (1.0, .9, true, true),
    // The translation would be 10.2 pt, less than any text of the app.
    (1.0, .68, true, false),
    (1.0, .57, false, false),
    (3.12, .68, true, true),
    (3.12, .57, false, false),
  ]) {
    testWidgets('with $share of the room x$scale the word gets smaller: $word, '
        'the translation: $translation', (t) async {
      Future<void> show(double width) => pumpApp(
        t,
        width: 1000,
        textScale: scale,
        home: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: width,
            child: const WordSummary(
              ItemInput('kalimor', translations: {'yy': 'dolanuvi'}),
              style: AppText.wordM,
            ),
          ),
        ),
      );
      for (final (text, isSmaller) in [
        ('kalimor', word),
        ('dolanuvi', translation),
      ]) {
        await show(900);
        final p = textOf(t, text);
        final code = t.getSize(find.text('YY'));
        await show(900 - p.constraints.maxWidth + p.size.width * share);
        final part = partOf(textOf(t, text), scale);
        expect(
          part,
          isSmaller ? moreOrLessEquals(share, epsilon: .02) : 1,
          reason: text,
        );
        expect(isWhole(textOf(t, text)), isSmaller, reason: text);
        expect(t.getSize(find.text('YY')), code);
      }
      expect(t.takeException(), isNull);
    });
  }
}
