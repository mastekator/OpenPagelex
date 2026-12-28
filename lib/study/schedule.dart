import 'dart:math';

import '../data/models.dart';

/// Days until the next review after a right answer, for steps 1, 2 and so on.
const _intervals = [1, 3, 7, 14, 30, 60, 120, 240];

/// Right answers in a row after which the word is typed.
const typingStreak = 3;

/// The number of the calendar date [time] shows. Clock changes do not affect it.
int dayNumber(DateTime time) =>
    DateTime.utc(time.year, time.month, time.day).millisecondsSinceEpoch ~/
    Duration.millisecondsPerDay;

/// The progress of a card after an answer given on the day [today].
Progress afterAnswer(
  Progress before, {
  required bool correct,
  required int today,
}) {
  final Progress(:step, :streak, :lapsed, :dueOn) = before;
  // Already answered right today: several right answers a day count as one.
  if (correct && dueOn != null && dueOn > today) return before;

  final isStepUp = correct && !lapsed;
  final newStep = isStepUp
      ? step + 1
      : !correct && !lapsed
      ? step ~/ 2
      : step;
  return Progress(
    step: newStep,
    streak: isStepUp ? streak + 1 : 0,
    lapsed: !correct,
    dueOn: isStepUp
        ? today + _intervals[min(newStep, _intervals.length) - 1]
        : correct
        ? today + 1
        : today,
    introducedOn: before.introducedOn ?? today,
    lastOn: today,
    wrongOn: correct ? before.wrongOn : today,
  );
}
