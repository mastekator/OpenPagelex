import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:openpagelex/ai/ai_answer.dart';
import 'package:openpagelex/data/models.dart';

// All words and languages are made up.
void main() {
  const languages = {'Hintish': 'aa', 'Otherish': 'bb'};

  Map<String, Object?> item(
    String term, {
    Object? hintish = 'river',
    Object? note = '',
    Object? doubt,
  }) => {
    'term': term,
    'translations': [
      {'lang': 'Hintish', 'text': hintish},
    ],
    'note': note,
    'doubt': doubt,
  };

  WordsAnswer? parse(String content, {bool isCut = false}) =>
      parseWords((content: content, isCut: isCut), languages);

  WordsAnswer parseItems(List<Object?> items) =>
      parse(jsonEncode({'title': ' Lesson 3 ', 'items': items}))!;

  List<String> terms(WordsAnswer answer) => [
    for (final word in answer.words) word.term,
  ];

  test('reads a whole answer', () {
    final answer = parseItems([
      {
        'term': ' mirelo ',
        'translations': [
          {'lang': 'Hintish', 'text': 'river'},
          {'lang': 'Otherish', 'text': 'rivero'},
        ],
        'note': 'formal',
        'doubt': 'blurred',
      },
      item('sota', hintish: ''),
    ]);

    expect(answer.title, 'Lesson 3');
    expect(answer.isComplete, isTrue);
    expect(terms(answer), ['mirelo', 'sota']);
    expect(answer.words.first.translations, {'aa': 'river', 'bb': 'rivero'});
    expect(answer.words.first.note, 'formal');
    expect(answer.words.first.doubt, 'blurred');
    expect(answer.words.first.otherTranslations, isEmpty);
    expect(answer.words.last.translations, isEmpty);
    expect(answer.words.last.doubt, isNull);
  });

  test('puts what the book breaks into lines on one line', () {
    final answer = parse(
      jsonEncode({
        'title': 'Lesson\n3',
        'items': [
          item('mirelo\r\n  sota', hintish: 'big\u2028river', note: 'a \n\n b'),
          item('mirelo sota', hintish: 'wide\u2029river'),
        ],
      }),
    )!;
    expect(answer.title, 'Lesson 3');
    final word = answer.words.single;
    expect(word.term, 'mirelo sota');
    expect(word.translations, {'aa': 'big river'});
    expect(word.otherTranslations, {
      'aa': ['wide river'],
    });
    expect(word.note, 'a b');
  });

  test(
    'drops a comma, semicolon or colon after a word and its translations',
    () {
      String clean(String text) {
        final word = parseItems([
          {
            'term': text,
            'translations': [
              {'lang': 'Hintish', 'text': text},
              {'lang': 'Hintish', 'text': 'other $text'},
            ],
          },
        ]).words.single;
        expect(word.translations, {'aa': word.term});
        expect(word.otherTranslations, {
          'aa': ['other ${word.term}'],
        });
        return word.term;
      }

      for (final end in [
        ...[',', ';', ':', ' ,', ',,', ' ; ', ',:'],
        ...['،', '؛', '、', '，', '；', '：', '､', '፣', '፤', '፥', '၊'],
      ]) {
        expect(clean('мирело$end'), 'мирело', reason: end);
      }
      expect(clean('mirelo!,'), 'mirelo!');
      for (final whole in [
        ...['mirelo?', 'mirelo!', 'mirelo.', 'mirelo…', 'mirelo...'],
        ...['mirelo, sota: ibi; obo', 'μιρελο;', 'μιρελό;', 'μιρελο\u0301;'],
      ]) {
        expect(clean(whole), whole);
      }
      expect(clean('μιρελο;,'), 'μιρελο;');
      expect(clean('μιρελο,'), 'μιρελο');
    },
  );

  test('a word or a translation of separators alone is empty', () {
    final answer = parseItems([item(' ,;'), item('sota', hintish: ':')]);
    expect(terms(answer), ['sota']);
    expect(answer.words.single.translations, isEmpty);
    expect(answer.isComplete, isFalse);
  });

  test('keeps the ends of the title, the note and the doubt', () {
    final answer = parse(
      jsonEncode({
        'title': 'Lesson 3:',
        'items': [item('mirelo', note: 'formal;', doubt: 'blurred,')],
      }),
    )!;
    expect(answer.title, 'Lesson 3:');
    expect(answer.words.single.note, 'formal;');
    expect(answer.words.single.doubt, 'blurred,');
  });

  test('an answer cut at any place gives its whole items', () {
    final first = item('mi"re}lo', note: r'a \ b ] {');
    final whole = jsonEncode({
      'title': 'Lesson 3',
      'items': [first, item('sota'), item('vanu')],
    });
    final ends = [
      for (final term in ['sota', 'vanu']) whole.indexOf('{"term":"$term"') - 1,
      whole.length - 2,
    ];
    for (var length = 1; length < whole.length; length++) {
      final answer = parse(whole.substring(0, length))!;
      final count = ends.where((end) => end <= length).length;
      expect(
        terms(answer),
        ['mi"re}lo', 'sota', 'vanu'].take(count),
        reason: 'cut at $length',
      );
      expect(answer.isComplete, isFalse, reason: 'cut at $length');
      if (count > 0) expect(answer.title, 'Lesson 3');
    }
    expect(parse(whole)!.isComplete, isTrue);
    expect(parse(whole, isCut: true)!.isComplete, isFalse);
    expect(parse('', isCut: true)!.words, isEmpty);
  });

  test('keeps the items before a broken one', () {
    final answer = parse(
      '{"title":"t","items":[${jsonEncode(item('mirelo'))},{"term":oops},'
      '${jsonEncode(item('sota'))}]}',
    )!;
    expect(terms(answer), ['mirelo']);
    expect(answer.isComplete, isFalse);
  });

  test('drops only the wrong parts', () {
    for (final wrong in <Object?>[
      null,
      'word',
      <String, Object?>{},
      item(' '),
      item('?!'),
      {...item('x'), 'term': 5},
    ]) {
      final answer = parseItems([wrong, item('mirelo')]);
      expect(terms(answer), ['mirelo'], reason: '$wrong');
      expect(answer.isComplete, isFalse, reason: '$wrong');
    }
    for (final wrong in [
      item('sota', hintish: 5),
      item('sota', note: 5),
      item('sota', doubt: 5),
      {...item('sota'), 'translations': 'river'},
    ]) {
      final answer = parseItems([wrong, item('mirelo')]);
      expect(terms(answer), ['sota', 'mirelo'], reason: '$wrong');
      expect(answer.isComplete, isFalse, reason: '$wrong');
    }
  });

  test('drops a translation into a language that was not asked for', () {
    final answer = parseItems([
      {
        ...item('mirelo'),
        'translations': [
          {'lang': 'Strangish', 'text': 'fluvo'},
          {'lang': 'Hintish', 'text': 'river'},
        ],
      },
    ]);
    expect(answer.words.single.translations, {'aa': 'river'});
    expect(answer.isComplete, isFalse);
  });

  test('joins repeats and keeps a different translation apart', () {
    final answer = parseItems([
      item('Mirelo', hintish: 'river'),
      item('sota', hintish: ''),
      item('mirelo.', hintish: 'River', note: 'formal'),
      item('mirelo', hintish: 'stream', note: 'other', doubt: 'blurred'),
      item('mirelo', hintish: 'Stream!'),
      item('sota', hintish: 'stone'),
    ]);
    expect(terms(answer), ['Mirelo', 'sota']);
    expect(answer.isComplete, isTrue);
    final word = answer.words.first;
    expect(word.translations, {'aa': 'river'});
    expect(word.otherTranslations, {
      'aa': ['stream'],
    });
    expect(word.note, 'formal');
    expect(word.doubt, 'blurred');
    expect(answer.words.last.translations, {'aa': 'stone'});
    expect(answer.words.last.otherTranslations, isEmpty);
  });

  test('tells an empty answer from something that is not an answer', () {
    expect(parseItems([]).words, isEmpty);
    expect(parseItems([]).isComplete, isTrue);
    for (final content in ['', 'Sorry, no.', '[]', '{}', '{"items":5}']) {
      expect(parse(content), isNull, reason: content);
    }
  });

  test('a text is accepted only whole', () {
    TextAnswer? text(String content, {bool isCut = false}) =>
        parseText((content: content, isCut: isCut));
    const whole =
        '{"title":" Mirelo ","text":" Mirelo sota. ","translation":"River stone."}';

    expect(text(whole), (
      title: 'Mirelo',
      text: 'Mirelo sota.',
      translation: 'River stone.',
    ));
    expect(text(whole, isCut: true), isNull);
    expect(text(whole.substring(0, 60)), isNull);
    expect(text('{"text":"Mirelo","translation":" "}'), isNull);
    expect(text('{"text":"Mirelo"}'), isNull);
  });

  test('a text without a title is accepted', () {
    for (final title in ['', '"title":" ",', '"title":null,', '"title":5,']) {
      final answer = parseText((
        content: '{$title"text":"Mirelo","translation":"River"}',
        isCut: false,
      ));
      expect(answer, (title: '', text: 'Mirelo', translation: 'River'));
    }
  });

  test('finds what the model wrote', () {
    String body(Object? message, [String finish = 'stop']) => jsonEncode({
      'choices': [
        {'message': message, 'finish_reason': finish},
      ],
    });
    expect(parseCompletion(body({'content': 'a'})), (
      content: 'a',
      isCut: false,
    ));
    expect(parseCompletion(body({'content': 'a'}, 'length'))!.isCut, isTrue);
    expect(parseCompletion(body({'content': null}, 'length')), (
      content: '',
      isCut: true,
    ));
    for (final wrong in [
      body({'content': null, 'refusal': 'no'}),
      '{"choices":[]}',
      '[]',
      '<html>',
      '',
    ]) {
      expect(parseCompletion(wrong), isNull, reason: wrong);
    }
  });
}
