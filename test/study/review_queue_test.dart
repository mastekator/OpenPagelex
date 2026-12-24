import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:openpagelex/data/models.dart';
import 'package:openpagelex/study/review_queue.dart';

StudyCard _card(int id, [Direction direction = Direction.recognize]) =>
    StudyCard(
      item: Item('word$id', id: id, translations: const {}, note: ''),
      direction: direction,
      language: 'aa',
      progress: const Progress(),
      isTyped: false,
    );

List<StudyCard> _allCards(int words) => [
  for (var id = 0; id < words; id++)
    for (final direction in Direction.values) _card(id, direction),
];

/// Answers everything right and returns the cards in the order they were shown.
List<StudyCard> _drain(ReviewQueue queue) {
  final shown = <StudyCard>[];
  while (queue.current != null) {
    shown.add(queue.current!);
    queue.next(null);
  }
  return shown;
}

void _expectApart(List<StudyCard> cards, {String? reason}) {
  for (var i = 1; i < cards.length; i++) {
    expect(cards[i].item.id, isNot(cards[i - 1].item.id), reason: reason);
  }
}

void main() {
  test('every card is shown once in random order', () {
    final cards = _allCards(10);
    final first = _drain(ReviewQueue(cards, Random(1)));
    final second = _drain(ReviewQueue(cards, Random(2)));
    expect(first, unorderedEquals(cards));
    expect(first, isNot(second));
    expect(ReviewQueue(cards, Random(1)).length, 30);
  });

  test('cards of one word are never next to each other', () {
    for (var seed = 0; seed < 300; seed++) {
      for (final words in [2, 3, 12]) {
        _expectApart(_drain(ReviewQueue(_allCards(words), Random(seed))));
      }
      // The first word has to take every other place here.
      _expectApart(
        _drain(
          ReviewQueue([
            _card(1),
            _card(1, Direction.recall),
            _card(1, Direction.listen),
            _card(2),
            _card(3),
          ], Random(seed)),
        ),
      );
    }
  });

  test('one word alone still gets all its cards', () {
    expect(_drain(ReviewQueue(_allCards(1), Random(1))), hasLength(3));
  });

  test('a mistake comes back after three other cards, as it was returned', () {
    final queue = ReviewQueue([
      for (var id = 0; id < 9; id++) _card(id),
    ], Random(1));
    final again = _card(queue.current!.item.id);
    queue.next(again);
    expect(queue.length, 9);
    expect(_drain(queue).indexOf(again), 3);
  });

  test('a mistake goes to the end when fewer than three cards are left', () {
    final queue = ReviewQueue([_card(1), _card(2), _card(3)], Random(1));
    final again = _card(queue.current!.item.id);
    queue.next(again);
    expect(_drain(queue).last, again);

    final single = ReviewQueue([_card(1)], Random(1))..next(again);
    expect(single.current, again);
  });

  test('a mistake with only another card of the same word left', () {
    final queue = ReviewQueue([
      _card(1),
      _card(1, Direction.recall),
    ], Random(1));
    final wrong = queue.current!;
    queue.next(wrong);
    expect(queue.length, 2);
    expect(queue.current, isNot(wrong));
    expect(_drain(queue).last, wrong);
  });

  test('a returned card does not touch other cards of its word', () {
    for (var seed = 0; seed < 300; seed++) {
      for (final words in [3, 4, 6]) {
        final queue = ReviewQueue(_allCards(words), Random(seed));
        final wrong = queue.current!;
        queue.next(wrong);
        final rest = _drain(queue);
        _expectApart([wrong, ...rest], reason: 'seed $seed, $words words');
        expect(rest.indexOf(wrong), greaterThanOrEqualTo(3));
      }
    }
  });

  test('postponed cards leave the queue, the others stay apart', () {
    for (var seed = 0; seed < 100; seed++) {
      final queue = ReviewQueue(_allCards(6), Random(seed));
      final current = queue.current!;
      queue.postpone([
        for (var id = 0; id < 6; id++) _card(id, Direction.listen),
      ]);
      expect(queue.length, 12);
      if (current.direction != Direction.listen) {
        expect(queue.current, current);
      }
      final shown = _drain(queue);
      _expectApart(shown);
      expect(shown.where((c) => c.direction == Direction.listen), isEmpty);
    }
  });
}
