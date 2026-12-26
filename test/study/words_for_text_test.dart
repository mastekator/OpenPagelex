import 'package:flutter_test/flutter_test.dart';
import 'package:openpagelex/data/models.dart';
import 'package:openpagelex/study/words_for_text.dart';

/// The two lists for a lesson with [words] and saved texts with [bodies].
(String, String, bool) split(List<String> words, List<String> bodies) {
  final (:main, :other, :isRepeat) = wordsForText(
    [
      for (final (i, word) in words.indexed)
        Item(word, id: i, translations: const {}, note: ''),
    ],
    [
      for (final body in bodies)
        LessonText(
          title: 'aba ebe ibi obo',
          body: body,
          translation: 'aba ebe ibi obo',
          translationLanguage: 'yy',
          length: TextLength.short,
          used: 0,
          total: 0,
        ),
    ],
  );
  String list(List<Item> items) => items.map((item) => item.term).join(' ');
  return (list(main), list(other), isRepeat);
}

void main() {
  const words = ['aba', 'ebe', 'ibi', 'obo'];

  test('without texts there is one list', () {
    expect(split(words, []), ('aba ebe ibi obo', '', false));
    expect(split([], ['Aba.']), ('', '', false));
  });

  test('texts without words of the lesson change nothing', () {
    expect(split(words, ['Nor.', '']), ('aba ebe ibi obo', '', false));
  });

  test('words that have not been in a text come first', () {
    expect(split(words, ['Ebe nor obo.']), ('aba ibi', 'ebe obo', false));
  });

  test('one new word: the others go from rare to frequent', () {
    expect(split(words, ['Aba ebe obo.', 'Aba, ebe.', 'Aba.']), (
      'ibi',
      'obo ebe aba',
      false,
    ));
  });

  test('all words have been in texts: the rarest come first', () {
    expect(split(words, ['Aba ebe ibi obo.', 'Obo, aba.']), (
      'ebe ibi',
      'aba obo',
      true,
    ));
  });

  test('all words are equally frequent: there is one list again', () {
    expect(split(words, ['Aba ebe.', 'Ibi obo.']), (
      'aba ebe ibi obo',
      '',
      true,
    ));
  });

  test('a word counts once per text', () {
    expect(split(['aba', 'ebe'], ['Aba, aba, aba ebe.']), (
      'aba ebe',
      '',
      true,
    ));
  });

  test('a long list keeps the order of the lesson', () {
    final many = [for (var i = 0; i < 120; i++) 'aba$i'];
    expect(split(many, [many.skip(60).join(' ')]), (
      many.take(60).join(' '),
      many.skip(60).join(' '),
      false,
    ));
  });
}
