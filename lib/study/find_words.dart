import 'answer_check.dart';

/// A place in a text where a word is, with the indexes of all words that are spelled this way.
typedef FoundWords = ({TextSpot spot, List<int> words});

/// Finds [words] in [text], in the order of the text. The places never overlap: a long expression
/// wins over a word inside it.
///
/// Spelling is compared as in answers, and any space or line break is one space. Another form of
/// a word is not found.
List<FoundWords> findWords(String text, List<String> words) {
  final chars = <String>[];
  // Where each of [chars] is in the text.
  final places = <int>[];
  for (final (i, char) in normalizeCharacters(text).indexed) {
    if (char == ' ' && chars.lastOrNull == ' ') continue;
    chars.add(char);
    places.add(i);
  }

  final bySpelling = <String, List<int>>{};
  for (final (i, word) in words.indexed) {
    final spelling = normalizeAnswer(word).replaceAll(_spaces, ' ');
    if (spelling.isNotEmpty) (bySpelling[spelling] ??= []).add(i);
  }
  final wanted = [
    for (final MapEntry(:key, :value) in bySpelling.entries)
      (chars: normalizeCharacters(key), words: value),
  ]..sort((a, b) => b.chars.length.compareTo(a.chars.length));

  final found = <FoundWords>[];
  var i = 0;
  while (i < chars.length) {
    final match = wanted
        .where((word) => _isWordAt(chars, i, word.chars))
        .firstOrNull;
    if (match == null) {
      i++;
      continue;
    }
    final end = i + match.chars.length;
    found.add((
      spot: (start: places[i], length: places[end - 1] + 1 - places[i]),
      words: match.words,
    ));
    i = end;
  }
  return found;
}

/// How many different words are in [texts].
int usedWords(List<List<FoundWords>> texts) => {
  for (final places in texts)
    for (final place in places) ...place.words,
}.length;

bool _isWordAt(List<String> text, int start, List<String> word) {
  final end = start + word.length;
  if (end > text.length) return false;
  for (var i = 0; i < word.length; i++) {
    if (text[start + i] != word[i]) return false;
  }
  return (start == 0 || _isEdge(text[start - 1], word.first)) &&
      (end == text.length || _isEdge(word.last, text[end]));
}

/// Whether a word can end between two characters.
bool _isEdge(String before, String after) =>
    !_letter.hasMatch(before) ||
    !_letter.hasMatch(after) ||
    _noSpaces.hasMatch(before) ||
    _noSpaces.hasMatch(after);

final _spaces = RegExp(' +');
final _letter = RegExp(r'^[\p{L}\p{M}\p{N}]', unicode: true);

/// Scripts that do not put spaces between words: there a word may start and end anywhere.
final _noSpaces = RegExp(
  r'^[\p{Script=Han}\p{Script=Hiragana}\p{Script=Katakana}\p{Script=Thai}'
  r'\p{Script=Lao}\p{Script=Khmer}\p{Script=Myanmar}]',
  unicode: true,
);
