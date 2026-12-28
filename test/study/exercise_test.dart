import 'package:flutter_test/flutter_test.dart';
import 'package:openpagelex/data/models.dart';
import 'package:openpagelex/study/exercise.dart';

void main() {
  Item item(int id, Map<String, String> translations) =>
      Item('w$id', id: id, translations: translations, note: '');

  final items = [
    item(1, {'yy': 'one', 'zz': 'uno'}),
    item(2, {'zz': 'due'}),
    item(3, {}),
  ];

  for (final (exercise, direction, ids) in [
    (Exercise.spelling, Direction.recall, [1]),
    (Exercise.dictation, Direction.listen, [1, 2, 3]),
  ]) {
    test('the words of ${exercise.name}', () {
      final cards = exerciseCards(exercise, items, mainLanguage: 'yy');
      expect([for (final card in cards) card.item.id], ids);
      for (final card in cards) {
        expect(card.direction, direction);
        expect(card.language, 'yy');
        expect(card.isTyped, isTrue);
      }
    });
  }

  group('the mark', () {
    for (final (name, answers, mark) in [
      ('no answers', <(int, bool)>[], ExerciseMark.notAsked),
      ('right', [(1, true)], ExerciseMark.correct),
      ('a mistake', [(1, false)], ExerciseMark.needsWork),
      (
        'right on the same day',
        [(1, false), (1, true)],
        ExerciseMark.needsWork,
      ),
      ('right on a later day', [(1, false), (2, true)], ExerciseMark.correct),
      (
        'right on the same day, then on a later one',
        [(1, false), (1, true), (3, true)],
        ExerciseMark.correct,
      ),
      (
        'a new mistake starts the count again',
        [(1, false), (2, false), (2, true)],
        ExerciseMark.needsWork,
      ),
      (
        'a mistake after it was corrected',
        [(1, false), (2, true), (2, false)],
        ExerciseMark.needsWork,
      ),
      (
        'the clock was moved back',
        [(2, false), (1, true)],
        ExerciseMark.needsWork,
      ),
    ]) {
      test(name, () {
        expect(
          exerciseMark([
            for (final (at, (day, correct)) in answers.indexed)
              (day: day, at: at, correct: correct),
          ]),
          mark,
        );
      });
    }
  });

  group('the portion', () {
    const today = 10;
    List<StudyCard> cards(int count) => exerciseCards(Exercise.spelling, [
      for (var id = 0; id < count; id++) item(id, {'yy': 'one'}),
    ], mainLanguage: 'yy');

    ExerciseAnswer on(int day, bool correct, {int at = 0}) =>
        (day: day, at: day * 1000 + at, correct: correct);

    /// The ids of the words and whether they are a repeat.
    List<Object> portion(
      int count, [
      Map<int, List<ExerciseAnswer>> answers = const {},
    ]) {
      final portion = exercisePortion(cards(count), answers, today: today);
      return [
        [for (final c in portion.cards) c.item.id],
        portion.isRepeat,
      ];
    }

    List<int> range(int from, int to) => [for (var i = from; i < to; i++) i];

    for (final (count, size) in [
      (0, 0),
      (4, 4),
      (5, 5),
      (10, 10),
      (14, 14),
      (15, 10),
      (120, 10),
    ]) {
      test('of $count new words', () {
        expect(portion(count), [range(0, size), false]);
      });

      test('of $count words when all were right today', () {
        // The last words of the lesson were asked first.
        final answers = {
          for (var id = 0; id < count; id++)
            id: [on(today, true, at: count - id)],
        };
        expect(portion(count, answers), [
          range(count - size, count).reversed,
          count > 0,
        ]);
      });
    }

    test('has up to 5 words that need work, asked longest ago', () {
      // Word 6 was asked last: its first answer is the oldest, but the last one counts.
      final answers = {
        for (var id = 0; id < 7; id++) id: [on(9 - id, false)],
      };
      answers[6]!.add(on(9, false, at: 1));
      expect(portion(30, answers), [
        [5, 4, 3, 2, 1, 7, 8, 9, 10, 11],
        false,
      ]);
    });

    test('takes more of them when there are few new words', () {
      final answers = {
        for (var id = 0; id < 13; id++) id: [on(1, false, at: id)],
      };
      expect(portion(15, answers), [
        [0, 1, 2, 3, 4, 13, 14, 5, 6, 7],
        false,
      ]);
    });

    test('has no words that are done', () {
      expect(
        portion(5, {
          0: [on(1, true)],
          1: [on(1, false), on(2, true)],
          // Still needs work, but not today.
          2: [on(today, false), on(today, true, at: 1)],
          // A right answer on an earlier day does not hold it back.
          3: [on(9, false), on(9, true, at: 1)],
        }),
        [
          [3, 4],
          false,
        ],
      );
    });

    test('has a word again after a new mistake on the same day', () {
      expect(
        portion(2, {
          0: [on(today, true), on(today, false, at: 1)],
          1: [on(today, true)],
        }),
        [
          [0],
          false,
        ],
      );
    });

    test('repeats words that need work but were right today', () {
      expect(
        portion(2, {
          0: [on(today, false), on(today, true, at: 2)],
          1: [on(1, true)],
        }),
        [
          [1, 0],
          true,
        ],
      );
    });

    test('has only the words that suit the exercise', () {
      final cards = exerciseCards(Exercise.spelling, items, mainLanguage: 'yy');
      final (cards: asked, :isRepeat) = exercisePortion(
        cards,
        const {},
        today: today,
      );
      expect([for (final card in asked) card.item.id], [1]);
      expect(isRepeat, isFalse);
      expect(
        exercisePortion(
          exerciseCards(Exercise.spelling, items, mainLanguage: 'qq'),
          const {},
          today: today,
        ),
        isA<({List<StudyCard> cards, bool isRepeat})>()
            .having((portion) => portion.cards, 'cards', isEmpty)
            .having((portion) => portion.isRepeat, 'isRepeat', isFalse),
      );
    });
  });
}
