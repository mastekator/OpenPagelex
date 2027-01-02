import 'dart:math';

import '../data/models.dart';
import 'answer_check.dart';

/// The order of cards in one review session. It lives in memory: the next session starts from
/// the database again.
///
/// The next card is chosen at every step, so that at least five other cards come between two
/// cards of one word while there are enough other words.
class ReviewQueue {
  ReviewQueue(Iterable<StudyCard> cards, Random random)
    : _cards = [...cards]..shuffle(random) {
    for (final StudyCard(:item) in _cards) {
      _words[item.id] ??= normalizeAnswer(item.term);
    }
    _choose();
  }

  /// A word may be shown again this many steps later: after five other cards.
  static const _distance = 6;

  /// The card on the screen, then the others in random order.
  final List<StudyCard> _cards;

  /// The spelling by the id of an item: items with the same one are one word. Normalizing is
  /// slow, so it is done once.
  final _words = <int, String>{};

  /// The step when a word was last shown.
  final _shownAt = <String, int>{};
  int _step = 0;

  StudyCard? get current => _cards.firstOrNull;

  int get length => _cards.length;

  /// All cards left, [current] first. The others are not in the order of showing.
  List<StudyCard> get cards => List.unmodifiable(_cards);

  /// Moves on from [current]. [again] is what `Store.answer` returned: the same card with its new
  /// progress if it has to come back in this session.
  void next(StudyCard? again) {
    _cards.removeAt(0);
    // At the start of the list it comes back as soon as the distance allows.
    if (again != null) _cards.insert(0, again);
    _choose();
  }

  /// Leaves [cards] for the next session, for example when they cannot be voiced now.
  void postpone(Iterable<StudyCard> cards) {
    final keys = {for (final card in cards) (card.item.id, card.direction)};
    final shown = current;
    _cards.removeWhere((card) => keys.contains((card.item.id, card.direction)));
    if (current != shown) _choose();
  }

  String _wordOf(StudyCard card) => _words[card.item.id]!;

  /// Puts the card to show now at the start of the list.
  void _choose() {
    if (_cards.isEmpty) return;
    final left = <String, int>{};
    for (final card in _cards) {
      left.update(_wordOf(card), (count) => count + 1, ifAbsent: () => 1);
    }
    final ready = [
      for (final card in _cards)
        if (_shownAt[_wordOf(card)] case final step
            when step == null || _step - step >= _distance)
          card,
    ];

    final StudyCard chosen;
    if (ready.isEmpty) {
      final oldest = left.keys.reduce(
        (a, b) => _shownAt[a]! < _shownAt[b]! ? a : b,
      );
      // The last one: a card with a mistake is at the start and waits for the others.
      chosen = _cards.lastWhere((card) => _wordOf(card) == oldest);
    } else {
      final most = left.values.reduce(max);
      final words = left.values.where((count) => count == most).length;
      // Just enough other cards to keep the words with the most cards apart: these go first.
      if ((most - 1) * _distance + words >= _cards.length) {
        final mostReady = ready.map((card) => left[_wordOf(card)]!).reduce(max);
        chosen = ready.firstWhere((card) => left[_wordOf(card)] == mostReady);
      } else {
        chosen = ready.first;
      }
    }
    _cards
      ..remove(chosen)
      ..insert(0, chosen);
    _shownAt[_wordOf(chosen)] = _step++;
  }
}
