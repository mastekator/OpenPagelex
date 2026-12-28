import 'dart:math';

import '../data/models.dart';
import 'find_words.dart';

/// How many parts a series of short texts for a lesson of [words] has. There is no series if this
/// is less than 2: one text is enough.
int partsOfSeries(int words) => min((words / 30).ceil(), 4);

/// Splits [items] for a new text by how many of [texts] each word is already in. [main] are the
/// rarest words in the order of the lesson, [other] are all the rest, the rarer first.
///
/// [other] is empty if there are no texts, or if all words are in the same number of them.
/// [isRepeat] is true if even the words of [main] have been in a text.
({List<Item> main, List<Item> other, bool isRepeat}) wordsForText(
  List<Item> items,
  List<LessonText> texts,
) {
  final terms = [for (final item in items) item.term];
  final counts = List.filled(items.length, 0);
  for (final text in texts) {
    // A word counts once per text, however often it is there.
    final found = {
      for (final place in findWords(text.body, terms, names: text.names))
        ...place.words,
    };
    for (final i in found) {
      counts[i]++;
    }
  }
  // The index keeps the order of the lesson: the sort itself is not stable.
  final order = [...counts.indexed]
    ..sort((a, b) => a.$2 != b.$2 ? a.$2 - b.$2 : a.$1 - b.$1);
  final least = order.firstOrNull?.$2 ?? 0;
  return (
    main: [
      for (final (i, count) in order)
        if (count == least) items[i],
    ],
    other: [
      for (final (i, count) in order)
        if (count > least) items[i],
    ],
    isRepeat: least > 0,
  );
}
