import 'dart:math';

import '../theme/theme.dart';

/// A part of the screen from [top] to [bottom]: a line of a dialogue, or what the bars leave free.
typedef Span = ({double top, double bottom});

/// Whether enough of the [line] is on the free part of the [page] to read something there.
bool isSeen(Span line, Span page) =>
    min(line.bottom, page.bottom) - max(line.top, page.top) >=
    min(Sizes.lineSeen, line.bottom - line.top);

bool isWhole(Span line, Span page) =>
    line.top >= page.top && line.bottom <= page.bottom;

/// How far the [page] has to scroll to bring the [line] to its place: a fifth of the page from the
/// top. It is higher if the [next] line would not fit under it, and lower if the [title] over it
/// would not be seen. A line that is too high shows its start.
double wayTo(Span line, Span page, {Span? next, Span? title}) {
  const gap = Space.s12;
  final room = page.bottom - page.top;
  final height = line.bottom - line.top;
  final needed = (next ?? line).bottom - line.top + gap;
  var y = room * Sizes.lineRest;
  if (y + needed > room) y = max(gap, room - needed);
  if (y + height > room - gap) y = max(gap, room - gap - height);
  if (title != null) {
    final over = line.top - title.top;
    if (over + height + gap <= room) y = max(y, over);
  }
  return line.top - page.top - y;
}
