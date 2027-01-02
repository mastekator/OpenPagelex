import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:openpagelex/data/models.dart';
import 'package:openpagelex/study/exercise.dart';
import 'package:openpagelex/study/review_queue.dart';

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

  group('a mistake', () {
    /// Answers after the first one in the review, which never counts.
    Map<AnswerPlace, OpenMistake> after(
      List<(AnswerPlace, int, bool)> answers, {
      bool isMet = true,
    }) => openMistakes([
      if (isMet) (AnswerPlace.recognize, (day: 0, at: -1, correct: true)),
      for (final (at, (place, day, correct)) in answers.indexed)
        (place, (day: day, at: at, correct: correct)),
    ]);

    const closedBy = {
      AnswerPlace.recognize: {AnswerPlace.recognize, AnswerPlace.spelling},
      AnswerPlace.recall: {AnswerPlace.recall, AnswerPlace.spelling},
      AnswerPlace.listen: {AnswerPlace.listen, AnswerPlace.dictation},
      AnswerPlace.spelling: {AnswerPlace.spelling},
      AnswerPlace.dictation: {AnswerPlace.dictation},
    };
    for (final wrong in AnswerPlace.values) {
      for (final right in AnswerPlace.values) {
        final counts = closedBy[wrong]!.contains(right);
        test('in ${wrong.name} is ${counts ? '' : 'not '}made up for by '
            '${right.name}', () {
          expect(after([(wrong, 1, false), (right, 2, true)]), {
            if (!counts) wrong: (count: 1, day: 1, at: 0, rightOn: null),
          });
          // Too early on the same day.
          expect(after([(wrong, 1, false), (right, 1, true)]), {
            wrong: (count: 1, day: 1, at: 0, rightOn: counts ? 1 : null),
          });
        });
      }
    }

    test('starts the count of days again', () {
      const place = AnswerPlace.recall;
      expect(
        after([
          (place, 1, false),
          (place, 1, true),
          (place, 2, false),
          (place, 2, true),
        ]),
        {place: (count: 2, day: 2, at: 2, rightOn: 2)},
      );
      // The right answer was before the mistake.
      expect(after([(place, 1, true), (place, 1, false)]), {
        place: (count: 1, day: 1, at: 1, rightOn: null),
      });
    });

    test('is counted from zero once the older ones are made up for', () {
      const place = AnswerPlace.dictation;
      expect(
        after([
          (place, 1, false),
          (place, 1, false),
          (place, 2, true),
          (place, 2, false),
        ]),
        {place: (count: 1, day: 2, at: 3, rightOn: null)},
      );
    });

    test('in one place does not hide another', () {
      expect(
        after([
          (AnswerPlace.recall, 1, false),
          (AnswerPlace.listen, 1, false),
          (AnswerPlace.spelling, 2, true),
        ]).keys,
        [AnswerPlace.listen],
      );
    });

    group('in the first answer of the review', () {
      test('does not count, the second one does', () {
        const first = (AnswerPlace.recognize, 1, false);
        expect(after([first], isMet: false), isEmpty);
        expect(after([first, first], isMet: false), {
          AnswerPlace.recognize: (count: 1, day: 1, at: 1, rightOn: null),
        });
      });

      test('is about the word, not about a direction', () {
        expect(
          after([
            (AnswerPlace.recognize, 1, true),
            (AnswerPlace.listen, 1, false),
          ], isMet: false).keys,
          [AnswerPlace.listen],
        );
      });

      test('does not depend on exercises before it', () {
        expect(
          after([
            (AnswerPlace.spelling, 1, false),
            (AnswerPlace.recall, 1, false),
          ], isMet: false).keys,
          [AnswerPlace.spelling],
        );
      });
    });
  });

  group('words to fix', () {
    const today = 10;

    PlacedAnswer wrong(AnswerPlace place, int at, {int day = 9}) =>
        (place, (day: day, at: at, correct: false));
    PlacedAnswer right(AnswerPlace place, int at) =>
        (place, (day: today, at: at, correct: true));

    ({List<String> cards, int wordCount, Map<int, FixWait> waits}) portion(
      Map<int, List<PlacedAnswer>> answers, {
      List<Item>? of,
      bool canSpeak = true,
    }) {
      final portion = fixPortion(
        wordsToFix(
          of ??
              [
                for (final id in answers.keys) item(id, {'yy': 'one'}),
              ],
          answers,
        ),
        mainLanguage: 'yy',
        canSpeak: canSpeak,
        today: today,
      );
      return (
        cards: [
          for (final card in portion.cards)
            '${card.item.id} ${card.direction.name}',
        ],
        wordCount: portion.wordCount,
        waits: portion.waits,
      );
    }

    test('go from more mistakes to fewer, then from the latest one', () {
      const spelling = AnswerPlace.spelling, dictation = AnswerPlace.dictation;
      final words = wordsToFix(
        [for (var id = 1; id <= 5; id++) item(id, {})],
        {
          1: [wrong(spelling, 1)],
          2: [wrong(spelling, 2)],
          // Two places count together.
          3: [wrong(spelling, 0), wrong(dictation, 1)],
          4: [
            // Made up for: these do not count any more.
            wrong(spelling, 3, day: 7),
            wrong(spelling, 4, day: 7),
            (spelling, (day: 8, at: 5, correct: true)),
            wrong(dictation, 6),
          ],
        },
      );
      expect([for (final word in words) word.item.id], [3, 4, 2, 1]);
    });

    for (final (place, asked) in [
      (AnswerPlace.recognize, 'recall'),
      (AnswerPlace.recall, 'recall'),
      (AnswerPlace.spelling, 'recall'),
      (AnswerPlace.listen, 'listen'),
      (AnswerPlace.dictation, 'listen'),
    ]) {
      test('a mistake in ${place.name} is asked by $asked', () {
        final answers = {
          1: [right(AnswerPlace.recognize, 0), wrong(place, 1)],
        };
        expect(portion(answers).cards, ['1 $asked']);
      });
    }

    for (final (count, size) in [
      (0, 0),
      (10, 10),
      (14, 14),
      (15, 10),
      (26, 10),
    ]) {
      test('a portion of $count words has $size, asked longest ago', () {
        final (:cards, :wordCount, :waits) = portion({
          for (var id = 0; id < count; id++)
            id: [
              wrong(AnswerPlace.spelling, 100 - id),
              wrong(AnswerPlace.dictation, 200 - id),
            ],
        });
        expect(wordCount, size);
        expect(cards, [
          for (var id = count - 1; id >= count - size; id--) ...[
            '$id recall',
            '$id listen',
          ],
        ]);
        expect(waits, isEmpty);
      });
    }

    test('two questions about a word are far apart', () {
      final portion = fixPortion(
        wordsToFix(
          [
            for (var id = 0; id < 5; id++) item(id, {'yy': 'one'}),
          ],
          {
            for (var id = 0; id < 5; id++)
              id: [
                wrong(AnswerPlace.spelling, id),
                wrong(AnswerPlace.dictation, id),
              ],
          },
        ),
        mainLanguage: 'yy',
        canSpeak: true,
        today: today,
      );
      for (var seed = 0; seed < 50; seed++) {
        final queue = ReviewQueue(portion.cards, Random(seed));
        final shown = <int>[];
        while (queue.current != null) {
          shown.add(queue.current!.item.id);
          queue.next(null);
        }
        expect(shown, hasLength(10));
        // Five words take turns.
        for (var i = 5; i < shown.length; i++) {
          expect(shown.sublist(i - 4, i), isNot(contains(shown[i])));
        }
      }
    });

    final both = {
      1: [wrong(AnswerPlace.spelling, 1), wrong(AnswerPlace.dictation, 2)],
    };

    test('without a voice are asked by the translation or wait', () {
      final result = portion({
        ...both,
        2: [wrong(AnswerPlace.dictation, 3)],
      }, canSpeak: false);
      expect(result.cards, ['1 recall']);
      expect(result.waits, {2: FixWait.voice});
    });

    test('without a translation are asked by ear or wait', () {
      final result = portion(
        {
          ...both,
          2: [wrong(AnswerPlace.spelling, 3)],
        },
        of: [
          item(1, {'zz': 'uno'}),
          item(2, {}),
        ],
      );
      expect(result.cards, ['1 listen']);
      expect(result.waits, {2: FixWait.translation});
    });

    test('with neither wait for the voice', () {
      final result = portion(both, of: [item(1, {})], canSpeak: false);
      expect([result.cards, result.wordCount], [isEmpty, 0]);
      expect(result.waits, {1: FixWait.voice});
    });

    test('are not asked again after a right answer today', () {
      final result = portion({
        1: [
          wrong(AnswerPlace.spelling, 1, day: today),
          right(AnswerPlace.spelling, 2),
        ],
      });
      expect([result.cards, result.wordCount], [isEmpty, 0]);
      expect(result.waits, {1: FixWait.anotherDay});
    });

    test('are asked again when they were right on an earlier day only', () {
      final result = portion({
        1: [
          wrong(AnswerPlace.spelling, 1),
          (AnswerPlace.spelling, (day: 9, at: 2, correct: true)),
        ],
      });
      expect(result.cards, ['1 recall']);
    });

    test('are asked only where they were not right today', () {
      final half = {
        1: [
          wrong(AnswerPlace.spelling, 1, day: today),
          wrong(AnswerPlace.dictation, 2, day: today),
          right(AnswerPlace.spelling, 3),
        ],
      };
      expect(portion(half).cards, ['1 listen']);
      final silent = portion(half, canSpeak: false);
      expect(
        [silent.cards, silent.waits],
        [
          isEmpty,
          {1: FixWait.voice},
        ],
      );
    });

    test('are asked while one of the places of a question was not right', () {
      final result = portion({
        1: [
          right(AnswerPlace.recognize, 0),
          wrong(AnswerPlace.recall, 1, day: today),
          wrong(AnswerPlace.spelling, 2, day: today),
          right(AnswerPlace.recall, 3),
        ],
      });
      expect(result.cards, ['1 recall']);
    });
  });

  test('every word is in one group, those right today are apart', () {
    final cards = exerciseCards(Exercise.dictation, [
      for (var i = 1; i <= 6; i++) item(i, {}),
    ], mainLanguage: 'yy');
    ExerciseAnswer answer(int day, {required bool correct}) =>
        (day: day, at: day * 100 + (correct ? 1 : 0), correct: correct);
    final wrong = answer(4, correct: false);
    final progress = ExerciseProgress(cards, {
      2: [wrong],
      3: [wrong, answer(4, correct: true)],
      4: [answer(5, correct: false), answer(5, correct: true)],
      5: [wrong, answer(5, correct: true)],
      6: [answer(5, correct: true), answer(5, correct: false)],
    }, today: 5);
    List<int> ids(List<Item> items) => [for (final item in items) item.id];
    expect(ids(progress.notAsked), [1]);
    // Right on an earlier day only after a mistake of the same day: still to ask today.
    expect(ids(progress.toFix), [2, 3, 6]);
    expect(ids(progress.waiting), [4]);
    expect(ids(progress.correct), [5]);
    expect(progress.portion.isRepeat, isFalse);
    expect(progress.portion.cards, hasLength(4));
  });
}
