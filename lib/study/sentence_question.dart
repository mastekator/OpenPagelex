import 'package:characters/characters.dart';

import '../data/models.dart';
import 'answer_check.dart';
import 'find_words.dart';

/// The longest sentence of a question. A wide character counts as two.
const _maxWidth = 90;

/// A sentence of a question with all places of its word. `translation` is null if its language is
/// no longer a hint language.
typedef AskedSentence = ({
  String body,
  List<TextSpot> places,
  String? translation,
  String translationLanguage,
});

/// Which of [sentences] to ask a card in, with all places of its word there. Null for a question
/// without a sentence. `names` are those of the people of a dialogue, see `findWords`.
///
/// [sentences] are those where the AI has marked the word, always in the same order. [terms] are
/// all words of its lesson and [word] is its index there: a word inside a longer expression is
/// not in its own place, and neither is a name. In "Recall" it would tell the answer from there, so
/// such a sentence is only for "Recognize". A sentence of nothing but the word is for neither.
/// [languages] is the number of hint languages.
///
/// Questions with and without a sentence take turns, each for as many right answers as there are
/// languages to ask in, see `questionLanguages`. A sentence comes back only after all others, and
/// the two directions start from different ones.
({int index, List<TextSpot> places})? pickSentence(
  List<({String body, List<String> names})> sentences, {
  required List<String> terms,
  required int word,
  required Direction direction,
  required Progress progress,
  required int languages,
  required int today,
}) {
  if (direction == Direction.listen) return null;
  // Not only `lapsed`: the user may have left after a mistake on another day.
  if (progress.lapsed && progress.lastOn == today) return null;
  final isRecall = direction == Direction.recall;
  final round = isRecall ? 1 : languages;
  final streak = progress.streak;
  if ((streak ~/ round).isOdd) return null;

  final suitable = <({int index, List<TextSpot> places})>[];
  for (final (index, (body: sentence, :names)) in sentences.indexed) {
    if (_width(sentence) > _maxWidth) continue;
    final places = [
      for (final (:spot, :words) in findWords(sentence, terms, names: names))
        if (words.contains(word)) spot,
    ];
    if (places.isEmpty || !_hasMore(sentence, places)) continue;
    if (isRecall && findWords(sentence, [terms[word]]).length > places.length) {
      continue;
    }
    suitable.add((index: index, places: places));
  }
  if (suitable.isEmpty) return null;
  final number =
      streak ~/ (2 * round) * round + streak % round + (isRecall ? 1 : 0);
  return suitable[number % suitable.length];
}

/// Whether [sentence] has a letter or a digit outside [places].
bool _hasMore(String sentence, List<TextSpot> places) {
  final rest = sentence.characters.toList();
  for (final (:start, :length) in places) {
    rest.fillRange(start, start + length, '');
  }
  return rest.any(_letterOrDigit.hasMatch);
}

/// Unicode counts the base of 1️⃣ as a digit and of ℹ️ as a letter: the mark of an emoji follows.
final _letterOrDigit = RegExp(r'[\p{L}\p{N}](?!\uFE0F)', unicode: true);

int _width(String text) => text.characters.fold(
  0,
  (width, char) => width + (_wide.hasMatch(char) ? 2 : 1),
);

/// Chinese, Japanese and Korean characters with their punctuation, which Unicode does not count
/// as a part of any script. The script decides, not the language.
final _wide = RegExp(
  r'^[\p{Script=Han}\p{Script=Hiragana}\p{Script=Katakana}\p{Script=Bopomofo}'
  r'\p{Script=Hangul}\u3000-\u303F\u30FB\u30FC\uFF01-\uFF60\uFFE0-\uFFE6]',
  unicode: true,
);
