import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openpagelex/data/models.dart';
import 'package:openpagelex/data/store.dart';
import 'package:openpagelex/ink/ink_level.dart';
import 'package:openpagelex/ink/ink_stage.dart';
import 'package:openpagelex/ink/ink_trail.dart';
import 'package:openpagelex/screens/lesson.dart';
import 'package:openpagelex/screens/lessons.dart';
import 'package:openpagelex/study/exercise.dart';
import 'package:openpagelex/study/schedule.dart';
import 'package:openpagelex/study/word_level.dart';
import 'package:openpagelex/theme/theme.dart';
import 'package:openpagelex/widgets/app_card.dart';
import 'package:openpagelex/widgets/note.dart';
import 'package:openpagelex/widgets/word_levels.dart';
import 'package:sqlite3/sqlite3.dart';

import '../helpers.dart';

void main() {
  const fresh = WordLevel.fresh, started = WordLevel.started;
  const growing = WordLevel.growing, learned = WordLevel.learned;

  late Database db;
  late Store store;

  setUp(() {
    db = sqlite3.openInMemory();
    store = readyStore(db: db);
  });

  /// Gives the cards of a word their levels, in the order of [Direction].
  void setLevels(int id, List<WordLevel> levels) {
    for (final (i, level) in levels.indexed) {
      db.execute(
        'UPDATE card SET step = ?, introduced_on = ?, last_on = ?, due_on = ? '
        'WHERE item_id = ? AND direction = ?',
        [
          const [0, 1, 2, 4][level.index],
          ...List.filled(2, level == fresh ? null : 10),
          level == fresh ? null : 99999,
          id,
          Direction.values[i].name,
        ],
      );
    }
  }

  var time = 0;

  /// A mistake in [place], yesterday or, with a right answer after it, today.
  void addMistake(int id, AnswerPlace place, {bool isRightToday = false}) {
    final day = dayNumber(testNow()) - (isRightToday ? 0 : 1);
    void add(int correct) => db.execute(
      place.isReview
          ? 'INSERT INTO answer (item_id, direction, day, at, correct) '
                'VALUES (?, ?, ?, ?, ?)'
          : 'INSERT INTO exercise_answer (item_id, exercise, day, at, correct) '
                'VALUES (?, ?, ?, ?, ?)',
      [id, place.name, day, time++, correct],
    );
    if (place.isReview) {
      db.execute(
        'UPDATE card SET last_on = ?, wrong_on = ? '
        'WHERE item_id = ? AND direction = ?',
        [day, day, id, place.name],
      );
      // The first answer only introduces the word.
      add(1);
    }
    add(0);
    if (isRightToday) add(1);
  }

  /// A lesson with that many learned, growing, started and new words.
  int addLesson(List<int> counts, {String title = 'Lesson 1'}) {
    final total = counts.reduce((a, b) => a + b);
    final lesson = store.createLesson(title, [
      for (var i = 0; i < total; i++)
        ItemInput('w$i', translations: {'yy': 't$i'}),
    ]);
    final items = store.items(lesson).iterator;
    for (final (i, level) in [learned, growing, started, fresh].indexed) {
      for (var n = 0; n < counts[i]; n++) {
        items.moveNext();
        setLevels(items.current.id, List.filled(3, level));
      }
    }
    return lesson;
  }

  Future<void> openLesson(WidgetTester t, int id, {double height = 1000}) =>
      pumpApp(t, store: store, home: LessonScreen(id), height: height);

  /// The words under the tube as they are read aloud.
  Finder progress(String label) => find.descendant(
    of: find.byType(LessonProgress),
    matching: find.byWidgetPredicate(
      (w) => w is Text && w.semanticsLabel == label,
    ),
  );

  /// The colors of the dots in them.
  List<Color?> dots(WidgetTester t) => [
    for (final box in t.widgetList<DecoratedBox>(
      find.descendant(
        of: find.byType(LessonProgress),
        matching: find.byType(DecoratedBox),
      ),
    ))
      (box.decoration as BoxDecoration).color,
  ];

  /// The levels of the lesson as they are read aloud.
  List<String> numbers(WidgetTester t) => [
    for (final element
        in find
            .descendant(
              of: find.byType(LessonLevels),
              matching: find.byWidgetPredicate(
                (w) =>
                    w is Semantics &&
                    RegExp(r'^\d').hasMatch(w.properties.label ?? ''),
              ),
            )
            .evaluate())
      (element.widget as Semantics).properties.label!,
  ];

  group('the progress of a lesson in the list', () {
    for (final (counts, en, ru) in const [
      (
        [0, 0, 0, 34],
        'Not started yet\u00a0· 34\u00a0words',
        'Ещё не начинали\u00a0· 34\u00a0слова',
      ),
      (
        [0, 9, 37, 74],
        'Covered\u00a046 of\u00a0120',
        'Прошли\u00a046 из\u00a0120',
      ),
      ([0, 64, 56, 0], 'Covered all\u00a0120', 'Прошли все\u00a0120'),
      (
        [20, 31, 34, 35],
        'Covered\u00a085 of\u00a0120, learned\u00a020',
        'Прошли\u00a085 из\u00a0120, выучили\u00a020',
      ),
      (
        [52, 40, 28, 0],
        'Covered all\u00a0120, learned\u00a052',
        'Прошли все\u00a0120, выучили\u00a052',
      ),
      ([0, 0, 1, 0], 'Covered\u00a01 of\u00a01', 'Прошли\u00a01 из\u00a01'),
      (
        [21, 0, 0, 0],
        'All words learned\u00a0· 21\u00a0words',
        'Все слова выучены\u00a0· 21\u00a0слово',
      ),
      ([0, 0, 0, 0], 'No words', 'Нет слов'),
    ]) {
      testWidgets(en, (t) async {
        addLesson(counts);
        for (final (locale, line, tab) in [
          ('en', en, 'Lessons'),
          ('ru', ru, 'Параграфы'),
        ]) {
          t.platformDispatcher.localesTestValue = [Locale(locale)];
          await t.pumpWidget(const SizedBox());
          await pumpApp(t, store: store);
          await tapOn(t, find.text(tab).last);
          expect(
            counts.any((count) => count > 0) ? progress(line) : find.text(line),
            findsOneWidget,
          );
        }
        expect(
          find.byType(LessonTrail),
          counts.any((count) => count > 0) ? findsOneWidget : findsNothing,
        );
        expect(
          find.byType(LevelMark),
          counts.first == 21 ? findsOneWidget : findsNothing,
        );
      });
    }

    testWidgets('has the texts too and is read with the title', (t) async {
      final semantics = t.ensureSemantics();
      store
        ..addText(addLesson([2, 0, 0, 0]), testStory)
        ..addText(addLesson([1, 1, 0, 0], title: 'Lesson 2'), testStory);
      await pumpApp(t, store: store);
      await tapOn(t, find.text('Lessons').last);
      for (final card in [
        'Lesson 1\nAll words learned\u00a0· 2\u00a0words, 1\u00a0text',
        'Lesson 2\nCovered all\u00a02, learned\u00a01\n1\u00a0text',
      ]) {
        expect(find.bySemanticsLabel(card), findsOneWidget);
      }
      semantics.dispose();
    });
  });

  group('a lesson', () {
    for (final (counts, line, colors) in const [
      ([0, 0, 0, 34], 'Not started yet', 0),
      ([0, 9, 37, 74], 'Covered\u00a046 of\u00a0120', 1),
      ([20, 31, 34, 35], 'Covered\u00a085 of\u00a0120, learned\u00a020', 2),
      ([52, 40, 28, 0], 'Covered all\u00a0120, learned\u00a052', 2),
    ]) {
      testWidgets('says once: $line', (t) async {
        final semantics = t.ensureSemantics();
        final id = addLesson(counts);
        store.addText(id, testStory);
        for (final brightness in Brightness.values) {
          await t.pumpWidget(const SizedBox());
          await pumpApp(
            t,
            store: store,
            home: LessonScreen(id),
            brightness: brightness,
          );
          expect(progress(line), findsOneWidget);
          final c = AppTheme.of(t.element(find.byType(LessonLevels)));
          expect(dots(t), [c.inkCovered, c.inkLearned].take(colors));
          final read = readingOrder(t).join('\n');
          expect(line.allMatches(read), hasLength(1));
          expect(read, isNot(contains('\uFFFC')));
        }
        semantics.dispose();
      });
    }

    testWidgets('is the same in the list, and a learned one has its dot', (
      t,
    ) async {
      addLesson([2, 0, 0, 0]);
      await pumpApp(t, store: store);
      await tapOn(t, find.text('Lessons').last);
      final c = AppTheme.of(t.element(find.byType(LessonTrail)));
      expect(dots(t), [c.inkLearned]);
      expect(t.getSize(find.byType(LessonTrail)).height, Sizes.trail);
    });

    testWidgets('keeps a dot with its word', (t) async {
      for (var width = 120.0; width < 330; width += 6) {
        await pumpApp(
          t,
          home: Center(
            child: SizedBox(
              width: width,
              child: LessonProgress(
                const {learned: 20, growing: 31, started: 34, fresh: 35},
                style: AppText.sub,
                width: width,
              ),
            ),
          ),
        );
        for (final word in ['Covered\u00a085', 'learned\u00a020']) {
          final part = find.byWidgetPredicate(
            (w) =>
                w is RichText &&
                w.text.toPlainText(includePlaceholders: false) == word,
          );
          expect(t.getSize(part).height, lessThan(AppText.sub.fontSize! * 1.6));
        }
      }
    });

    for (final locale in ['en', 'ru']) {
      testWidgets('no line is a number alone or begins with a dot: $locale', (
        t,
      ) async {
        t.platformDispatcher.localesTestValue = [Locale(locale)];
        for (final counts in [
          [0, 0, 0, 34],
          [0, 9, 37, 74],
          [20, 31, 34, 35],
          [310, 240, 200, 500],
          [52, 40, 28, 0],
          [21, 0, 0, 0],
        ]) {
          store.addText(addLesson(counts), testStory);
        }
        for (final scale in [1.0, 2.0, 3.0]) {
          await t.pumpWidget(const SizedBox());
          await pumpApp(
            t,
            store: store,
            home: const LessonsScreen(),
            textScale: scale,
            height: 4000,
          );
          final all = find.byType(LessonProgress);
          expect(all, findsNWidgets(6));
          for (final progress in all.evaluate()) {
            final width = progress.size!.width;
            for (final element
                in find
                    .descendant(
                      of: find.byWidget(progress.widget),
                      matching: find.byType(RichText),
                    )
                    .evaluate()) {
              final text = element.renderObject! as RenderParagraph;
              final plain = text.text.toPlainText();
              expect(text.size.width, lessThanOrEqualTo(width));
              final lines = <double, String>{};
              for (var i = 0; i < plain.length; i++) {
                // A dot with its word is on some line whole.
                if (plain[i] == '\uFFFC' || plain[i] == '\n') continue;
                final [box, ...] = text.getBoxesForSelection(
                  TextSelection(baseOffset: i, extentOffset: i + 1),
                );
                lines[box.top] = (lines[box.top] ?? '') + plain[i];
              }
              for (final line in lines.values) {
                expect(
                  line.trim(),
                  isNot(matches(RegExp(r'^(·|[\d,]+$)'))),
                  reason: '$scale: $plain',
                );
              }
            }
          }
          expect(t.takeException(), isNull);
        }
      });
    }

    testWidgets('has the number of words on every level', (t) async {
      await openLesson(t, addLesson([1, 2, 0, 3]));
      expect(numbers(t), ['1 Learned', '2 Growing', '0 Started', '3 New']);
      expect(progress('Covered all\u00a03, learned\u00a01'), findsNothing);
      expect(
        progress('Covered\u00a03 of\u00a06, learned\u00a01'),
        findsOneWidget,
      );
      expect(
        [
          for (final card in find.byType(AppCard).evaluate())
            t
                .widget<LevelMark>(
                  find.descendant(
                    of: find.byWidget(card.widget),
                    matching: find.byType(LevelMark),
                  ),
                )
                .level,
        ],
        [
          learned,
          growing,
          growing,
          fresh,
          fresh,
          fresh,
        ].take(find.byType(AppCard).evaluate().length),
      );
    });

    testWidgets('counts added, edited and deleted words', (t) async {
      final id = addLesson([1, 1, 0, 0]);
      final [first, second] = store.items(id);
      await openLesson(t, id);
      expect(numbers(t), ['1 Learned', '1 Growing', '0 Started', '0 New']);
      store.updateItem(first.id, const ItemInput('edited'));
      await t.pumpAndSettle();
      expect(numbers(t), ['1 Learned', '1 Growing', '0 Started', '0 New']);
      store.addItems(id, const [ItemInput('new')]);
      await t.pumpAndSettle();
      expect(numbers(t), ['1 Learned', '1 Growing', '0 Started', '1 New']);
      store.deleteItem(second.id);
      await t.pumpAndSettle();
      expect(numbers(t), ['1 Learned', '0 Growing', '0 Started', '1 New']);
    });

    testWidgets('that is learned looks finished until a word is forgotten or '
        'added', (t) async {
      final semantics = t.ensureSemantics();
      final id = addLesson([2, 0, 0, 0]);
      final finished = find.descendant(
        of: find.byType(LessonLevels),
        matching: find.byType(Blot),
      );
      await openLesson(t, id);
      expect(finished, findsOneWidget);
      expect(numbers(t), isEmpty);
      expect(
        readingOrder(t),
        contains(
          'Levels of words\nAll words learned\n'
          'They will still come back for review now and then.',
        ),
      );
      final trail = t.state(find.byType(LessonTrail));

      store.addItems(id, const [ItemInput('new')]);
      await t.pumpAndSettle();
      expect(finished, findsNothing);
      expect(numbers(t), ['2 Learned', '0 Growing', '0 Started', '1 New']);
      expect(t.state(find.byType(LessonTrail)), same(trail));
      store.deleteItem(store.items(id).last.id);
      await t.pumpAndSettle();
      expect(finished, findsOneWidget);

      db.execute('UPDATE card SET due_on = 1');
      store.answer(
        store.today(canSpeak: false).cards.first,
        correct: false,
        canSpeak: false,
      );
      await t.pumpAndSettle();
      expect(finished, findsNothing);
      expect(numbers(t), ['1 Learned', '1 Growing', '0 Started', '0 New']);
      semantics.dispose();
    });

    testWidgets('that is not started says so', (t) async {
      await openLesson(t, addLesson([0, 0, 0, 2]));
      expect(progress('Not started yet'), findsOneWidget);
      expect(numbers(t).last, '2 New');
    });

    testWidgets('without words has neither the tube nor numbers', (t) async {
      await openLesson(t, addLesson([0, 0, 0, 0]));
      expect(find.byType(LessonLevels), findsNothing);
      expect(find.byType(LessonTrail), findsNothing);
    });

    for (final (width, scale, columns) in [
      (600.0, 1.0, 4),
      (320.0, 1.0, 2),
      (393.0, 1.5, 2),
      (393.0, 3.0, 1),
      (320.0, 3.0, 1),
    ]) {
      testWidgets('has its numbers in columns: $columns, $width x$scale', (
        t,
      ) async {
        await pumpApp(
          t,
          store: store,
          home: LessonScreen(addLesson([60, 40, 0, 20])),
          width: width,
          height: 1400,
          textScale: scale,
        );
        final marks = [
          for (final mark
              in find
                  .descendant(
                    of: find.byType(LessonLevels),
                    matching: find.byType(LevelMark),
                  )
                  .evaluate())
            t.getTopLeft(find.byWidget(mark.widget)),
        ];
        expect(marks.map((place) => place.dx.round()).toSet().length, columns);
        expect(
          marks.map((place) => place.dy.round()).toSet().length,
          4 ~/ columns,
        );
      });
    }
  });

  group('a word', () {
    /// Opens the panel of a word whose cards have [levels].
    Future<void> openWord(
      WidgetTester t,
      List<WordLevel> levels, {
      ItemInput word = const ItemInput('aba', translations: {'yy': 'one'}),
      double height = 1000,
    }) async {
      final id = store.createLesson('Lesson 1', [word]);
      setLevels(store.items(id).single.id, levels);
      await openLesson(t, id, height: height);
      await tapOn(t, find.text(word.term));
    }

    List<String> block(WidgetTester t) {
      final read = readingOrder(t);
      final start = read.indexOf('Level of the word');
      return start < 0 ? [] : read.sublist(start + 1, start + 5);
    }

    const follows = 'The word’s level follows its weakest side: ';
    for (final (name, levels, title, meaning, line) in const [
      ('new', [fresh, fresh, fresh], 'New', 'Not shown yet', null),
      ('started', [started, fresh, fresh], 'Started', 'You have met it', null),
      (
        'with two weak sides',
        [learned, growing, growing],
        'Growing',
        'You recall it on different days',
        '${follows}Recall and Listen.',
      ),
      (
        'with a voice that came later',
        [learned, learned, started],
        'Started',
        'You have met it',
        '${follows}Listen.',
      ),
      (
        'learned',
        [learned, learned, learned],
        'Learned',
        'You remember it after a week’s break',
        null,
      ),
    ]) {
      testWidgets(name, (t) async {
        final semantics = t.ensureSemantics();
        await openWord(t, levels);
        String of(WordLevel level) =>
            const ['New', 'Started', 'Growing', 'Learned'][level.index];
        expect(block(t), [
          '$title\n$meaning',
          'Recognize: ${of(levels[0])}',
          'Recall: ${of(levels[1])}',
          'Listen: ${of(levels[2])}',
        ]);
        expect(
          find.textContaining(follows),
          line == null ? findsNothing : findsOneWidget,
        );
        if (line != null) expect(find.text(line), findsOneWidget);
        expect(find.textContaining('Recall starts'), findsNothing);
        semantics.dispose();
      });
    }

    testWidgets('without a main translation waits for it in Recall', (t) async {
      final semantics = t.ensureSemantics();
      await openWord(t, const [
        growing,
        fresh,
        growing,
      ], word: const ItemInput('aba'));
      expect(block(t).first, startsWith('Growing'));
      expect(
        find.text(
          'Recall starts when the word has a translation into the main '
          'language.',
        ),
        findsOneWidget,
      );
      expect(find.textContaining(follows), findsNothing);
      semantics.dispose();
    });

    testWidgets('whose Recall has started waits for nothing', (t) async {
      await openWord(t, const [
        growing,
        started,
        growing,
      ], word: const ItemInput('aba'));
      expect(find.textContaining('Recall starts'), findsNothing);
    });

    const recognize = AnswerPlace.recognize, recall = AnswerPlace.recall;
    const listen = AnswerPlace.listen, spelling = AnswerPlace.spelling;
    const dictation = AnswerPlace.dictation;
    const one = 'It leaves the list after a correct answer on another\u00a0day';
    const many =
        'It leaves the list after correct answers on another\u00a0day:';
    const today =
        'Correct today. We’ll check on another\u00a0day, and it leaves the '
        'list.';
    const ruOne = 'Уйдёт после верного ответа в другой\u00a0день';
    const ruMany = 'Уйдёт после верных ответов в другой\u00a0день:';
    for (final (places, rightToday, en, ru) in const [
      (
        [recognize],
        <AnswerPlace>[],
        'Mistake in: “Recognize”. $one in review or in Spelling.',
        'Ошибка: «Узнавание». $ruOne в повторении или в «Написании».',
      ),
      (
        [listen],
        <AnswerPlace>[],
        'Mistake in: “Listen”. $one in a Listen card or in Dictation.',
        'Ошибка: «На\u00a0слух». $ruOne на слух в повторении или в «Диктанте».',
      ),
      (
        [spelling, dictation],
        <AnswerPlace>[],
        'Mistakes in: “Spelling”, “Dictation”. $many in Spelling and in '
            'Dictation.',
        'Ошибки: «Написание», «Диктант». $ruMany в «Написании» и в '
            '«Диктанте».',
      ),
      // One answer in the exercise makes up for all of them.
      (
        [recognize, recall, spelling],
        <AnswerPlace>[],
        'Mistakes in: “Recognize”, “Recall”, “Spelling”. $one in Spelling.',
        'Ошибки: «Узнавание», «Вспоминание», «Написание». $ruOne в '
            '«Написании».',
      ),
      (
        [listen, dictation],
        <AnswerPlace>[],
        'Mistakes in: “Listen”, “Dictation”. $one in Dictation.',
        'Ошибки: «На\u00a0слух», «Диктант». $ruOne в «Диктанте».',
      ),
      (
        [recognize, recall],
        <AnswerPlace>[],
        'Mistakes in: “Recognize”, “Recall”. $many in review or in Spelling.',
        'Ошибки: «Узнавание», «Вспоминание». $ruMany в повторении или в '
            '«Написании».',
      ),
      (
        <AnswerPlace>[],
        [recognize],
        'Mistake in: “Recognize”. $today',
        'Ошибка: «Узнавание». Сегодня верно. Проверим в другой\u00a0день, и '
            'слово уйдёт из доработки.',
      ),
      (
        [spelling],
        [dictation],
        'Mistakes in: “Spelling”, “Dictation”. $many in Spelling and in '
            'Dictation.',
        'Ошибки: «Написание», «Диктант». $ruMany в «Написании» и в '
            '«Диктанте».',
      ),
    ]) {
      testWidgets('to fix: $en', (t) async {
        for (final (locale, lead, text) in [
          ('en', 'To fix.', en),
          ('ru', 'На доработке.', ru),
        ]) {
          t.platformDispatcher.localesTestValue = [Locale(locale)];
          await t.pumpWidget(const SizedBox());
          final id = store.createLesson('Lesson 1', const [
            ItemInput('aba', translations: {'yy': 'one'}),
          ]);
          final item = store.items(id).single.id;
          for (final place in places) {
            addMistake(item, place);
          }
          for (final place in rightToday) {
            addMistake(item, place, isRightToday: true);
          }
          await openLesson(t, id);
          await tapOn(t, find.text('aba').last);
          final note = t.widget<Note>(find.byType(Note));
          expect((note.lead, note.text), (lead, text));
        }
      });
    }

    const add = 'No Yoyish translation: add it';
    const other = {'zz-Aaaa': 'one'};
    const byEar = '$one in a Listen card or in Dictation.';
    for (final (translations, places, text) in const [
      (other, [recall], 'Mistake in: “Recall”. $add.'),
      (other, [spelling], 'Mistake in: “Spelling”. $add.'),
      (other, [recall, listen], 'Mistakes in: “Recall”, “Listen”. $add.'),
      (
        other,
        [recognize],
        'Mistake in: “Recognize”. $add or answer in review.',
      ),
      (
        other,
        [recognize, listen],
        'Mistakes in: “Recognize”, “Listen”. $add or answer in review.',
      ),
      (other, [listen], 'Mistake in: “Listen”. $byEar'),
      // The review cannot ask such a word either.
      (<String, String>{}, [recognize], 'Mistake in: “Recognize”. $add.'),
      (
        <String, String>{},
        [recognize, listen],
        'Mistakes in: “Recognize”, “Listen”. $add.',
      ),
      (<String, String>{}, [listen], 'Mistake in: “Listen”. $byEar'),
      // A language that is not a hint any more.
      ({'qq': 'one'}, [recognize], 'Mistake in: “Recognize”. $add.'),
    ]) {
      testWidgets('to fix with $translations only: $text', (t) async {
        store.addHintLanguage('zz-Aaaa');
        final id = store.createLesson('Lesson 1', [
          ItemInput('aba', translations: translations),
        ]);
        for (final place in places) {
          addMistake(store.items(id).single.id, place);
        }
        await openLesson(t, id);
        await tapOn(t, find.text('aba').last);
        expect(t.widget<Note>(find.byType(Note)).text, text);
      });
    }

    testWidgets('without mistakes has no note', (t) async {
      await openWord(t, const [growing, growing, growing]);
      expect(find.byType(WordLevels), findsOneWidget);
      expect(find.byType(Note), findsNothing);
    });

    testWidgets('that is not saved has no level', (t) async {
      await openLesson(t, addLesson([0, 0, 0, 0]));
      await tapOn(t, find.text('Add a word'));
      expect(find.byType(WordLevels), findsNothing);
    });
  });

  /// The test font is much wider than the real one, so this checks the rule, not the real look.
  void expectWhole(WidgetTester t, Type block) {
    final texts = t.renderObjectList<RenderParagraph>(
      find.descendant(of: find.byType(block), matching: find.byType(RichText)),
    );
    expect(texts, isNotEmpty);
    for (final text in texts) {
      expect(
        text.getMinIntrinsicWidth(double.infinity),
        lessThanOrEqualTo(text.constraints.maxWidth),
        reason: text.text.toPlainText(),
      );
    }
  }

  group('no overflow and every word is whole:', () {
    for (final locale in ['en', 'ru']) {
      for (final width in [320.0, 393.0]) {
        for (final scale in [1.0, 1.5, 3.0]) {
          testWidgets('$locale, $width, x$scale', (t) async {
            t.platformDispatcher.localesTestValue = [Locale(locale)];
            final id = store.createLesson(longWord, [
              for (final term in [longWord, longPhrase])
                ItemInput(term, translations: {'yy': longPhrase}),
            ]);
            final [first, second] = store.items(id);
            for (final item in [first, second]) {
              setLevels(item.id, List.filled(3, learned));
            }
            addMistake(second.id, AnswerPlace.listen);
            addMistake(second.id, AnswerPlace.spelling);
            await pumpApp(
              t,
              store: store,
              width: width,
              height: 9000,
              textScale: scale,
            );
            await tapOn(
              t,
              find.text(locale == 'en' ? 'Lessons' : 'Параграфы').last,
            );
            expectWhole(t, LessonProgress);
            for (final (one, two) in [
              (fresh, fresh),
              (started, fresh),
              (learned, fresh),
              (learned, started),
              (learned, learned),
            ]) {
              setLevels(first.id, List.filled(3, one));
              setLevels(second.id, List.filled(3, two));
              for (final title in [longPhrase, longWord]) {
                store.renameLesson(id, title);
                await t.pumpAndSettle();
                expectWhole(t, LessonProgress);
              }
            }
            await tapOn(t, find.text(longWord));
            expectWhole(t, LessonLevels);
            setLevels(second.id, [learned, growing, growing]);
            // Tells the screen about it.
            store.renameLesson(id, longPhrase);
            await t.pumpAndSettle();
            expectWhole(t, LessonLevels);
            final cards = find.byType(AppCard);
            // With the one that offers to fix words.
            expect(cards, findsNWidgets(3));
            expect(t.getSize(cards.first).width, width - 32);
            await t.tap(cards.last);
            await t.pumpAndSettle();
            expect(find.byType(Note), findsOneWidget);
            expectWhole(t, WordLevels);
          });
        }
      }
    }
  });
}
