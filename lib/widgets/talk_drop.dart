import 'dart:math';

import 'package:flutter/widgets.dart';

import '../theme/theme.dart';

/// The shapes of the drops of who talks first in a dialogue and of the other one, in a square
/// of 24.
final talkDrops = [
  Path()
    ..moveTo(12, 2)
    ..cubicTo(16, 7, 20, 10, 20, 15)
    ..arcToPoint(const Offset(4, 15), radius: const Radius.elliptical(8, 7.5))
    ..cubicTo(4, 10, 8, 7, 12, 2)
    ..close(),
  Path()
    ..addOval(Rect.fromCircle(center: const Offset(10, 14.5), radius: 7.5))
    ..addOval(Rect.fromCircle(center: const Offset(19, 5.5), radius: 3.4)),
];

/// The colors of [talkDrops].
List<Color> talkColors(AppColors c) => [c.spark, c.pink];

/// One of [talkDrops] before a name. It grows with the text. A screen reader gets only the name.
class TalkDrop extends StatelessWidget {
  const TalkDrop(this.speaker, {super.key});

  /// 0 or 1.
  final int speaker;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.square(
      min(
        Sizes.voiceDropMax,
        MediaQuery.textScalerOf(context).scale(Sizes.talkDrop),
      ),
    ),
    painter: _TalkDropPainter(
      speaker,
      talkColors(AppTheme.of(context))[speaker],
    ),
  );
}

class _TalkDropPainter extends CustomPainter {
  _TalkDropPainter(this.speaker, this.color);

  final int speaker;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) => canvas
    ..scale(size.width / 24)
    ..drawPath(talkDrops[speaker], Paint()..color = color);

  @override
  bool shouldRepaint(_TalkDropPainter old) =>
      speaker != old.speaker || color != old.color;
}
