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

  test('the question is in the first filled language, recall in the main', () {
    final item = _word('veka', {'bb': 'h2', 'cc': 'h3'}).item;
    const languages = ['aa', 'cc', 'bb'];
    expect(questionLanguage(item, Direction.recognize, languages), 'cc');
    expect(questionLanguage(item, Direction.listen, languages), 'cc');
    expect(questionLanguage(item, Direction.recall, languages), isNull);
    expect(questionLanguage(right.item, Direction.recall, languages), 'aa');
    expect(
      questionLanguage(_word('dora', {}).item, Direction.recognize, languages),
      isNull,
    );
  });
}
