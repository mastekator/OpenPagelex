import 'package:flutter_test/flutter_test.dart';
import 'package:openpagelex/data/models.dart';
import 'package:openpagelex/study/sentence_question.dart';

// All words are made up.
void main() {
  const today = 100;

  /// The number of the sentence, or null for a question without one.
  int? pick(
    List<String> sentences, {
    int streak = 0,
    int languages = 2,
    Direction direction = Direction.recognize,
    bool lapsed = false,
    int? lastOn,
    List<String> terms = const ['aba'],
    List<String> names = const [],
  }) => pickSentence(
    [for (final body in sentences) (body: body, names: names)],
    terms: terms,
    word: 0,
    direction: direction,
    progress: Progress(streak: streak, lapsed: lapsed, lastOn: lastOn),
    languages: languages,
    today: today,
  )?.index;

  List<int?> picks(Direction direction, {int count = 3, int languages = 2}) => [
    for (var streak = 0; streak < 8 * count * languages; streak++)
      pick(
        List.filled(count, 'Aba.'),
        streak: streak,
        languages: languages,
        direction: direction,
      ),
  ];

  test('three sentences by right answers in a row', () {
    expect(picks(Direction.recognize).take(8), [
      0, 1, null, null, 2, 0, null, null, //
    ]);
    expect(picks(Direction.recall).take(8), [
      1, null, 2, null, 0, null, 1, null, //
    ]);
  });

  test('a sentence comes back only after all others', () {
    for (var languages = 1; languages <= 4; languages++) {
      for (var count = 1; count <= 6; count++) {
        final starts = <int?>{};
        for (final direction in [Direction.recognize, Direction.recall]) {
          final asked = picks(
            direction,
            count: count,
            languages: languages,
          ).nonNulls.toList();
          starts.add(asked.first);
          for (var i = 0; i + count <= asked.length; i++) {
            expect(
              asked.skip(i).take(count).toSet(),
              hasLength(count),
              reason: '$direction, $languages languages, $count sentences',
            );
          }
        }
        expect(starts, hasLength(count == 1 ? 1 : 2));
      }
    }
  });

  test('no sentence on the day of a mistake', () {
    expect(pick(['Aba.'], lapsed: true, lastOn: today), isNull);
    expect(pick(['Aba.'], lapsed: true, lastOn: today - 1), 0);
    expect(pick(['Aba.'], lastOn: today), 0);
  });

  test('no sentence for a heard word', () {
    for (var streak = 0; streak < 8; streak++) {
      expect(
        pick(['Aba.'], streak: streak, direction: Direction.listen),
        isNull,
      );
    }
  });

  test('no sentence if none is suitable', () {
    expect(pick([]), isNull);
    expect(pick(['Ebe.', 'Abanor.']), isNull);
    // Those that are not suitable do not count.
    expect(pick(['Ebe.', 'Aba.', 'Ebe.', 'Aba nor.'], streak: 1), 3);
  });

  test('the word is also inside a longer expression: "Recall" has no such '
      'sentence, it would be seen there', () {
    const terms = ['aba', 'aba nor'];
    for (final (sentence, isForRecall) in [
      ('Aba nor, aba.', false),
      ('Aba, ABA NOR.', false),
      ('Aba, aba.', true),
      // Another word.
      ('Aba, abanor.', true),
    ]) {
      expect(pick([sentence], terms: terms), 0);
      expect(
        pick([sentence], terms: terms, direction: Direction.recall),
        isForRecall ? 0 : isNull,
        reason: sentence,
      );
    }
    expect(
      pick(
        ['Aba nor, aba.', 'Ebe aba.'],
        terms: terms,
        direction: Direction.recall,
      ),
      1,
    );
  });

  test(
    'a name spelled like the word is not its place, and "Recall" has no such '
    'sentence',
    () {
      for (final (sentence, forRecognize, forRecall) in [
        ('Aba, nor.', isNull, isNull),
        ('Aba, aba nor.', 0, isNull),
        ('Nor aba.', 0, 0),
      ]) {
        for (final (direction, expected) in [
          (Direction.recognize, forRecognize),
          (Direction.recall, forRecall),
        ]) {
          expect(
            pick([sentence], names: ['Aba', 'Ebe'], direction: direction),
            expected,
            reason: '$sentence ${direction.name}',
          );
        }
      }
    },
  );

  test('the longest sentence', () {
    String filled(String char, int count) => 'aba ${char * count}';
    expect(pick([filled('o', 86)]), 0);
    expect(pick([filled('o', 87)]), isNull);
    // One visible character of several code units.
    expect(pick([filled('e\u0301', 86)]), 0);
    // Not wide.
    expect(pick([filled('…', 86)]), 0);
    for (final char in ['水', 'か', 'カ', 'ー', '한', '。', '「', '！']) {
      expect(pick([filled(char, 43)]), 0, reason: char);
      expect(pick([filled(char, 44)]), isNull, reason: char);
    }
    expect(pick(['水' * 45], terms: ['水']), 0);
    expect(pick(['水' * 46], terms: ['水']), isNull);
  });

  test('all places of the word, but not inside a longer expression', () {
    final picked = pickSentence(
      [(body: 'Aba nor, aba «ABA».', names: const [])],
      terms: ['aba', 'aba nor'],
      word: 0,
      direction: Direction.recognize,
      progress: const Progress(),
      languages: 1,
      today: today,
    )!;
    expect(picked.places, [(start: 9, length: 3), (start: 14, length: 3)]);
    expect(pick(['Aba nor.'], terms: ['aba', 'aba nor']), isNull);
  });
}
