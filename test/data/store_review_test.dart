import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:openpagelex/data/models.dart';
import 'package:openpagelex/data/schema.dart';
import 'package:openpagelex/data/store.dart';
import 'package:openpagelex/study/exercise.dart';
import 'package:openpagelex/study/schedule.dart';
import 'package:openpagelex/study/word_level.dart';
import 'package:sqlite3/sqlite3.dart';

import '../helpers.dart' show fillDatabase, repair;

// All words are made up.
void main() {
  late Database db;
  late DateTime now;
  late int notifications;
  late Store store;

  Store open(Database database) {
    db = database;
    final store = Store(db, now: () => now);
    addTearDown(store.dispose);
    notifications = 0;
    store.addListener(() => notifications++);
    return store;
  }

  /// [count] words with different translations into the main language.
  List<ItemInput> words(int count, {String prefix = 'w'}) => [
    for (var n = 0; n < count; n++)
      ItemInput('$prefix$n', translations: {'aa': '$prefix$n-a'}),
  ];

  List<StudyCard> today({bool canSpeak = true, int? lessonId}) =>
      store.today(canSpeak: canSpeak, lessonId: lessonId).cards;

  List<String> names(Iterable<StudyCard> cards) => [
    for (final card in cards) '${card.item.term} ${card.direction.name}',
  ];

  StudyCard card(String term, Direction direction) => today().singleWhere(
    (card) => card.item.term == term && card.direction == direction,
  );

  StudyCard? answer(StudyCard card, {bool correct = true}) =>
      store.answer(card, correct: correct, canSpeak: true).again;

  void answerAll() {
    for (final card in today()) {
      answer(card);
    }
  }

  double minLeft() => store.overview(canSpeak: true).minLeft;

  void setLimit(int limit) => store.setSetting(Setting.newPerDay, '$limit');

  void nextDay([int days = 1]) =>
      now = DateTime(now.year, now.month, now.day + days, 12);

  Map<String, Object?> row(StudyCard card) => db.select(
    'SELECT * FROM card WHERE item_id = ? AND direction = ?',
    [card.item.id, card.direction.name],
  ).single;

  int count(String table) =>
      db.select('SELECT count(*) FROM $table').single.values.single! as int;

  setUp(() {
    now = DateTime(2027, 1, 10, 12);
    store = open(sqlite3.openInMemory())
      ..addHintLanguage('aa')
      ..addHintLanguage('bb');
  });

  group('cards for today', () {
    test('new ones follow the order of lessons, words and directions', () {
      store
        ..createLesson('One', words(1, prefix: 'x'))
        ..createLesson('Two', words(2, prefix: 'y'));
      setLimit(5);
      expect(names(today()), [
        'x0 recognize',
        'x0 recall',
        'x0 listen',
        'y0 recognize',
        'y0 recall',
      ]);
    });

    test('the limit is 20 until it is set, and it can be 0', () {
      store.createLesson('One', words(10));
      expect(today(), hasLength(20));
      setLimit(0);
      expect(today(), isEmpty);
    });

    test('cards started today use up the limit, tomorrow it is new', () {
      store.createLesson('One', words(10));
      setLimit(4);
      final [first, second, ...] = today();
      answer(first);
      expect(today(), hasLength(3));
      // A mistake stays for today and is not new any more.
      answer(second, correct: false);
      expect(today(), hasLength(3));
      answerAll();
      expect(today(), isEmpty);
      nextDay();
      expect(today(), hasLength(8));
    });

    test('all due cards are there after missed days, above the limit', () {
      store.createLesson('One', words(3));
      answerAll();
      setLimit(1);
      store.createLesson('Two', words(3, prefix: 'x'));
      nextDay(12);
      expect(today(), hasLength(10));
    });

    test('a card is due from midnight of its day', () {
      store.createLesson('One', words(2));
      setLimit(1);
      now = DateTime(2027, 1, 10, 23, 59);
      answer(today().single);
      setLimit(0);
      expect(today(), isEmpty);
      now = DateTime(2027, 1, 11);
      expect(today(), hasLength(1));
      // The clock went back: nothing is lost, the card waits for its date.
      now = DateTime(2027, 1, 10, 22);
      expect(today(), isEmpty);
    });

    test('one lesson can be reviewed, the limit is shared', () {
      final one = store.createLesson('One', words(1));
      final two = store.createLesson('Two', words(4, prefix: 'x'));
      setLimit(5);
      expect(today(lessonId: one), hasLength(3));
      expect(today(lessonId: two), hasLength(5));
      today(lessonId: one).forEach(answer);
      expect(today(lessonId: two), hasLength(2));
    });

    test('without any voice there is no listening', () {
      store.createLesson('One', words(2));
      setLimit(3);
      expect(names(today(canSpeak: false)), [
        'w0 recognize',
        'w0 recall',
        'w1 recognize',
      ]);
    });

    test('an empty main translation: the next language and no recall', () {
      store.createLesson('One', [
        const ItemInput('blumo', translations: {'bb': 'b1'}),
        const ItemInput('veka', translations: {'aa': 'a2', 'bb': 'b2'}),
        const ItemInput('dora'),
      ]);
      expect(names(today()).where((name) => !name.startsWith('veka')), [
        'blumo recognize',
        'blumo listen',
      ]);
      final question = card('blumo', Direction.recognize);
      expect(question.language, 'bb');
      expect([
        for (final item in store.options(question, Random(1)))
          item.translations['bb'],
      ], unorderedEquals(['b1', 'b2']));
      // No other word has a main translation to compare with.
      expect(names(today()), isNot(contains('veka recall')));
    });

    test('cards without a wrong option wait and do not use the limit', () {
      store.createLesson('One', [
        const ItemInput('blumo', translations: {'aa': 'river'}),
      ]);
      setLimit(2);
      expect(store.today(canSpeak: true).needsMoreWords, isTrue);
      expect(today(), isEmpty);

      final same = store.createLesson('Two', [
        const ItemInput('veka', translations: {'aa': 'River'}),
      ]);
      expect(store.today(canSpeak: true).needsMoreWords, isTrue);

      store.addItems(same, [
        const ItemInput('dora', translations: {'aa': 'hill'}),
      ]);
      expect(today(), hasLength(2));
      expect(store.today(canSpeak: true).needsMoreWords, isFalse);
    });

    test('a lesson asks for more words even if another one is done today', () {
      const same = {'aa': 'hill'};
      final one = store.createLesson('One', [
        const ItemInput('dora', translations: same),
      ]);
      final two = store.createLesson('Two', [
        const ItemInput('blumo', translations: {'bb': 'b1'}),
        const ItemInput('veka', translations: {'bb': 'b2'}),
      ]);
      bool needsMoreWords([int? lessonId]) =>
          store.today(canSpeak: true, lessonId: lessonId).needsMoreWords;
      expect(needsMoreWords(one), isTrue);
      expect(needsMoreWords(two), isFalse);
      answerAll();
      expect(today(), isEmpty);
      expect(needsMoreWords(one), isTrue);
      expect(needsMoreWords(two), isFalse);
      // The whole day is done.
      expect(needsMoreWords(), isFalse);
      expect(store.overview(canSpeak: true).isFinished, isTrue);
    });

    test('more words are not asked for when they would not help', () {
      expect(store.today(canSpeak: true).needsMoreWords, isFalse);
      store.createLesson('One', [const ItemInput('blumo')]);
      expect(store.today(canSpeak: true).needsMoreWords, isFalse);
      store.createLesson('Two', words(1));
      setLimit(0);
      expect(store.today(canSpeak: true).needsMoreWords, isFalse);
    });
  });

  test('options take wrong answers from other lessons too', () {
    final one = store.createLesson('One', words(2));
    store.createLesson('Two', words(5, prefix: 'x'));
    final question = today(lessonId: one).first;
    final options = store.options(question, Random(1));
    expect(options, hasLength(4));
    expect(options.map((item) => item.term), containsAll(['w0', 'w1']));
  });

  group('the language of options', () {
    const asked = [Direction.recognize, Direction.listen];

    /// [count] words with different translations into both languages.
    List<ItemInput> both(int count) => [
      for (var n = 0; n < count; n++)
        ItemInput('w$n', translations: {'aa': 'w$n-a', 'bb': 'w$n-b'}),
    ];

    test('is the next one after each right day, recall stays', () {
      store.createLesson('One', both(5));
      for (final (language, days) in [('aa', 1), ('bb', 3), ('aa', 7)]) {
        for (final direction in asked) {
          final question = card('w0', direction);
          expect(question.language, language);
          final options = store.options(question, Random(1));
          expect(options, hasLength(4));
          expect(options.where((item) => item.term == 'w0'), hasLength(1));
        }
        expect(card('w0', Direction.recall).language, 'aa');
        answerAll();
        nextDay(days);
      }
      expect(card('w0', Direction.recognize).language, 'bb');
    });

    test('goes round three languages and skips a missing one', () {
      store
        ..addHintLanguage('cc')
        ..createLesson('One', [
          for (final term in ['blumo', 'veka', 'dora'])
            ItemInput(
              term,
              translations: {
                'aa': '$term-a',
                if (term != 'blumo') 'bb': '$term-b',
                'cc': '$term-c',
              },
            ),
        ]);
      for (final (blumo, veka, days) in [
        ('aa', 'aa', 1),
        ('aa', 'bb', 3),
        ('cc', 'cc', 7),
        ('aa', 'aa', 14),
      ]) {
        for (final direction in asked) {
          expect(card('blumo', direction).language, blumo);
          expect(card('veka', direction).language, veka);
        }
        answerAll();
        nextDay(days);
      }
    });

    test('is the main one again after a mistake, also the next day', () {
      store.createLesson('One', both(2));
      answerAll();
      nextDay();
      for (final direction in asked) {
        final question = card('w0', direction);
        expect(question.language, 'bb');
        final again = answer(question, correct: false)!;
        expect(again.language, 'aa');
        expect(card('w0', direction).language, 'aa');
        expect(answer(again), isNull);
      }
      nextDay();
      for (final direction in asked) {
        expect(card('w0', direction).language, 'aa');
      }
    });

    test('is another one if this one has no wrong option', () {
      // Only w0 is translated into the second language.
      final lesson = store.createLesson('One', [
        ...both(1),
        ...words(1, prefix: 'x'),
      ]);
      answerAll();
      nextDay();
      final due = names(today());
      expect(due, hasLength(6));
      expect(card('w0', Direction.recognize).language, 'aa');

      // Now the second language is the only one with a wrong option.
      final [_, other] = store.items(lesson);
      store.updateItem(
        other.id,
        const ItemInput('x0', translations: {'bb': 'x0-b'}),
      );
      expect(card('w0', Direction.recognize).language, 'bb');
      final again = answer(card('w0', Direction.recognize), correct: false)!;
      expect(again.language, 'bb');
      expect(store.options(again, Random(1)), hasLength(2));
    });

    test('a word waits only if it is translated', () {
      final lesson = store.createLesson('One', [
        const ItemInput('blumo'),
        const ItemInput('dora', translations: {'cc': 'c1'}),
      ]);
      expect(store.today(canSpeak: true).needsMoreWords, isFalse);
      store.addItems(lesson, both(1));
      expect(today(), isEmpty);
      expect(store.today(canSpeak: true).needsMoreWords, isTrue);
    });

    test('changes neither the number of cards nor their dates', () {
      final other = open(sqlite3.openInMemory())
        ..addHintLanguage('aa')
        ..createLesson('One', both(4));
      store = open(sqlite3.openInMemory())
        ..addHintLanguage('aa')
        ..addHintLanguage('bb')
        ..createLesson('One', both(4));
      for (final one in [store, other]) {
        one.setSetting(Setting.newPerDay, '5');
      }
      List<Object?> state(Store store) => [
        for (final card in store.today(canSpeak: true).cards)
          (card.item.term, card.direction, card.progress.dueOn, card.isTyped),
        store.tomorrow(canSpeak: true),
      ];
      for (var day = 0; day < 15; day++) {
        expect(state(store), state(other));
        for (final one in [store, other]) {
          for (final (i, card) in one.today(canSpeak: true).cards.indexed) {
            one.answer(card, correct: (i + day) % 4 > 0, canSpeak: true);
          }
        }
        expect(state(store), state(other));
        nextDay();
      }
    });

    test('is the same after a restart', () {
      final folder = Directory.systemTemp.createTempSync('openpagelex');
      addTearDown(() => folder.deleteSync(recursive: true));
      final path = '${folder.path}/test.db';
      final before = Store(sqlite3.open(path), now: () => now)
        ..addHintLanguage('aa')
        ..addHintLanguage('bb')
        ..createLesson('One', both(3));
      for (final card in before.today(canSpeak: true).cards) {
        before.answer(card, correct: true, canSpeak: true);
      }
      nextDay();
      List<String> languages(Store store) => [
        for (final card in store.today(canSpeak: true).cards) card.language,
      ];
      final shown = languages(before);
      expect(shown.toSet(), {'aa', 'bb'});
      before.dispose();
      store = open(sqlite3.open(path));
      expect(languages(store), shown);
    });
  });

  group('typing', () {
    /// Answers recall of w0 right on three days.
    void learn() {
      for (final days in [1, 3, 7]) {
        expect(card('w0', Direction.recall).isTyped, isFalse);
        answer(card('w0', Direction.recall));
        nextDay(days);
      }
    }

    test('starts after three right days, a mistake brings options back', () {
      store.createLesson('One', words(2));
      learn();
      final typed = card('w0', Direction.recall);
      expect(typed.isTyped, isTrue);

      final again = answer(typed, correct: false)!;
      expect(again.isTyped, isFalse);
      expect(again.progress.lapsed, isTrue);
      expect(again.progress.streak, 0);
      expect(store.options(again, Random(1)), hasLength(2));
      expect(answer(again), isNull);
      nextDay();
      expect(card('w0', Direction.recall).isTyped, isFalse);
    });

    test('is only for recall', () {
      store.createLesson('One', words(2));
      for (final days in [1, 3, 7]) {
        answer(card('w0', Direction.recognize));
        answer(card('w0', Direction.listen));
        nextDay(days);
      }
      expect(card('w0', Direction.recognize).progress.streak, 3);
      expect(card('w0', Direction.recognize).isTyped, isFalse);
      expect(card('w0', Direction.listen).isTyped, isFalse);
    });

    test('needs no options, also after a mistake', () {
      final lesson = store.createLesson('One', words(2));
      learn();
      store.deleteItem(store.items(lesson).last.id);
      expect(names(today()), ['w0 recall']);

      final again = answer(today().single, correct: false)!;
      expect(again.isTyped, isTrue);
      expect(today().single.isTyped, isTrue);
      expect(answer(again), isNull);
      nextDay();
      // Corrected, so it waits for more words like any other card.
      expect(store.today(canSpeak: true).needsMoreWords, isTrue);
    });
  });

  group('an answer that makes up for the last mistake', () {
    const spelling = Exercise.spelling, dictation = Exercise.dictation;
    late int lesson, id;

    setUp(() {
      lesson = store.createLesson('One', words(1));
      id = store.items(lesson).single.id;
    });

    /// Whether the word is fixed by this answer. The list of the lesson always agrees.
    bool check(bool Function() answer) {
      now = now.add(const Duration(minutes: 1));
      final before = store.toFix(lesson);
      final isFixed = answer();
      final after = store.toFix(lesson);
      expect(isFixed, before.isNotEmpty && after.isEmpty);
      expect(
        store.mistakesOf(id),
        after.isEmpty ? isEmpty : after.single.mistakes,
      );
      return isFixed;
    }

    bool practice(Exercise exercise, {bool correct = true}) =>
        check(() => store.answerExercise(id, exercise, correct: correct));

    bool review(Direction direction, {bool correct = true}) => check(
      () => store
          .answer(
            StudyCard(
              item: store.items(lesson).single,
              direction: direction,
              language: 'aa',
              progress: const Progress(),
              isTyped: false,
            ),
            correct: correct,
            canSpeak: true,
          )
          .isFixed,
    );

    test('only on another day', () {
      expect(practice(spelling, correct: false), isFalse);
      expect(practice(spelling), isFalse);
      nextDay();
      expect(practice(spelling, correct: false), isFalse);
      nextDay();
      expect(practice(spelling), isTrue);
      expect(practice(spelling), isFalse);
    });

    test('is the second one of two', () {
      practice(spelling, correct: false);
      practice(dictation, correct: false);
      nextDay();
      expect(practice(spelling), isFalse);
      expect(practice(dictation), isTrue);
    });

    test('may be in the review or in the exercise that asks the same', () {
      // The first answer only introduces the word.
      expect(review(Direction.recognize, correct: false), isFalse);
      expect(store.mistakesOf(id), isEmpty);
      for (final direction in Direction.values) {
        review(direction, correct: false);
        nextDay();
        expect(review(direction), isTrue, reason: direction.name);
        nextDay();
      }
      review(Direction.recognize, correct: false);
      review(Direction.recall, correct: false);
      nextDay();
      expect(practice(dictation), isFalse);
      expect(practice(spelling), isTrue);
      review(Direction.listen, correct: false);
      nextDay();
      expect(practice(spelling), isFalse);
      expect(practice(dictation), isTrue);
      // The review does not make up for a mistake in an exercise.
      practice(spelling, correct: false);
      nextDay();
      expect(review(Direction.recall), isFalse);
      expect(practice(spelling), isTrue);
    });
  });

  group('levels of words', () {
    /// Answers a card of the word 'w0' and returns its level before and after.
    (WordLevel, WordLevel) ask(
      Direction direction, {
      bool correct = true,
      bool canSpeak = true,
    }) {
      final (again: _, :before, :after, isFixed: _) = store.answer(
        card('w0', direction),
        correct: correct,
        canSpeak: canSpeak,
      );
      return (before, after);
    }

    WordLevel level() {
      final lesson = store.lessons().first.id;
      return store.wordLevels(lesson)[store.items(lesson).first.id]!;
    }

    test('an answer returns the level before and after it', () {
      store.createLesson('One', words(2));
      const started = (WordLevel.started, WordLevel.started);
      expect(ask(Direction.recognize), (WordLevel.fresh, WordLevel.started));
      expect(ask(Direction.recall), started);
      expect(ask(Direction.listen), started);
      nextDay();
      // The weakest card decides.
      expect(ask(Direction.recognize), started);
      expect(ask(Direction.recall), started);
      expect(ask(Direction.listen), (WordLevel.started, WordLevel.growing));
      nextDay(3);
      expect(ask(Direction.recall, correct: false), (
        WordLevel.growing,
        WordLevel.started,
      ));
      expect(ask(Direction.recall), started);
      expect(level(), WordLevel.started);
    });

    test('without mistakes a word is learned in 11 days', () {
      store.createLesson('One', words(2));
      final levels = <int, WordLevel>{};
      for (var day = 0; day <= 11; day++) {
        answerAll();
        levels[day] = level();
        nextDay();
      }
      expect(levels, {
        0: WordLevel.started,
        for (var day = 1; day < 11; day++) day: WordLevel.growing,
        11: WordLevel.learned,
      });
      // Neither the due day nor missed days change it.
      nextDay(100);
      expect(level(), WordLevel.learned);
      expect(store.grownToday(), 0);
    });

    test('listening counts from its first answer, also without a voice', () {
      store.createLesson('One', words(2));
      for (final days in [1, 3, 7, 1]) {
        ask(Direction.recognize);
        ask(Direction.recall);
        nextDay(days);
      }
      expect(level(), WordLevel.learned);
      expect(ask(Direction.listen), (WordLevel.learned, WordLevel.started));
      expect(store.grownToday(), 0);
      nextDay(13);
      expect(ask(Direction.recognize, canSpeak: false), (
        WordLevel.started,
        WordLevel.started,
      ));
    });

    test('are counted for every lesson, words come and go', () {
      final one = store.createLesson('One', words(2));
      final two = store.createLesson('Two', words(1, prefix: 'x'));
      final empty = store.createLesson('Empty', []);
      ask(Direction.recognize);
      nextDay();
      ask(Direction.recognize);
      answer(card('x0', Direction.recall), correct: false);

      Map<WordLevel, int> counts(int fresh, int started, int growing) => {
        WordLevel.fresh: fresh,
        WordLevel.started: started,
        WordLevel.growing: growing,
        WordLevel.learned: 0,
      };
      expect(store.lessonLevels(), {
        one: counts(1, 0, 1),
        two: counts(0, 1, 0),
        empty: counts(0, 0, 0),
      });
      expect(store.grownToday(), 2);

      final [w0, _] = store.items(one);
      store
        ..addItems(one, words(1, prefix: 'y'))
        ..updateItem(w0.id, const ItemInput('z', translations: {'aa': 'z-a'}));
      expect(store.lessonLevels()[one], counts(2, 0, 1));
      expect(store.wordLevels(one)[w0.id], WordLevel.growing);
      store.deleteItem(w0.id);
      expect(store.lessonLevels()[one], counts(2, 0, 0));
      expect(store.wordLevels(one).keys.toSet(), {
        for (final item in store.items(one)) item.id,
      });
      expect(store.grownToday(), 1);
    });

    test('a mistake before midnight is corrected right after it', () {
      store.createLesson('One', words(2));
      ask(Direction.recognize);
      // Up to step 8, a mistake there halves it to 4.
      for (final days in [1, 3, 7, 14, 30, 60, 120, 240]) {
        nextDay(days);
        if (days < 240) ask(Direction.recognize);
      }
      now = DateTime(now.year, now.month, now.day, 23, 59);
      expect(ask(Direction.recognize, correct: false), (
        WordLevel.learned,
        WordLevel.growing,
      ));
      now = DateTime(now.year, now.month, now.day + 1);
      expect(store.grownToday(), 0);
      expect(ask(Direction.recognize), (WordLevel.growing, WordLevel.learned));
      expect(store.grownToday(), 1);
      now = DateTime(now.year, now.month, now.day + 1);
      expect(store.grownToday(), 0);
    });

    test('the history gives the same cards and the same growth of the day', () {
      final lesson = store.createLesson('One', words(4));
      setLimit(3);
      final random = Random(1);
      final seen = <int>{};
      for (var i = 0; i < 80; i++) {
        final morning = store.wordLevels(lesson);
        for (var cards = today(); cards.isNotEmpty; cards = today()) {
          now = now.add(const Duration(minutes: 1));
          answer(cards.first, correct: random.nextInt(5) > 0);
          final grown = store
              .wordLevels(lesson)
              .entries
              .where((word) => word.value.index > morning[word.key]!.index);
          expect(store.grownToday(), grown.length);
          seen.add(grown.length);
        }
        nextDay(1 + random.nextInt(4));
      }
      expect(seen, containsAll([0, 1, 2]));

      final replayed = <(Object?, Object?), Progress>{};
      for (final row in db.select('SELECT * FROM answer ORDER BY at')) {
        final key = (row['item_id'], row['direction']);
        replayed[key] = afterAnswer(
          replayed[key] ?? const Progress(),
          correct: row['correct'] == 1,
          today: row['day'] as int,
        );
      }
      final cards = db.select('SELECT * FROM card');
      expect(replayed, hasLength(cards.length));
      for (final row in cards) {
        final card = replayed[(row['item_id'], row['direction'])]!;
        expect([
          card.step,
          card.streak,
          card.lapsed ? 1 : 0,
          card.dueOn,
          card.introducedOn,
          card.lastOn,
          card.wrongOn,
        ], row.values.skip(2));
      }
    });
  });

  group('an answer', () {
    test('saves the card, the history and the day with one notification', () {
      store.createLesson('One', words(2));
      notifications = 0;
      final first = today().first;
      final again = store
          .answer(first, correct: false, canSpeak: true, typed: 'wo')
          .again;
      expect(again!.progress.dueOn, dayNumber(now));
      expect(answer(again), isNull);
      expect(notifications, 2);

      final day = dayNumber(now);
      expect(row(first), containsPair('due_on', day + 1));
      expect(row(first), containsPair('lapsed', 0));
      expect(row(first), containsPair('introduced_on', day));
      expect(row(first), containsPair('last_on', day));
      final history = db.select('SELECT * FROM answer ORDER BY correct');
      expect(history, hasLength(2));
      expect(history.first, containsPair('typed', 'wo'));
      expect(history.first, containsPair('day', day));
      expect(history.first, containsPair('at', now.millisecondsSinceEpoch));
      expect(history.last, containsPair('typed', null));
      expect(
        db.select('SELECT min_left FROM day WHERE day = ?', [day]),
        hasLength(1),
      );
    });

    test('is saved as a whole or not at all', () {
      store.createLesson('One', words(2));
      final first = today().first;
      final before = row(first);
      notifications = 0;
      db.execute(
        'CREATE TRIGGER broken BEFORE INSERT ON day '
        "BEGIN SELECT RAISE(ABORT, 'broken'); END",
      );
      expect(() => answer(first), throwsA(isA<SqliteException>()));
      expect(row(first), before);
      expect(count('answer'), 0);
      expect(notifications, 0);
    });

    test('is not lost silently when the phone is full', () {
      store.createLesson('One', words(2));
      final first = today().first;
      final before = row(first);
      fillDatabase(db);
      expect(() => answer(first), throwsA(isA<SqliteException>()));
      expect(row(first), before);
      expect(count('answer'), 0);
      repair(db);
      answer(first);
      expect(count('answer'), 1);
    });

    test('survives a restart: a mistake is still there to review', () {
      final folder = Directory.systemTemp.createTempSync('openpagelex');
      addTearDown(() => folder.deleteSync(recursive: true));
      final path = '${folder.path}/test.db';
      final before = Store(sqlite3.open(path), now: () => now)
        ..addHintLanguage('aa')
        ..createLesson('One', words(2))
        ..setSetting(Setting.newPerDay, '2');
      final [wrong, right] = before.today(canSpeak: true).cards;
      before
        ..answer(wrong, correct: false, canSpeak: true)
        ..answer(right, correct: true, canSpeak: true)
        ..dispose();

      store = open(sqlite3.open(path));
      final left = today().single;
      expect(names([left]), names([wrong]));
      expect(left.progress.lapsed, isTrue);
      expect(minLeft(), 0.5);
    });
  });

  group('the smallest share left', () {
    test('goes from 1 to 0 and starts again the next day', () {
      store.createLesson('One', words(2));
      setLimit(4);
      expect(minLeft(), 1);
      for (final left in [0.75, 0.5, 0.25, 0]) {
        answer(today().first);
        expect(minLeft(), left);
      }
      nextDay();
      expect(minLeft(), 1);
    });

    test('does not grow after a mistake, a new lesson or a higher limit', () {
      store.createLesson('One', words(2));
      setLimit(4);
      answer(today().first);
      answer(today().first);
      expect(minLeft(), 0.5);
      answer(today().first, correct: false);
      expect(minLeft(), 0.5);
      setLimit(20);
      expect(minLeft(), 0.5);
      store.createLesson('Two', words(9, prefix: 'x'));
      expect(minLeft(), 0.5);
      answer(today().first);
      expect(minLeft(), 0.5);
    });

    test('is remembered when it is shown, without a notification', () {
      store.createLesson('One', words(2));
      answerAll();
      setLimit(0);
      nextDay();
      answerAll();
      nextDay();
      notifications = 0;
      expect(today(), isEmpty);
      expect(minLeft(), 0);
      expect(notifications, 0);
      setLimit(20);
      store.createLesson('Two', words(5, prefix: 'x'));
      expect(today(), isNotEmpty);
      expect(minLeft(), 1);
      expect(notifications, 2, reason: 'only the limit and the lesson');
    });

    test('starts again from 1 for every set after a finished day', () {
      store.createLesson('One', words(6));
      setLimit(4);
      answerAll();
      expect(minLeft(), 0);

      setLimit(8);
      expect(minLeft(), 1);
      for (final left in [0.75, 0.5]) {
        answer(today().first);
        expect(minLeft(), left);
      }
      answer(today().first, correct: false);
      setLimit(10);
      expect(minLeft(), 0.5, reason: 'this set is not finished');
      answerAll();
      expect(minLeft(), 0);

      store.createLesson('Two', words(2, prefix: 'x'));
      setLimit(14);
      expect(today(), hasLength(4));
      expect(minLeft(), 1);
      answer(today().first);
      expect(minLeft(), 0.75);
      answerAll();
      final overview = store.overview(canSpeak: true);
      expect(overview.minLeft, 0);
      expect(overview.isFinished, isTrue);
      expect(overview.done, 14, reason: 'all cards of the day');
    });

    test('starts from 1 after a day that had nothing to review', () {
      setLimit(0);
      store.createLesson('One', words(2));
      expect(minLeft(), 0);
      setLimit(4);
      expect(minLeft(), 1);
      answer(today().first);
      expect(minLeft(), 0.75);
    });

    test('is never more than 1 when words of an earlier set are deleted', () {
      final one = store.createLesson('One', words(2));
      answerAll();
      store.createLesson('Two', words(4, prefix: 'x'));
      setLimit(10);
      expect(minLeft(), 1);
      store.deleteLesson(one);
      expect(minLeft(), 1);
      answer(today().first);
      expect(minLeft(), inInclusiveRange(0, 1));
      answerAll();
      expect(minLeft(), 0);
    });

    test('of a new set survives a restart', () {
      final folder = Directory.systemTemp.createTempSync('openpagelex');
      addTearDown(() => folder.deleteSync(recursive: true));
      final path = '${folder.path}/test.db';
      final before = Store(sqlite3.open(path), now: () => now)
        ..addHintLanguage('aa')
        ..createLesson('One', words(4))
        ..setSetting(Setting.newPerDay, '4');
      void answerFirst(int count) {
        for (final card in before.today(canSpeak: true).cards.take(count)) {
          before.answer(card, correct: true, canSpeak: true);
        }
      }

      answerFirst(4);
      before.setSetting(Setting.newPerDay, '8');
      expect(before.overview(canSpeak: true).minLeft, 1);
      answerFirst(2);
      before.dispose();

      store = open(sqlite3.open(path));
      expect(minLeft(), 0.5);
      answer(today().first);
      expect(minLeft(), 0.25);
    });

    test('reaches 0 while another card waits for more words', () {
      // Recall of veka has no wrong option: other words lack the main translation.
      store.createLesson('One', const [
        ItemInput('blumo', translations: {'bb': 'b1'}),
        ItemInput('veka', translations: {'aa': 'a2', 'bb': 'b2'}),
      ]);
      answerAll();
      expect(today(), isEmpty);
      expect(store.today(canSpeak: true).needsMoreWords, isFalse);
      expect(minLeft(), 0);
    });

    test('stays while there is nothing that could be reviewed', () {
      expect(minLeft(), 1);
      final lesson = store.createLesson('One', [const ItemInput('blumo')]);
      expect(minLeft(), 1);
      store.addItems(lesson, words(1));
      expect(store.today(canSpeak: true).needsMoreWords, isTrue);
      expect(minLeft(), 1);
      expect(count('day'), 0);
      store.addItems(lesson, words(1, prefix: 'x'));
      expect(today(), hasLength(6));
      expect(minLeft(), 1);
    });
  });

  group('more cards', () {
    bool take({bool canSpeak = true}) =>
        store.takeMoreCards(canSpeak: canSpeak);
    int more({bool canSpeak = true}) => store.moreCards(canSpeak: canSpeak);

    test('are a set as large as the limit, any number of times a day', () {
      store.createLesson('One', words(5));
      setLimit(4);
      final all = [
        for (final word in words(5))
          for (final direction in Direction.values)
            '${word.term} ${direction.name}',
      ];
      for (final set in [1, 2, 3]) {
        expect(names(today()), all.skip(4 * (set - 1)).take(4));
        expect(minLeft(), 1);
        answer(today().first);
        answer(today().first, correct: false);
        expect(minLeft(), 0.75);
        answerAll();
        expect(minLeft(), 0);
        expect(store.overview(canSpeak: true).done, 4 * set);
        expect(more(), set == 3 ? 3 : 5);
        expect(take(), isTrue);
      }
      expect(today(), hasLength(3), reason: 'fewer than the limit');
      expect(minLeft(), 1);
      answerAll();
      expect(more(), 0);
      expect(take(), isFalse);
      expect(store.newPerDay, 4);
      expect(store.tomorrow(canSpeak: true), 15);
    });

    test('are not given in the middle of a day, so twice gives one set', () {
      store.createLesson('One', words(9));
      setLimit(4);
      expect(take(), isFalse);
      answerAll();
      expect(take(), isTrue);
      expect(take(), isFalse);
      expect(today(), hasLength(4));
      answer(today().first);
      expect(take(), isFalse);
      expect(today(), hasLength(3));
    });

    test('follow the limit of the moment', () {
      store.createLesson('One', words(20));
      setLimit(8);
      answerAll();
      setLimit(4);
      expect(today(), isEmpty);
      expect(minLeft(), 0);
      expect(take(), isTrue);
      expect(today(), hasLength(4), reason: 'more were done than the limit');
      setLimit(6);
      expect(today(), hasLength(6));
      setLimit(3);
      expect(today(), hasLength(3));
      answerAll();
      expect(minLeft(), 0);
      setLimit(5);
      expect(today(), hasLength(2));
    });

    test('are not there with the limit of 0, but are known', () {
      store.createLesson('One', words(2));
      setLimit(0);
      expect(minLeft(), 0);
      expect(more(), 1);
      expect(take(), isFalse);
      expect(today(), isEmpty);
    });

    test('appear with a new lesson when there were none', () {
      store.createLesson('One', words(2));
      setLimit(6);
      answerAll();
      expect(more(), 0);
      expect(take(), isFalse);
      store.createLesson('Two', words(1, prefix: 'x'));
      expect(today(), isEmpty);
      expect(more(), 3);
      expect(take(), isTrue);
      expect(today(), hasLength(3));
    });

    test('are only those that can be shown now', () {
      store.createLesson('One', [...words(3), const ItemInput('blumo')]);
      setLimit(2);
      for (final card in store.today(canSpeak: false).cards) {
        store.answer(card, correct: true, canSpeak: false);
      }
      expect(more(canSpeak: false), 3);
      setLimit(10);
      setLimit(2);
      expect(take(canSpeak: false), isTrue);
      expect(store.today(canSpeak: false).cards, hasLength(2));
      setLimit(20);
      for (final card in store.today(canSpeak: false).cards) {
        store.answer(card, correct: true, canSpeak: false);
      }
      expect(more(canSpeak: false), 0);
      expect(take(canSpeak: false), isFalse);
      expect(today(), hasLength(3), reason: 'three to hear with a voice');
    });

    test('start from 1 even if the end of the day was not saved', () {
      store.createLesson('One', words(4));
      setLimit(4);
      answerAll();
      db.execute('DELETE FROM day');
      expect(take(), isTrue);
      expect(minLeft(), 1);
      expect(today(), hasLength(4));
      answer(today().first);
      expect(minLeft(), 0.75);
    });

    test('are taken as a whole or not at all', () {
      store.createLesson('One', words(4));
      setLimit(4);
      answerAll();
      expect(minLeft(), 0);
      final before = db.select('SELECT * FROM day').single;
      notifications = 0;
      fillDatabase(db);
      expect(take, throwsA(isA<SqliteException>()));
      expect(notifications, 0);
      repair(db);
      expect(db.select('SELECT * FROM day').single, before);
      expect(today(), isEmpty);
      expect(take(), isTrue);
      expect(notifications, 1);
    });

    test('survive a restart and do not go over to the next day', () {
      final folder = Directory.systemTemp.createTempSync('openpagelex');
      addTearDown(() => folder.deleteSync(recursive: true));
      final path = '${folder.path}/test.db';
      final before = Store(sqlite3.open(path), now: () => now)
        ..addHintLanguage('aa')
        ..createLesson('One', words(9))
        ..setSetting(Setting.newPerDay, '4');
      for (final card in before.today(canSpeak: true).cards) {
        before.answer(card, correct: true, canSpeak: true);
      }
      expect(before.takeMoreCards(canSpeak: true), isTrue);
      final first = before.today(canSpeak: true).cards.first;
      before
        ..answer(first, correct: true, canSpeak: true)
        ..dispose();

      store = open(sqlite3.open(path));
      expect(today(), hasLength(3));
      expect(minLeft(), 0.75);
      // Due again: 4 of the first set and 1 of the second one.
      expect(store.tomorrow(canSpeak: true), 5 + 4);
      nextDay();
      expect(today(), hasLength(5 + 4));
      expect(minLeft(), 1);
      expect(take(), isFalse, reason: 'the screen may show the last day');
      answerAll();
      expect(take(), isTrue);
      expect(today(), hasLength(4));
    });

    test('stay within the limit after words of an earlier set are deleted', () {
      final one = store.createLesson('One', words(2));
      store.createLesson('Two', words(9, prefix: 'x'));
      setLimit(6);
      answerAll();
      expect(take(), isTrue);
      store.deleteLesson(one);
      expect(today(), hasLength(6));
      expect(minLeft(), 1);
      answerAll();
      // Deleted cards give their place in the limit back, as without any set.
      expect(today(), hasLength(6));
      expect(minLeft(), 1);
      answerAll();
      expect(minLeft(), 0);
      expect(today(), isEmpty);
    });
  });

  group('answers in exercises', () {
    test('are kept by exercise and lesson, from the oldest', () {
      final one = store.createLesson('One', words(3));
      final two = store.createLesson('Two', words(1, prefix: 'x'));
      final [w0, w1, _] = store.items(one);
      final x0 = store.items(two).single;
      notifications = 0;
      final start = now;
      for (final (minute, item, exercise, correct) in [
        (0, w0, Exercise.spelling, false),
        (1, w1, Exercise.spelling, true),
        (2, w0, Exercise.dictation, true),
        (3, w0, Exercise.spelling, true),
        (4, x0, Exercise.spelling, true),
      ]) {
        now = start.add(Duration(minutes: minute));
        store.answerExercise(item.id, exercise, correct: correct);
      }
      expect(notifications, 5);
      ExerciseAnswer at(int minute, bool correct) => (
        day: dayNumber(start),
        at: start.add(Duration(minutes: minute)).millisecondsSinceEpoch,
        correct: correct,
      );
      expect(store.exerciseAnswers(one, Exercise.spelling), {
        w0.id: [at(0, false), at(3, true)],
        w1.id: [at(1, true)],
      });
      expect(store.exerciseAnswers(one, Exercise.dictation), {
        w0.id: [at(2, true)],
      });
    });

    test('do not touch the review', () {
      final lesson = store.createLesson('One', words(3));
      answer(today().first);
      List<Object?> review() => [
        for (final table in ['card', 'answer', 'day'])
          db.select('SELECT * FROM $table').rows,
        names(today()),
        store.wordLevels(lesson),
        store.grownToday(),
      ];
      final before = review();
      for (final item in store.items(lesson)) {
        store.answerExercise(item.id, Exercise.spelling, correct: false);
      }
      expect(count('exercise_answer'), 3);
      expect(review(), before);
    });

    test('are saved as a whole or not at all', () {
      final lesson = store.createLesson('One', words(1));
      final id = store.items(lesson).single.id;
      notifications = 0;
      fillDatabase(db);
      void save() =>
          store.answerExercise(id, Exercise.dictation, correct: true);
      expect(save, throwsA(isA<SqliteException>()));
      expect((notifications, count('exercise_answer')), (0, 0));
      repair(db);
      save();
      expect((notifications, count('exercise_answer')), (1, 1));
    });

    test('a mistake before midnight is corrected right after it', () {
      final lesson = store.createLesson('One', words(1));
      final id = store.items(lesson).single.id;
      ExerciseMark mark() => exerciseMark(
        store.exerciseAnswers(lesson, Exercise.spelling)[id] ?? const [],
      );
      expect(mark(), ExerciseMark.notAsked);
      for (final (time, correct, expected) in [
        (DateTime(2027, 1, 10, 23, 58), false, ExerciseMark.needsWork),
        (DateTime(2027, 1, 10, 23, 59), true, ExerciseMark.needsWork),
        (DateTime(2027, 1, 11), true, ExerciseMark.correct),
      ]) {
        now = time;
        store.answerExercise(id, Exercise.spelling, correct: correct);
        expect(mark(), expected, reason: '$time');
      }
    });
  });

  group('words to fix', () {
    /// All answers of all words, read without the choice that [Store.toFix] makes.
    Map<int, List<PlacedAnswer>> history() {
      final answers = <int, List<PlacedAnswer>>{};
      for (final row in db.select(
        'SELECT item_id, direction AS place, day, at, correct FROM answer '
        'UNION ALL SELECT item_id, exercise, day, at, correct '
        'FROM exercise_answer ORDER BY at',
      )) {
        (answers[row['item_id'] as int] ??= []).add((
          AnswerPlace.values.byName(row['place'] as String),
          (
            day: row['day'] as int,
            at: row['at'] as int,
            correct: row['correct'] == 1,
          ),
        ));
      }
      return answers;
    }

    List<Object> plain(List<WordToFix> words) => [
      for (final word in words)
        (word.item.term, '${word.mistakes}', word.askedAt),
    ];

    List<String> terms(int lesson) => [
      for (final word in store.toFix(lesson)) word.item.term,
    ];

    test('are those that the whole history gives', () {
      final random = Random(158);
      final lessons = [
        store.createLesson('One', words(12)),
        store.createLesson('Two', words(12, prefix: 'x')),
      ];
      setLimit(9);
      var found = 0, left = 0;
      for (var day = 0; day < 25; day++) {
        nextDay(1 + random.nextInt(2));
        void tick() => now = now.add(const Duration(seconds: 1));
        for (final card in today()) {
          // Some cards wait for another day.
          if (random.nextInt(5) == 0) continue;
          tick();
          final again = answer(card, correct: random.nextInt(4) > 0);
          if (again == null) continue;
          tick();
          answer(again, correct: random.nextBool());
        }
        for (final lesson in lessons) {
          for (final item in store.items(lesson)) {
            if (random.nextInt(4) > 0) continue;
            tick();
            store.answerExercise(
              item.id,
              Exercise.values[random.nextInt(2)],
              correct: random.nextInt(4) > 0,
            );
          }
          final words = store.toFix(lesson);
          expect(
            plain(words),
            plain(wordsToFix(store.items(lesson), history())),
            reason: 'day $day',
          );
          found += words.length;
          left += store.items(lesson).length - words.length;
        }
      }
      // Neither list was trivial.
      expect((found > 100, left > 100), (true, true));
    });

    test('leave the list on another day, right after midnight', () {
      final lesson = store.createLesson('One', words(4));
      final first = card('w0', Direction.recognize);
      now = DateTime(2027, 1, 10, 23, 57);
      final again = answer(first, correct: false)!;
      expect(terms(lesson), isEmpty);
      for (final (time, correct, expected) in [
        (DateTime(2027, 1, 10, 23, 58), false, ['w0']),
        (DateTime(2027, 1, 10, 23, 59), true, ['w0']),
        (DateTime(2027, 1, 11), true, <String>[]),
      ]) {
        now = time;
        answer(again, correct: correct);
        expect(terms(lesson), expected, reason: '$time');
      }
    });

    test('are only of this lesson and go away with the word', () {
      final one = store.createLesson('One', words(2));
      final two = store.createLesson('Two', words(1, prefix: 'x'));
      for (final item in [...store.items(one), ...store.items(two)]) {
        now = now.add(const Duration(seconds: 1));
        store.answerExercise(item.id, Exercise.spelling, correct: false);
      }
      expect(
        [terms(one), terms(two)],
        [
          ['w1', 'w0'],
          ['x0'],
        ],
      );
      store.deleteItem(store.items(one).last.id);
      expect(
        [terms(one), terms(two)],
        [
          ['w0'],
          ['x0'],
        ],
      );
    });

    test('have the mistakes that were made before the update', () {
      final old = sqlite3.openInMemory();
      migrate(old, migrations: schemaMigrations.sublist(0, 5));
      old.execute(
        "INSERT INTO lesson VALUES (1, 'One', 0, 0);"
        "INSERT INTO item VALUES (2, 1, 'blumo', '', 0), "
        "(3, 1, 'arbo', '', 1), (4, 1, 'norvo', '', 2);"
        'INSERT INTO card VALUES '
        "(2, 'recognize', 1, 1, 0, 101, 100, 100),"
        "(2, 'recall', 0, 0, 1, 100, 100, 100),"
        "(3, 'recall', 1, 1, 0, 102, 100, 101),"
        "(4, 'listen', 0, 0, 1, 100, 100, 100);"
        'INSERT INTO answer VALUES '
        "(1, 2, 'recognize', 100, 1, 1, NULL),"
        "(2, 2, 'recall', 100, 2, 0, NULL),"
        "(3, 3, 'recall', 100, 3, 0, NULL),"
        "(4, 3, 'recall', 100, 4, 0, NULL),"
        "(5, 3, 'recall', 101, 6, 1, NULL),"
        // Only the first answer was wrong.
        "(6, 4, 'listen', 100, 5, 0, NULL);",
      );
      final word = open(old).toFix(1).single;
      expect(word.item.term, 'blumo');
      expect(word.mistakes, {
        AnswerPlace.recall: (count: 1, day: 100, at: 2, rightOn: null),
      });
    });

    test('change nothing in the review or in the marks of exercises', () {
      final lesson = store.createLesson('One', words(2));
      final id = store.items(lesson).first.id;
      store.answerExercise(id, Exercise.spelling, correct: false);
      List<Object?> saved() => [
        for (final table in ['card', 'answer', 'day', 'exercise_answer'])
          db.select('SELECT * FROM $table').rows,
      ];
      final before = saved();
      notifications = 0;
      expect(terms(lesson), ['w0']);
      expect(saved(), before);
      expect(notifications, 0);
      // Right in the review on a later day does not count in the exercise.
      nextDay();
      answerAll();
      expect(terms(lesson), ['w0']);
      expect(
        exerciseMark(store.exerciseAnswers(lesson, Exercise.spelling)[id]!),
        ExerciseMark.needsWork,
      );
    });
  });

  group('overview', () {
    test('counts what a review of each lesson has', () {
      final one = store.createLesson('One', words(3));
      final two = store.createLesson('Two', words(4, prefix: 'x'));
      final empty = store.createLesson('Three', const []);
      setLimit(8);
      answer(today().first, correct: false);
      answer(today().last);
      final overview = store.overview(canSpeak: true);
      expect(names(overview.cards), names(today()));
      expect(overview.byLesson, {
        for (final id in [one, two]) id: today(lessonId: id).length,
      });
      expect(today(lessonId: empty), isEmpty);
      expect(overview.done, 1);
      expect(overview.minLeft, 7 / 8);
      expect(overview.isFinished, isFalse);
      answerAll();
      expect(store.overview(canSpeak: true).isFinished, isTrue);
      expect(store.overview(canSpeak: true).done, 8);
    });

    test('tomorrow has due cards and new ones within the limit', () {
      store.createLesson('One', words(4));
      setLimit(5);
      answerAll();
      expect(store.tomorrow(canSpeak: true), 10);
      setLimit(0);
      expect(store.tomorrow(canSpeak: true), 5);
      final expected = store.tomorrow(canSpeak: false);
      nextDay();
      expect(store.today(canSpeak: false).cards, hasLength(expected));
    });

    test('tomorrow of one lesson has only its cards', () {
      final one = store.createLesson('One', words(2));
      final two = store.createLesson('Two', words(3, prefix: 'x'));
      int tomorrow(int id) => store.tomorrow(canSpeak: true, lessonId: id);
      answerAll();
      expect((tomorrow(one), tomorrow(two)), (6, 9));
      nextDay();
      expect(today(lessonId: one), hasLength(6));
      answerAll();
      // The next time is in three days.
      expect((tomorrow(one), tomorrow(two)), (0, 0));
      // Each lesson may take the whole limit of new cards.
      store
        ..addItems(one, words(2, prefix: 'y'))
        ..addItems(two, words(2, prefix: 'z'));
      setLimit(4);
      expect((tomorrow(one), tomorrow(two)), (4, 4));
      expect(store.tomorrow(canSpeak: true), 4);
    });
  });

  group('the sentence of a question', () {
    late int lesson;

    setUp(() {
      lesson = store.createLesson('One', const [
        ItemInput('blumo', translations: {'aa': 'a1', 'bb': 'b1'}),
        ItemInput('arfa', translations: {'aa': 'a2', 'bb': 'b2'}),
        ItemInput('arfa nor', translations: {'aa': 'a3', 'bb': 'b3'}),
      ]);
    });

    /// Adds a text where the words with [marked] numbers are marked in every one of [bodies].
    int addText(
      List<String> bodies, {
      List<int> marked = const [0],
      String language = 'aa',
    }) => store.addText(
      lesson,
      LessonText(
        title: '',
        body: bodies.join(' '),
        translation: bodies.join(' '),
        translationLanguage: language,
        length: TextLength.short,
        used: 1,
        total: 3,
        sentences: [
          for (final body in bodies)
            Sentence(
              line: 0,
              body: body,
              translation: 'about $body',
              words: [for (final i in marked) store.items(lesson)[i]],
            ),
        ],
      ),
    );

    String? ask(String term, [Direction direction = Direction.recognize]) =>
        store.sentenceFor(card(term, direction))?.body;

    test('comes with its translation and all places of the word', () {
      addText(['Blumo, blumo ebe!']);
      final sentence = store.sentenceFor(card('blumo', Direction.recognize))!;
      expect(sentence.body, 'Blumo, blumo ebe!');
      expect(sentence.places, [(start: 0, length: 5), (start: 7, length: 5)]);
      expect(sentence.translation, 'about Blumo, blumo ebe!');
      expect(sentence.translationLanguage, 'aa');
      expect(store.sentenceFor(card('blumo', Direction.listen)), isNull);
    });

    test('has no translation if its language was removed', () {
      addText(['Blumo ebe.'], language: 'bb');
      store.removeHintLanguage('bb');
      final sentence = store.sentenceFor(card('blumo', Direction.recognize))!;
      expect(sentence.body, 'Blumo ebe.');
      expect(sentence.translation, isNull);
      expect(sentence.translationLanguage, 'bb');
    });

    test('is taken in the order of texts, then of sentences', () {
      // The ids go down, so they are not the order.
      var id = 1000;
      final path = '${Directory.systemTemp.createTempSync().path}/a.db';
      addTearDown(() => File(path).parent.deleteSync(recursive: true));
      db = sqlite3.open(path);
      store = Store(db, now: () => now, newId: () => id--)
        ..addHintLanguage('aa');
      addTearDown(store.dispose);
      lesson = store.createLesson('One', words(3, prefix: 'blumo'));
      addText(['Blumo0 1.', 'Blumo0 2.']);
      addText(['Blumo0 3.']);
      final seen = <String?>[];
      for (var streak = 0; streak < 6; streak += 2) {
        db.execute('UPDATE card SET streak = ?', [streak]);
        seen.add(ask('blumo0'));
      }
      expect(seen, ['Blumo0 1.', 'Blumo0 2.', 'Blumo0 3.']);
    });

    test(
      'is only one where this word is marked and is not in a longer one',
      () {
        addText(['Arfa ebe.'], marked: [0]);
        expect(ask('arfa'), isNull, reason: 'not marked');
        expect(ask('blumo'), isNull, reason: 'marked but not there');
        addText(['Ebe arfa nor.'], marked: [1, 2]);
        expect(ask('arfa'), isNull);
        expect(ask('arfa nor'), 'Ebe arfa nor.');
      },
    );

    test('of a dialogue: the name is not a place of the word', () {
      store.addText(
        lesson,
        LessonText(
          title: '',
          body: 'Blumo, blumo!\nEbe.',
          translation: 'about\nabout',
          translationLanguage: 'aa',
          length: TextLength.short,
          used: 1,
          total: 3,
          dialogue: (
            woman: 'Blumo',
            man: 'Nor',
            speakers: const [Speaker.man, Speaker.woman],
          ),
          sentences: [
            Sentence(
              line: 0,
              speaker: Speaker.man,
              body: 'Blumo, blumo!',
              translation: 'about',
              words: [store.items(lesson).first],
            ),
            const Sentence(
              line: 1,
              speaker: Speaker.woman,
              body: 'Ebe.',
              translation: 'about',
            ),
          ],
        ),
      );
      final sentence = store.sentenceFor(card('blumo', Direction.recognize))!;
      expect(sentence.places, [(start: 7, length: 5)]);
      expect(ask('blumo', Direction.recall), isNull, reason: 'it is seen');
    });

    test('is not affected by the words of other lessons', () {
      store.createLesson('Two', const [
        ItemInput('ebe blumo', translations: {'aa': 'a4'}),
      ]);
      addText(['Ebe blumo.']);
      expect(ask('blumo'), 'Ebe blumo.');
    });

    test('is found by the mark if two words have one spelling', () {
      store.addItems(lesson, const [
        ItemInput('blumo', translations: {'aa': 'a5'}),
      ]);
      addText(['Blumo ebe.'], marked: [3]);
      final cards = today().where(
        (card) =>
            card.item.term == 'blumo' && card.direction == Direction.recognize,
      );
      expect(
        [for (final card in cards) store.sentenceFor(card)?.body],
        [null, 'Blumo ebe.'],
      );
    });

    test('goes away with its text, the cards stay', () {
      final before = names(today());
      final id = addText(['Blumo ebe.']);
      expect(ask('blumo'), 'Blumo ebe.');
      expect(names(today()), before);
      final other = addText(['Ebe blumo.']);
      store.deleteText(id);
      expect(ask('blumo'), 'Ebe blumo.', reason: 'from another text');
      store.deleteText(other);
      expect(ask('blumo'), isNull);
      expect(names(today()), before);
    });

    test('is back the day after a mistake, even if the app was closed', () {
      final path = '${Directory.systemTemp.createTempSync().path}/a.db';
      addTearDown(() => File(path).parent.deleteSync(recursive: true));
      final first = Store(sqlite3.open(path), now: () => now)
        ..addHintLanguage('aa')
        ..addHintLanguage('bb');
      store = first;
      lesson = store.createLesson('One', words(3, prefix: 'blumo'));
      addText(['Blumo0 ebe.']);
      final again = answer(
        card('blumo0', Direction.recognize),
        correct: false,
      )!;
      expect(store.sentenceFor(again), isNull);
      expect(ask('blumo0'), isNull);
      expect(ask('blumo0', Direction.recall), 'Blumo0 ebe.');
      first.dispose();

      nextDay();
      store = open(sqlite3.open(path));
      expect(ask('blumo0'), 'Blumo0 ebe.');
    });
  });
}
