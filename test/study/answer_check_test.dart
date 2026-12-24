import 'package:characters/characters.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openpagelex/study/answer_check.dart';

const _vocabulary = [
  (term: 'jendela', translation: 'окно'),
  (term: 'tingkap', translation: 'Окно.'),
  (term: 'hujan', translation: 'дождь'),
  (term: 'jendera', translation: 'храп'),
  (term: 'jendola', translation: null),
  // The same spelling with two meanings.
  (term: 'jendila', translation: 'дождь'),
  (term: 'jendila', translation: 'окно'),
];

AnswerCheck _check(
  String right,
  String typed, {
  String? translation = 'окно',
  List<({String term, String? translation})> vocabulary = const [],
}) => checkAnswer(
  right: right,
  typed: typed,
  translation: translation,
  vocabulary: vocabulary,
);

/// Kind, highlighted text and where it is: `right` or `typed`.
String _describe(String right, String typed) {
  final result = _check(right, typed);
  if (result is! AnswerWithTypo) return '${result.runtimeType}';
  final inTyped = result.highlightTyped;
  final spot = inTyped ? result.inTyped : result.inRight;
  final marked = (inTyped ? typed : right).characters.getRange(
    spot.start,
    spot.start + spot.length,
  );
  return '${result.kind.name}${result.isGap ? ' gap' : ''} [$marked] '
      'at ${spot.start} in ${inTyped ? 'typed' : 'right'}';
}

void main() {
  const correct = 'CorrectAnswer', wrong = 'WrongAnswer';

  void expectAll(List<(String, String, String)> cases) {
    for (final (right, typed, expected) in cases) {
      expect(_describe(right, typed), expected, reason: '"$right" / "$typed"');
    }
  }

  test('examples from the design prototype', () {
    expectAll([
      ('jendela', 'Jendela. ', correct),
      ('jendela', 'jendla', 'missing [e] at 4 in right'),
      ('jendela', 'jendella', 'extra [l] at 6 in typed'),
      ('jendela', 'jendila', 'replaced [e] at 4 in right'),
      ('jendela', 'jendeal', 'swapped [la] at 5 in right'),
      ('jendela', 'jndla', wrong),
      ('di dekat pintu', 'di dekt pintu', 'missing [a] at 6 in right'),
      ('di dekat pintu', 'da dekat pintu', wrong),
      ('di dekat pintu', 'didekat pintu', 'missing gap [ ] at 2 in right'),
      ('di dekat pintu', 'di dekat-pintu', 'replaced gap [ ] at 8 in right'),
      ('di mana', 'dimana', 'missing gap [ ] at 2 in right'),
      ('di mana', 'di-mana', 'replaced gap [ ] at 2 in right'),
      ('di mana', 'de mana', wrong),
      ('jalan-jalan', 'jalanjalan', 'missing gap [-] at 5 in right'),
      ('jalan-jalan', 'jalan jalan', 'replaced gap [-] at 5 in right'),
      ('jendela', 'jen dela', 'extra gap [ ] at 3 in typed'),
      ('api', 'apa', wrong),
      ('jendela', 'hujan', wrong),
    ]);
    expect(
      _check('jendela', 'tingkap', vocabulary: _vocabulary),
      isA<AnotherCorrectWord>(),
    );
  });

  test('case, edges, final punctuation and look of signs do not matter', () {
    expectAll([
      ('jendela', '  JENDELA ?! ', correct),
      ('jendela', 'jendela .', correct),
      ('Apa kabar?', 'apa kabar', correct),
      ('jendela', 'jendela؟', correct),
      ('jendela', 'jendela。', correct),
      for (final sign in "'’‘ʼʻ`´′".characters)
        ("ma'nola", 'ma${sign}nola', correct),
      for (final sign in '"“”„«»'.characters)
        ('di "mana" itu', 'di ${sign}mana$sign itu', correct),
      for (final sign in '-‐‑–—−'.characters)
        ('jalan-jalan', 'jalan${sign}jalan', correct),
      ('di mana', 'di\u00a0mana', correct),
    ]);
  });

  test('an apostrophe and a hyphen at the end are a part of the word', () {
    expectAll([
      ('ber-', 'ber–', correct),
      ('ber-', 'ber', 'missing gap [-] at 3 in right'),
      ('mantu’', "mantu'", correct),
      ('mantu’', 'mantu', 'missing [’] at 5 in right'),
    ]);
  });

  test('only punctuation or nothing is a mistake', () {
    expectAll([
      ('jendela', '...', wrong),
      ('jendela', ' ', wrong),
      ('a', '!', wrong),
      ('?', '...', wrong),
    ]);
  });

  test('diacritics matter', () {
    expectAll([
      ('café', 'cafe', 'replaced [é] at 3 in right'),
      ('thé', 'the', wrong),
    ]);
  });

  test('a letter typo needs a word of four letters or more', () {
    expectAll([
      ('apis', 'apas', 'replaced [i] at 2 in right'),
      ('api', 'ap', wrong),
      ('api', 'apii', wrong),
      ('api', 'pai', wrong),
      ('di mana', 'dii mana', wrong),
      ('di mana', 'di mmana', 'extra [m] at 4 in typed'),
      ('ke-dua', 'ke-dia', wrong),
      ('a b', 'ab', 'missing gap [ ] at 1 in right'),
      ('di mana', 'dmana', wrong),
    ]);
  });

  test('a letter mixed up with a space', () {
    expectAll([
      ('dekat pintu', 'deka tpintu', 'swapped [t ] at 4 in right'),
      ('di mana', 'dim ana', 'swapped [ m] at 2 in right'),
      ('jendela', 'jen ela', 'replaced [d] at 3 in right'),
      ('dekat pintu', 'dekatxpintu', 'replaced [ ] at 5 in right'),
      ('di mana', 'dixmana', wrong),
    ]);
  });

  test('positions refer to the original texts', () {
    expectAll([
      (' Jendela!', '   jendella. ', 'extra [l] at 9 in typed'),
      ('  Jendela!', ' endela', 'missing [J] at 2 in right'),
    ]);
    final typo = _check(' jendela', '   jendila') as AnswerWithTypo;
    expect(typo.inRight, (start: 5, length: 1));
    expect(typo.inTyped, (start: 7, length: 1));
  });

  test('another saved word is never a typo', () {
    AnswerCheck check(String typed, {String? translation = 'окно'}) => _check(
      'jendela',
      typed,
      translation: translation,
      vocabulary: _vocabulary,
    );
    expect(check('Jendela'), isA<CorrectAnswer>());
    expect(check('jendera'), isA<WrongAnswer>());
    expect(check('jendola'), isA<WrongAnswer>());
    expect(check('JENDILA!'), isA<AnotherCorrectWord>());
    expect(check('jendala'), isA<AnswerWithTypo>());

    // Dictation: no translation in the question.
    for (final word in ['tingkap', 'jendera', 'jendola', 'jendila']) {
      expect(check(word, translation: null), isA<WrongAnswer>(), reason: word);
    }
    expect(check('jendala', translation: null), isA<AnswerWithTypo>());
  });

  test('combined signs are one character, any script works', () {
    expectAll([
      ('am\u0303bora', 'ambora', 'replaced [m\u0303] at 1 in right'),
      ('am\u0303b', 'am\u0303', wrong),
      ('Окошко', 'окошк', 'missing [о] at 5 in right'),
      ('किताबघर', 'किताबघर।', correct),
      ('किताबघर', 'कताबघर', 'replaced [कि] at 0 in right'),
      ('किताबघर', 'किताबर', 'missing [घ] at 3 in right'),
    ]);
  });
}
