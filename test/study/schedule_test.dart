import 'package:flutter_test/flutter_test.dart';
import 'package:openpagelex/data/models.dart';
import 'package:openpagelex/study/schedule.dart';

const _today = 1000;

/// A card that is due today.
Progress _card({int step = 0, int streak = 0, bool lapsed = false}) => Progress(
  step: step,
  streak: streak,
  lapsed: lapsed,
  dueOn: _today,
  introducedOn: 900,
  lastOn: 990,
);

({int step, int streak, bool lapsed, int days}) _after(
  Progress before, {
  required bool correct,
}) {
  final after = afterAnswer(before, correct: correct, today: _today);
  return (
    step: after.step,
    streak: after.streak,
    lapsed: after.lapsed,
    days: after.dueOn! - _today,
  );
}

void main() {
  test('a right answer moves the card up the ladder', () {
    const days = [1, 3, 7, 14, 30, 60, 120, 240, 240, 240];
    for (final (step, interval) in days.indexed) {
      expect(_after(_card(step: step, streak: 1), correct: true), (
        step: step + 1,
        streak: 2,
        lapsed: false,
        days: interval,
      ), reason: 'from step $step');
    }
  });

  test('the first answer introduces the card, later ones do not', () {
    final first = afterAnswer(const Progress(), correct: true, today: _today);
    expect(first.introducedOn, _today);
    expect(first.lastOn, _today);
    final second = afterAnswer(first, correct: false, today: _today + 1);
    expect(second.introducedOn, _today);
    expect(second.lastOn, _today + 1);
  });

  test('the last mistake is remembered until the next one', () {
    var card = afterAnswer(const Progress(), correct: true, today: _today);
    expect(card.wrongOn, isNull);
    for (final (day, correct, wrongOn) in [
      (1, false, 1),
      (1, true, 1),
      (2, true, 1),
      (5, false, 5),
    ]) {
      card = afterAnswer(card, correct: correct, today: _today + day);
      expect(card.wrongOn, _today + wrongOn);
    }
  });

  test('a mistake halves the step and leaves the card for today', () {
    for (final (step, half) in [(0, 0), (1, 0), (4, 2), (5, 2), (9, 4)]) {
      expect(_after(_card(step: step, streak: 5), correct: false), (
        step: half,
        streak: 0,
        lapsed: true,
        days: 0,
      ), reason: 'from step $step');
    }
  });

  test('another mistake before a right answer does not lower the step', () {
    expect(_after(_card(step: 4, lapsed: true), correct: false), (
      step: 4,
      streak: 0,
      lapsed: true,
      days: 0,
    ));
  });

  test('a right answer after a mistake only brings the card back tomorrow', () {
    expect(_after(_card(step: 4, lapsed: true), correct: true), (
      step: 4,
      streak: 0,
      lapsed: false,
      days: 1,
    ));
  });

  test('a right answer after a mistake made today still corrects it', () {
    final wrong = afterAnswer(
      _card(step: 4, streak: 2),
      correct: false,
      today: _today,
    );
    final right = afterAnswer(wrong, correct: true, today: _today);
    expect(right.lapsed, isFalse);
    expect(right.step, 2);
    expect(right.dueOn, _today + 1);
  });

  test('several right answers in one day count as one', () {
    final once = afterAnswer(_card(), correct: true, today: _today);
    expect(afterAnswer(once, correct: true, today: _today), same(once));
  });

  test('missed days change nothing: the interval starts from the answer', () {
    final late = afterAnswer(
      _card(step: 2, streak: 2),
      correct: true,
      today: _today + 40,
    );
    expect(late.step, 3);
    expect(late.streak, 3);
    expect(late.dueOn, _today + 40 + 7);
  });

  group('day number', () {
    test('changes at midnight', () {
      final evening = dayNumber(DateTime(2027, 3, 9, 23, 59, 59, 999));
      expect(dayNumber(DateTime(2027, 3, 9)), evening);
      expect(dayNumber(DateTime(2027, 3, 10)), evening + 1);
    });

    test('grows by one every date, also when the clocks change', () {
      final first = dayNumber(DateTime(2027));
      for (var i = 0; i < 366; i++) {
        for (final hour in [0, 1, 2, 3, 12, 23]) {
          expect(dayNumber(DateTime(2027, 1, 1 + i, hour)), first + i);
        }
      }
    });
  });
}
