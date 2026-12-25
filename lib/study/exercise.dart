import '../data/models.dart';

/// Practice with all words of a lesson. It saves nothing and does not move the review dates.
enum Exercise {
  /// The translation is shown, the word is typed.
  spelling,

  /// The word is only heard and is typed.
  dictation,
}

/// The cards of [exercise] for those of [items] that suit it: only spelling needs a translation
/// into [mainLanguage].
List<StudyCard> exerciseCards(
  Exercise exercise,
  Iterable<Item> items, {
  required String mainLanguage,
}) => [
  for (final item in items)
    if (exercise == Exercise.dictation ||
        item.translations.containsKey(mainLanguage))
      StudyCard(
        item: item,
        direction: switch (exercise) {
          Exercise.spelling => Direction.recall,
          Exercise.dictation => Direction.listen,
        },
        language: mainLanguage,
        progress: const Progress(),
        isTyped: true,
      ),
];
