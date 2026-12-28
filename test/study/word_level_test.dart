import 'package:flutter_test/flutter_test.dart';
import 'package:openpagelex/data/models.dart';
import 'package:openpagelex/study/schedule.dart';
import 'package:openpagelex/study/word_level.dart';

Progress _card(int step, {int? wrongOn}) => Progress(
  step: step,
  introducedOn: 900,
  lastOn: 990,
  dueOn: 1000,
  wrongOn: wrongOn,
);

/// The level after more answers to [card], each with its day.
WordLevel _after(Progress card, List<(int day, bool correct)> answers) =>
    cardLevel(
      answers.fold(
        card,
        (card, answer) =>
            afterAnswer(card, correct: answer.$2, today: answer.$1),
      ),
    );

void main() {
  test('the step decides the level of a card without mistakes', () {
    expect(cardLevel(const Progress()), WordLevel.fresh);
    expect(
      [for (var step = 0; step < 6; step++) cardLevel(_card(step))],
      [
        WordLevel.started,
        WordLevel.started,
        WordLevel.growing,
        WordLevel.growing,
        WordLevel.learned,
        WordLevel.learned,
      ],
    );
  });

  test('a card is learned only after a right answer on a later day', () {
    expect(cardLevel(_card(4, wrongOn: 989)), WordLevel.learned);
    expect(cardLevel(_card(4, wrongOn: 990)), WordLevel.growing);
    expect(cardLevel(_card(3, wrongOn: 989)), WordLevel.growing);

    final card = _card(8);
    expect(_after(card, [(1000, false)]), WordLevel.growing);
    expect(_after(card, [(1000, false), (1000, true)]), WordLevel.growing);
    expect(
      _after(card, [(1000, false), (1000, true), (1001, true)]),
      WordLevel.learned,
    );
    expect(_after(card, [(1000, false), (1001, true)]), WordLevel.learned);
  });

  test('a mistake takes away one level at most', () {
    for (var step = 0; step < 12; step++) {
      final before = cardLevel(_card(step));
      final after = _after(_card(step), [(1000, false)]);
      expect(
        before.index - after.index,
        inInclusiveRange(0, 1),
        reason: 'from step $step',
      );
      expect(after, isNot(WordLevel.fresh));
    }
  });

  test('the weakest card that was ever asked decides the level of a word', () {
    const fresh = Progress();
    expect(wordLevel([]), WordLevel.fresh);
    expect(wordLevel([fresh, fresh, fresh]), WordLevel.fresh);
    expect(wordLevel([fresh, _card(4), fresh]), WordLevel.learned);
    expect(wordLevel([_card(4), _card(2), fresh]), WordLevel.growing);
    expect(wordLevel([_card(4), _card(2), _card(0)]), WordLevel.started);
  });
}
