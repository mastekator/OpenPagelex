import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:openpagelex/data/models.dart';
import 'package:openpagelex/study/options.dart';

// All words are made up.
var _nextId = 1;

Word _word(String term, Map<String, String> translations, {int lesson = 1}) =>
    Word(
      Item(term, id: _nextId++, translations: translations, note: ''),
      lessonId: lesson,
    );

List<String> _options(
  Word right,
  List<Word> others, {
  Direction direction = Direction.recognize,
  String language = 'aa',
  int seed = 1,
}) {
  final options = pickOptions(
    right,
    [right, ...others],
    direction: direction,
    language: language,
    random: Random(seed),
  );
  expect(options.where((item) => item.id == right.item.id), hasLength(1));
  return [
    for (final item in options)
      direction == Direction.recall ? item.term : item.translations[language]!,
  ];
}

void main() {
  final right = _word('blumo', {'aa': 'river', 'bb': 'r2'});

  test('three wrong options come from the same lesson first', () {
    final near = [
      for (final n in [1, 2]) _word('near$n', {'aa': 'n$n'}),
    ];
    final far = [
      for (var n = 0; n < 20; n++) _word('far$n', {'aa': 'f$n'}, lesson: 2),
    ];
    for (var seed = 0; seed < 20; seed++) {
      final options = _options(right, [...far, ...near], seed: seed);
      expect(options, hasLength(4));
      expect(options, containsAll(['river', 'n1', 'n2']));
    }
  });

  test('wrong options and the order are random', () {
    final others = [
      for (var n = 0; n < 9; n++) _word('w$n', {'aa': 't$n'}),
    ];
    final seen = <String>{}, places = <int>{};
    for (var seed = 0; seed < 100; seed++) {
      final options = _options(right, others, seed: seed);
      seen.addAll(options);
      places.add(options.indexOf('river'));
    }
    expect(seen, hasLength(10));
    expect(places, {0, 1, 2, 3});
  });

  test('few words give three options or two', () {
    final one = _word('veka', {'aa': 'hill'});
    final two = _word('dora', {'aa': 'lake'});
    expect(_options(right, [one, two]), hasLength(3));
    expect(_options(right, [one]), unorderedEquals(['river', 'hill']));
  });

  test('the same spelling or translation is never a wrong option', () {
    final others = [
      _word('Blumo!', {'aa': 'flower'}),
      _word('veka', {'aa': ' River. '}),
      _word('dora', {'aa': 'lake'}),
    ];
    for (final direction in Direction.values) {
      expect(_options(right, others, direction: direction), hasLength(2));
    }
  });

  test('a translation shared in another hint language is enough', () {
    final other = _word('veka', {'aa': 'stream', 'bb': 'R2'});
    for (final direction in Direction.values) {
      expect(_options(right, [other], direction: direction), hasLength(1));
      expect(isWrongOption(right, other, 'aa'), isFalse);
    }
  });

  test('options do not repeat each other', () {
    final sameMeaning = [
      _word('veka', {'aa': 'hill'}),
      _word('dora', {'aa': 'Hill'}),
    ];
    expect(_options(right, sameMeaning), hasLength(2));
    expect(
      _options(right, sameMeaning, direction: Direction.recall),
      unorderedEquals(['blumo', 'veka', 'dora']),
    );

    final sameTerm = [
      _word('veka', {'aa': 'hill'}),
      _word('Veka', {'aa': 'lake'}),
    ];
    expect(_options(right, sameTerm), hasLength(3));
    expect(
      _options(right, sameTerm, direction: Direction.recall),
      hasLength(2),
    );
  });

  test('words without a translation into the language are left out', () {
    final other = _word('veka', {'bb': 'h2'});
    for (final direction in Direction.values) {
      expect(_options(right, [other], direction: direction), hasLength(1));
    }
    expect(_options(right, [other], language: 'bb'), hasLength(2));
  });

  group('languages to ask in', () {
    const all = {'aa': 'h1', 'bb': 'h2', 'cc': 'h3'};

    List<String> asked(
      Map<String, String> translations,
      List<String> languages, {
      Direction direction = Direction.recognize,
      int streak = 0,
    }) => questionLanguages(
      _word('veka', translations).item,
      direction,
      languages,
      streak: streak,
    ).toList();

    /// The first language for each streak from 0 to 6.
    List<String> firsts(List<String> languages, Direction direction) => [
      for (var streak = 0; streak < 7; streak++)
        asked(all, languages, direction: direction, streak: streak).first,
    ];

    test('go round in the order of the settings, recall stays', () {
      for (final direction in [Direction.recognize, Direction.listen]) {
        expect(firsts(['aa'], direction).toSet(), {'aa'});
        expect(
          firsts(['bb', 'aa'], direction).join(' '),
          'bb aa bb aa bb aa bb',
        );
        expect(
          firsts(['aa', 'cc', 'bb'], direction).join(' '),
          'aa cc bb aa cc bb aa',
        );
      }
      expect(firsts(['aa', 'cc', 'bb'], Direction.recall).toSet(), {'aa'});
    });

    test('the others follow from the main one', () {
      expect(asked(all, ['aa', 'bb', 'cc'], streak: 2), ['cc', 'aa', 'bb']);
    });

    test('a missing translation is left out but keeps its turn', () {
      const languages = ['aa', 'bb', 'cc'];
      const item = {'aa': 'h1', 'cc': 'h3'};
      expect(
        [
          for (var streak = 0; streak < 4; streak++)
            asked(item, languages, streak: streak).first,
        ],
        ['aa', 'aa', 'cc', 'aa'],
      );
      expect(asked({'cc': 'h3'}, languages), ['cc']);
      expect(
        asked({'cc': 'h3'}, languages, direction: Direction.recall),
        isEmpty,
      );
      expect(asked({}, languages), isEmpty);
      expect(asked(all, []), isEmpty);
    });
  });
}
