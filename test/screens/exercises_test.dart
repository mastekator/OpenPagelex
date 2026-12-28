import 'dart:async';
import 'dart:math';

import 'package:flutter/cupertino.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart';
import 'package:openpagelex/data/models.dart';
import 'package:openpagelex/data/store.dart';
import 'package:openpagelex/ink/ink_body.dart';
import 'package:openpagelex/ink/ink_stage.dart';
import 'package:openpagelex/screens/exercise_result.dart';
import 'package:openpagelex/screens/exercises.dart';
import 'package:openpagelex/screens/lesson.dart';
import 'package:openpagelex/screens/no_voice.dart';
import 'package:openpagelex/screens/review.dart';
import 'package:openpagelex/speech/speech.dart';
import 'package:openpagelex/theme/theme.dart';
import 'package:openpagelex/widgets/app_button.dart';
import 'package:openpagelex/widgets/ink_bars.dart';
import 'package:openpagelex/widgets/empty_state.dart';
import 'package:openpagelex/widgets/level_tag.dart';
import 'package:openpagelex/widgets/note.dart';
import 'package:openpagelex/widgets/speak_button.dart';
import 'package:sqlite3/sqlite3.dart';

import '../helpers.dart';

// All words are made up.
void main() {
  const words = [
    ItemInput('lumeta', translations: {'yy': 'one', 'zz-Aaaa': 'uno'}),
    ItemInput('sirope', translations: {'yy': 'two'}),
    ItemInput('dolanu', translations: {'yy': 'three'}),
  ];
  late Database db;
  late Store store;
  late int lesson;

  void create(
    List<ItemInput> items, {
    List<String> hints = const ['yy', 'zz-Aaaa'],
    String title = 'Lesson 1',
  }) {
    db = sqlite3.openInMemory();
    store = Store(db, now: testNow)
      ..setUpLanguages(learning: 'xx', hints: hints);
    addTearDown(store.dispose);
    lesson = store.createLesson(title, items);
  }

  setUp(() => create(words));

  final choice = find.byType(ExercisesScreen);
  final series = find.byType(ReviewScreen);
  final result = find.byType(ExerciseResultScreen);
  final lessonScreen = find.byType(LessonScreen);
  final field = find.byType(CupertinoTextField);
  Future<void> close(WidgetTester t) =>
      t.tap(find.bySemanticsLabel('End session'));
  Finder shown(String text) => find.text(text).hitTestable();

  /// Opens the choice of an exercise from the lesson.
  Future<FakePhoneVoice> open(
    WidgetTester t, {
    FakePhoneVoice? voice,
    Speech? speech,
    double textScale = 1,
    double width = 393,
    double height = 852,
    Brightness brightness = Brightness.light,
  }) async {
    final phone = voice ?? FakePhoneVoice();
    await pumpApp(
      t,
      store: store,
      voice: phone,
      speech: speech,
      textScale: textScale,
      width: width,
      height: height,
      brightness: brightness,
    );
    final l10nLessons = find.byWidgetPredicate(
      (widget) =>
          widget is Text &&
          (widget.data == 'Lessons' || widget.data == 'Параграфы'),
    );
    await tapOn(t, l10nLessons.last);
    await tapOn(t, find.text(store.lessons().single.title));
    await tapOn(
      t,
      find.byWidgetPredicate(
        (widget) =>
            widget is AppButton &&
            (widget.label == 'Exercises' || widget.label == 'Упражнения'),
      ),
    );
    expect(choice, findsOneWidget);
    return phone;
  }

  Future<void> answer(WidgetTester t, String typed) async {
    await t.enterText(field, typed);
    await t.pump();
    await t.tap(find.widgetWithText(AppButton, 'Check'));
    await t.pumpAndSettle();
  }

  Future<void> next(WidgetTester t) => tapOn(t, find.text('Next'));

  /// Every word that the phone is asked to read fails.
  Future<void> failAll(WidgetTester t, FakePhoneVoice phone) async {
    while (series.evaluate().isNotEmpty) {
      await phone.finished('failed');
      await t.pumpAndSettle();
    }
  }

  /// The word whose translation is asked.
  ItemInput asked() => words.firstWhere(
    (word) => find.text(word.translations['yy']!).evaluate().isNotEmpty,
  );

  List<List<Object?>> saved() => [
    for (final table in ['card', 'answer', 'day', 'setting'])
      for (final row in db.select('SELECT * FROM $table')) row.values,
  ];

  /// The saved answers in exercises by the word.
  Map<String, (String, int)> answers() => {
    for (final row in db.select(
      'SELECT term, exercise, correct FROM exercise_answer '
      'JOIN item ON item.id = item_id',
    ))
      row['term'] as String: (row['exercise'] as String, row['correct'] as int),
  };

  int answerCount() => db.select('SELECT * FROM exercise_answer').length;

  /// [text] is read aloud once, as a heading.
  void expectHeading(String text) => expect(
    find.semantics.byLabel(text).evaluate().single,
    isSemantics(label: text, isHeader: true),
  );

  InkPose pose(WidgetTester t) => t
      .widgetList<Blot>(find.byType(Blot).hitTestable())
      .firstWhere((blot) => blot.who == Ink.blot)
      .pose;

  testWidgets('spelling: every word once, a typo is right, the review stays', (
    t,
  ) async {
    final phone = await open(t);
    final before = saved();
    expect(before, isNotEmpty);
    await tapOn(t, find.text('Spelling'));
    expect(find.textContaining('Type it in'), findsOneWidget);
    final seen = <String>[];
    late ItemInput wrong, unknown;
    for (var i = 0; i < 3; i++) {
      expect(find.text('${i + 1} of 3'), findsOneWidget);
      // The word may not be heard before the answer.
      expect(find.byType(SpeakButton).hitTestable(), findsNothing);
      final word = asked();
      seen.add(word.term);
      switch (i) {
        case 0:
          await answer(t, word.term.substring(1));
          expect(find.text('Correct, with a typo'), findsOneWidget);
        case 1:
          wrong = word;
          await answer(t, 'qqq');
          expect(find.text('Incorrect'), findsOneWidget);
          expect(find.textContaining('come back'), findsNothing);
        case 2:
          unknown = word;
          await tapOn(t, find.text('I don’t know'));
          expect(find.text('Here it is'), findsOneWidget);
      }
      expect(answerCount(), i + 1, reason: 'saved before "Next"');
      expect(find.byType(SpeakButton).hitTestable(), findsOneWidget);
      expect(find.byType(LevelTag), findsNothing);
      await next(t);
    }
    expect(answers(), {
      seen.first: ('spelling', 1),
      wrong.term: ('spelling', 0),
      unknown.term: ('spelling', 0),
    });
    expect(seen.toSet(), hasLength(3));
    expect(phone.sounds, [
      'drops/typo',
      'drops/mistake',
      'drops/skip',
      'drops/drops',
    ]);
    expect(series, findsNothing);
    expect(shown('1 of 3 correct'), findsOneWidget);
    expect(shown('Mistakes'), findsOneWidget);
    expect(shown(wrong.term), findsOneWidget);
    expect(shown(unknown.term), findsOneWidget);
    expect(shown(seen.first), findsNothing);
    expect(find.byType(SpeakButton).hitTestable(), findsNWidgets(2));
    expect(saved(), before);

    await swipeBack(t);
    expect(result, findsNothing);
    expect(choice, findsNothing);
    expect(lessonScreen, findsOneWidget);
    expect(saved(), before);
  });

  testWidgets('left in the middle: the given answers are saved', (t) async {
    await open(t);
    await tapOn(t, find.text('Spelling'));
    final first = asked().term;
    await answer(t, first);
    await next(t);
    final second = asked().term;
    final dontKnow = find.text('I don’t know');
    // Two taps before the next frame are one answer.
    await t.tap(dontKnow);
    await t.tap(dontKnow);
    await t.pumpAndSettle();
    await next(t);
    await t.enterText(field, 'some');
    await close(t);
    await t.pumpAndSettle();
    expect(series, findsNothing);
    expect(answerCount(), 2);
    expect(answers(), {first: ('spelling', 1), second: ('spelling', 0)});
  });

  testWidgets('all right, then once more from zero', (t) async {
    final phone = await open(t);
    await tapOn(t, find.text('Spelling'));
    for (var i = 0; i < 3; i++) {
      await answer(t, asked().term);
      await next(t);
    }
    expect(find.text('All 3 words correct'), findsOneWidget);
    expect(find.text('Mistakes'), findsNothing);
    expect(phone.sounds, [
      for (var i = 1; i <= 3; i++) 'drops/correct-$i',
      'drops/finish',
    ]);
    expect(pose(t), InkPose.good);
    // In the middle between the bar and the buttons.
    final picture = find.descendant(
      of: find.byType(EmptyState),
      matching: find.byType(Blot),
    );
    final place = t
        .getRect(picture.first)
        .expandToInclude(t.getRect(find.text('You are ready for class.')));
    final button = t.getRect(find.widgetWithText(AppButton, 'Finish'));
    expect(place.center.dy, closeTo((40 + Sizes.navBar + button.top) / 2, 20));
    await tapOn(t, find.text('Start over'));
    expect(result, findsNothing);
    expect(find.text('1 of 3'), findsOneWidget);
    for (var i = 0; i < 3; i++) {
      await tapOn(t, find.text('I don’t know'));
      await next(t);
    }
    expect(find.text('0 of 3 correct'), findsOneWidget);
  });

  testWidgets('the blots of a perfect result hop once', (t) async {
    create(words.take(1).toList());
    await open(t);
    await tapOn(t, find.text('Spelling'));
    await answer(t, asked().term);
    reduceMotion(t, false);
    await t.pump();
    await t.tap(find.text('Next'));

    /// How high the blot that asks jumps.
    Future<double> highest() async {
      final body = t.state<InkStageState>(find.byType(InkStage)).body(Ink.pink);
      var top = 0.0;
      for (var i = 0; i < 90; i++) {
        await t.pump(const Duration(milliseconds: 16));
        top = min(top, body.jump);
      }
      return top;
    }

    expect(await highest(), lessThan(-5));
    expect(result, findsOneWidget);
    // Builds the screen again.
    t.platformDispatcher.textScaleFactorTestValue = 1.2;
    t.view.viewInsets = const FakeViewPadding(bottom: 100);
    expect(await highest(), greaterThan(-1));
  });

  testWidgets('another right word: a new try in spelling, wrong in dictation', (
    t,
  ) async {
    create(const [
      ItemInput('lumeta', translations: {'yy': 'one'}),
      ItemInput('sirope', translations: {'yy': 'one'}),
    ]);
    // Only one of them is asked in this lesson.
    store.deleteItem(store.items(lesson).last.id);
    store.createLesson('Lesson 2', const [
      ItemInput('sirope', translations: {'yy': 'one'}),
    ]);
    for (final exercise in ['Spelling', 'Dictation']) {
      await t.pumpWidget(const SizedBox());
      final phone = FakePhoneVoice();
      await pumpApp(t, store: store, voice: phone, width: 393, height: 852);
      await tapOn(t, find.text('Lessons').last);
      await tapOn(t, find.text('Lesson 1'));
      await tapOn(t, find.widgetWithText(AppButton, 'Exercises'));
      await tapOn(t, find.text(exercise));
      if (exercise == 'Dictation') await phone.finished('spoken');
      await answer(t, 'sirope');
      final isSpelling = exercise == 'Spelling';
      expect(find.byType(Note), isSpelling ? findsOneWidget : findsNothing);
      expect(
        find.text('Incorrect'),
        isSpelling ? findsNothing : findsOneWidget,
      );
      expect(
        answers(),
        isSpelling ? isEmpty : {'lumeta': ('dictation', 0)},
        reason: 'a new try is not an answer',
      );
    }
  });

  group('the question stays while the keyboard closes,', () {
    for (final exercise in ['Spelling', 'Dictation']) {
      for (final button in ['Check', 'I don’t know']) {
        for (final (name, meaning, size) in [
          ('short', 'one', const Size(393, 932)),
          ('80 characters', longPhrase, const Size(393, 932)),
          ('80 characters, small phone', longPhrase, const Size(320, 568)),
        ]) {
          testWidgets('$exercise, $button, $name', (t) async {
            create([
              ItemInput('lumeta', translations: {'yy': meaning}),
            ]);
            final phone = await open(t, width: size.width, height: size.height);
            await tapOn(t, find.text(exercise));
            if (exercise == 'Dictation') await phone.finished('spoken');
            // As on a phone: the keyboard covers the system bar at the bottom.
            void keyboard(double height) => t.view
              ..viewInsets = FakeViewPadding(bottom: height)
              ..padding = FakeViewPadding(top: 40, bottom: max(0, 30 - height));
            keyboard(260);
            await t.pumpAndSettle();
            await t.enterText(field, 'lumeta');
            await t.pump();

            double question() => t
                .getTopLeft(
                  find.descendant(
                    of: series,
                    matching: find.byWidgetPredicate(
                      (w) => w is Blot && w.who == Ink.pink,
                    ),
                  ),
                )
                .dy;
            final tapped = find.widgetWithText(AppButton, button);
            final scroll = PrimaryScrollController.of(t.element(tapped));
            final before = scroll.offset;
            await t.tap(tapped);
            // The place is found under the whole keyboard.
            for (var i = 0; i < 3; i++) {
              await t.pump();
            }
            // On a small phone the page moves once, to the answer.
            if (size.height > 600) expect(scroll.offset, before);
            final after = question();
            final next = find.widgetWithText(AppButton, 'Next');
            final buttonAfter = t.getRect(next);
            for (var height = 260.0; height >= 0; height -= 10) {
              keyboard(height);
              await t.pump();
              expect(question(), after, reason: 'keyboard $height');
              expect(t.getRect(next), buttonAfter);
            }
            await t.pumpAndSettle();
            expect(question(), after);
            await hearAnswer(t, phone);
          });
        }
      }
    }
  });

  testWidgets('dictation: the word is a secret until the answer', (t) async {
    final semantics = t.ensureSemantics();
    final phone = await open(t);
    final before = saved();
    await tapOn(t, find.text('Dictation'));
    expect(find.text('Type what you hear'), findsOneWidget);
    final word = phone.words.single! as String;
    final texts = StringBuffer();
    bool visit(SemanticsNode node) {
      texts.writeln('${node.label} ${node.value} ${node.hint}');
      node.visitChildren(visit);
      return true;
    }

    visit(t.getSemantics(series));
    expect(texts.toString(), isNot(contains(word)));
    expect(find.text(word), findsNothing);
    await phone.finished('spoken');
    await tapOn(t, find.bySemanticsLabel('Play again'));
    expect(phone.words, [word, word]);
    // It was heard before, so the failure is not a reason to skip it.
    await phone.finished('failed');
    await t.pumpAndSettle();
    expect(find.text('1 of 3'), findsOneWidget);

    await answer(t, word);
    expect(find.text('Correct!'), findsOneWidget);
    expect(find.text(word), findsNWidgets(2), reason: 'typed and right');
    final main = words.firstWhere((w) => w.term == word).translations['yy']!;
    expect(find.text(main), findsNWidgets(2), reason: 'question and answer');
    expect(saved(), before);
    semantics.dispose();
  });

  testWidgets('dictation without translations', (t) async {
    create(const [
      ItemInput('lumeta', translations: {'zz-Aaaa': 'uno'}),
      ItemInput('sirope'),
    ]);
    final phone = await open(t);
    await tapOn(t, find.text('Dictation'));
    for (var i = 0; i < 2; i++) {
      final word = phone.words.last;
      await phone.finished('spoken');
      await tapOn(t, find.text('I don’t know'));
      if (word == 'lumeta') {
        expect(find.text('uno'), findsNWidgets(2));
        expect(find.text('lumeta'), findsOneWidget);
      } else {
        expect(find.text('sirope'), findsNWidgets(2));
      }
      await next(t);
    }
    expect(find.text('0 of 2 correct'), findsOneWidget);
  });

  testWidgets('a word that cannot be played is skipped', (t) async {
    final phone = await open(t);
    await tapOn(t, find.text('Dictation'));
    final skipped = phone.words.single! as String;
    await t.enterText(field, 'some');
    await phone.finished('failed');
    await t.pumpAndSettle();
    expect(find.text('1 of 2'), findsOneWidget);
    expect(find.textContaining('later'), findsNothing);
    final bar = t.widget<FillBar>(find.byType(FillBar));
    expect((bar.done, bar.of), (0, 2), reason: 'only fewer in all');
    expect(t.widget<CupertinoTextField>(field).controller!.text, isEmpty);
    expect(t.testTextInput.isVisible, isTrue);
    for (var i = 0; i < 2; i++) {
      final word = phone.words.last! as String;
      expect(word, isNot(skipped));
      await phone.finished('spoken');
      await answer(t, word);
      await next(t);
    }
    expect(find.text('2 of 2 correct'), findsOneWidget);
    expect(phone.sounds.last, 'drops/drops', reason: 'not all were heard');
    expect(find.text('Mistakes'), findsNothing);
    expect(find.text('1 word skipped'), findsOneWidget);
    expect(find.textContaining('the voice did not answer'), findsOneWidget);
    expect(find.text(skipped), findsOneWidget);
    expect(answers(), {
      for (final word in words)
        if (word.term != skipped) word.term: ('dictation', 1),
    });
  });

  testWidgets('the last word is skipped: the result opens', (t) async {
    final phone = await open(t);
    await tapOn(t, find.text('Dictation'));
    for (var i = 0; i < 2; i++) {
      await phone.finished('spoken');
      await tapOn(t, find.text('I don’t know'));
      await next(t);
    }
    await phone.finished('failed');
    await t.pumpAndSettle();
    expect(series, findsNothing);
    expect(find.text('0 of 2 correct'), findsOneWidget);
    expect(find.text('1 word skipped'), findsOneWidget);
  });

  group('a dictation with the cloud voice only:', () {
    late List<int> codes;

    /// Every next word gets the next of [codes], 0 is no network.
    Future<FakePhoneVoice> dictate(WidgetTester t) async {
      FlutterSecureStorage.setMockInitialValues({'voice': 'google key-1'});
      final phone = FakePhoneVoice(voices: []);
      final speech = testSpeech(
        store,
        respond: (_) async => switch (codes.removeAt(0)) {
          0 => throw ClientException(''),
          200 => voiceAnswer(),
          final code => Response('', code),
        },
      );
      await speech.setCloudOn(true);
      await open(t, voice: phone, speech: speech);
      await t.tap(find.text('Dictation'));
      // Not until everything settles: the voice would fail meanwhile.
      for (var i = 0; i < 20; i++) {
        await t.pump(const Duration(milliseconds: 50));
      }
      return phone;
    }

    testWidgets('skipped words are grouped by the reason', (t) async {
      create([...words, const ItemInput('nubila'), const ItemInput('torvek')]);
      codes = [0, 500, 0, 200, 500];
      final phone = await dictate(t);
      await phone.finished('spoken');
      await tapOn(t, find.text('I don’t know'));
      await next(t);
      expect(find.text('0 of 1 correct'), findsOneWidget);
      await scrollTo(t, find.text('4 words skipped'));
      expect(find.text('4 words skipped'), findsOneWidget);
      for (final reason in ['no internet', 'Gemini did not answer']) {
        final group = find.text(
          'They couldn’t be played: $reason. They are not in the score.',
        );
        await scrollTo(t, group);
        expect(group, findsOneWidget);
      }
    });

    testWidgets('no word was played, for one reason', (t) async {
      codes = [0, 0, 0];
      final phone = await dictate(t);
      expect(phone.sounds, isEmpty);
      expect(
        find.textContaining('played: no internet. Try again when you are'),
        findsOneWidget,
      );
    });

    testWidgets('no word was played, the model does not fit', (t) async {
      // The other words are not sent.
      codes = [404];
      await dictate(t);
      expect(codes, isEmpty);
      expect(
        find.textContaining(
          'played: the voice model doesn’t work. '
          'Choose another one in the voice settings.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('no word was played, for different reasons', (t) async {
      codes = [0, 500, 0];
      await dictate(t);
      expect(
        find.textContaining('could be played. Try again a little later.'),
        findsOneWidget,
      );
    });
  });

  testWidgets('a word that was heard is not skipped: the button tells why it '
      'is silent', (t) async {
    final phone = await open(t);
    await tapOn(t, find.text('Dictation'));
    await phone.finished('spoken');
    final button = find.bySemanticsLabel('Play again');
    await t.tap(button);
    await t.pump();
    await phone.finished('failed');
    await t.pump();
    await t.pump();
    final reason = find.text('Couldn’t play it');
    expect(reason, findsOneWidget);
    expect(find.text('1 of 3'), findsOneWidget);
    expect(t.getRect(reason).top, greaterThan(t.getRect(button).center.dy));
    await t.pump(const Duration(seconds: 4));
    expect(reason, findsNothing);
  });

  testWidgets('an answer before the failure counts', (t) async {
    final phone = await open(t);
    await tapOn(t, find.text('Dictation'));
    await tapOn(t, find.text('I don’t know'));
    await phone.finished('failed');
    await t.pumpAndSettle();
    expect(find.text('Here it is'), findsOneWidget);
    expect(find.text('1 of 3'), findsOneWidget);
  });

  testWidgets('a failure while closing opens nothing over the lesson', (
    t,
  ) async {
    create(words.take(1).toList());
    final phone = await open(t);
    await tapOn(t, find.text('Dictation'));
    reduceMotion(t, false);
    await t.pump();
    // The failure is on its way when the user closes the exercise.
    final failure = phone.finished('failed');
    Navigator.pop(t.element(field));
    await failure;
    // The keyboard goes away meanwhile and builds the screen again.
    t.view.viewInsets = const FakeViewPadding(bottom: 100);
    await t.pump(const Duration(milliseconds: 50));
    expect(series, findsOneWidget);
    expect(find.textContaining('for later'), findsNothing);
    reduceMotion(t, true);
    await t.pumpAndSettle();
    expect(series, findsNothing);
    expect(result, findsNothing);
    expect(lessonScreen.hitTestable(), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('no word was played: again, spelling or back to the choice', (
    t,
  ) async {
    final phone = await open(t);
    phone.voices = [];
    await tapOn(t, find.text('Dictation'));

    Future<void> fail() async {
      await failAll(t, phone);
      expect(find.text('Dictation needs a voice'), findsOneWidget);
    }

    // After the first failure the app looks for the voice again and learns that it is gone. The
    // second word is asked for meanwhile, the third one is not.
    await fail();
    expect(phone.words, hasLength(2));
    expect(find.textContaining('no voice on the phone'), findsOneWidget);

    await tapOn(t, find.text('Try again'));
    expect(find.text('Dictation needs a voice'), findsOneWidget);

    for (final back in <Future<void> Function()>[
      () => t.tap(find.bySemanticsLabel('Exercises').hitTestable()),
      () => t.binding.handlePopRoute(),
      () => swipeBack(t),
    ]) {
      await back();
      await t.pumpAndSettle();
      expect(result, findsNothing);
      expect(choice, findsOneWidget);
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
      phone.voices = [];
      await tapOn(t, find.text('Dictation'));
      await fail();
    }
    await tapOn(t, find.text('Practice spelling instead'));
    expect(find.textContaining('Type it in'), findsOneWidget);
    await close(t);
    await t.pumpAndSettle();
    expect(lessonScreen.hitTestable(), findsOneWidget);
  });

  testWidgets('the result says aloud which exercise it is for', (t) async {
    final semantics = t.ensureSemantics();
    await open(t);
    await tapOn(t, find.text('Spelling'));
    for (var i = 0; i < 3; i++) {
      await tapOn(t, find.text('I don’t know'));
      await next(t);
    }
    expectHeading('Spelling');
    expectHeading('0 of 3 correct');
    final order = readingOrder(t);
    expect(order.take(3), ['Spelling', '0 of 3 correct', 'Mistakes']);
    expect(order.sublist(order.length - 2), ['Finish', 'Start over']);

    await tapOn(t, find.text('Start over'));
    for (var i = 0; i < 3; i++) {
      await answer(t, asked().term);
      await next(t);
    }
    expect(find.text('All 3 words correct'), findsOneWidget);
    expectHeading('Spelling');
    semantics.dispose();
  });

  testWidgets('no word was played and none can be spelled', (t) async {
    final semantics = t.ensureSemantics();
    create(const [ItemInput('lumeta')]);
    final phone = await open(t);
    await tapOn(t, find.text('Dictation'));
    await phone.finished('failed');
    await t.pumpAndSettle();
    expect(find.text('Dictation needs a voice'), findsOneWidget);
    expect(find.text('Practice spelling instead'), findsNothing);
    expectHeading('Dictation');
    expect(readingOrder(t), [
      'Exercises',
      'Dictation',
      startsWith('Dictation needs a voice'),
      'Try again',
    ]);
    semantics.dispose();
  });

  group('the choice:', () {
    testWidgets('both can be done', (t) async {
      final semantics = t.ensureSemantics();
      await open(t);
      expect(
        find.textContaining('All 3 words in random order.'),
        findsOneWidget,
      );
      expect(find.textContaining(' of 3'), findsNothing);
      expect(find.text('How to turn on audio'), findsNothing);
      for (final name in ['Spelling', 'Dictation']) {
        expect(
          t.getSemantics(find.text(name)),
          isSemantics(isButton: true, isEnabled: true),
        );
      }
      semantics.dispose();
    });

    testWidgets('no voice, until it is installed', (t) async {
      final semantics = t.ensureSemantics();
      final phone = await open(t, voice: FakePhoneVoice(voices: []));
      final reason = find.text('Nothing can read Xaxish aloud yet');
      expect(reason, findsOneWidget);
      expect(
        t.getSemantics(find.text('Dictation')),
        isSemantics(isButton: true, hasEnabledState: true, isEnabled: false),
      );
      await tapOn(t, find.text('Dictation'));
      expect(series, findsNothing);
      await tapOn(t, find.text('How to turn on audio'));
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
      await tapOn(t, find.text('Dictation'));
      expect(series, findsOneWidget);
      await phone.started();
      semantics.dispose();
    });

    testWidgets('the voice is not known yet', (t) async {
      final gate = Completer<void>();
      final phone = FakePhoneVoice()..answer = gate.future;
      await open(t, voice: phone);
      expect(find.textContaining('Nothing can read'), findsNothing);
      await tapOn(t, find.text('Dictation'));
      expect(series, findsNothing);
      gate.complete();
      await t.pumpAndSettle();
      await tapOn(t, find.text('Dictation'));
      expect(series, findsOneWidget);
      await phone.started();
    });

    testWidgets('no main translations', (t) async {
      create(const [
        ItemInput('lumeta', translations: {'zz-Aaaa': 'uno'}),
      ]);
      await open(t);
      expect(
        find.text(
          'No word here has a Yoyish translation yet. Add at least one.',
        ),
        findsOneWidget,
      );
      await tapOn(t, find.text('Spelling'));
      expect(series, findsNothing);
    });

    testWidgets('some main translations', (t) async {
      create([...words, const ItemInput('ubu')]);
      await open(t);
      expect(
        find.textContaining('3 of 4: the others have no Yoyish translation'),
        findsOneWidget,
      );
      await tapOn(t, find.text('Spelling'));
      expect(find.text('1 of 3'), findsOneWidget);
    });
  });

  group('no overflow with', () {
    const hints = ['yy', 'zz-Aaaa', 'phrase', 'word'];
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
          final isRu = locale == 'ru';
          create(
            [
              for (var i = 0; i < 3; i++)
                ItemInput(
                  '$i${term.substring(1)}',
                  translations: {
                    if (i > 0)
                      for (final code in hints) code: '$i${term.substring(1)}',
                  },
                ),
            ],
            hints: hints,
            title: term,
          );
          final phone = await open(
            t,
            width: 320,
            height: 568,
            textScale: scale,
            brightness: brightness,
          );
          await scrollTo(t, find.text('nothing'));
          await tapOn(t, find.text(isRu ? 'Диктант' : 'Dictation'));
          await phone.finished('failed');
          await t.pumpAndSettle();
          for (var i = 0; i < 2; i++) {
            await phone.finished('spoken');
            await tapOn(t, find.text(isRu ? 'Не знаю' : 'I don’t know'));
            await scrollTo(t, find.text('nothing'));
            await tapOn(t, find.text(isRu ? 'Дальше' : 'Next'));
          }
          expect(
            find.text(isRu ? 'Верно 0 из 2' : '0 of 2 correct'),
            findsOneWidget,
          );
          await scrollTo(t, find.text('nothing'));

          // Nothing is played at all.
          phone.voices = [];
          await tapOn(t, find.text(isRu ? 'Пройти ещё раз' : 'Start over'));
          await failAll(t, phone);
          await scrollTo(t, find.text('nothing'));
          await t.binding.handlePopRoute();
          await t.pumpAndSettle();
          // The choice without a voice and with a part of the words.
          final part = find.textContaining(isRu ? '2 из 3' : '2 of 3');
          await scrollTo(t, part);
          expect(part.hitTestable(), findsOne);
          await scrollTo(t, find.text('nothing'));
        });
      }
    }
  });
}
