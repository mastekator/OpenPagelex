import 'package:flutter/cupertino.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openpagelex/data/models.dart';
import 'package:openpagelex/data/store.dart';
import 'package:openpagelex/screens/exercise_result.dart';
import 'package:openpagelex/screens/review.dart';
import 'package:openpagelex/theme/theme.dart';
import 'package:openpagelex/widgets/app_button.dart';
import 'package:sqlite3/sqlite3.dart';

import '../helpers.dart';

/// "I don’t know" and "Next" take the place of each other: a second tap, meant for the button that
/// has just gone, must not press the new one.
void main() {
  // All words are made up.
  const words = [
    ItemInput('lumeta', translations: {'yy': 'one'}),
    ItemInput('sirope', translations: {'yy': 'two'}),
    ItemInput('dolanu', translations: {'yy': 'three'}),
  ];
  late Database db;
  late Store store;
  late DateTime now;

  setUp(() {
    now = DateTime(2030, 1, 1, 12);
    db = sqlite3.openInMemory();
    store = Store(db, now: () => now)
      ..setUpLanguages(learning: 'xx', hints: ['yy'])
      ..createLesson('Lesson 1', words);
    addTearDown(store.dispose);
  });

  List<StudyCard> left() => store.today(canSpeak: true).cards;

  /// Answers right until only typed cards are left for today.
  void learn() {
    void answer(Iterable<StudyCard> cards) {
      for (final card in cards) {
        store.answer(card, correct: true, canSpeak: true);
      }
    }

    while (!left().any((card) => card.isTyped)) {
      answer(left());
      now = now.add(const Duration(days: 1));
    }
    answer(left().where((card) => !card.isTyped));
    expect(left().length, greaterThan(1));
  }

  final field = find.byType(CupertinoTextField);
  final answer = find.text('Here it is');
  final dontKnow = find.widgetWithText(AppButton, 'I don’t know');
  final next = find.widgetWithText(AppButton, 'Next');

  List<List<Object?>> saved() => [
    for (final table in ['card', 'answer', 'exercise_answer'])
      for (final row in db.select('SELECT * FROM $table')) row.values,
  ];

  Future<void> review(WidgetTester t) =>
      tapOn(t, find.widgetWithText(AppButton, 'Review'));

  final ways = <String, Future<void> Function(WidgetTester)>{
    'review': review,
    'typed review': review,
    'exercise': (t) async {
      await tapOn(t, find.text('Lessons').last);
      await tapOn(t, find.text('Lesson 1'));
      await tapOn(t, find.widgetWithText(AppButton, 'Exercises'));
      await tapOn(t, startOf('Spelling'));
    },
  };
  for (final MapEntry(key: name, value: open) in ways.entries) {
    for (final isReduced in [false, true]) {
      for (final ms in [100, 200]) {
        testWidgets('$name, ${isReduced ? 'reduced ' : ''}motion, $ms ms', (
          t,
        ) async {
          if (name == 'typed review') learn();
          await pumpApp(
            t,
            store: store,
            width: 393,
            height: 852,
            now: () => now,
          );
          await open(t);
          expect(find.byType(ReviewScreen), findsOneWidget);
          expect(field, name == 'review' ? findsNothing : findsOneWidget);
          reduceMotion(t, isReduced);
          await t.pump();

          Future<void> tapTwice(Finder button) async {
            final place = t.getCenter(button);
            await t.tapAt(place);
            await t.pump();
            await t.pump(Duration(milliseconds: ms));
            await t.tapAt(place);
            await t.pump();
          }

          final total = RegExp(r'^\d+ of \d+$');
          String number() => t.widget<Text>(find.textContaining(total)).data!;
          final first = number();
          await tapTwice(dontKnow);
          expect(answer, findsOneWidget);
          expect(number(), first);
          await t.pump(Motion.secondTap);
          expect(answer, findsOneWidget);

          final before = saved();
          await tapTwice(next);
          expect(answer, findsNothing);
          expect(dontKnow, findsOneWidget);
          expect(saved(), before);

          // After a pause the first tap is enough.
          await t.pump(Motion.secondTap);
          await t.tap(dontKnow);
          await t.pump();
          expect(answer, findsOneWidget);
          expect(saved(), isNot(before));
          await t.pump(Motion.secondTap);
          await t.tap(next);
          await t.pump();
          expect(answer, findsNothing);
          // The voice of the last card has a timer.
          await t.tap(find.bySemanticsLabel('End session'));
          await t.pump(const Duration(seconds: 2));
          await t.pump(const Duration(seconds: 2));
          expect(find.byType(ReviewScreen), findsNothing);
        });
      }
    }
  }

  for (final isReduced in [false, true]) {
    for (final ms in [100, 200]) {
      testWidgets('the result of an exercise stays, '
          '${isReduced ? 'reduced ' : ''}motion, $ms ms', (t) async {
        await pumpApp(t, store: store, width: 393, height: 852, now: () => now);
        await ways['exercise']!(t);
        reduceMotion(t, isReduced);
        await t.pumpAndSettle();
        for (final word in words) {
          await tapOn(t, dontKnow);
          await t.pump(Motion.secondTap);
          if (word == words.last) break;
          await tapOn(t, next);
          await t.pump(Motion.secondTap);
        }
        final before = saved();
        final place = t.getCenter(next);
        await t.tapAt(place);
        await t.pump();
        await t.pump(Duration(milliseconds: ms));
        await t.tapAt(place);
        await t.pumpAndSettle();
        final result = find.byType(ExerciseResultScreen);
        expect(result, findsOneWidget);
        expect(find.byType(ReviewScreen), findsNothing);
        expect(saved(), before);

        // After a pause the first tap is enough.
        await t.pump(Motion.secondTap);
        await t.tap(find.widgetWithText(AppButton, 'Finish'));
        await t.pumpAndSettle();
        expect(result, findsNothing);
      });
    }
  }
}
