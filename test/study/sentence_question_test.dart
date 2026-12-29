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
        List.filled(count, 'Ebe aba.'),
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
    expect(pick(['Ebe aba.'], lapsed: true, lastOn: today), isNull);
    expect(pick(['Ebe aba.'], lapsed: true, lastOn: today - 1), 0);
    expect(pick(['Ebe aba.'], lastOn: today), 0);
  });

  test('no sentence for a heard word', () {
    for (var streak = 0; streak < 8; streak++) {
      expect(
        pick(['Ebe aba.'], streak: streak, direction: Direction.listen),
        isNull,
      );
    }
  });

  test('no sentence if none is suitable', () {
    expect(pick([]), isNull);
    expect(pick(['Ebe.', 'Abanor.']), isNull);
    // Those that are not suitable do not count.
    expect(pick(['Ebe.', 'Ebe aba.', 'Ebe.', 'Aba nor.'], streak: 1), 3);
  });

  test('the word is also inside a longer expression: "Recall" has no such '
      'sentence, it would be seen there', () {
    const terms = ['aba', 'aba nor'];
    for (final (sentence, isForRecall) in [
      ('Aba nor, aba.', false),
      ('Aba, ABA NOR.', false),
      ('Aba, aba ebe.', true),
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
    String filled(String char, int count) => 'aba e ${char * count}';
    expect(pick([filled('o', 84)]), 0);
    expect(pick([filled('o', 85)]), isNull);
    // One visible character of several code units.
    expect(pick([filled('e\u0301', 84)]), 0);
    // Not wide.
    expect(pick([filled('…', 84)]), 0);
    for (final char in ['水', 'か', 'カ', 'ー', '한', '。', '「', '！']) {
      expect(pick([filled(char, 42)]), 0, reason: char);
      expect(pick([filled(char, 43)]), isNull, reason: char);
    }
    expect(pick(['${'水' * 44}か'], terms: ['水']), 0);
    expect(pick(['${'水' * 44}かe'], terms: ['水']), isNull);
  });

  test('a sentence of nothing but the word is not suitable', () {
    for (final (sentence, term, isSuitable) in [
      ('Aba nor.', 'aba nor', false),
      ('«Aba  nor»…', 'aba nor', false),
      ('Aba nor! 🎉', 'aba nor', false),
      // Their base is a digit or a letter.
      ('1️⃣ Aba nor ℹ️', 'aba nor', false),
      ('Aba nor, aba nor!', 'aba nor', false),
      // A visible character of several code units.
      ('🎉 E\u0301be.', 'e\u0301be', false),
      ('水か。', '水か', false),
      ('水か水か！', '水か', false),
      ('Aba nor ebe.', 'aba nor', true),
      ('🎉 Ebe, aba nor.', 'aba nor', true),
      ('Aba nor 1.', 'aba nor', true),
      ('Aba nor ٣.', 'aba nor', true),
      ('水かカ。', '水か', true),
    ]) {
      for (final direction in [Direction.recognize, Direction.recall]) {
        expect(
          pick([sentence], terms: [term], direction: direction),
          isSuitable ? 0 : isNull,
          reason: '$sentence ${direction.name}',
        );
      }
    }
  });

  test('another sentence is asked instead of nothing but the word', () {
    for (final direction in [Direction.recognize, Direction.recall]) {
      for (var streak = 0; streak < 12; streak++) {
        expect(
          pick(
            ['Aba.', 'Ebe aba.', 'Aba!'],
            streak: streak,
            direction: direction,
          ),
          pick(
            ['Ebe.', 'Ebe aba.', 'Ebe!'],
            streak: streak,
            direction: direction,
          ),
        );
      }
      expect(pick(['Aba.', 'Ebe aba.', 'Aba!'], direction: direction), 1);
    }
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
