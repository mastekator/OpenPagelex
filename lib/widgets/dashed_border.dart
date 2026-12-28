import 'package:flutter/widgets.dart';

import '../theme/theme.dart';

/// The outline of an empty place.
class DashedBorder extends CustomPainter {
  DashedBorder(this.color, {required this.radius});

  final Color color;
  final BorderRadius radius;

  @override
  void paint(Canvas canvas, Size size) {
    final border = Path()
      ..addRRect(radius.toRRect((Offset.zero & size).deflate(1)));
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    for (final line in border.computeMetrics()) {
      for (var at = 0.0; at < line.length; at += Space.s12) {
        canvas.drawPath(line.extractPath(at, at + Space.s8), paint);
      }
    }
  }

  @override
  bool shouldRepaint(DashedBorder old) =>
      color != old.color || radius != old.radius;
}
