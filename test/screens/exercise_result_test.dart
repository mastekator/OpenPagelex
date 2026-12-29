import 'package:flutter/cupertino.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openpagelex/data/models.dart';
import 'package:openpagelex/data/store.dart';
import 'package:openpagelex/l10n/app_localizations.dart';
import 'package:openpagelex/screens/exercise_result.dart';
import 'package:openpagelex/screens/exercises.dart';
import 'package:openpagelex/screens/review.dart';
import 'package:openpagelex/study/exercise.dart';
import 'package:openpagelex/widgets/app_button.dart';
import 'package:openpagelex/widgets/ink_bars.dart';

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

  final series = find.byType(ReviewScreen);
  final result = find.byType(ExerciseResultScreen);
  late DateTime now;
  late Store store;
  late int lesson;
  late FakePhoneVoice phone;

  /// Later answers have a later time.
  var minute = 0;

  /// The word number [i], from 1.
  String word(int i) => 'w${'$i'.padLeft(3, '0')}';

  void create(int count) {
    now = DateTime(2030, 1, 10, 12);
    store = readyStore(now: () => now);
    lesson = store.createLesson('Lesson 1', [
      for (var i = 1; i <= count; i++)
        ItemInput(word(i), translations: {'yy': 'tr$i'}),
    ]);
  }

  /// Answers in spelling to the words from [first] to [last], given today.
  void answered(int first, int last, {bool correct = true}) {
    final today = now;
    minute++;
    final items = store.items(lesson);
    for (var i = first; i <= last; i++) {
      now = DateTime(2030, 1, 10, 10, minute, i);
      store.answerExercise(
        items[i - 1].id,
        Exercise.spelling,
        correct: correct,
      );
    }
    now = today;
  }

  Future<void> open(
    WidgetTester t, {
    double textScale = 1,
    Size size = const Size(393, 852),
  }) async {
    phone = FakePhoneVoice();
    await pumpApp(
      t,
      now: () => now,
      store: store,
      voice: phone,
      textScale: textScale,
      width: size.width,
      height: size.height,
      home: ExercisesScreen(lessonId: lesson, from: 'Back'),
    );
    await t.pumpAndSettle();
  }

  bool isRu(WidgetTester t) =>
      AppLocalizations.of(t.element(series)).localeName == 'ru';

  /// Answers every question of the round on the screen, only the words of [wrong] with a mistake and
  /// those of [silent] cannot be played. The words in the order they were asked.
  Future<List<String>> finishRound(
    WidgetTester t, {
    Set<String> wrong = const {},
    Set<String> silent = const {},
  }) async {
    final asked = <String>[];
    while (series.evaluate().isNotEmpty) {
      final isDictation =
          t.widget<ReviewScreen>(series).exercise == Exercise.dictation;
      final term = isDictation
          ? phone.words.last! as String
          : store
                .items(lesson)
                .firstWhere(
                  (item) =>
                      find.text(item.translations['yy']!).evaluate().isNotEmpty,
                )
                .term;
      asked.add(term);
      now = now.add(const Duration(seconds: 1));
      if (isDictation) {
        await phone.finished(silent.contains(term) ? 'failed' : 'spoken');
        // The next word is already being read. Without a sign from the phone it would be skipped too, if
        // the blots move for long.
        if (phone.words.last != term) await phone.started();
        await t.pumpAndSettle();
        if (silent.contains(term)) continue;
      }
      final ru = isRu(t);
      if (wrong.contains(term)) {
        await tapOn(t, find.text(ru ? 'Не знаю' : 'I don’t know'));
      } else {
        await t.enterText(find.byType(CupertinoTextField), term);
        await t.pump();
        await tapOn(
          t,
          find.widgetWithText(AppButton, ru ? 'Проверить' : 'Check'),
        );
      }
      await tapOn(t, find.text(ru ? 'Дальше' : 'Next'));
    }
    return asked;
  }

  Finder button(String label) => find.widgetWithText(AppButton, label);
  List<(String, AppButtonKind)> buttons(WidgetTester t) => [
    for (final button in t.widgetList<AppButton>(find.byType(AppButton)))
      (button.label, button.kind),
  ];
  (int, int) bar(WidgetTester t) {
    final bar = t.widget<FillBar>(find.byType(FillBar));
    return (bar.done, bar.of);
  }

  const primary = AppButtonKind.primary;
  const secondary = AppButtonKind.secondary;
  const quiet = AppButtonKind.quiet;
  final anotherDay = find.textContaining('another\u00a0day');

  testWidgets('mistakes are asked until there are none', (t) async {
    final motor = FakeMotor();
    create(60);
    answered(1, 34);
    await open(t);
    await tapOn(t, startOf('Spelling'));
    final first = await finishRound(t, wrong: {word(36), word(40)});
    expect(first.toSet(), {for (var i = 35; i <= 44; i++) word(i)});
    expect(find.text('8\u00a0of\u00a010 correct'), findsOneWidget);
    expect(bar(t), (42, 60));
    expect(find.text('42\u00a0of\u00a060 correct so far'), findsOneWidget);
    expect(find.text('To fix: 2'), findsOneWidget);
    expect(find.text('Mistakes'), findsOneWidget);
    expect(find.text(word(36)), findsOneWidget);
    expect(find.text(word(40)), findsOneWidget);
    expect(find.text(word(35)), findsNothing);
    expect(anotherDay, findsNothing);
    expect(buttons(t), [
      ('Fix 2\u00a0words', primary),
      ('Finish', secondary),
      ('10\u00a0more words', secondary),
    ]);
    expect(phone.sounds.last, 'drops/drops');

    // One mistake is left.
    await tapOn(t, button('Fix 2\u00a0words'));
    expect(find.text('1 of 2'), findsOneWidget);
    expect((await finishRound(t, wrong: {word(40)})).toSet(), {
      word(36),
      word(40),
    });
    expect(find.text('1\u00a0of\u00a02 correct'), findsOneWidget);
    expect(
      find.text('We’ll check the correct word on another\u00a0day.'),
      findsOneWidget,
    );
    expect(bar(t), (42, 60), reason: 'only another day makes up for it');
    expect(find.text('To fix: 2'), findsOneWidget);
    expect(find.text(word(36)), findsNothing);
    expect(find.text(word(40)), findsOneWidget);

    // And once more.
    await tapOn(t, button('Fix 1\u00a0word'));
    expect(await finishRound(t, wrong: {word(40)}), [word(40)]);
    expect(find.text('0\u00a0of\u00a01 correct'), findsOneWidget);
    expect(anotherDay, findsNothing);

    await tapOn(t, button('Fix 1\u00a0word'));
    motor.touches.clear();
    expect(await finishRound(t), [word(40)]);
    expect(find.text('The word is correct'), findsOneWidget);
    expect(
      find.text(
        'We’ll check this word on another\u00a0day. '
        'Until then it stays in “To fix”.',
      ),
      findsOneWidget,
    );
    expect(phone.sounds.last, 'drops/drops', reason: 'not the festive one');
    expect(motor.strengths, [.6], reason: 'only for the answer');
    expect(buttons(t), [('10\u00a0more words', primary), ('Finish', quiet)]);
    await tapOn(t, button('10\u00a0more words'));
    expect((await finishRound(t)).toSet(), {
      for (var i = 45; i <= 54; i++) word(i),
    });

    // No mistakes in a batch.
    expect(find.text('All 10\u00a0words correct'), findsOneWidget);
    expect(anotherDay, findsNothing, reason: 'nothing of this batch waits');
    expect(find.text('You are ready for class.'), findsNothing);
    expect(phone.sounds.last, 'drops/finish');
    expect(buttons(t), [('6\u00a0more words', primary), ('Finish', quiet)]);
    await tapOn(t, button('Finish'));
    expect(result, findsNothing);
    expect(find.byType(ExercisesScreen).hitTestable(), findsOneWidget);
    expect(find.text('52\u00a0of\u00a060 correct'), findsOneWidget);
  });

  testWidgets('both words are fixed', (t) async {
    create(20);
    await open(t);
    await tapOn(t, startOf('Spelling'));
    await finishRound(t, wrong: {word(1), word(2)});
    await tapOn(t, button('Fix 2\u00a0words'));
    await finishRound(t);
    expect(find.text('Both words correct'), findsOneWidget);
    expect(
      find.text(
        'We’ll check these words on another\u00a0day. '
        'Until then they stay in “To fix”.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('nothing left to ask today', (t) async {
    create(16);
    answered(1, 3, correct: false);
    answered(1, 3);
    await open(t);
    await tapOn(t, startOf('Spelling'));
    await finishRound(t);
    expect(find.text('All 13\u00a0words correct'), findsOneWidget);
    expect(
      find.text(
        'That’s all for today. We’ll check 3\u00a0words on another\u00a0day.',
      ),
      findsOneWidget,
    );
    expect(bar(t), (13, 16));
    expect(phone.sounds.last, 'drops/finish');
    expect(buttons(t), [('Finish', primary), ('Practice again', quiet)]);
  });

  testWidgets('all the words at once, then the oldest ones again', (t) async {
    create(20);
    await open(t);
    await tapOn(t, button('All 20').first);
    final asked = await finishRound(t);
    expect(asked, hasLength(20));
    expect(find.text('All 20\u00a0words correct'), findsNWidgets(2));
    expect(find.text('You are ready for class.'), findsOneWidget);
    expect(buttons(t), [('Finish', primary), ('Practice again', quiet)]);
    await tapOn(t, button('Practice again'));
    expect((await finishRound(t)).toSet(), hasLength(10));
    expect(find.text('All 10\u00a0words correct'), findsOneWidget);
    expect(find.text('All 20\u00a0words correct'), findsOneWidget);
  });

  testWidgets('all mistakes are fixed at once, however many', (t) async {
    create(20);
    answered(1, 5);
    await open(t);
    await tapOn(t, button('All 20').first);
    await finishRound(t, wrong: {for (var i = 1; i <= 20; i++) word(i)});
    // The next batch would have only the same words.
    expect(buttons(t), [('Fix 20\u00a0words', primary), ('Finish', secondary)]);
    await tapOn(t, button('Fix 20\u00a0words'));
    expect(find.text('1 of 20'), findsOneWidget);
  });

  testWidgets('a word is fixed after midnight: it does not wait', (t) async {
    create(20);
    await open(t);
    await tapOn(t, startOf('Spelling'));
    await finishRound(t, wrong: {word(1)});
    now = now.add(const Duration(days: 1));
    await tapOn(t, button('Fix 1\u00a0word'));
    await finishRound(t);
    expect(find.text('The word is correct'), findsOneWidget);
    expect(find.text('10\u00a0of\u00a020 correct so far'), findsOneWidget);
    expect(anotherDay, findsNothing);
    expect(find.textContaining('To fix'), findsNothing);
  });

  testWidgets('dictation: skipped words are not fixed', (t) async {
    create(20);
    await open(t);
    await tapOn(t, startOf('Dictation'));
    await finishRound(t, wrong: {word(1)}, silent: {word(2), word(3)});
    expect(find.text('7\u00a0of\u00a08 correct'), findsOneWidget);
    expect(bar(t), (7, 20));
    expect(find.text('To fix: 1'), findsOneWidget);
    expect(find.text('2\u00a0words skipped'), findsOneWidget);
    expect(
      find.text(
        'They couldn’t be played: the voice did not answer. '
        'Nothing changed for them.',
      ),
      findsOneWidget,
    );
    expect(buttons(t), [
      ('Fix 1\u00a0word', primary),
      ('Finish', secondary),
      ('13\u00a0more words', secondary),
    ]);
    await tapOn(t, button('Fix 1\u00a0word'));
    expect(phone.words.last, word(1));

    // It cannot be played now, and is still a word to fix when it can.
    await phone.finished('failed');
    await t.pumpAndSettle();
    expect(find.text('Dictation needs a voice'), findsOneWidget);
    await tapOn(t, button('Try again'));
    expect(await finishRound(t), [word(1)]);
    expect(find.textContaining('We’ll check this word'), findsOneWidget);
  });

  testWidgets('dictation: no mistakes, but a word is skipped', (t) async {
    create(3);
    await open(t);
    await tapOn(t, startOf('Dictation'));
    await finishRound(t, silent: {word(2)});
    expect(find.text('2\u00a0of\u00a02 correct'), findsOneWidget);
    expect(find.text('Mistakes'), findsNothing);
    expect(find.textContaining('Nothing changed for it.'), findsOneWidget);
    expect(buttons(t), [('1\u00a0more word', primary), ('Finish', quiet)]);
  });

  testWidgets('dictation: the voice goes away on the result', (t) async {
    create(20);
    await open(t);
    await tapOn(t, startOf('Dictation'));
    await finishRound(t, wrong: {word(1)});
    phone.voices = [];
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      t.binding.handleAppLifecycleStateChanged(state);
    }
    await t.pumpAndSettle();
    expect(find.text('9\u00a0of\u00a010 correct'), findsOneWidget);
    expect(buttons(t), [('Finish', primary)]);
  });

  testWidgets('large text: only the main button stays at the bottom', (
    t,
  ) async {
    bool isInList(String label) => find
        .descendant(of: find.byType(CustomScrollView), matching: button(label))
        .evaluate()
        .isNotEmpty;
    for (final (scale, areAbove) in [(1.2, false), (1.3, true)]) {
      create(20);
      await open(t, textScale: scale);
      await tapOn(t, startOf('Spelling'));
      await finishRound(t, wrong: {word(1)});
      final last = find.text(word(1));
      await scrollTo(t, button('11\u00a0more words'));
      expect(isInList('Fix 1\u00a0word'), isFalse);
      for (final label in ['Finish', '11\u00a0more words']) {
        expect(isInList(label), areAbove, reason: '$label, x$scale');
        await scrollTo(t, button(label));
        expect(
          t.getTopLeft(button(label)).dy,
          greaterThan(t.getTopLeft(last).dy),
        );
      }
      await tapOn(t, button('11\u00a0more words'));
      await finishRound(t);
      expect(isInList('Finish'), isFalse);
      expect(isInList('Practice again'), areAbove);
      await t.pumpWidget(const SizedBox());
    }
  });

  testWidgets('a screen reader goes to the outcome of an open screen', (
    t,
  ) async {
    final semantics = t.ensureSemantics();
    final focused = <Object?>[];
    final messenger = t.binding.defaultBinaryMessenger;
    messenger.setMockDecodedMessageHandler<Object?>(
      SystemChannels.accessibility,
      (message) async {
        if (message case {'type': 'focus', 'nodeId': final id}) focused.add(id);
        return null;
      },
    );
    addTearDown(
      () => messenger.setMockDecodedMessageHandler<Object?>(
        SystemChannels.accessibility,
        null,
      ),
    );
    create(2);
    await open(t);
    await tapOn(t, startOf('Spelling'));
    await tapOn(t, find.text('I don’t know'));
    await tapOn(t, find.text('Next'));
    await tapOn(t, find.text('I don’t know'));
    reduceMotion(t, false);
    await t.pump();
    focused.clear();
    await t.tap(find.text('Next'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 200));
    expect(result, findsOneWidget);
    expect(focused, isEmpty, reason: 'the screen is still opening');
    await t.pump(const Duration(seconds: 1));
    await t.pump();
    expect(focused, [t.getSemantics(find.text('0\u00a0of\u00a02 correct')).id]);

    // With reduced motion the screen is open at once.
    reduceMotion(t, true);
    await t.pumpAndSettle();
    await tapOn(t, button('Fix 2\u00a0words'));
    await finishRound(t);
    final title = t.getSemantics(find.text('Both words correct'));
    expect(focused.last, title.id);
    expect(title.label, contains('Both words correct\nThat’s all for today.'));
    semantics.dispose();
  });

  test('numbers and words', () {
    String of(String code, int count) {
      final l10n = lookupAppLocalizations(Locale(code));
      return [
        l10n.fixWords(count),
        l10n.moreWords(count),
        l10n.allCorrect(count),
      ].join(', ');
    }

    expect(
      of('en', 1),
      'Fix 1\u00a0word, 1\u00a0more word, The word is correct',
    );
    expect(
      of('en', 2),
      'Fix 2\u00a0words, 2\u00a0more words, Both words correct',
    );
    expect(
      of('ru', 1),
      'Доработать 1\u00a0слово, Ещё 1\u00a0слово, 1\u00a0слово верно',
    );
    expect(
      of('ru', 2),
      'Доработать 2\u00a0слова, Ещё 2\u00a0слова, Оба слова верно',
    );
    expect(
      of('ru', 5),
      'Доработать 5\u00a0слов, Ещё 5\u00a0слов, Все 5\u00a0слов верно',
    );
    expect(
      of('ru', 22),
      'Доработать 22\u00a0слова, Ещё 22\u00a0слова, Все 22\u00a0слова верно',
    );
  });

  for (final width in [320.0, 393.0]) {
    testWidgets('no usual word is split, $width pt, x3.12', (t) async {
      t.platformDispatcher.localesTestValue = [const Locale('ru')];
      void expectWhole() {
        for (final paragraph in t.renderObjectList<RenderParagraph>(
          find.descendant(of: result, matching: find.byType(RichText)),
        )) {
          // The cards of words have a look of their own.
          if (RegExp(r'^(w|tr)\d+$').hasMatch(paragraph.text.toPlainText())) {
            continue;
          }
          expect(
            paragraph.getMinIntrinsicWidth(double.infinity),
            lessThanOrEqualTo(paragraph.constraints.maxWidth),
            reason: paragraph.text.toPlainText(),
          );
        }
      }

      create(20);
      // High enough to have everything built, and with the keyboard closed.
      await open(t, textScale: 3.12, size: Size(width, 5000));
      await tapOn(t, startOf('Диктант'));
      await finishRound(t, wrong: {word(1), word(2)}, silent: {word(3)});
      expect(find.text('Верно 7\u00a0из\u00a09'), findsOneWidget);
      expectWhole();
      await tapOn(t, button('Доработать 2\u00a0слова'));
      await finishRound(t, wrong: {word(1)});
      expect(find.textContaining('Верное слово проверим'), findsOneWidget);
      expectWhole();
      await tapOn(t, button('Доработать 1\u00a0слово'));
      await finishRound(t);
      expect(find.textContaining('Это слово проверим'), findsOneWidget);
      expectWhole();
      await tapOn(t, button('Ещё 11\u00a0слов'));
      await finishRound(t);
      expect(find.textContaining('На сегодня всё'), findsOneWidget);
      expectWhole();
    });
  }

  testWidgets('no mistakes, 320 x 568, x3.12: everything can be reached', (
    t,
  ) async {
    create(20);
    answered(1, 1, correct: false);
    answered(1, 1);
    await open(t, textScale: 3.12, size: const Size(320, 568));
    await tapOn(t, find.text('Spelling'));
    await tapOn(t, button('All 20 words at once'));
    await finishRound(t);
    expect(button('Finish').hitTestable(), findsOneWidget);
    for (final text in ['19\u00a0of\u00a020 correct so far', 'To fix: 1']) {
      await scrollTo(t, find.text(text));
      expect(find.text(text).hitTestable(), findsOneWidget);
    }
    await tapOn(t, button('Practice again'));
    expect(series, findsOneWidget);
  });
}
