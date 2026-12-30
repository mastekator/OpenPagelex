import 'package:flutter/cupertino.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openpagelex/data/models.dart';
import 'package:openpagelex/data/store.dart';
import 'package:openpagelex/l10n/app_localizations.dart';
import 'package:openpagelex/screens/exercise_result.dart';
import 'package:openpagelex/screens/lesson.dart';
import 'package:openpagelex/screens/no_voice.dart';
import 'package:openpagelex/screens/review.dart';
import 'package:openpagelex/screens/words_to_fix.dart';
import 'package:openpagelex/study/exercise.dart';
import 'package:openpagelex/widgets/app_button.dart';
import 'package:openpagelex/widgets/app_card.dart';
import 'package:openpagelex/widgets/ink_bars.dart';
import 'package:openpagelex/widgets/nav_bar.dart';
import 'package:openpagelex/widgets/word_row.dart';

import '../helpers.dart';

// All words are made up.
void main() {
  // The test font is much wider than a real one.
  setUpAll(() async {
    final font = rootBundle.load('assets/fonts/ShantellSans.ttf');
    for (final family in [
      'ShantellSans',
      'CupertinoSystemText',
      'CupertinoSystemDisplay',
    ]) {
      await (FontLoader(family)..addFont(font)).load();
    }
  });

  final row = find.byType(WordsToFixCard);
  final list = find.byType(WordsToFixScreen);
  final series = find.byType(ReviewScreen);
  final result = find.byType(ExerciseResultScreen);
  const spelling = Exercise.spelling, dictation = Exercise.dictation;
  late DateTime now;
  late Store store;
  late int lesson;
  late FakePhoneVoice phone;

  /// Later answers have a later time.
  var minute = 0;

  /// The word number [i], from 1.
  String word(int i) => 'w${'$i'.padLeft(3, '0')}';
  Item item(int i) => store.items(lesson)[i - 1];

  void create(
    int count, {
    Set<int> withoutTranslation = const {},
    String Function(int)? term,
  }) {
    now = DateTime(2030, 1, 10, 12);
    store = readyStore(
      hints: ['yy', if (withoutTranslation.isNotEmpty) 'zz-Aaaa'],
      now: () => now,
    );
    lesson = store.createLesson('Lesson 1', [
      for (var i = 1; i <= count; i++)
        ItemInput(
          (term ?? word)(i),
          translations: {
            if (withoutTranslation.contains(i))
              'zz-Aaaa': 'z$i'
            else
              'yy': 'tr$i',
          },
        ),
    ]);
  }

  /// An answer to the word number [i], [daysAgo].
  void answered(
    int i,
    Exercise exercise, {
    bool correct = false,
    int daysAgo = 1,
  }) {
    final today = now;
    now = DateTime(2030, 1, 10 - daysAgo, 8, minute++);
    store.answerExercise(item(i).id, exercise, correct: correct);
    now = today;
  }

  /// A mistake in the review yesterday. The first answer there only introduces the word.
  void wrongInReview(int i, Direction direction) {
    final today = now;
    for (var time = 0; time < 2; time++) {
      now = DateTime(2030, 1, 9, 8, minute++);
      store.answer(
        StudyCard(
          item: item(i),
          direction: direction,
          language: 'yy',
          progress: const Progress(),
          isTyped: false,
        ),
        correct: false,
        canSpeak: true,
      );
    }
    now = today;
  }

  Future<void> open(
    WidgetTester t, {
    Widget? home,
    bool hasVoice = true,
    double textScale = 1,
    Size size = const Size(393, 852),
    Brightness brightness = Brightness.light,
  }) async {
    phone = FakePhoneVoice(voices: [if (hasVoice) FakePhoneVoice.xaxa]);
    await pumpApp(
      t,
      now: () => now,
      store: store,
      voice: phone,
      textScale: textScale,
      width: size.width,
      height: size.height,
      brightness: brightness,
      home: home ?? LessonScreen(lesson),
    );
    await t.pumpAndSettle();
  }

  Future<void> openList(
    WidgetTester t, {
    bool hasVoice = true,
    double textScale = 1,
  }) => open(
    t,
    home: WordsToFixScreen(lesson),
    hasVoice: hasVoice,
    textScale: textScale,
    size: const Size(393, 5000),
  );

  /// Everything the row says and its button.
  (String, String?) rowOf(WidgetTester t) {
    final button = find.descendant(of: row, matching: find.byType(AppButton));
    final label = button.evaluate().isEmpty
        ? null
        : t.widget<AppButton>(button).label;
    return (
      [
        for (final text in t.widgetList<RichText>(
          find.descendant(of: row, matching: find.byType(RichText)),
        ))
          if (text.text.toPlainText() != label) text.text.toPlainText(),
      ].join('\n'),
      label,
    );
  }

  List<(String, AppButtonKind)> buttons(WidgetTester t) => [
    for (final button in t.widgetList<AppButton>(find.byType(AppButton)))
      (button.label, button.kind),
  ];
  Finder button(String label) => find.widgetWithText(AppButton, label);

  /// The words of the list with their marks.
  Map<String, List<String>> marks(WidgetTester t) => {
    for (final card in find.byType(AppCard).evaluate())
      t
          .widget<RichText>(
            find
                .descendant(
                  of: find.byWidget(card.widget),
                  matching: find.byType(RichText),
                )
                .first,
          )
          .text
          .toPlainText(): [
        for (final mark in t.widgetList<WordMark>(
          find.descendant(
            of: find.byWidget(card.widget),
            matching: find.byType(WordMark),
          ),
        ))
          mark.text,
      ],
  };

  bool isRu() => store.setting(Setting.interfaceLanguage) == 'ru';

  /// The questions whose answers were called "Fixed".
  final fixed = <(String, Exercise)>[];

  /// Answers [count] questions, or all of them. [wrong] and [silent] have a word with its exercise.
  /// Returns the questions in the order they were asked.
  Future<List<(String, Exercise)>> answer(
    WidgetTester t, {
    Set<(String, Exercise)> wrong = const {},
    Set<(String, Exercise)> silent = const {},
    int count = 100,
  }) async {
    final asked = <(String, Exercise)>[];
    fixed.clear();
    while (asked.length < count && series.evaluate().isNotEmpty) {
      final byTranslation = [
        for (final item in store.items(lesson))
          if (item.translations['yy'] case final text?
              when find.text(text).evaluate().isNotEmpty)
            item.term,
      ].firstOrNull;
      final question = byTranslation == null
          ? (phone.words.last! as String, dictation)
          : (byTranslation, spelling);
      asked.add(question);
      now = now.add(const Duration(seconds: 1));
      if (byTranslation == null) {
        final isSilent = silent.contains(question);
        await phone.finished(isSilent ? 'failed' : 'spoken');
        // The next word is already being read. Without a sign from the phone it would be skipped too, if
        // the blots move for long.
        if (phone.words.last != question.$1) await phone.started();
        await t.pumpAndSettle();
        if (isSilent) continue;
      }
      if (wrong.contains(question)) {
        await tapOn(t, find.text(isRu() ? 'Не знаю' : 'I don’t know'));
      } else {
        await t.enterText(find.byType(CupertinoTextField), question.$1);
        await t.pump();
        await tapOn(t, button(isRu() ? 'Проверить' : 'Check'));
      }
      if (find.text(isRu() ? 'Доработано' : 'Fixed').evaluate().isNotEmpty) {
        fixed.add(question);
      }
      await tapOn(t, find.text(isRu() ? 'Дальше' : 'Next'));
    }
    return asked;
  }

  const primary = AppButtonKind.primary;
  const secondary = AppButtonKind.secondary;
  const quiet = AppButtonKind.quiet;

  group('in the lesson:', () {
    testWidgets('no row without such words', (t) async {
      create(3);
      answered(1, spelling);
      answered(1, spelling, correct: true, daysAgo: 0);
      answered(2, spelling, correct: true);
      now = now.add(const Duration(days: 1));
      store.answerExercise(item(1).id, spelling, correct: true);
      await open(t);
      expect(rowOf(t), ('', null));
      expect(find.textContaining('To fix'), findsNothing);
    });

    testWidgets('the numbers', (t) async {
      final semantics = t.ensureSemantics();
      create(30);
      for (var i = 1; i <= 26; i++) {
        answered(i, spelling, daysAgo: i < 24 ? 2 : 0);
      }
      await open(t);
      expect(rowOf(t), ('To fix\n26\u00a0words', 'Fix 10'));
      expect(find.bySemanticsLabel('To fix\n26\u00a0words'), findsOneWidget);
      expect(find.bySemanticsLabel('Fix 10\u00a0words'), findsOneWidget);
      semantics.dispose();

      // The row changes with the answers.
      for (var i = 1; i <= 23; i++) {
        answered(i, spelling, correct: true);
      }
      answered(24, spelling, correct: true, daysAgo: 0);
      await t.pumpAndSettle();
      expect(rowOf(t), ('To fix\n3\u00a0words, 1\u00a0correct today', 'Fix 2'));
      answered(25, spelling, correct: true, daysAgo: 0);
      answered(26, spelling, correct: true, daysAgo: 0);
      await t.pumpAndSettle();
      expect(rowOf(t), (
        'To fix\n'
            '3\u00a0words. That’s all for today, we’ll check on another\u00a0day.',
        null,
      ));
    });

    testWidgets('all words wait for a voice', (t) async {
      create(2);
      answered(1, dictation);
      answered(2, dictation);
      await open(t, hasVoice: false);
      expect(rowOf(t), (
        'To fix\n2\u00a0words. Nothing can read Xaxish aloud yet',
        null,
      ));
    });

    testWidgets('the list and the questions open over the tabs', (t) async {
      create(3);
      answered(1, spelling);
      // The real app with its tabs.
      phone = FakePhoneVoice();
      await pumpApp(t, now: () => now, store: store, voice: phone, height: 852);
      await tapOn(t, find.text('Lessons').last);
      await tapOn(t, find.text('Lesson 1'));
      final tab = find.text('Settings');
      expect(tab.hitTestable(), findsOneWidget);
      await tapOn(t, find.text('1\u00a0word'));
      expect(list, findsOneWidget);
      expect(tab.hitTestable(), findsNothing);
      await tapOn(t, find.bySemanticsLabel('Lesson').last);
      expect(list, findsNothing);
      await tapOn(t, button('Fix 1'));
      expect(series, findsOneWidget);
      expect(tab.hitTestable(), findsNothing);
      await answer(t);
      expect(result, findsOneWidget);
      expect(tab.hitTestable(), findsNothing);
      await tapOn(t, button('Finish'));
      expect(tab.hitTestable(), findsOneWidget);
      expect(row, findsOneWidget);
    });
  });

  group('the list:', () {
    testWidgets('places of mistakes, the order and marks', (t) async {
      create(6);
      answered(1, dictation);
      wrongInReview(2, Direction.recognize);
      answered(3, spelling);
      answered(3, dictation);
      answered(4, spelling, daysAgo: 0);
      answered(4, spelling, correct: true, daysAgo: 0);
      await openList(t);
      expect(marks(t), {
        word(3): ['Mistakes in: “Spelling”, “Dictation”'],
        word(4): [
          'Mistake in: “Spelling”',
          'Correct, we’ll check on another\u00a0day',
        ],
        word(2): ['Mistake in: “Recognize”'],
        word(1): ['Mistake in: “Dictation”'],
      });
      expect(marks(t).keys, [word(3), word(4), word(2), word(1)]);
      expect(find.text('tr3', findRichText: true), findsWidgets);
      expect(find.textContaining('A word leaves this list'), findsOneWidget);
      expect(buttons(t), [('Fix 3\u00a0words', primary)]);
      expect(find.textContaining('all for today'), findsNothing);
    });

    testWidgets('26 words: a batch of 10', (t) async {
      create(26);
      for (var i = 1; i <= 26; i++) {
        answered(i, spelling);
      }
      await openList(t);
      expect(marks(t), hasLength(26));
      expect(buttons(t), [('Fix 10\u00a0words', primary)]);
      await tapOn(t, button('Fix 10\u00a0words'));
      expect(find.text('1 of 10'), findsOneWidget);
    });

    testWidgets('nothing left to ask today', (t) async {
      create(2);
      for (final i in [1, 2]) {
        answered(i, spelling, daysAgo: 0);
        answered(i, spelling, correct: true, daysAgo: 0);
      }
      for (final scale in [1.0, 1.3]) {
        await openList(t, textScale: scale);
        expect(buttons(t), isEmpty);
        expect(
          find.text(
            'That’s all for today. '
            'We’ll check these words on another\u00a0day.',
          ),
          findsOneWidget,
        );
        await t.pumpWidget(const SizedBox());
      }
    });

    testWidgets('waiting for a voice', (t) async {
      create(3);
      answered(1, dictation);
      wrongInReview(2, Direction.listen);
      await openList(t, hasVoice: false);
      expect(marks(t).values.map((marks) => marks.last), [
        'Waits for a voice',
        'Waits for a voice',
      ]);
      expect(find.text('Nothing can read Xaxish aloud yet'), findsOneWidget);
      expect(buttons(t), [('How to turn on audio', quiet)]);
      await tapOn(t, button('How to turn on audio'));
      expect(find.byType(NoVoiceScreen), findsOneWidget);
    });

    testWidgets('a word without a translation', (t) async {
      create(4, withoutTranslation: {1, 2, 4});
      answered(1, spelling);
      wrongInReview(2, Direction.recognize);
      answered(3, spelling);
      wrongInReview(4, Direction.recall);
      await openList(t);
      const add = 'No Yoyish translation: add it';
      const addOrReview = '$add or answer in review';
      expect(marks(t)[word(1)]!.last, add);
      expect(marks(t)[word(2)]!.last, addOrReview);
      expect(marks(t)[word(3)], hasLength(1));
      // The review asks Recall in the main language only.
      expect(marks(t)[word(4)]!.last, add);
      expect(buttons(t), [('Fix 1\u00a0word', primary)]);

      // Only those are left: the text has to be true for all of them.
      answered(3, spelling, correct: true, daysAgo: 0);
      await t.pumpAndSettle();
      expect(buttons(t), isEmpty);
      expect(find.text(add), findsNWidgets(3));
      store.deleteItem(item(1).id);
      await t.pumpAndSettle();
      expect(find.text(add), findsNWidgets(2));
      store.deleteItem(item(3).id);
      await t.pumpAndSettle();
      expect(find.text(addOrReview), findsNWidgets(2));
    });

    testWidgets('the review helps only with a translation it can ask by', (
      t,
    ) async {
      create(3);
      const add = 'No Yoyish translation: add it';
      store
        ..addHintLanguage('zz-Aaaa')
        ..updateItem(item(1).id, ItemInput(word(1)))
        ..updateItem(item(2).id, ItemInput(word(2)))
        ..updateItem(
          item(3).id,
          ItemInput(word(3), translations: const {'zz-Aaaa': 'z3'}),
        );
      wrongInReview(1, Direction.recognize);
      // By ear it was right today, so only the other mistake is left to ask about.
      wrongInReview(2, Direction.recognize);
      answered(2, dictation);
      answered(2, dictation, correct: true, daysAgo: 0);
      wrongInReview(3, Direction.recognize);
      await openList(t);
      expect(marks(t)[word(1)]!.last, add);
      expect(marks(t)[word(2)]!.last, add);
      expect(marks(t)[word(3)]!.last, '$add or answer in review');
      expect(buttons(t), isEmpty);
    });

    testWidgets('different reasons: the voice comes first', (t) async {
      create(3, withoutTranslation: {1});
      answered(1, spelling);
      answered(2, dictation);
      answered(3, spelling, daysAgo: 0);
      answered(3, spelling, correct: true, daysAgo: 0);
      await openList(t, hasVoice: false);
      expect(marks(t).values.map((marks) => marks.last).toSet(), {
        'No Yoyish translation: add it',
        'Waits for a voice',
        'Correct, we’ll check on another\u00a0day',
      });
      expect(find.text('Nothing can read Xaxish aloud yet'), findsOneWidget);
      expect(find.textContaining('all for today'), findsNothing);
    });

    testWidgets('no words are left', (t) async {
      create(1);
      answered(1, spelling);
      await openList(t);
      await tapOn(t, button('Fix 1\u00a0word'));
      await answer(t);
      await tapOn(t, button('Finish'));
      expect(list, findsOneWidget);
      expect(find.text('All words are fixed'), findsOneWidget);
      expect(buttons(t), isEmpty);
    });
  });

  group('the questions:', () {
    testWidgets('a word with both comes twice, not in a row, and its answers '
        'are those of the exercises', (t) async {
      create(4);
      for (final i in [1, 2, 3]) {
        answered(i, spelling);
      }
      answered(1, dictation);
      wrongInReview(4, Direction.listen);
      Object review() => [
        for (var i = 1; i <= 4; i++)
          for (final MapEntry(:key, :value)
              in store.cardsOf(item(i).id).entries)
            (i, key, value.step, value.dueOn, value.lastOn),
        store.wordLevels(lesson),
      ].toString();
      final before = review();
      await open(t);
      await tapOn(t, button('Fix 4'));
      expect(find.text('1 of 5'), findsOneWidget);
      final asked = await answer(t, wrong: {(word(1), dictation)});
      expect(asked.toSet(), {
        for (final i in [1, 2, 3]) (word(i), spelling),
        (word(1), dictation),
        (word(4), dictation),
      });
      expect(asked, hasLength(5));
      // The first word still has a mistake in Dictation.
      expect(fixed.toSet(), {
        (word(2), spelling),
        (word(3), spelling),
        (word(4), dictation),
      });
      final places = [
        for (final (i, (term, _)) in asked.indexed)
          if (term == word(1)) i,
      ];
      expect(places.last - places.first, greaterThan(1));
      expect(review(), before);
      ExerciseMark mark(int i, Exercise exercise) => exerciseMark(
        store.exerciseAnswers(lesson, exercise)[item(i).id] ?? const [],
      );
      expect(mark(1, spelling), ExerciseMark.correct);
      expect(mark(1, dictation), ExerciseMark.needsWork);
      expect(mark(4, dictation), ExerciseMark.correct);
      expect(mark(4, spelling), ExerciseMark.notAsked);

      // One of its two answers was wrong: the word is there once.
      expect(find.text('3\u00a0of\u00a04 correct'), findsOneWidget);
      expect(find.text(word(1)), findsOneWidget);
      expect(find.text('3\u00a0words are fixed.'), findsOneWidget);
      expect(find.byType(FillBar), findsNothing);
      expect(buttons(t), [('Fix 1\u00a0word', primary), ('Finish', quiet)]);
      // Only the question with the mistake.
      await tapOn(t, button('Fix 1\u00a0word'));
      expect(await answer(t), [(word(1), dictation)]);
      // Too early.
      expect(fixed, isEmpty);
      expect(find.text('The word is correct'), findsOneWidget);
      expect(find.textContaining('We’ll check this word on'), findsOneWidget);
      expect(buttons(t), [('Finish', primary)]);
    });

    testWidgets('a word with both is fixed by the second answer', (t) async {
      create(1);
      answered(1, spelling);
      answered(1, dictation);
      await open(t);
      await tapOn(t, button('Fix 1'));
      expect(fixed, isEmpty);
      final asked = await answer(t);
      expect(asked, hasLength(2));
      expect(fixed, [asked.last]);
    });

    for (final exercise in Exercise.values) {
      testWidgets('${exercise.name} fixes words too', (t) async {
        create(4);
        answered(1, exercise);
        // Another exercise has its own mistakes.
        for (final one in Exercise.values) {
          answered(2, one);
        }
        answered(3, exercise, daysAgo: 0);
        await open(
          t,
          home: ReviewScreen.exercise(
            exercise,
            lessonId: lesson,
            cards: exerciseCards(
              exercise,
              store.items(lesson),
              mainLanguage: 'yy',
            ),
          ),
        );
        expect(await answer(t), hasLength(4));
        expect(fixed, [(word(1), exercise)]);
      });
    }

    testWidgets('leaving halfway keeps the answers', (t) async {
      create(3);
      for (final i in [1, 2, 3]) {
        answered(i, spelling);
      }
      await open(t);
      await tapOn(t, button('Fix 3'));
      final asked = await answer(t, count: 1);
      await t.tap(find.bySemanticsLabel('End session'));
      await t.pumpAndSettle();
      expect(result, findsNothing);
      expect(rowOf(t), ('To fix\n2\u00a0words', 'Fix 2'));
      await tapOn(t, find.text('2\u00a0words'));
      expect(marks(t).keys, isNot(contains(asked.single.$1)));
      expect(marks(t), hasLength(2));
    });

    testWidgets('the voice goes away before the first word by ear', (t) async {
      create(2);
      answered(1, dictation);
      answered(2, dictation);
      await open(t);
      await tapOn(t, button('Fix 2'));
      final both = {(word(1), dictation), (word(2), dictation)};
      await answer(t, silent: both);
      expect(find.text('Words by ear need a voice'), findsOneWidget);
      expect(find.text('To fix'), findsOneWidget);
      expect(find.textContaining('ictation'), findsNothing);
      expect(buttons(t), [('Try again', primary)]);
      await tapOn(t, button('Try again'));
      expect((await answer(t)).toSet(), both);
      expect(find.text('All words are fixed'), findsOneWidget);
    });

    testWidgets('the voice goes away after some answers', (t) async {
      create(3);
      answered(1, spelling);
      answered(1, dictation);
      answered(2, spelling);
      answered(3, spelling);
      answered(3, dictation);
      await open(t);
      await tapOn(t, button('Fix 3'));
      await answer(
        t,
        wrong: {(word(3), spelling)},
        silent: {(word(1), dictation), (word(3), dictation)},
      );
      // The word 1 is not in the score, the word 3 is a mistake and not a skipped one.
      expect(find.text('1\u00a0of\u00a02 correct'), findsOneWidget);
      expect(find.text('1\u00a0word is fixed.'), findsOneWidget);
      expect(find.text('1\u00a0word skipped'), findsOneWidget);
      expect(
        find.text(
          'It couldn’t be played: the voice did not answer. '
          'It stays in “To fix”.',
        ),
        findsOneWidget,
      );
      expect(find.text(word(3)), findsOneWidget);
      expect(find.text(word(1)), findsOneWidget);
      // The answer that was given is saved.
      expect(
        store
            .toFix(lesson)
            .firstWhere((it) => it.item.term == word(1))
            .mistakes
            .keys,
        [AnswerPlace.dictation],
      );
    });
  });

  group('the result:', () {
    testWidgets('some words leave the list, one stays', (t) async {
      create(3);
      answered(1, spelling);
      answered(2, spelling, daysAgo: 0);
      answered(3, spelling, daysAgo: 0);
      await open(t);
      await tapOn(t, button('Fix 3'));
      await answer(t, wrong: {(word(3), spelling)});
      expect(find.text('2\u00a0of\u00a03 correct'), findsOneWidget);
      expect(
        find.text(
          '1\u00a0word is fixed. We’ll check one more on another\u00a0day.',
        ),
        findsOneWidget,
      );
      expect(buttons(t), [('Fix 1\u00a0word', primary), ('Finish', quiet)]);
    });

    testWidgets('all are right, but one stays', (t) async {
      create(3);
      answered(1, spelling);
      answered(2, spelling);
      answered(3, spelling, daysAgo: 0);
      await open(t);
      await tapOn(t, button('Fix 3'));
      await answer(t);
      expect(find.text('All 3\u00a0words correct'), findsOneWidget);
      expect(
        find.text(
          '2\u00a0words are fixed. We’ll check one more on another\u00a0day.',
        ),
        findsOneWidget,
      );
      expect(buttons(t), [('Finish', primary)]);
    });

    testWidgets('all words are fixed', (t) async {
      create(2);
      answered(1, spelling);
      answered(2, dictation);
      await open(t);
      await tapOn(t, button('Fix 2'));
      await answer(t);
      expect(find.text('All words are fixed'), findsOneWidget);
      expect(
        find.text('If a word slips again, it will be back in this list.'),
        findsOneWidget,
      );
      expect(buttons(t), [('Finish', primary)]);
      await tapOn(t, button('Finish'));
      expect(rowOf(t), ('', null));
    });

    testWidgets('the next batch counts words, not questions', (t) async {
      create(26);
      for (var i = 1; i <= 26; i++) {
        answered(i, spelling);
        answered(i, dictation);
      }
      await open(t);
      await tapOn(t, button('Fix 10'));
      expect(find.text('1 of 20'), findsOneWidget);
      final asked = await answer(t);
      expect({for (final (term, _) in asked) term}, hasLength(10));
      expect(find.text('All 10\u00a0words correct'), findsOneWidget);
      expect(find.text('10\u00a0words are fixed.'), findsOneWidget);
      expect(buttons(t), [('10\u00a0more words', primary), ('Finish', quiet)]);
      await tapOn(t, button('10\u00a0more words'));
      final wrong = {(word(11), spelling)};
      expect(
        (await answer(t, wrong: wrong)).toSet().intersection(wrong),
        wrong,
      );
      expect(buttons(t), [
        ('Fix 1\u00a0word', primary),
        ('Finish', secondary),
        ('7\u00a0more words', secondary),
      ]);
    });
  });

  // Every screen of the task, with the longest words.
  for (final (width, code, brightness) in [
    (320.0, 'ru', Brightness.light),
    (320.0, 'en', Brightness.dark),
    (393.0, 'ru', Brightness.dark),
  ]) {
    testWidgets('long words, x3.12, $width pt, $code', (t) async {
      final long = [
        'abcdefghij' * 4,
        'abcdefghi ' * 7 + 'abcdefghij',
        'aba',
        'ebe',
      ];
      create(4, term: (i) => long[i - 1]);
      store.setSetting(Setting.interfaceLanguage, code);
      for (final i in [1, 2, 3, 4]) {
        answered(i, spelling, daysAgo: i.isEven ? 0 : 1);
        answered(i, dictation, daysAgo: i == 4 ? 0 : 1);
      }
      answered(4, spelling, correct: true, daysAgo: 0);
      answered(4, dictation, correct: true, daysAgo: 0);

      void expectWhole(Finder screen) {
        expect(t.takeException(), isNull);
        final bar = t
            .renderObjectList(
              find.descendant(
                of: find.byType(NavBar),
                matching: find.byType(RichText),
              ),
            )
            .toSet();
        for (final paragraph in t.renderObjectList<RenderParagraph>(
          find.descendant(of: screen, matching: find.byType(RichText)),
        )) {
          // A long name of the previous screen is cut there on every page.
          if (bar.contains(paragraph)) continue;
          final text = paragraph.text.toPlainText();
          // The words of the user have a look of their own.
          if (long.contains(text.trim()) || text.contains('tr')) continue;
          expect(
            paragraph.getMinIntrinsicWidth(double.infinity),
            lessThanOrEqualTo(paragraph.constraints.maxWidth + .01),
            reason: text,
          );
        }
      }

      // High enough to have everything built.
      await open(
        t,
        textScale: 3.12,
        size: Size(width, 6000),
        brightness: brightness,
      );
      expectWhole(row);
      final toFix = code == 'ru' ? 'На доработке' : 'To fix';
      await tapOn(t, find.descendant(of: row, matching: find.text(toFix)));
      expectWhole(list);
      await tapOn(
        t,
        button(code == 'ru' ? 'Доработать 3\u00a0слова' : 'Fix 3\u00a0words'),
      );
      expectWhole(series);
      await answer(
        t,
        wrong: {(long[0], spelling)},
        silent: {(long[2], dictation)},
      );
      expect(
        find.text(
          code == 'ru' ? 'Верно 1\u00a0из\u00a02' : '1\u00a0of\u00a02 correct',
        ),
        findsOneWidget,
      );
      expectWhole(result);
    });
  }

  testWidgets('a small phone, x3.12: everything can be reached', (t) async {
    create(3);
    answered(1, spelling);
    answered(2, dictation);
    await open(t, textScale: 3.12, size: const Size(320, 568));
    await scrollTo(t, find.text('2\u00a0words'));
    await tapOn(t, find.text('2\u00a0words'));
    expect(list, findsOneWidget);
    await scrollTo(t, find.text('tr2'));
    await tapOn(t, button('Fix 2\u00a0words'));
    await answer(t, wrong: {(word(1), spelling)});
    await scrollTo(t, button('Finish'));
    expect(button('Finish').hitTestable(), findsOneWidget);
  });

  test('numbers and words in Russian', () {
    final l10n = lookupAppLocalizations(const Locale('ru'));
    expect(
      [
        for (final count in [1, 2, 5, 21]) l10n.wordsFixed(count),
      ],
      [
        'Доработано 1\u00a0слово.',
        'Доработано 2\u00a0слова.',
        'Доработано 5\u00a0слов.',
        'Доработано 21\u00a0слово.',
      ],
    );
    expect(l10n.moreLater(1), 'Ещё одно проверим в другой\u00a0день.');
    expect(l10n.moreLater(5), 'Ещё 5\u00a0слов проверим в другой\u00a0день.');
  });
}
