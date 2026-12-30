import 'dart:math';

import 'package:flutter/foundation.dart';

import 'cut_recording.dart';

/// The shortest pause between two pieces of speech, in steps of a recording.
const _minPause = 25;

/// The steps a mark in the text takes beside its letters, and how much the length of speech varies.
const _markLength = 8, _spread = 0.2;

/// What a mark read without a pause and a pause without a mark cost.
const _noPause = 4.0, _noMark = 6.0;

/// How many pieces of speech one piece of the text may take, and the other way round.
const _maxPauses = 5, _maxMarks = 6;

/// How near another start of a reply is no doubt, in steps: either would show it at nearly the same
/// time.
const _near = 150;

/// The voice makes a pause at a mark, but not at one inside a number, such as 10:30, and not at an
/// apostrophe or a hyphen.
final _mark = RegExp(
  r"(?<!\p{N}(?=\p{P}\p{N}))(?!['’\u2010\u2011-])\p{P}",
  unicode: true,
);
final _letterOrDigit = RegExp(r'\p{L}|(\p{N})', unicode: true);

/// Where every reply begins in a recording of a dialogue: the pauses are matched with the
/// punctuation. The rules and the numbers were measured with the voices of Google.
///
/// [margin] is how much worse the best match with another start is, unless that one is [_near],
/// [skipped] is how much better the recording fits the text without one of the replies.
typedef ReplyStarts = ({List<Duration> starts, double margin, double skipped});

/// Whether [found] can be shown. A voice that has skipped a reply would shift all the next ones.
bool isSure(ReplyStarts? found) =>
    found != null && found.margin >= 1.5 && found.skipped < 8;

/// The starts of [replies] in [wav], null if there is any doubt. Works in an isolate.
Future<List<Duration>?> findReplies(Uint8List wav, List<String> replies) =>
    compute(_find, (wav, replies));

List<Duration>? _find((Uint8List, List<String>) dialogue) {
  final found = matchReplies(dialogue.$1, dialogue.$2);
  return isSure(found) ? found!.starts : null;
}

/// The most likely starts, also when they are not sure. Null if nothing matches.
ReplyStarts? matchReplies(Uint8List wav, List<String> replies) {
  final speech = <({int start, int end})>[];
  for (final step in heardSteps(wav)) {
    if (speech.isNotEmpty && step - speech.last.end < _minPause) {
      speech.last = (start: speech.last.start, end: step + 1);
    } else {
      speech.add((start: step, end: step + 1));
    }
  }
  final text = [for (final reply in replies) _lettersOf(reply)];
  // The numbers of the next replies would shift.
  if (text.any((reply) => reply.isEmpty)) return null;
  final best = _match(speech, text);
  if (best == null) return null;
  final costs = [
    for (var i = 0; i < text.length; i++)
      ?_match(speech, [...text]..removeAt(i))?.cost,
  ];
  return (
    starts: [
      for (final piece in best.starts)
        Duration(milliseconds: speech[piece].start * 1000 ~/ stepsInSecond),
    ],
    margin: best.margin,
    skipped: best.cost - costs.fold(double.infinity, min),
  );
}

/// The letters between the marks of a reply. A digit is read as a word, so it counts as four.
List<int> _lettersOf(String reply) => [
  for (final piece in reply.split(_mark))
    if (_letterOrDigit.hasMatch(piece))
      _letterOrDigit
          .allMatches(piece)
          .fold(0, (sum, match) => sum + (match[1] == null ? 1 : 4)),
];

/// The cheapest way to read the pieces of [text], by replies, as the pieces of [speech]: where the
/// replies start, what it costs, and how much more it costs to start any of them elsewhere, not
/// [_near].
({List<int> starts, double cost, double margin})? _match(
  List<({int start, int end})> speech,
  List<List<int>> text,
) {
  final lengths = [for (final (:start, :end) in speech) end - start];
  final pieces = [for (final reply in text) ...reply];
  final isFirst = [
    for (final reply in text)
      for (var i = 0; i < reply.length; i++) i == 0,
  ];
  if (speech.isEmpty || pieces.isEmpty) return null;
  // The pace is that of the recording itself.
  final pace =
      (lengths.reduce((a, b) => a + b) - _markLength * pieces.length) /
      pieces.reduce((a, b) => a + b);
  if (pace <= 0) return null;

  /// The next places in speech and text after one step from [i] and [j], with the cost.
  Iterable<(int, int, double)> steps(int i, int j) sync* {
    double cost(int length, double expected, double penalty) =>
        pow(log(length / expected) / _spread, 2) / 2 + penalty;
    double expected(int j) => pieces[j] * pace + _markLength;

    var length = 0;
    for (var n = 1; n <= _maxPauses && i + n <= speech.length; n++) {
      length += lengths[i + n - 1];
      yield (i + n, j + 1, cost(length, expected(j), (n - 1) * _noMark));
    }
    var sum = expected(j);
    for (var n = 2; n <= _maxMarks && j + n <= pieces.length; n++) {
      // A new reply always begins after a pause.
      if (isFirst[j + n - 1]) break;
      sum += expected(j + n - 1);
      yield (i + 1, j + n, cost(lengths[i], sum, (n - 1) * _noPause));
    }
  }

  List<List<double>> table() => [
    for (var i = 0; i <= speech.length; i++)
      List.filled(pieces.length + 1, double.infinity),
  ];
  // The lowest costs from every place to the end and from the beginning to it.
  final after = table(), before = table();
  after[speech.length][pieces.length] = 0;
  for (var i = speech.length - 1; i >= 0; i--) {
    for (var j = pieces.length - 1; j >= 0; j--) {
      for (final (nextI, nextJ, cost) in steps(i, j)) {
        after[i][j] = min(after[i][j], cost + after[nextI][nextJ]);
      }
    }
  }
  final cost = after[0][0];
  if (cost == double.infinity) return null;
  before[0][0] = 0;
  for (var i = 0; i < speech.length; i++) {
    for (var j = 0; j < pieces.length; j++) {
      if (before[i][j] == double.infinity) continue;
      for (final (nextI, nextJ, cost) in steps(i, j)) {
        before[nextI][nextJ] = min(before[nextI][nextJ], before[i][j] + cost);
      }
    }
  }

  final starts = <int>[];
  var margin = double.infinity;
  for (var j = 0; j < pieces.length; j++) {
    if (!isFirst[j]) continue;
    // What the whole match costs if the reply starts at each piece of speech.
    final costs = [
      for (var i = 0; i < speech.length; i++) before[i][j] + after[i][j],
    ];
    final start = costs.indexOf(costs.reduce(min));
    starts.add(start);
    for (final (i, other) in costs.indexed) {
      if ((speech[i].start - speech[start].start).abs() >= _near) {
        margin = min(margin, other - cost);
      }
    }
  }
  return (starts: starts, cost: cost, margin: margin);
}
