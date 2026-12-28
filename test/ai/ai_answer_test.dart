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

  group('a text', () {
    const words = [
      Item('sakit', id: 11, translations: {'aa': 'ill'}, note: ''),
      Item('rumah sakit', id: 12, translations: {'aa': 'hospital'}, note: ''),
      Item('tahu', id: 13, translations: {'aa': 'tofu'}, note: ''),
      Item('tahu', id: 14, translations: {'aa': 'to know'}, note: ''),
    ];

    Map<String, Object?> sentence(
      Object? text, [
      Object? translation = 'River.',
      Object? words = const <int>[],
    ]) => {'text': text, 'translation': translation, 'words': words};

    /// The JSON of a part with these paragraphs.
    Map<String, Object?> part(
      List<List<Object?>> lines, {
      Object? title = 'Mirelo',
    }) => {
      'title': title,
      'lines': [
        for (final sentences in lines) {'sentences': sentences},
      ],
    };

    List<TextAnswer>? parseSeries(
      Object? parts, {
      bool isCut = false,
      bool isSeries = true,
    }) => parseText(
      (content: jsonEncode({'parts': parts}), isCut: isCut),
      words,
      isSeries: isSeries,
    );

    TextAnswer? parseParts(Object? parts, {bool isCut = false}) =>
        parseSeries(parts, isCut: isCut, isSeries: false)?.single;

    /// The text of one paragraph.
    String? joined(List<String> sentences) => parseParts([
      part([
        [for (final text in sentences) sentence(text)],
      ]),
    ])?.text;

    /// The ids of the words marked in the only sentence.
    List<int> marked(String text, Object? numbers) => [
      for (final word in parseParts([
        part([
          [sentence(text, 'River.', numbers)],
        ]),
      ])!.sentences.single.words)
        word.id,
    ];

    test('is put together from its sentences', () {
      final answer = parseParts([
        part(title: ' Mirelo ', [
          [
            sentence(' Mirelo sota. ', 'River stone.'),
            sentence('Luno.', 'Moon.'),
          ],
          [
            sentence('Saya tahu.', 'I know.', [4]),
          ],
        ]),
      ])!;
      expect(answer.title, 'Mirelo');
      expect(answer.text, 'Mirelo sota. Luno.\nSaya tahu.');
      expect(answer.translation, 'River stone. Moon.\nI know.');
      expect(
        [for (final s in answer.sentences) (s.line, s.body, s.translation)],
        [
          (0, 'Mirelo sota.', 'River stone.'),
          (0, 'Luno.', 'Moon.'),
          (1, 'Saya tahu.', 'I know.'),
        ],
      );
      expect([for (final s in answer.sentences) s.words.length], [0, 0, 1]);
    });

    test('is accepted only whole', () {
      final whole = [
        part([
          [sentence('Mirelo.')],
        ]),
      ];
      expect(parseParts(whole), isNotNull);
      expect(parseParts(whole, isCut: true), isNull);
      final json = jsonEncode({'parts': whole});
      for (final content in [
        json.substring(0, json.length - 5),
        '{}',
        '[]',
        'Sorry, no.',
        '{"text":"Mirelo","translation":"River"}',
      ]) {
        expect(
          parseText((content: content, isCut: false), words),
          isNull,
          reason: content,
        );
      }
      for (final parts in <Object?>[
        null,
        <Object>[],
        ['Mirelo'],
        [<String, Object>{}],
        [part([])],
        [
          part([[]]),
        ],
        // The second part is empty.
        [...whole, part([])],
        [
          {
            'title': '',
            'lines': [<String, Object>{}],
          },
        ],
      ]) {
        expect(parseParts(parts), isNull, reason: '$parts');
      }
    });

    test('needs every sentence with its translation', () {
      for (final broken in [
        sentence('Luno.', ''),
        sentence('Luno.', ' \n'),
        sentence('Luno.', null),
        sentence('', 'Moon.'),
        sentence(null, 'Moon.'),
        sentence(5, 'Moon.'),
        {'text': 'Luno.'},
      ]) {
        expect(
          parseParts([
            part([
              [sentence('Mirelo.'), broken],
            ]),
          ]),
          isNull,
          reason: '$broken',
        );
      }
    });

    test('an empty paragraph is skipped', () {
      final answer = parseParts([
        part([
          [sentence('Mirelo.')],
          [],
          [sentence('', ' ')],
          [sentence('Luno.')],
        ]),
      ])!;
      expect(answer.text, 'Mirelo.\nLuno.');
      expect([for (final s in answer.sentences) s.line], [0, 1]);
    });

    test('several parts are one text with the first title', () {
      final answer = parseParts([
        part(title: 'One', [
          [sentence('Mirelo.', 'River.')],
        ]),
        part(title: 'Two', [
          [sentence('Luno.', 'Moon.')],
        ]),
      ])!;
      expect(
        (answer.title, answer.text, answer.translation),
        ('One', 'Mirelo.\nLuno.', 'River.\nMoon.'),
      );
    });

    test('a part of a series is a text of its own', () {
      final parts = [
        part(title: 'One', [
          [
            sentence('Mirelo.', 'River.', [1]),
          ],
          [sentence('Sota.', 'Stone.')],
        ]),
        part(title: null, [
          [
            sentence('Saya tahu.', 'I know.', [4]),
          ],
        ]),
      ];
      final [one, two] = parseSeries(parts)!;
      expect(
        (one.title, one.text, one.translation),
        ('One', 'Mirelo.\nSota.', 'River.\nStone.'),
      );
      expect(
        (two.title, two.text, two.translation),
        ('', 'Saya tahu.', 'I know.'),
      );
      // Paragraphs are counted from 0 in each part.
      expect([for (final s in one.sentences) s.line], [0, 1]);
      expect(two.sentences.single.line, 0);
      expect(two.sentences.single.words.single.id, 14);
      expect(parseSeries(parts.take(1).toList()), hasLength(1));

      expect(parseSeries(parts, isCut: true), isNull);
      expect(parseSeries([...parts, part([])]), isNull);
      expect(
        parseSeries([
          ...parts,
          part([
            [sentence('Luno.', '')],
          ]),
        ]),
        isNull,
      );
    });

    group('that is a dialogue', () {
      const people = {'woman': ' Sakit ', 'man': 'Budi'};

      Map<String, Object?> line(Object? speaker, List<Object?> sentences) => {
        'speaker': speaker,
        'sentences': sentences,
      };

      Map<String, Object?> said(List<Map<String, Object?>> lines) => {
        'title': 'Mirelo',
        'lines': lines,
      };

      final whole = said([
        line('man', [
          sentence('Halo.'),
          sentence('Sakit, sakit?', 'Ill?', [1]),
        ]),
        line('woman', [
          sentence('Sakit.', 'Sakit.', [1]),
        ]),
      ]);

      List<TextAnswer>? parse(
        List<Object?> parts, {
        Object? names = people,
        bool isSeries = false,
        bool isCut = false,
        TextKind kind = TextKind.dialogue,
      }) => parseText(
        (content: jsonEncode({'names': names, 'parts': parts}), isCut: isCut),
        words,
        isSeries: isSeries,
        kind: kind,
      );

      test('has the names and who says each line apart from the text', () {
        final answer = parse([whole])!.single;
        expect(answer.text, 'Halo. Sakit, sakit?\nSakit.');
        final (:woman, :man, :speakers) = answer.dialogue!;
        expect((woman, man), ('Sakit', 'Budi'));
        expect(speakers, [Speaker.man, Speaker.woman]);
        expect(
          [for (final s in answer.sentences) (s.line, s.speaker)],
          [(0, Speaker.man), (0, Speaker.man), (1, Speaker.woman)],
        );
        // In the last sentence there is only the name.
        expect([for (final s in answer.sentences) s.words.length], [0, 1, 0]);
      });

      test('is not clear without two names and a speaker of every line', () {
        final text = sentence('Halo.');
        for (final (reason, names, parts) in [
          ('no names', null, [whole]),
          ('a list', ['Sakit', 'Budi'], [whole]),
          ('one name', {'woman': 'Sakit'}, [whole]),
          ('an empty name', {'woman': 'Sakit', 'man': ' '}, [whole]),
          ('the same name', {'woman': 'Budi ', 'man': ' Budi'}, [whole]),
          for (final speaker in [null, 'Budi', 'child', 5])
            (
              'said by $speaker',
              people,
              [
                said([
                  line('man', [text]),
                  line('woman', [text]),
                  line(speaker, [text]),
                ]),
              ],
            ),
          (
            'only one talks',
            people,
            [
              said([
                line('man', [text]),
                line('man', [text]),
              ]),
            ],
          ),
          (
            'the other line is empty',
            people,
            [
              said([
                line('man', [text]),
                line('woman', []),
                line('woman', [sentence('', '')]),
              ]),
            ],
          ),
        ]) {
          final answer = parse(parts, names: names)!.single;
          expect(answer.dialogue, isNull, reason: reason);
        }
      });

      test('may have an empty line that nobody says', () {
        final answer = parse([
          said([
            line(null, []),
            line('woman', [sentence('Halo.')]),
            line(null, [sentence(' ', '')]),
            line('man', [sentence('Halo!')]),
          ]),
        ])!.single;
        expect(answer.text, 'Halo.\nHalo!');
        expect(answer.dialogue!.speakers, [Speaker.woman, Speaker.man]);
      });

      test('needs both people in every part of a series', () {
        final one = said([
          line('man', [sentence('Halo.')]),
        ]);
        final two = said([
          line('woman', [sentence('Halo!')]),
        ]);
        expect(
          [
            for (final part in parse([whole, one], isSeries: true)!)
              part.dialogue?.woman,
          ],
          ['Sakit', null],
        );
        // One part was asked for: the parts are one text, and there both talk.
        final joined = parse([one, two])!.single;
        expect(joined.dialogue!.speakers, [Speaker.man, Speaker.woman]);
      });

      test('has to be whole like a story', () {
        expect(parse([whole], isCut: true), isNull);
        final broken = said([
          line('man', [sentence('Halo.', '')]),
        ]);
        expect(parse([broken]), isNull);
      });

      test('was not asked for: the names and speakers are dropped', () {
        final answer = parse([whole], kind: TextKind.story)!.single;
        expect(answer.dialogue, isNull);
        expect(answer.sentences.first.speaker, isNull);
      });
    });

    test('without a title is accepted', () {
      for (final title in ['', ' ', null, 5]) {
        final answer = parseParts([
          part(title: title, [
            [sentence('Mirelo.')],
          ]),
        ])!;
        expect((answer.title, answer.text), ('', 'Mirelo.'));
      }
    });

    test('a line break inside a sentence is a space', () {
      final answer = parseParts([
        part([
          [sentence('Mirelo\n sota.', 'River\r\nstone.')],
        ]),
      ])!;
      expect(
        (answer.text, answer.translation),
        ('Mirelo sota.', 'River stone.'),
      );
    });

    test('only the marks at the end decide about a space', () {
      for (final (sentences, text) in [
        (['我喝茶。', '你呢？', '好！', '走。'], '我喝茶。你呢？好！走。'),
        (['「行こう。」', '（はい。）', '雨｡', '雪。'], '「行こう。」（はい。）雨｡雪。'),
        (['他说：“好。”', '她笑。'], '他说：“好。”她笑。'),
        (['비가 와요.', '집에 가요.'], '비가 와요. 집에 가요.'),
        (['ฝนตก', 'ฉันกลับบ้าน'], 'ฝนตก ฉันกลับบ้าน'),
        (
          ['Saya baca 中文.', 'Dia baca 中文', 'Ya.'],
          'Saya baca 中文. Dia baca 中文 Ya.',
        ),
      ]) {
        expect(joined(sentences), text);
      }
      // The translation has its own marks.
      final answer = parseParts([
        part([
          [sentence('我喝茶。', 'I drink tea.'), sentence('走。', 'Go.')],
        ]),
      ])!;
      expect(answer.translation, 'I drink tea. Go.');
    });

    test('marks a word by its number', () {
      expect(marked('Saya tahu.', [4]), [14]);
      expect(marked('Saya tahu.', [3]), [13]);
      expect(marked('Tahu, tahu!', [4, 3, 4]), [13, 14]);
      expect(marked('Dia di Rumah sakit.', [2]), [12]);
    });

    test('drops a wrong mark and keeps the text', () {
      for (final (text, numbers) in <(String, Object?)>[
        ('Saya tahu.', [0, -1, 5, 99]),
        ('Saya tahu.', [1]),
        // Only inside a longer expression, or in another form.
        ('Dia di rumah sakit.', [1]),
        ('Dia kesakitan.', [1]),
        ('Saya tahu.', null),
        ('Saya tahu.', 4),
        (
          'Saya tahu.',
          [
            '4',
            null,
            'tahu',
            [4],
          ],
        ),
      ]) {
        expect(marked(text, numbers), isEmpty, reason: '$text $numbers');
      }
      expect(marked('Saya tahu.', [99, 'x', 4]), [14]);
      final answer = parseParts([
        part([
          [
            {'text': 'Saya tahu.', 'translation': 'I know.'},
          ],
        ]),
      ])!;
      expect(answer.text, 'Saya tahu.');
      expect(answer.sentences.single.words, isEmpty);
    });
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
