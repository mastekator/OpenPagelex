import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openpagelex/study/find_words.dart';

/// What is marked in [text], with the numbers of the words.
List<String> find(String text, List<String> words) => [
  for (final (:spot, :words) in findWords(text, words))
    '${text.characters.getRange(spot.start, spot.start + spot.length)} $words',
];

void main() {
  test('only whole words, every time, in any case', () {
    expect(find('Aba, abab «ABA» baba aba1 (aba).', ['aba']), [
      'Aba [0]',
      'ABA [0]',
      'aba [0]',
    ]);
    expect(find('', ['aba']), isEmpty);
    expect(find('aba', ['', ' ', '?!']), isEmpty);
  });

  test('a long expression wins over a word inside it', () {
    expect(find('blu aba nor, aba.', ['aba', 'blu aba nor', 'nor']), [
      'blu aba nor [1]',
      'aba [0]',
    ]);
  });

  test('the look of apostrophes, hyphens and spaces does not matter', () {
    expect(find('L’aba ebe‑ebe ab\n  ob', ["l'aba", 'ebe-ebe', 'ab ob']), [
      'L’aba [0]',
      'ebe‑ebe [1]',
      'ab\n  ob [2]',
    ]);
    expect(find('l’aba ebe-obo', ['aba', 'obo']), hasLength(2));
  });

  test('words with the same spelling share a place', () {
    expect(find('An aba.', ['aba', 'ebe', 'Aba!']), ['aba [0, 2]']);
  });

  test('characters that mean something in patterns are only characters', () {
    expect(find(r'a.b a+b (c) axb', ['a.b', 'a+b', r'c$']), [
      'a.b [0]',
      'a+b [1]',
    ]);
  });

  test('places are counted in visible characters', () {
    // The lower case of "İ" may be longer than the letter.
    expect(find('İİİ aba İl ebe', ['aba', 'İl', 'ebe']), [
      'aba [0]',
      'İl [1]',
      'ebe [2]',
    ]);
    expect(find('👨‍👩‍👧 e\u0301 aba', ['aba']).single, 'aba [0]');
  });

  test('scripts without spaces: a word is found inside a line', () {
    expect(find('我喜欢苹果。', ['苹果', '喜欢']), ['喜欢 [1]', '苹果 [0]']);
    expect(find('ฉันกินข้าว', ['กิน']).single, 'กิน [0]');
    expect(find('我用Aba写', ['aba']).single, 'Aba [0]');
    // Hangul has spaces.
    expect(find('사과나무', ['사과']), isEmpty);
  });

  test('right to left', () {
    expect(find('قرأت كتاب، ثم كتابي', ['كتاب']), ['كتاب [0]']);
  });
}
