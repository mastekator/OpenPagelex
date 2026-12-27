import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../theme/theme.dart';

/// A part of a text, in UTF-16 units, and the color under it.
typedef TextMark = ({TextRange range, Color color});

/// Where [range] is, a rectangle for each line.
List<Rect> textLines(RenderParagraph text, TextRange range) {
  // A space may come from another font and be a box of its own.
  final lines = <Rect>[];
  for (final box in text.getBoxesForSelection(
    TextSelection(baseOffset: range.start, extentOffset: range.end),
  )) {
    final rect = box.toRect();
    if (lines.isNotEmpty && rect.top < lines.last.bottom) {
      lines.last = lines.last.expandToInclude(rect);
    } else {
      lines.add(rect);
    }
  }
  return lines;
}

/// The colored mark of a word. Paints under the text and not with a text style, which has no round
/// corners and whose underline depends on the font.
class MarkPainter extends CustomPainter {
  MarkPainter(this.paragraph, this.marks, {this.underline});

  final GlobalKey paragraph;
  final List<TextMark> marks;

  /// Color of the line in the lower edge of a mark. Null for a mark without it.
  final Color? underline;

  /// How far a mark goes over its text.
  static const double edge = Space.s4 / 2;

  @override
  void paint(Canvas canvas, Size size) {
    final text =
        paragraph.currentContext!.findRenderObject()! as RenderParagraph;
    for (final (:range, :color) in marks) {
      for (final line in textLines(text, range)) {
        final mark = line.inflate(edge);
        canvas.drawRRect(
          RRect.fromRectAndRadius(mark, const Radius.circular(Radii.mark)),
          Paint()..color = color,
        );
        if (underline case final underline?) {
          canvas.drawRect(
            Rect.fromLTRB(
              line.left,
              mark.bottom - Sizes.underline,
              line.right,
              mark.bottom,
            ),
            Paint()..color = underline,
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(MarkPainter old) =>
      underline != old.underline || !listEquals(marks, old.marks);
}
