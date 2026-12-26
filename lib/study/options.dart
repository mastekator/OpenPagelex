import 'dart:math';

import '../data/models.dart';
import 'answer_check.dart';

/// A saved word prepared for comparing. Normalizing is slow, so it waits until it is needed.
class Word {
  Word(this.item, {required this.lessonId});

  final Item item;
  final int lessonId;
  late final String _term = normalizeAnswer(item.term);
  late final Map<String, String> _translations = {
    for (final MapEntry(:key, :value) in item.translations.entries)
      key: normalizeAnswer(value),
  };
}

/// The hint languages to try for a question about [item], best first; empty if it lacks the
/// needed translation.
///
/// [languages] are the hint languages in the user's order. Each right answer of [streak] moves
/// the options to the next one. Recall is asked in the main one only.
Iterable<String> questionLanguages(
  Item item,
  Direction direction,
  List<String> languages, {
  required int streak,
}) => {
  if (direction == Direction.recall)
    ...languages.take(1)
  else if (languages.isNotEmpty) ...[
    languages[streak % languages.length],
    ...languages,
  ],
}.where(item.translations.containsKey);

/// Whether [other] is certainly a wrong answer to a question about [right] in [language].
///
/// A translation shared in any hint language is enough to reject it: all of them are visible.
bool isWrongOption(Word right, Word other, String language) =>
    other.item.translations.containsKey(language) &&
    other._term != right._term &&
    !other._translations.entries.any(
      (entry) => right._translations[entry.key] == entry.value,
    );

/// The right answer and up to three wrong ones in random order, first from the same lesson.
List<Item> pickOptions(
  Word right,
  List<Word> vocabulary, {
  required Direction direction,
  required String language,
  required Random random,
}) {
  final shuffled = [...vocabulary]..shuffle(random);
  final candidates = shuffled
      .where((word) => word.lessonId == right.lessonId)
      .followedBy(shuffled.where((word) => word.lessonId != right.lessonId));
  final shown = <String>{};
  final wrong = candidates
      .where((word) => isWrongOption(right, word, language))
      .where(
        (word) => shown.add(
          direction == Direction.recall
              ? word._term
              : word._translations[language]!,
        ),
      )
      .take(3);
  return [right.item, for (final word in wrong) word.item]..shuffle(random);
}
