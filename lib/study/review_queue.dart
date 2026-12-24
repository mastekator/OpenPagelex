import 'dart:math';

import '../data/models.dart';

/// The order of cards in one review session. It lives in memory: the next session starts from
/// the database again.
class ReviewQueue {
  ReviewQueue(Iterable<StudyCard> cards, this._random)
    : _cards = [...cards]..shuffle(_random) {
    _separate(from: 0);
  }

  final Random _random;
  final List<StudyCard> _cards;

  StudyCard? get current => _cards.firstOrNull;

  int get length => _cards.length;

  List<StudyCard> get cards => List.unmodifiable(_cards);

  /// Moves on from [current]. [again] is what `Store.answer` returned: the same card with its new
  /// progress if it has to come back in this session.
  void next(StudyCard? again) {
    _cards.removeAt(0);
    if (again == null) return;

    final id = again.item.id;
    var index = min(3, _cards.length);
    while (index < _cards.length && !_fits(index, id)) {
      index++;
    }
    if (!_fits(index, id)) {
      // Another card of this word is the last one: it goes earlier, this one takes its place.
      final last = _cards.removeLast();
      var earlier = min(1, _cards.length);
      while (earlier < _cards.length && !_fits(earlier, id)) {
        earlier++;
      }
      _cards.insert(earlier, last);
      index = _cards.length;
    }
    _cards.insert(index, again);
  }

  /// Leaves [cards] for the next session, for example when they cannot be voiced now.
  void postpone(Iterable<StudyCard> cards) {
    final keys = {for (final card in cards) (card.item.id, card.direction)};
    _cards.removeWhere((card) => keys.contains((card.item.id, card.direction)));
    // The first card may be on the screen already.
    _separate(from: 1);
  }

  /// Whether a card of the word [id] would have no neighbours of the same word at [index].
  bool _fits(int index, int id) =>
      (index == 0 || _cards[index - 1].item.id != id) &&
      (index == _cards.length || _cards[index].item.id != id);

  /// Moves cards of one word apart where possible, to places starting at [from].
  void _separate({required int from}) {
    var i = 1;
    while (i < _cards.length) {
      final card = _cards[i];
      if (_cards[i - 1].item.id != card.item.id) {
        i++;
        continue;
      }
      _cards.removeAt(i);
      final places = [
        for (var place = from; place <= _cards.length; place++)
          if (_fits(place, card.item.id)) place,
      ];
      if (places.isEmpty) {
        _cards.insert(i++, card);
      } else {
        _cards.insert(places[_random.nextInt(places.length)], card);
      }
    }
  }
}
