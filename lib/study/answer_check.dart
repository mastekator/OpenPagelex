import 'package:characters/characters.dart';

/// The result of [checkAnswer].
sealed class AnswerCheck {
  const AnswerCheck();
}

class CorrectAnswer extends AnswerCheck {
  const CorrectAnswer();
}

/// A different word with the same translation: also right, but not the one asked for.
class AnotherCorrectWord extends AnswerCheck {
  const AnotherCorrectWord();
}

class WrongAnswer extends AnswerCheck {
  const WrongAnswer();
}

enum TypoKind { missing, extra, replaced, swapped }

/// Position in the original text, in visible characters (`text.characters`).
typedef TextSpot = ({int start, int length});

/// Counts as correct.
class AnswerWithTypo extends AnswerCheck {
  const AnswerWithTypo(
    this.kind, {
    required this.isGap,
    required this.inRight,
    required this.inTyped,
  });

  final TypoKind kind;

  /// The typo is only in spaces or hyphens, not in letters.
  final bool isGap;

  /// Empty when [kind] is [TypoKind.extra].
  final TextSpot inRight;

  /// Empty when [kind] is [TypoKind.missing].
  final TextSpot inTyped;

  /// An extra character is highlighted in the typed text: the right one lacks it.
  bool get highlightTyped => kind == TypoKind.extra;
}

/// Compares [typed] with the [right] word.
///
/// [vocabulary] is every saved word with its translation into the language of
/// [translation], the one shown in the question. Dictation shows none: without
/// [translation] the result is never [AnotherCorrectWord].
AnswerCheck checkAnswer({
  required String right,
  required String typed,
  required Iterable<({String term, String? translation})> vocabulary,
  String? translation,
}) {
  final a = _normalize(right), b = _normalize(typed);
  final answer = b.chars.join();
  if (answer.isEmpty) return const WrongAnswer();
  if (answer == a.chars.join()) return const CorrectAnswer();

  final sameSpelling = vocabulary.where(
    (word) => normalizeAnswer(word.term) == answer,
  );
  if (sameSpelling.isNotEmpty) {
    final meaning = translation == null ? null : normalizeAnswer(translation);
    final sameMeaning = sameSpelling.any(
      (word) =>
          word.translation != null &&
          normalizeAnswer(word.translation!) == meaning,
    );
    return sameMeaning ? const AnotherCorrectWord() : const WrongAnswer();
  }
  return _findTypo(a, b) ?? const WrongAnswer();
}

/// Drops the differences that do not matter in an answer: case, outer spaces,
/// punctuation at the end, the look of apostrophes, quotes and hyphens.
// shortcut: a letter with a separate combining mark differs from the same single-code letter,
// normalize to NFC when a language in the list needs it.
String normalizeAnswer(String text) => _normalize(text).chars.join();

/// Normalized characters and the position of the first one in the original text.
typedef _Normalized = ({List<String> chars, int start});

final _space = RegExp(r'^\s+$');
final _apostrophe = RegExp('[’‘ʼʻ`´′]');
final _quote = RegExp('[“”„«»]');
final _hyphen = RegExp(r'[\p{Pd}−]', unicode: true);
final _punctuation = RegExp(r'^\p{P}', unicode: true);

/// Apostrophes and hyphens stay at the end: they can be a part of the word.
bool _isDroppedAtEnd(String char) =>
    char == ' ' || char != "'" && char != '-' && _punctuation.hasMatch(char);

bool _isGap(String char) => char == ' ' || char == '-';

/// Every visible character of [text] without the differences that do not matter, one for one, so
/// a place in the list is a place in the text.
List<String> normalizeCharacters(String text, {bool keepsCase = false}) => [
  for (final char in text.characters)
    (keepsCase ? char : char.toLowerCase())
        .replaceAll(_space, ' ')
        .replaceAll(_apostrophe, "'")
        .replaceAll(_quote, '"')
        .replaceAll(_hyphen, '-'),
];

_Normalized _normalize(String text) {
  final chars = normalizeCharacters(text);
  var start = 0, end = chars.length;
  while (end > 0 && _isDroppedAtEnd(chars[end - 1])) {
    end--;
  }
  while (start < end && chars[start] == ' ') {
    start++;
  }
  return (chars: chars.sublist(start, end), start: start);
}

/// Returns null unless exactly one typo turns [right] into [typed].
AnswerWithTypo? _findTypo(_Normalized right, _Normalized typed) {
  final a = right.chars, b = typed.chars;
  final shorter = a.length < b.length ? a.length : b.length;
  var head = 0, tail = 0;
  while (head < shorter && a[head] == b[head]) {
    head++;
  }
  while (tail < shorter - head &&
      a[a.length - 1 - tail] == b[b.length - 1 - tail]) {
    tail++;
  }
  final x = a.sublist(head, a.length - tail);
  final y = b.sublist(head, b.length - tail);
  final kind = switch ((x.length, y.length)) {
    (1, 0) => TypoKind.missing,
    (0, 1) => TypoKind.extra,
    (1, 1) => TypoKind.replaced,
    (2, 2) when x[0] == y[1] && x[1] == y[0] => TypoKind.swapped,
    _ => null,
  };
  if (kind == null) return null;

  final isGap = x.every(_isGap) && y.every(_isGap);
  if (!isGap) {
    // A different letter in a short word usually makes another word.
    final letter = x.indexWhere((char) => !_isGap(char));
    if (_wordLength(a, letter < 0 ? head : head + letter) <= 3) return null;
  }
  return AnswerWithTypo(
    kind,
    isGap: isGap,
    inRight: (start: right.start + head, length: x.length),
    inTyped: (start: typed.start + head, length: y.length),
  );
}

/// Length of the word at [index]; at a space or a hyphen, of the word before it.
int _wordLength(List<String> chars, int index) {
  var start = index, end = index;
  while (start > 0 && !_isGap(chars[start - 1])) {
    start--;
  }
  while (end < chars.length && !_isGap(chars[end])) {
    end++;
  }
  return end - start;
}
