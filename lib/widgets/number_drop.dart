import 'dart:math';

import 'package:flutter/widgets.dart';

import '../theme/theme.dart';

/// The number of a part of a series in a drop of ink. Decorative: the text next to it carries the
/// label. Grows with the text up to [Sizes.touch].
class NumberDrop extends StatelessWidget {
  const NumberDrop(this.number, {super.key});

  final int number;

  @override
  Widget build(BuildContext context) {
    final c = AppTheme.of(context);
    final scale = min(
      MediaQuery.textScalerOf(context).scale(1),
      Sizes.touch / Sizes.numberDrop,
    );
    final width = Sizes.numberDrop * scale;
    return ExcludeSemantics(
      child: CustomPaint(
        painter: _DropPainter(c.blot),
        child: Container(
          width: width,
          height: width / _DropPainter.box.aspectRatio,
          alignment: const Alignment(0, .3),
          child: Text(
            '$number',
            textScaler: TextScaler.linear(scale),
            style: AppText.dropNumber.copyWith(color: c.onBlot),
          ),
        ),
      ),
    );
  }
}

class _DropPainter extends CustomPainter {
  const _DropPainter(this.color);

  static const box = Size(34, 38);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..scale(size.width / box.width)
      ..drawPath(
        Path()
          ..moveTo(16, 1)
          ..cubicTo(20, 8, 31, 12, 31, 23)
          ..arcToPoint(
            const Offset(3, 24),
            radius: const Radius.elliptical(14, 13.5),
          )
          ..cubicTo(2, 14, 12, 9, 16, 1)
          ..close(),
        Paint()..color = color,
      );
  }

  @override
  bool shouldRepaint(_DropPainter old) => color != old.color;
}
