import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:openpagelex/data/models.dart';
import 'package:openpagelex/study/review_queue.dart';

StudyCard _card(
  int id, [
  Direction direction = Direction.recognize,
  String? term,
]) => StudyCard(
  item: Item(term ?? 'word$id', id: id, translations: const {}, note: ''),
  direction: direction,
  language: 'aa',
  progress: const Progress(),
  isTyped: false,
);

/// Words with as many cards as [counts] say.
List<StudyCard> _cards(List<int> counts) => [
  for (final (id, count) in counts.indexed)
    for (final direction in Direction.values.take(count)) _card(id, direction),
];

String _spelling(StudyCard card) => card.item.term.toLowerCase();

/// Shows the cards to the end and checks the rule at every step. [isWrong] decides which answers
/// are mistakes.
List<StudyCard> _play(
  ReviewQueue queue, {
  bool Function()? isWrong,
  List<StudyCard> before = const [],
  String? reason,
}) {
  final shown = [...before];
  while (queue.current != null) {
    final card = queue.current!;
    final recent = {
      for (final other in shown.skip(max(0, shown.length - 5)))
        _spelling(other),
    };
    final left = queue.cards.map(_spelling).toSet();
    if (left.difference(recent).isNotEmpty) {
      expect(recent, isNot(contains(_spelling(card))), reason: reason);
    } else {
      final order = shown.map(_spelling).toList();
      final oldest = left.reduce(
        (a, b) => order.lastIndexOf(a) < order.lastIndexOf(b) ? a : b,
      );
      expect(_spelling(card), oldest, reason: reason);
    }
    shown.add(card);
    expect(shown.length, lessThan(1000), reason: 'never ends, $reason');
    queue.next(isWrong?.call() ?? false ? card : null);
  }
  return shown.sublist(before.length);
}

/// The fewest other cards between two cards of one word.
int _closest(List<StudyCard> shown) {
  var closest = shown.length;
  final last = <String, int>{};
  for (final (i, card) in shown.indexed) {
    if (last[_spelling(card)] case final before?) {
      closest = min(closest, i - before - 1);
    }
    last[_spelling(card)] = i;
  }
  return closest;
}

void main() {
  test('every card is shown once in random order', () {
    final cards = _cards(List.filled(10, 3));
    final first = _play(ReviewQueue(cards, Random(1)));
    final second = _play(ReviewQueue(cards, Random(2)));
    expect(first, unorderedEquals(cards));
    expect(first, isNot(second));
    expect(ReviewQueue(cards, Random(1)).length, 30);
  });

  for (final (name, counts) in [
    ('20 new cards', [3, 3, 3, 3, 3, 3, 2]),
    (
      '20 new cards and 15 of other words',
      [3, 3, 3, 3, 3, 3, 2, ...List.filled(15, 1)],
    ),
    ('a word with three cards among single ones', [3, ...List.filled(10, 1)]),
  ]) {
    test('$name: five others between two cards of a word', () {
      for (var seed = 0; seed < 1000; seed++) {
        final shown = _play(
          ReviewQueue(_cards(counts), Random(seed)),
          reason: 'seed $seed',
        );
        expect(shown, hasLength(counts.reduce((a, b) => a + b)));
        expect(_closest(shown), greaterThanOrEqualTo(5), reason: 'seed $seed');
      }
    });
  }

  test('random mistakes keep the distance, every card is shown', () {
    for (final counts in [
      [3],
      [1, 1],
      [3, 3, 3],
      [3, 2, 1, 1, 1],
      [3, 3, 3, 3, 3, 3, 2],
      [3, 3, 3, 3, 3, 3, 2, ...List.filled(15, 1)],
    ]) {
      for (var seed = 0; seed < 300; seed++) {
        final cards = _cards(counts);
        final random = Random(seed);
        final shown = _play(
          ReviewQueue(cards, random),
          isWrong: () => random.nextInt(4) == 0,
          reason: '$counts, seed $seed',
        );
        expect(shown.toSet(), cards.toSet());
      }
    }
  });

  test(
    'a mistake comes back after exactly five others, as it was returned',
    () {
      for (var seed = 0; seed < 300; seed++) {
        final queue = ReviewQueue(_cards(List.filled(9, 1)), Random(seed));
        final wrong = queue.current!;
        final again = _card(wrong.item.id);
        queue.next(again);
        expect(queue.length, 9);
        expect(_play(queue, before: [wrong]).indexOf(again), 5);
      }
    },
  );

  test('a mistake in the last card: it is shown again at once', () {
    final queue = ReviewQueue([_card(1)], Random(1));
    final again = _card(1);
    queue.next(again);
    expect(queue.current, same(again));
    queue.next(null);
    expect(queue.current, isNull);
  });

  test('a mistake with only another card of the same word left', () {
    final queue = ReviewQueue(_cards([2]), Random(1));
    final wrong = queue.current!;
    queue.next(wrong);
    expect(queue.length, 2);
    expect(queue.current, isNot(wrong));
    expect(_play(queue, before: [wrong]).last, wrong);
  });

  test('one word alone still gets all its cards', () {
    expect(_play(ReviewQueue(_cards([3]), Random(1))), hasLength(3));
  });

  test('two to four words take turns', () {
    for (var seed = 0; seed < 300; seed++) {
      for (final words in [2, 3, 4]) {
        final queue = ReviewQueue(_cards(List.filled(words, 3)), Random(seed));
        expect(_closest(_play(queue)), words - 1);
      }
    }
  });

  test('the same spelling in different lessons is one word', () {
    for (var seed = 0; seed < 300; seed++) {
      final queue = ReviewQueue([
        _card(100, Direction.recognize, 'Same'),
        _card(101, Direction.recognize, 'same'),
        ..._cards(List.filled(9, 1)),
      ], Random(seed));
      expect(_closest(_play(queue)), greaterThanOrEqualTo(5));
    }
  });

  test('postponed cards leave the queue, the others keep the distance', () {
    for (var seed = 0; seed < 300; seed++) {
      final queue = ReviewQueue(_cards(List.filled(8, 3)), Random(seed));
      final shown = <StudyCard>[];
      for (var i = 0; i < 4; i++) {
        shown.add(queue.current!);
        queue.next(null);
      }
      final current = queue.current!;
      final before = queue.cards;
      final listen = before.where((c) => c.direction == Direction.listen);
      queue.postpone(listen);
      expect(queue.length, before.length - listen.length);
      if (current.direction == Direction.listen) {
        // It was on the screen, so it counts as shown.
        shown.add(current);
      } else {
        expect(queue.current, same(current));
      }
      final rest = _play(queue, before: shown, reason: 'seed $seed');
      expect(rest.where((c) => c.direction == Direction.listen), isEmpty);
    }
  });

  test('postponing everything ends the queue', () {
    final queue = ReviewQueue(_cards([1, 1]), Random(1));
    queue.postpone(queue.cards);
    expect(queue.current, isNull);
  });
}
