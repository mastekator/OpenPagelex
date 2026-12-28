import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openpagelex/data/models.dart';
import 'package:openpagelex/data/store.dart';
import 'package:openpagelex/screens/exercise_words.dart';
import 'package:openpagelex/screens/exercises.dart';
import 'package:openpagelex/screens/no_voice.dart';
import 'package:openpagelex/screens/review.dart';
import 'package:openpagelex/study/exercise.dart';
import 'package:openpagelex/widgets/app_button.dart';
import 'package:openpagelex/widgets/ink_bars.dart';
import 'package:openpagelex/widgets/speak_button.dart';
import 'package:openpagelex/widgets/word_row.dart';

import '../helpers.dart';

// All words are made up.
void main() {
  final choice = find.byType(ExercisesScreen);
  final list = find.byType(ExerciseWordsScreen);
  final series = find.byType(ReviewScreen);
  late DateTime now;
  late Store store;
  late int lesson;

  /// Later answers have a later time.
  var minute = 0;

  /// The word number [i], from 1.
  String word(int i) => 'w${'$i'.padLeft(3, '0')}';

  void create(int count, {int withoutTranslation = 0}) {
    now = DateTime(2030, 1, 10, 12);
    store = readyStore(now: () => now);
    lesson = store.createLesson('Lesson 1', [
      for (var i = 1; i <= count; i++)
        ItemInput(
          word(i),
          translations: {if (i <= count - withoutTranslation) 'yy': 'tr$i'},
        ),
    ]);
  }

  /// Answers to the words from [first] to [last], [daysAgo].
  void answered(
    Exercise exercise,
    int first,
    int last, {
    bool correct = true,
    int daysAgo = 0,
  }) {
    final today = now;
    final items = store.items(lesson);
    minute++;
    for (var i = first; i <= last; i++) {
      now = DateTime(2030, 1, 10 - daysAgo, 12, minute, i);
      store.answerExercise(items[i - 1].id, exercise, correct: correct);
    }
    now = today;
  }

  /// 34 of 120 are right and 2 have to be fixed.
  void createHalfDone() {
    create(120);
    answered(Exercise.spelling, 1, 34, daysAgo: 1);
    answered(Exercise.spelling, 119, 120, correct: false);
  }

  Future<FakePhoneVoice> open(
    WidgetTester t, {
    FakePhoneVoice? voice,
    double textScale = 1,
    Size size = const Size(393, 852),
    Brightness brightness = Brightness.light,
  }) async {
    final phone = voice ?? FakePhoneVoice();
    await pumpApp(
      t,
      now: () => now,
      store: store,
      voice: phone,
      textScale: textScale,
      width: size.width,
      height: size.height,
      brightness: brightness,
      home: ExercisesScreen(lessonId: lesson, from: 'Back'),
    );
    await t.pumpAndSettle();
    return phone;
  }

  Finder button(String label) => find.widgetWithText(AppButton, label);
  AppButtonKind kindOf(WidgetTester t, Finder button) =>
      t.widget<AppButton>(button).kind;
  List<String> buttons(WidgetTester t) => [
    for (final button in t.widgetList<AppButton>(find.byType(AppButton)))
      button.label,
  ];
  List<(int, int)> bars(WidgetTester t) => [
    for (final bar in t.widgetList<FillBar>(find.byType(FillBar)))
      (bar.done, bar.of),
  ];

  /// The titles of the groups and the words, all on a tall screen.
  List<String> rows(WidgetTester t) => [
    for (final text in t.widgetList<Text>(
      find.descendant(of: list, matching: find.byType(Text)),
    ))
      if (text.data ?? text.textSpan?.toPlainText() case final String text
          when text.contains(' · ') || RegExp(r'^w\d{3}$').hasMatch(text))
        text,
  ];
  const tall = Size(393, 12000);

  /// Leaves the exercise that is on the screen.
  Future<void> leave(WidgetTester t) async {
    await t.tap(find.bySemanticsLabel('End session'));
    await t.pumpAndSettle();
  }

  group('the choice:', () {
    testWidgets('a batch, or all the words at once', (t) async {
      final semantics = t.ensureSemantics();
      createHalfDone();
      await open(t);
      expect(
        find.textContaining(
          'Exercises do not change word levels or review dates.',
        ),
        findsOneWidget,
      );
      expect(bars(t), [(34, 120), (0, 120)]);
      expect(find.text('34 of 120 correct'), findsOneWidget);
      expect(find.text('To fix: 2'), findsOneWidget);
      expect(buttons(t), [
        'Practice 10 words',
        'All 120',
        'Practice 10 words',
        'All 120',
      ]);
      // One main button on the screen.
      expect(
        kindOf(t, button('Practice 10 words').first),
        AppButtonKind.primary,
      );
      expect(
        kindOf(t, button('Practice 10 words').last),
        AppButtonKind.secondary,
      );
      expect(readingOrder(t), [
        'Back',
        'Exercises',
        contains('Lesson 1'),
        'Spelling\nSee the translation, type the word\n34 of 120 correct\n'
            'To fix: 2',
        'Practice 10 words',
        'All 120 words at once',
        'Dictation\nListen and type the word\n0 of 120 correct',
        'Practice 10 words',
        'All 120 words at once',
      ]);
      semantics.dispose();

      await tapOn(t, button('Practice 10 words').first);
      expect(find.text('1 of 10'), findsOneWidget);
      await leave(t);
      await tapOn(t, button('All 120').first);
      expect(find.text('1 of 120'), findsOneWidget);
    });

    testWidgets('a batch that has all the words: one button', (t) async {
      create(14);
      answered(Exercise.dictation, 1, 6);
      await open(t);
      expect(buttons(t), ['Practice 14 words', 'Practice 8 words', 'All 14']);
    });

    testWidgets('nothing to ask today, some words wait', (t) async {
      create(120);
      answered(Exercise.spelling, 1, 117);
      answered(Exercise.spelling, 118, 120, correct: false);
      answered(Exercise.spelling, 118, 120);
      await open(t);
      expect(find.text('117 of 120 correct'), findsOneWidget);
      expect(find.text('To fix: 3'), findsOneWidget);
      expect(
        find.text(
          'That’s all for today. We’ll check 3 words on another\u00a0day. '
          'Next batch: 10 words, the oldest answers first.',
        ),
        findsOneWidget,
      );
      expect(buttons(t).take(3), [
        'Practice again',
        'All 120',
        'Practice 10 words',
      ]);
      expect(kindOf(t, button('Practice again')), AppButtonKind.secondary);
      expect(kindOf(t, button('Practice 10 words')), AppButtonKind.primary);
      await tapOn(t, button('Practice again'));
      expect(find.text('1 of 10'), findsOneWidget);
    });

    testWidgets('all the words are right', (t) async {
      create(15);
      answered(Exercise.spelling, 1, 15);
      await open(t);
      expect(find.text('All 15 words correct'), findsOneWidget);
      expect(bars(t).first, (15, 15));
      expect(find.textContaining('That’s all'), findsNothing);
      expect(
        find.text('Next batch: 10 words, the oldest answers first.'),
        findsOneWidget,
      );
      expect(buttons(t).take(2), ['Practice again', 'All 15']);
    });

    testWidgets('all of a few words are right: one button', (t) async {
      create(3);
      answered(Exercise.spelling, 1, 3);
      await open(t);
      expect(find.textContaining('Next batch'), findsNothing);
      expect(buttons(t), ['Practice again', 'Practice 3 words']);
    });

    testWidgets('no voice: the progress stays, until it is installed', (
      t,
    ) async {
      create(20);
      answered(Exercise.dictation, 1, 4);
      final phone = await open(t, voice: FakePhoneVoice(voices: []));
      final reason = find.text('Nothing can read Xaxish aloud yet');
      expect(reason, findsOneWidget);
      expect(find.text('4 of 20 correct'), findsOneWidget);
      expect(buttons(t), [
        'Practice 10 words',
        'All 20',
        'How to turn on audio',
      ]);
      await tapOn(t, find.text('Dictation'));
      expect(reason.hitTestable(), findsOneWidget);
      expect(
        find.descendant(of: list, matching: find.byType(AppButton)),
        findsNothing,
      );
      expect(find.byType(SpeakButton).hitTestable(), findsNothing);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();

      await tapOn(t, button('How to turn on audio'));
      expect(find.byType(NoVoiceScreen), findsOneWidget);
      phone.voices = [FakePhoneVoice.xaxa];
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        t.binding.handleAppLifecycleStateChanged(state);
      }
      await t.pumpAndSettle();
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(reason, findsNothing);
      await tapOn(t, button('Practice 10 words').last);
      expect(series, findsOneWidget);
      await phone.started();
    });

    testWidgets('the voice is not known yet: no reason, no start', (t) async {
      create(20);
      answered(Exercise.dictation, 1, 4);
      final gate = Completer<void>();
      final phone = FakePhoneVoice()..answer = gate.future;
      await open(t, voice: phone);
      expect(find.text('4 of 20 correct'), findsOneWidget);
      expect(find.textContaining('Nothing can read'), findsNothing);
      final start = button('Practice 10 words').last;
      await tapOn(t, start);
      expect(series, findsNothing);
      gate.complete();
      await t.pumpAndSettle();
      await tapOn(t, start);
      expect(series, findsOneWidget);
      await phone.started();
    });

    testWidgets('no main translations', (t) async {
      create(3, withoutTranslation: 3);
      await open(t);
      expect(
        find.text(
          'No word here has a Yoyish translation yet. Add at least one.',
        ),
        findsOneWidget,
      );
      expect(bars(t), [(0, 3)]);
      expect(kindOf(t, button('Practice 3 words')), AppButtonKind.primary);
      await tapOn(t, find.text('Spelling'));
      expect(list, findsNothing);
    });

    for (final (locale, texts) in [
      (
        'en',
        {
          1: ('Practice 1 word', 'We’ll check 1 word on'),
          2: ('Practice 2 words', 'We’ll check 2 words on'),
          5: ('Practice 5 words', 'We’ll check 5 words on'),
          21: ('Practice 10 words', 'We’ll check 21 words on'),
        },
      ),
      (
        'ru',
        {
          1: ('Пройти 1 слово', '1 слово проверим'),
          2: ('Пройти 2 слова', '2 слова проверим'),
          5: ('Пройти 5 слов', '5 слов проверим'),
          21: ('Пройти 10 слов', '21 слово проверим'),
        },
      ),
    ]) {
      testWidgets('numbers and words, $locale', (t) async {
        t.platformDispatcher.localesTestValue = [Locale(locale)];
        for (final MapEntry(key: count, value: (practice, wait))
            in texts.entries) {
          create(count);
          answered(Exercise.spelling, 1, count, correct: false);
          answered(Exercise.spelling, 1, count);
          await open(t);
          expect(find.textContaining(wait), findsOneWidget);
          expect(button(practice), findsOneWidget);
          await t.pumpWidget(const SizedBox());
        }
        final semantics = t.ensureSemantics();
        await open(t);
        expect(
          find.bySemanticsLabel(
            locale == 'ru'
                ? 'Все 21 слово за один раз'
                : 'All 21 words at once',
          ),
          findsNWidgets(2),
        );
        semantics.dispose();
      });
    }
  });

  group('the words:', () {
    Future<void> openWords(
      WidgetTester t, [
      String exercise = 'Spelling',
    ]) async {
      await open(t, size: tall);
      await tapOn(t, find.text(exercise));
      expect(list, findsOneWidget);
    }

    testWidgets('three groups and the buttons', (t) async {
      createHalfDone();
      await openWords(t);
      expect(rows(t), [
        'To fix · 2',
        word(119),
        word(120),
        'Not yet · 84',
        for (var i = 35; i <= 118; i++) word(i),
        'Correct · 34',
        for (var i = 1; i <= 34; i++) word(i),
      ]);
      expect(find.textContaining('we’ll check'), findsNothing);
      await tapOn(t, button('All 120 words at once'));
      expect(find.text('1 of 120'), findsOneWidget);
      await leave(t);
      expect(list.hitTestable(), findsOneWidget);
      await tapOn(t, button('Practice 10 words').hitTestable());
      expect(find.text('1 of 10'), findsOneWidget);
    });

    testWidgets('an empty group is not shown', (t) async {
      create(12);
      answered(Exercise.dictation, 1, 1);
      await openWords(t, 'Dictation');
      expect(rows(t).where((row) => row.contains('·')), [
        'Not yet · 11',
        'Correct · 1',
      ]);
    });

    testWidgets('words that are right today are the last to fix', (t) async {
      create(20);
      answered(Exercise.spelling, 1, 4, correct: false);
      answered(Exercise.spelling, 1, 2);
      answered(Exercise.spelling, 5, 20);
      await openWords(t);
      expect(rows(t).take(5), [
        'To fix · 4',
        word(3),
        word(4),
        word(1),
        word(2),
      ]);
      expect(
        find.text('Correct, we’ll check on another\u00a0day'),
        findsNWidgets(2),
      );
      expect(button('Practice 2 words').hitTestable(), findsOneWidget);
    });

    testWidgets('nothing to ask today', (t) async {
      create(20);
      answered(Exercise.spelling, 1, 3, correct: false);
      answered(Exercise.spelling, 1, 20);
      await openWords(t);
      expect(
        find
            .text(
              'That’s all for today. We’ll check 3 words on another\u00a0day.',
            )
            .hitTestable(),
        findsOneWidget,
      );
      expect(
        [
          for (final button in t.widgetList<AppButton>(
            find.descendant(of: list, matching: find.byType(AppButton)),
          ))
            (button.label, button.kind),
        ],
        [('Practice again', AppButtonKind.secondary)],
      );
    });

    testWidgets('all the words are right', (t) async {
      create(20);
      answered(Exercise.spelling, 1, 20);
      await openWords(t);
      expect(find.text('All 20 words correct').hitTestable(), findsOneWidget);
      expect(rows(t).first, 'Correct · 20');
      expect(
        find
            .text('Next batch: 10 words, the oldest answers first.')
            .hitTestable(),
        findsOneWidget,
      );
    });

    testWidgets('words without a translation are counted', (t) async {
      create(20, withoutTranslation: 8);
      await openWords(t);
      expect(
        find.text(
          '8 more words have no Yoyish translation, so Spelling skips them.',
        ),
        findsOneWidget,
      );
      expect(rows(t), hasLength(1 + 12));
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      await tapOn(t, find.text('Dictation'));
      expect(find.textContaining('so Spelling skips'), findsNothing);
      expect(rows(t), hasLength(1 + 20));
    });

    testWidgets('large text: the line over the buttons goes to the top', (
      t,
    ) async {
      create(20);
      answered(Exercise.spelling, 1, 3, correct: false);
      answered(Exercise.spelling, 1, 20);
      for (final (scale, isAbove) in [(1.2, false), (1.3, true)]) {
        await open(t, textScale: scale);
        await tapOn(t, find.text('Spelling'));
        final note = find.textContaining('That’s all for today').hitTestable();
        expect(
          t.getTopLeft(note).dy < t.getTopLeft(find.byType(WordRow).first).dy,
          isAbove,
        );
        await t.pumpWidget(const SizedBox());
      }
    });

    testWidgets('a word is edited, and the last ones are deleted', (t) async {
      create(2, withoutTranslation: 1);
      await openWords(t);
      Future<void> delete() async {
        await tapOn(t, find.byType(WordRow).hitTestable().first);
        await tapOn(t, find.text('Delete word'));
        await tapOn(t, find.text('Delete'));
      }

      await tapOn(t, find.text(word(1)).hitTestable());
      await t.enterText(find.byType(CupertinoTextField).first, 'w009');
      await t.pump();
      await tapOn(t, find.text('Done'));
      expect(rows(t), ['Not yet · 1', 'w009']);

      await delete();
      expect(
        find
            .text(
              'No word here has a Yoyish translation yet. Add at least one.',
            )
            .hitTestable(),
        findsOneWidget,
      );
      expect(find.textContaining('All 0'), findsNothing);
      expect(
        find.descendant(of: list, matching: find.byType(FillBar)),
        findsNothing,
      );
      expect(
        find.descendant(of: list, matching: find.byType(AppButton)),
        findsNothing,
      );
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      await tapOn(t, find.text('Dictation'));
      await delete();
      expect(
        find.textContaining('There are no words here').hitTestable(),
        findsOneWidget,
      );
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(bars(t), isEmpty);
      expect(buttons(t), isEmpty);
    });
  });

  for (final isFromWords in [false, true]) {
    testWidgets(
      'left in the middle, from the ${isFromWords ? 'words' : 'choice'}'
      ': the numbers are new, and not before',
      (t) async {
        create(20);
        await open(t, size: tall);
        if (isFromWords) await tapOn(t, find.text('Spelling'));
        await tapOn(t, button('Practice 10 words').hitTestable().first);
        // The answers are to 2 words of the batch.
        for (final correct in [true, false]) {
          if (correct) {
            final asked = store
                .items(lesson)
                .firstWhere(
                  (item) =>
                      find.text(item.translations['yy']!).evaluate().isNotEmpty,
                );
            await t.enterText(find.byType(CupertinoTextField), asked.term);
            await t.pump();
            await t.tap(button('Check'));
            await t.pumpAndSettle();
          } else {
            await tapOn(t, find.text('I don’t know'));
          }
          await tapOn(t, find.text('Next'));
        }
        final below = find.descendant(
          of: find.byType(
            isFromWords ? ExerciseWordsScreen : ExercisesScreen,
            skipOffstage: false,
          ),
          matching: find.byType(FillBar, skipOffstage: false),
          skipOffstage: false,
        );
        expect(t.widgetList<FillBar>(below).first.done, 0);
        await leave(t);
        expect(t.widgetList<FillBar>(below).first.done, 1);
        if (isFromWords) {
          expect(rows(t).where((row) => row.contains('·')), [
            'To fix · 1',
            'Not yet · 18',
            'Correct · 1',
          ]);
          await t.binding.handlePopRoute();
          await t.pumpAndSettle();
        }
        expect(find.text('1 of 20 correct').hitTestable(), findsOneWidget);
        expect(find.text('To fix: 1').hitTestable(), findsOneWidget);
      },
    );
  }

  testWidgets('the result repeats the same words', (t) async {
    create(20);
    await open(t);
    await tapOn(t, button('Practice 10 words').first);
    Future<Set<String>> answerAll() async {
      final asked = <String>{};
      for (var i = 0; i < 10; i++) {
        asked.add(
          store
              .items(lesson)
              .firstWhere(
                (item) =>
                    find.text(item.translations['yy']!).evaluate().isNotEmpty,
              )
              .term,
        );
        await tapOn(t, find.text('I don’t know'));
        await tapOn(t, find.text('Next'));
      }
      return asked;
    }

    final first = await answerAll();
    expect(first, {for (var i = 1; i <= 10; i++) word(i)});
    await tapOn(t, find.text('Start over'));
    expect(await answerAll(), first);
    await tapOn(t, find.text('Finish'));
    expect(choice.hitTestable(), findsOneWidget);
    expect(find.text('To fix: 10'), findsOneWidget);
  });

  for (final width in [320.0, 375.0, 402.0]) {
    testWidgets('no usual word is split, $width pt, x3.12', (t) async {
      t.platformDispatcher.localesTestValue = [const Locale('ru')];
      create(20);
      answered(Exercise.spelling, 1, 3, correct: false);
      answered(Exercise.spelling, 1, 20);
      await open(t, textScale: 3.12, size: Size(width, 12000));
      void expectWhole(String text) {
        final texts = find.descendant(
          of: find.textContaining(text),
          matching: find.byType(RichText),
        );
        expect(texts, findsWidgets);
        for (final paragraph in t.renderObjectList<RenderParagraph>(texts)) {
          expect(
            paragraph.getMinIntrinsicWidth(double.infinity),
            lessThanOrEqualTo(paragraph.constraints.maxWidth),
            reason: text,
          );
        }
      }

      expectWhole('На доработке: 3');
      expectWhole('На сегодня всё');
      await tapOn(t, find.text('Написание'));
      expect(list, findsOneWidget);
      expectWhole('На сегодня всё');
      expectWhole('Верно, проверим');
    });
  }

  group('no overflow with', () {
    for (final (name, term) in [
      ('80 characters', longPhrase),
      ('40 letters', longWord),
    ]) {
      for (final (scale, brightness, locale) in [
        (1.0, Brightness.light, 'en'),
        (1.5, Brightness.dark, 'ru'),
        (3.0, Brightness.light, 'ru'),
      ]) {
        testWidgets('$name, $locale, x$scale', (t) async {
          t.platformDispatcher.localesTestValue = [Locale(locale)];
          now = DateTime(2030, 1, 10, 12);
          store = readyStore(
            hints: ['yy', 'zz-Aaaa', 'phrase', 'word'],
            now: () => now,
          );
          String text(int i) => '${i % 10}${term.substring(1)}';
          lesson = store.createLesson(term, [
            for (var i = 0; i < 20; i++)
              ItemInput(
                text(i),
                translations: {
                  if (i < 18)
                    for (final code in store.hintLanguages) code: text(i),
                },
              ),
          ]);
          answered(Exercise.spelling, 1, 3, correct: false);
          answered(Exercise.spelling, 1, 2);
          for (final isDone in [false, true]) {
            if (isDone) answered(Exercise.spelling, 3, 18);
            await open(
              t,
              voice: isDone ? FakePhoneVoice(voices: []) : null,
              textScale: scale,
              size: const Size(320, 568),
              brightness: brightness,
            );
            await scrollTo(t, find.text('nothing'));
            for (final exercise
                in locale == 'ru'
                    ? ['Написание', 'Диктант']
                    : ['Spelling', 'Dictation']) {
              await tapOn(t, find.text(exercise));
              expect(list, findsOneWidget);
              await scrollTo(t, find.text('nothing'));
              await t.binding.handlePopRoute();
              await t.pumpAndSettle();
            }
            await t.pumpWidget(const SizedBox());
          }
        });
      }
    }
  });
}
