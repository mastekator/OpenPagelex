import '../data/models.dart';

/// How well a word is known, from the lowest level to the highest. Never saved: it always follows
/// from the cards of the word.
enum WordLevel {
  /// Never asked.
  fresh,
  started,

  /// Recalled on different days.
  growing,

  /// Recalled after a week without it.
  learned,
}

/// The level of one card. Only an answer changes it: neither a due day nor missed days do.
WordLevel cardLevel(Progress card) {
  final Progress(:step, :introducedOn, :lastOn, :wrongOn) = card;
  if (introducedOn == null) return WordLevel.fresh;
  if (step < 2) return WordLevel.started;
  // The last answer on a later day than the last mistake can only be a right one.
  final isCorrected = wrongOn == null || lastOn! > wrongOn;
  return step >= 4 && isCorrected ? WordLevel.learned : WordLevel.growing;
}

/// The level of the weakest of the [cards] that were ever asked.
WordLevel wordLevel(Iterable<Progress> cards) {
  var weakest = WordLevel.fresh;
  for (final card in cards) {
    final level = cardLevel(card);
    if (level == WordLevel.fresh) continue;
    if (weakest == WordLevel.fresh || level.index < weakest.index) {
      weakest = level;
    }
  }
  return weakest;
}
