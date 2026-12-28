import 'package:flutter_test/flutter_test.dart';
import 'package:openpagelex/data/models.dart';
import 'package:openpagelex/data/schema.dart';
import 'package:openpagelex/data/store.dart';
import 'package:openpagelex/study/exercise.dart';
import 'package:sqlite3/sqlite3.dart';

import '../helpers.dart';

// All words are made up.
void main() {
  late Database db;
  late DateTime now;
  late int notifications;

  Store open({int Function()? newId}) {
    db = sqlite3.openInMemory();
    final store = newId == null
        ? Store(db, now: () => now)
        : Store(db, now: () => now, newId: newId);
    addTearDown(store.dispose);
    store
      ..addHintLanguage('aa')
      ..addHintLanguage('bb');
    notifications = 0;
    store.addListener(() => notifications++);
    return store;
  }

  int count(String table) =>
      db.select('SELECT count(*) FROM $table').single.values.single! as int;

  List<String> terms(Store store, int lessonId) => [
    for (final item in store.items(lessonId)) item.term,
  ];

  setUp(() => now = DateTime.utc(2027, 1, 10, 12));

  test('the first run saves both choices or nothing', () {
    db = sqlite3.openInMemory();
    final store = Store(db, now: () => now);
    addTearDown(store.dispose);
    for (final (learning, hints) in [
      ('xx', <String>[]),
      ('xx', ['yy', 'xx']),
    ]) {
      expect(
        () => store.setUpLanguages(learning: learning, hints: hints),
        throwsArgumentError,
      );
    }
    expect(
      () => store.setUpLanguages(learning: 'xx', hints: ['yy', 'yy']),
      throwsA(isA<SqliteException>()),
    );
    expect(store.learningLanguage, isNull);
    expect(store.hintLanguages, isEmpty);

    store.setUpLanguages(learning: 'xx', hints: ['yy', 'zz']);
    expect(store.learningLanguage, 'xx');
    expect(store.hintLanguages, ['yy', 'zz']);
  });

  test('closes a database it cannot use', () {
    final foreign = sqlite3.openInMemory()
      ..execute('CREATE TABLE fruit (name)');
    expect(
      () => Store(foreign, now: () => now),
      throwsA(isA<UnsupportedDatabaseException>()),
    );
    expect(() => foreign.select('SELECT 1'), throwsStateError);
  });

  group('settings', () {
    test('are saved, replaced and removed', () {
      final store = open();
      expect(store.setting(Setting.newPerDay), isNull);
      store.setSetting(Setting.newPerDay, '20');
      store.setSetting(Setting.newPerDay, '30');
      store.setSetting(Setting.model, 'test');
      expect(store.setting(Setting.newPerDay), '30');
      store.setSetting(Setting.newPerDay, null);
      expect(store.setting(Setting.newPerDay), isNull);
      expect(store.setting(Setting.model), 'test');
      expect(notifications, 4);
    });

    test('the learning language changes only while there is no data', () {
      final store = open();
      expect(store.learningLanguage, isNull);
      store.setLearningLanguage('xx');
      store.setLearningLanguage('yy');
      expect(store.learningLanguage, 'yy');

      final lesson = store.createLesson('One', []);
      expect(store.canChangeLearningLanguage, isFalse);
      expect(() => store.setLearningLanguage('xx'), throwsStateError);
      expect(store.learningLanguage, 'yy');

      store.deleteLesson(lesson);
      expect(store.canChangeLearningLanguage, isTrue);
      db.execute('INSERT INTO draft (id, created_at) VALUES (1, 0)');
      expect(() => store.setLearningLanguage('xx'), throwsStateError);
    });
  });

  group('hint languages', () {
    test('changing the order keeps the translations', () {
      final store = open()..addHintLanguage('cc');
      final lesson = store.createLesson('One', [
        const ItemInput('blumo', translations: {'aa': 'a1', 'bb': 'b1'}),
      ]);
      store.reorderHintLanguages(['cc', 'bb', 'aa']);
      expect(store.hintLanguages, ['cc', 'bb', 'aa']);
      expect(store.items(lesson).single.translations, {'aa': 'a1', 'bb': 'b1'});
      store
        ..removeHintLanguage('bb')
        ..addHintLanguage('dd');
      expect(store.hintLanguages, ['cc', 'aa', 'dd']);
    });

    test('a new order must have exactly the current languages', () {
      final store = open();
      for (final codes in [
        ['aa'],
        ['aa', 'aa'],
        ['aa', 'cc'],
        ['aa', 'bb', 'bb'],
      ]) {
        expect(() => store.reorderHintLanguages(codes), throwsArgumentError);
      }
      expect(store.hintLanguages, ['aa', 'bb']);
    });

    test('removing one deletes its translations, the last one stays', () {
      final store = open();
      final lesson = store.createLesson('One', [
        const ItemInput('blumo', translations: {'aa': 'a1', 'bb': 'b1'}),
      ]);
      store.removeHintLanguage('aa');
      expect(store.hintLanguages, ['bb']);
      expect(store.items(lesson).single.translations, {'bb': 'b1'});
      expect(() => store.removeHintLanguage('bb'), throwsStateError);
      expect(store.hintLanguages, ['bb']);
      expect(store.items(lesson).single.translations, {'bb': 'b1'});
    });
  });

  group('lessons', () {
    test('are created with items and three new cards for each', () {
      final store = open();
      final id = store.createLesson(' One ', [
        const ItemInput(' blumo ', translations: {'aa': ' a1 ', 'bb': ' '}),
        const ItemInput('di veka', note: ' polite '),
      ]);
      expect(notifications, 1);

      final lesson = store.lessons().single;
      expect(lesson.id, id);
      expect(lesson.title, 'One');
      expect(lesson.createdAt, now);
      expect(lesson.itemCount, 2);

      final [first, second] = store.items(id);
      expect(first.term, 'blumo');
      expect(first.translations, {'aa': 'a1'});
      expect(first.note, '');
      expect(second.term, 'di veka');
      expect(second.translations, isEmpty);
      expect(second.note, 'polite');

      for (final item in [first, second]) {
        final cards = db.select('SELECT * FROM card WHERE item_id = ?', [
          item.id,
        ]);
        expect(
          {for (final card in cards) card['direction']},
          {'recognize', 'recall', 'listen'},
        );
        for (final card in cards) {
          expect(card['step'], 0);
          expect(card['introduced_on'], isNull);
        }
      }
    });

    test(
      'are in the order they were added, whatever the ids and the clock',
      () {
        var id = 1000;
        final store = open(newId: () => id--);
        final one = store.createLesson('One', [
          const ItemInput('blumo'),
          const ItemInput('arfa'),
        ]);
        store.createLesson('Two', []);
        now = now.subtract(const Duration(days: 1));
        store.createLesson('Three', []);
        store.addItems(one, [const ItemInput('norvo')]);

        expect(
          [for (final lesson in store.lessons()) lesson.title],
          ['One', 'Two', 'Three'],
        );
        expect(terms(store, one), ['blumo', 'arfa', 'norvo']);
      },
    );

    test('can be renamed', () {
      final store = open();
      final id = store.createLesson('One', []);
      store.renameLesson(id, ' Uno ');
      expect(store.lessons().single.title, 'Uno');
      expect(
        () => store.renameLesson(id, ' '),
        throwsA(isA<SqliteException>()),
      );
      expect(store.lessons().single.title, 'Uno');
    });

    test('are deleted with everything that belongs to them', () {
      final store = open();
      final one = store.createLesson('One', [
        const ItemInput('blumo', translations: {'aa': 'a1'}),
      ]);
      final two = store.createLesson('Two', [
        const ItemInput('arfa', translations: {'aa': 'a2'}),
      ]);
      db.execute(
        "INSERT INTO answer SELECT 1, id, 'recall', 5, 0, 1, NULL FROM item WHERE lesson_id = ?",
        [one],
      );
      db.execute(
        "INSERT INTO lesson_text (id, lesson_id, body, translation, length, used, total, created_at) VALUES (1, ?, 'body', 'text', 'short', 1, 1, 0)",
        [one],
      );
      db.execute(
        'INSERT INTO draft (id, lesson_id, created_at) VALUES (1, ?, 0)',
        [one],
      );

      store.deleteLesson(one);

      expect([for (final lesson in store.lessons()) lesson.id], [two]);
      expect(terms(store, two), ['arfa']);
      expect(count('item'), 1);
      expect(count('translation'), 1);
      expect(count('card'), 3);
      expect(count('answer'), 0);
      expect(count('lesson_text'), 0);
      expect(count('draft'), 0);
    });
  });

  group('items', () {
    test('an edit replaces the fields and keeps the cards', () {
      final store = open();
      final lesson = store.createLesson('One', [
        const ItemInput('blumo', translations: {'aa': 'a1', 'bb': 'b1'}),
      ]);
      db.execute('UPDATE card SET step = 4, streak = 2, due_on = 77');
      final before = db.select('SELECT * FROM card').rows;

      final id = store.items(lesson).single.id;
      store.updateItem(
        id,
        const ItemInput(
          'bluma',
          translations: {'aa': 'a2', 'bb': '  '},
          note: 'new',
        ),
      );

      final item = store.items(lesson).single;
      expect(item.id, id);
      expect(item.term, 'bluma');
      expect(item.translations, {'aa': 'a2'});
      expect(item.note, 'new');
      expect(db.select('SELECT * FROM card').rows, before);
    });

    test('translations into a removed language are skipped', () {
      final store = open()..removeHintLanguage('bb');
      const input = ItemInput('blumo', translations: {'aa': 'a1', 'bb': 'b1'});
      final lesson = store.createLesson('One', [input]);
      store.updateItem(store.items(lesson).single.id, input);
      expect(store.items(lesson).single.translations, {'aa': 'a1'});
    });

    test('are deleted with their translations, cards and answers', () {
      final store = open();
      final lesson = store.createLesson('One', [
        const ItemInput('blumo', translations: {'aa': 'a1'}),
        const ItemInput('arfa', translations: {'aa': 'a2'}),
      ]);
      final id = store.items(lesson).first.id;
      db.execute("INSERT INTO answer VALUES (1, ?, 'recall', 5, 0, 1, NULL)", [
        id,
      ]);
      store.answerExercise(id, Exercise.spelling, correct: false);
      store.deleteItem(id);
      expect(terms(store, lesson), ['arfa']);
      expect(count('translation'), 1);
      expect(count('card'), 3);
      expect(count('answer'), 0);
      expect(count('exercise_answer'), 0);
    });

    test('a list is added with one notification', () {
      final store = open();
      final lesson = store.createLesson('One', [const ItemInput('blumo')]);
      notifications = 0;
      store.addItems(lesson, [
        const ItemInput('arfa'),
        const ItemInput('norvo'),
      ]);
      expect(notifications, 1);
      expect(terms(store, lesson), ['blumo', 'arfa', 'norvo']);
      expect(count('card'), 9);
    });

    test('known terms are found in any case, the first lesson wins', () {
      final store = open();
      final one = store.createLesson('One', [
        const ItemInput('Ёлмо'),
        const ItemInput('ÉTÛ da'),
      ]);
      store.createLesson('Two', [const ItemInput('ёлмо')]);

      final found = store.lessonsWithTerms([' ёЛМО!', 'étû DA', 'arfa']);
      expect(found.keys, [' ёЛМО!', 'étû DA']);
      expect({for (final lesson in found.values) lesson.id}, {one});
    });
  });

  group('ids', () {
    test('are random positive 63-bit numbers', () {
      final store = open();
      final lesson = store.createLesson('One', [
        for (var i = 0; i < 50; i++) ItemInput('blumo$i'),
      ]);
      final ids = [lesson, for (final item in store.items(lesson)) item.id];
      expect(ids.every((id) => id > 0), isTrue);
      expect(ids.any((id) => id > 1 << 61), isTrue);
      expect(ids.toSet(), hasLength(51));
    });

    test('a taken id is replaced with another one', () {
      // Lessons get 1 and 2, items get 1 and 2: every second id is already taken.
      final ids = [1, 1, 1, 2, 1, 2].iterator;
      final store = open(newId: () => (ids..moveNext()).current);
      final one = store.createLesson('One', [const ItemInput('blumo')]);
      final two = store.createLesson('Two', [const ItemInput('arfa')]);
      expect([one, two], [1, 2]);
      expect(store.items(one).single.id, 1);
      expect(store.items(two).single.id, 2);
      expect(terms(store, one), ['blumo']);
      expect(terms(store, two), ['arfa']);
    });
  });

  test('a failure halfway leaves nothing behind and notifies nobody', () {
    final store = open();
    expect(
      () => store.createLesson('One', [
        const ItemInput('blumo', translations: {'aa': 'a1'}),
        const ItemInput(' '),
      ]),
      throwsA(isA<SqliteException>()),
    );
    for (final table in ['lesson', 'item', 'translation', 'card']) {
      expect(count(table), 0, reason: table);
    }
    expect(notifications, 0);

    // The store still works.
    store.createLesson('One', [const ItemInput('blumo')]);
    expect(count('item'), 1);
  });

  test('the words of a draft are read back after a restart', () {
    final file = '${newFolder().path}/a.db';
    const found = WordsAnswer(
      title: 'Rain',
      isComplete: false,
      words: [
        FoundWord(
          'blumo',
          translations: {'aa': 'a1'},
          otherTranslations: {
            'aa': ['a2', 'a3'],
          },
          note: 'rare',
          doubt: 'blurred',
          isOn: true,
        ),
        FoundWord(
          'dako',
          translations: {},
          otherTranslations: {},
          note: '',
          doubt: null,
        ),
      ],
    );
    final first = Store(sqlite3.open(file), now: () => DateTime(2030));
    final draft = first.createDraft();
    expect(first.draftWords(draft), isNull);
    expect(first.drafts().single.wordCount, 0);
    first
      ..saveDraftWords(draft, found)
      ..dispose();

    final store = Store(sqlite3.open(file), now: () => DateTime(2030));
    addTearDown(store.dispose);
    expect(store.drafts().single.wordCount, 2);
    final read = store.draftWords(draft)!;
    expect((read.title, read.isComplete), ('Rain', false));
    for (final (i, word) in read.words.indexed) {
      final expected = found.words[i];
      expect(
        [word.term, word.note, word.doubt, word.isOn],
        [expected.term, expected.note, expected.doubt, expected.isOn],
      );
      expect(word.translations, expected.translations);
      expect(word.otherTranslations, expected.otherTranslations);
    }
  });

  test(
    'words are added to a lesson in place of the draft, or nothing changes',
    () {
      final db = sqlite3.openInMemory();
      final store = Store(db, now: () => DateTime(2030))
        ..setUpLanguages(learning: 'xx', hints: ['aa']);
      addTearDown(store.dispose);
      final lesson = store.createLesson('One', [const ItemInput('blumo')]);
      final draft = store.createDraft(lessonId: lesson);
      db.execute(
        'CREATE TRIGGER fail BEFORE DELETE ON draft '
        "BEGIN SELECT raise(ABORT, 'no'); END",
      );
      void add() =>
          store.addItems(lesson, [const ItemInput('dako')], draftId: draft);
      expect(add, throwsA(isA<SqliteException>()));
      expect(store.items(lesson), hasLength(1));
      expect(store.drafts(), hasLength(1));

      db.execute('DROP TRIGGER fail');
      add();
      expect(
        [for (final item in store.items(lesson)) item.term],
        ['blumo', 'dako'],
      );
      expect(store.drafts(), isEmpty);
    },
  );

  test('the words of a draft from an older version have no decision', () {
    final db = sqlite3.openInMemory();
    final store = Store(db, now: () => DateTime(2030));
    addTearDown(store.dispose);
    final draft = store.createDraft();
    db.execute('UPDATE draft SET items = ?', [
      '{"isComplete":true,"words":[{"term":"blumo","translations":{},"note":"",'
          '"otherTranslations":{},"doubt":null}]}',
    ]);
    expect(store.draftWords(draft)!.words.single.isOn, isNull);
  });

  group('a lesson entered by hand', () {
    const words = [
      ItemInput('blumo', translations: {'bb': 'b1', 'aa': 'a1'}, note: 'rare'),
      ItemInput('arfa'),
      ItemInput('dako', translations: {'aa': 'a3'}),
    ];

    void expectWords(List<ItemInput> actual, List<ItemInput> expected) {
      expect(
        [for (final word in actual) (word.term, word.note)],
        [for (final word in expected) (word.term, word.note)],
      );
      expect(
        [for (final word in actual) word.translations],
        [for (final word in expected) word.translations],
      );
    }

    test('is read back after a restart as it was typed', () {
      final file = '${newFolder().path}/a.db';
      final first = Store(sqlite3.open(file), now: () => now);
      final id = first.saveManualDraft(null, 'Ra', const [])!;
      expect(first.saveManualDraft(id, ' Rain ', words), id);
      first.dispose();

      final store = Store(sqlite3.open(file), now: () => now);
      addTearDown(store.dispose);
      final draft = store.drafts().single;
      expect(
        (draft.id, draft.title, draft.wordCount, draft.isManual),
        (id, ' Rain ', 3, true),
      );
      final read = store.manualDraft(id)!;
      expect(read.title, ' Rain ');
      expectWords(read.words, words);
      // It must not open as words of the AI, nor the other way round.
      expect(store.draftWords(id), isNull);
      store.deleteDraft(id);
      final other = store.createDraft();
      expect(store.manualDraft(other), isNull);
      expect(store.drafts().single.isManual, isFalse);
    });

    test('is not kept when it is empty', () {
      final store = open();
      expect(store.saveManualDraft(null, ' ', const []), isNull);
      expect(notifications, 0);
      final id = store.saveManualDraft(null, 'R', const []);
      expect(store.canChangeLearningLanguage, isFalse);
      notifications = 0;
      expect(store.saveManualDraft(id, ' ', const [], notify: false), isNull);
      expect(store.drafts(), isEmpty);
      expect(store.canChangeLearningLanguage, isTrue);
      expect(notifications, 1);
    });

    test('is saved quietly only when asked to', () {
      final store = open();
      final id = store.saveManualDraft(null, 'R', words, notify: false);
      store.saveManualDraft(id, 'Ra', words, notify: false);
      expect(notifications, 0);
      store.saveManualDraft(id, 'Rai', words);
      expect(notifications, 1);
      expect(store.drafts().single.title, 'Rai');
    });

    test('becomes one lesson, only its own draft goes away', () {
      final store = open();
      final id = store.saveManualDraft(null, 'Rain', words)!;
      final other = store.saveManualDraft(null, 'Snow', words);
      expect(store.today(canSpeak: true).cards, isEmpty);
      notifications = 0;
      final lesson = store.createLesson('Rain', words, draftId: id);
      expect(notifications, 1);
      expect(store.lessons().single.id, lesson);
      expect(terms(store, lesson), ['blumo', 'arfa', 'dako']);
      expect(store.drafts().single.id, other);
    });

    test('stays a draft if the lesson was not saved to the end', () {
      final store = open();
      final id = store.saveManualDraft(null, 'Rain', words)!;
      expect(
        () => store.createLesson('Rain', [
          ...words,
          const ItemInput(' '),
        ], draftId: id),
        throwsA(isA<SqliteException>()),
      );
      expect(store.lessons(), isEmpty);
      expectWords(store.manualDraft(id)!.words, words);
    });

    test('outlives a change of the hint languages', () {
      final store = open();
      final id = store.saveManualDraft(null, 'Rain', words)!;
      store
        ..removeHintLanguage('bb')
        ..addHintLanguage('cc');
      final lesson = store.createLesson(
        'Rain',
        store.manualDraft(id)!.words,
        draftId: id,
      );
      expect(store.items(lesson).first.translations, {'aa': 'a1'});
    });
  });

  group('texts of the AI', () {
    LessonText text(String title, {int used = 1}) => LessonText(
      title: title,
      body: 'Blumo arfa.',
      translation: 'A flower.',
      translationLanguage: 'aa',
      length: TextLength.medium,
      used: used,
      total: 2,
    );

    test('are kept in the order they were added and deleted one by one', () {
      final store = open();
      final one = store.createLesson('One', const [ItemInput('blumo')]);
      final two = store.createLesson('Two', const []);
      final first = store.addText(one, text('First'));
      store
        ..addText(one, text('Second', used: 2))
        ..addText(two, text('Third'));
      final saved = store.texts(one);
      expect([for (final text in saved) text.title], ['First', 'Second']);
      expect(
        (saved.last.body, saved.last.translation, saved.last.length),
        ('Blumo arfa.', 'A flower.', TextLength.medium),
      );
      expect((saved.last.used, saved.last.total), (2, 2));
      expect([for (final lesson in store.lessons()) lesson.textCount], [2, 1]);

      store.deleteText(first);
      expect(store.texts(one).single.title, 'Second');
      expect(store.items(one), hasLength(1));
      store.deleteLesson(one);
      expect(store.texts(one), isEmpty);
      expect(store.texts(two), hasLength(1));
    });

    test('stay as they were after their language and words are gone', () {
      final store = open();
      final id = store.createLesson('One', const [ItemInput('blumo')]);
      store.addText(id, text('First'));
      final others = store.hintLanguages.where((code) => code != 'aa').toList();
      expect(others, isNotEmpty);
      store
        ..reorderHintLanguages([...others, 'aa'])
        ..removeHintLanguage('aa')
        ..deleteItem(store.items(id).single.id);
      final saved = store.texts(id).single;
      expect(
        (saved.translation, saved.translationLanguage),
        ('A flower.', 'aa'),
      );
      expect((saved.used, saved.total), (1, 2));
    });

    group('by sentences', () {
      late Store store;
      late int lesson;

      setUp(() {
        store = open();
        lesson = store.createLesson('One', const [
          ItemInput('blumo', translations: {'aa': 'flower', 'bb': 'b1'}),
          ItemInput('arfa', translations: {'bb': 'b2'}, note: 'a note'),
        ]);
      });

      LessonText withSentences({
        List<Item>? words,
        String language = 'aa',
        String second = 'Arfa.',
      }) {
        final sent = words ?? store.items(lesson);
        return LessonText(
          title: '',
          body: 'Blumo arfa.\n$second',
          translation: 'A flower.\nIt is.',
          translationLanguage: language,
          length: TextLength.short,
          used: 2,
          total: 2,
          sentences: [
            Sentence(
              line: 0,
              body: 'Blumo arfa.',
              translation: 'A flower.',
              words: sent,
            ),
            Sentence(
              line: 1,
              body: second,
              translation: 'It is.',
              words: [sent.last],
            ),
          ],
        );
      }

      /// The language of the text, the number of the sentence and the current word of every mark.
      List<String> marks() => [
        for (final row in db.select(
          'SELECT translation_lang, sentence_word.position, term '
          'FROM sentence_word JOIN item ON item.id = item_id '
          'JOIN lesson_text ON lesson_text.id = text_id '
          'ORDER BY lesson_text.created_at, sentence_word.position, item.position',
        ))
          row.values.join(' '),
      ];

      /// Changes the first word, "blumo".
      void edit(
        String term, {
        Map<String, String> translations = const {'aa': 'flower', 'bb': 'b1'},
        String note = '',
      }) => store.updateItem(
        store.items(lesson).first.id,
        ItemInput(term, translations: translations, note: note),
      );

      const aa = ['aa 0 blumo', 'aa 0 arfa', 'aa 1 arfa'];

      test('are saved with their translations and marks', () {
        final id = store.addText(lesson, withSentences());
        expect(notifications, 2, reason: 'the lesson and the text');
        expect(db.select('SELECT * FROM sentence ORDER BY position').rows, [
          [id, 0, 0, null, 'Blumo arfa.', 'A flower.'],
          [id, 1, 1, null, 'Arfa.', 'It is.'],
        ]);
        expect(marks(), aa);
      });

      test('are saved as a whole or not at all', () {
        expect(
          () => store.addText(lesson, withSentences(second: '')),
          throwsA(isA<SqliteException>()),
        );
        expect(store.texts(lesson), isEmpty);
        expect((count('sentence'), count('sentence_word')), (0, 0));
      });

      test('of a dialogue are saved with the names and who says them', () {
        LessonText dialogue(String woman, List<Speaker> speakers) => LessonText(
          title: 'Two',
          body: speakers.map((_) => 'Blumo. Arfa.').join('\n'),
          translation: speakers.map((_) => 'A flower. It is.').join('\n'),
          translationLanguage: 'aa',
          length: TextLength.short,
          used: 2,
          total: 2,
          dialogue: (woman: woman, man: 'Nor', speakers: speakers),
          sentences: [
            for (final (line, speaker) in speakers.indexed) ...[
              Sentence(
                line: line,
                speaker: speaker,
                body: 'Blumo.',
                translation: 'A flower.',
              ),
              Sentence(
                line: line,
                speaker: speaker,
                body: 'Arfa.',
                translation: 'It is.',
              ),
            ],
          ],
        );
        const one = [Speaker.man, Speaker.woman, Speaker.woman];
        const two = [Speaker.woman, Speaker.man];
        store
          ..addText(lesson, withSentences())
          ..addText(lesson, dialogue('Ebe', one))
          ..addSeries(lesson, [dialogue('Ibi', two), dialogue('Ibi', one)]);
        final [story, single, first, second] = store.texts(lesson);
        expect((story.kind, story.dialogue), (TextKind.story, null));
        for (final (text, woman, speakers) in [
          (single, 'Ebe', one),
          (first, 'Ibi', two),
          (second, 'Ibi', one),
        ]) {
          expect(text.kind, TextKind.dialogue);
          expect(text.names, [woman, 'Nor']);
          expect(text.dialogue!.speakers, speakers);
          expect(text.withId(7).dialogue, text.dialogue);
        }
        expect(single.speakerOf(0), 'Nor');
        expect(single.speakerOf(2), 'Ebe');
        expect(second.part, (series: 1, number: 2, count: 2));
        expect(
          db
              .select('SELECT woman, man FROM lesson_text ORDER BY created_at')
              .rows,
          [
            [null, null],
            ['Ebe', 'Nor'],
            ['Ibi', 'Nor'],
            ['Ibi', 'Nor'],
          ],
        );
      });

      /// The series, the number of the part and how many there were, in the order of the list.
      List<List<Object?>> parts() => db
          .select(
            'SELECT series, part, parts FROM lesson_text ORDER BY created_at',
          )
          .rows;

      test('in a series are saved with the numbers of their parts', () {
        final other = store.createLesson('Two', const []);
        final before = notifications;
        store
          ..addSeries(lesson, [
            withSentences(),
            withSentences(second: 'Ebe.'),
            withSentences(second: 'Ibi.'),
          ])
          ..addText(lesson, withSentences(second: 'Obo.'))
          ..addSeries(lesson, [withSentences(), withSentences()])
          ..addSeries(other, [withSentences(words: store.items(lesson))]);
        expect(notifications, before + 4);
        expect(parts(), [
          [1, 1, 3],
          [1, 2, 3],
          [1, 3, 3],
          [null, null, null],
          [2, 1, 2],
          [2, 2, 2],
          [1, 1, 1],
        ]);
        expect(
          [for (final text in store.texts(lesson)) text.body.split('\n').last],
          ['Arfa.', 'Ebe.', 'Ibi.', 'Obo.', 'Arfa.', 'Arfa.'],
        );
        // The words of the other lesson are not marked.
        expect(marks(), [for (var i = 0; i < 6; i++) ...aa]);
      });

      test('in a series keep their numbers after a part is deleted', () {
        final part = withSentences();
        store
          ..addSeries(lesson, [part, part, part])
          ..addText(lesson, part)
          ..addSeries(lesson, [part, part]);
        List<SeriesPart?> places() => [
          for (final text in store.texts(lesson)) text.part,
        ];
        expect(places(), [
          for (var i = 1; i <= 3; i++) (series: 1, number: i, count: 3),
          null,
          for (var i = 1; i <= 2; i++) (series: 2, number: i, count: 2),
        ]);
        final second = store.texts(lesson)[1];
        expect(second.withId(7).part, second.part);
        store.deleteText(second.id!);
        expect(places().take(3), [
          (series: 1, number: 1, count: 3),
          (series: 1, number: 3, count: 3),
          null,
        ]);
      });

      test('are in a review while a word is marked', () {
        final old = store.addText(lesson, text('Before'));
        final id = store.addText(lesson, withSentences());
        expect((store.isInReview(old), store.isInReview(id)), (false, true));
        for (final item in store.items(lesson)) {
          store.deleteItem(item.id);
        }
        expect(store.isInReview(id), isFalse);
      });

      test('in a series are saved all or none', () {
        store.addText(lesson, text('Before'));
        expect(
          () => store.addSeries(lesson, [
            withSentences(),
            withSentences(),
            withSentences(second: ''),
          ]),
          throwsA(isA<SqliteException>()),
        );
        expect(store.texts(lesson).single.title, 'Before');
        expect((count('sentence'), count('sentence_word')), (0, 0));
      });

      test('are told apart from older texts', () {
        final other = store.createLesson('Two', const []);
        store.addText(lesson, text('Before'));
        expect(store.hasSentences(lesson), isFalse);
        final id = store.addText(lesson, withSentences());
        expect(store.hasSentences(lesson), isTrue);
        expect(store.hasSentences(other), isFalse);
        store.deleteText(id);
        expect(store.hasSentences(lesson), isFalse);
      });

      test('are offered until there is one or the user refuses', () {
        final other = store.createLesson('Two', const []);
        expect(store.offersTexts(lesson), isTrue);
        store.addText(lesson, text('Before'));
        expect(store.offersTexts(lesson), isTrue);
        final id = store.addText(lesson, withSentences());
        expect(store.offersTexts(lesson), isFalse);
        store.addItems(lesson, const [ItemInput('obo')]);
        expect(store.offersTexts(lesson), isFalse);
        store.deleteText(id);
        expect(store.offersTexts(lesson), isTrue);
        store.declineTexts(lesson);
        expect(store.offersTexts(lesson), isFalse);
        expect(store.offersTexts(other), isTrue);
        // The same database after a restart.
        expect(Store(db, now: () => now).offersTexts(lesson), isFalse);
      });

      test('another spelling drops all marks of the word', () {
        store
          ..addText(lesson, withSentences())
          ..addText(lesson, withSentences(language: 'bb'));
        edit('bluma');
        expect(marks(), ['aa 0 arfa', 'aa 1 arfa', 'bb 0 arfa', 'bb 1 arfa']);
        // The old spelling does not bring them back.
        edit('blumo');
        expect(marks(), hasLength(4));
      });

      test('another translation drops marks only in texts with it', () {
        for (final other in [
          {'aa': 'bloom', 'bb': 'b1'},
          {'bb': 'b1'},
        ]) {
          store
            ..addText(lesson, withSentences())
            ..addText(lesson, withSentences(language: 'bb'));
          expect(marks(), hasLength(6));
          edit('blumo', translations: other);
          expect(marks(), [
            ...aa.skip(1),
            'bb 0 blumo',
            'bb 0 arfa',
            'bb 1 arfa',
          ]);
          edit('blumo');
          for (final text in store.texts(lesson)) {
            store.deleteText(text.id!);
          }
        }
      });

      test('a translation that was missing drops the marks too', () {
        store.addText(lesson, withSentences());
        store.updateItem(
          store.items(lesson).last.id,
          const ItemInput('arfa', translations: {'aa': 'is', 'bb': 'b2'}),
        );
        expect(marks(), ['aa 0 blumo']);
      });

      test('a note, another translation, case and spaces keep the marks', () {
        store.addText(lesson, withSentences());
        edit('blumo', note: 'new');
        edit('blumo', translations: {'aa': 'flower', 'bb': 'b3'});
        edit('blumo', translations: {'aa': 'flower'});
        edit(' Blumo ', translations: {'aa': ' Flower '});
        expect(marks(), ['aa 0 Blumo', ...aa.skip(1)]);
        // No translation and an empty one are the same.
        store.updateItem(
          store.items(lesson).last.id,
          const ItemInput('arfa', translations: {'aa': ' ', 'bb': 'b2'}),
        );
        expect(marks(), hasLength(3));
      });

      test('go away with their word, text or lesson', () {
        final first = store.addText(lesson, withSentences());
        store.addText(lesson, withSentences(language: 'bb'));
        store.deleteItem(store.items(lesson).first.id);
        expect(marks(), [...aa.skip(1), 'bb 0 arfa', 'bb 1 arfa']);
        expect(count('sentence'), 4);
        store.deleteText(first);
        expect(marks(), ['bb 0 arfa', 'bb 1 arfa']);
        expect(count('sentence'), 2);
        store.deleteLesson(lesson);
        expect((count('sentence'), count('sentence_word')), (0, 0));
      });

      test('keep the marks without the language of the text', () {
        store
          ..addText(lesson, withSentences())
          ..removeHintLanguage('aa');
        expect(marks(), aa);
        edit('blumo', translations: {'bb': 'b1'});
        expect(marks(), aa);
      });

      test('a word changed or deleted before saving is not marked', () {
        final sent = store.items(lesson);
        edit('bluma');
        store.addText(lesson, withSentences(words: sent));
        expect(marks(), aa.skip(1));

        edit('blumo', translations: {'aa': 'bloom', 'bb': 'b1'});
        store
          ..addText(lesson, withSentences(words: sent))
          ..addText(lesson, withSentences(words: sent, language: 'bb'));
        expect(marks().where((mark) => mark.contains('blumo')), ['bb 0 blumo']);

        store.deleteItem(sent.last.id);
        final before = marks();
        store.addText(lesson, withSentences(words: sent));
        expect(marks(), before);
        expect(store.texts(lesson), hasLength(4));
      });

      test('a word with another case before saving is marked', () {
        final sent = store.items(lesson);
        edit('Blumo', translations: {'aa': 'Flower '});
        store.addText(lesson, withSentences(words: sent));
        expect(marks(), hasLength(3));
      });
    });

    test('without a title are named by their beginning', () {
      expect(text('Title').name, 'Title');
      expect(text('').name, 'Blumo arfa.');
      final long = LessonText(
        title: '',
        body: 'İ\n${'a' * 60}',
        translation: '',
        translationLanguage: 'aa',
        length: TextLength.short,
        used: 0,
        total: 0,
      );
      expect(long.name, 'İ ${'a' * 38}…');
    });
  });
}
