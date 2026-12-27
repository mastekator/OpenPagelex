import 'package:flutter/widgets.dart';

import '../ink/ink_ring.dart';
import '../theme/theme.dart';
import 'waiting_ink.dart';

/// The app waits: a drop of ink runs round [child]. With reduced motion it stands and changes its
/// brightness.
class WaitRing extends StatefulWidget {
  const WaitRing({
    super.key,
    this.size = Sizes.ring,
    this.line = Sizes.ringLine,
    required this.color,
    this.child,
  });

  /// Beside a text or alone in a small place.
  const WaitRing.small({super.key, required this.color})
    : size = Sizes.ringSmall,
      line = Sizes.ringLineSmall,
      child = null;

  final double size, line;
  final Color color;
  final Widget? child;

  @override
  State<WaitRing> createState() => _WaitRingState();
}

class _WaitRingState extends State<WaitRing>
    with TickerProviderStateMixin, WaitingInk {
  @override
  final Ring ink = Ring();

  @override
  double get dim => Motion.dimRing;

  @override
  Widget build(BuildContext context) {
    final WaitRing(:size, :line, :color, :child) = widget;
    return SizedBox.square(
      dimension: size,
      child: RepaintBoundary(
        child: CustomPaint(
          painter: _RingPainter(ink, line, color, brightness, repaint),
          child: child == null ? null : Center(child: child),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter(
    this.ink,
    this.line,
    this.color,
    this.brightness,
    Listenable repaint,
  ) : super(repaint: repaint);

  final Ring ink;
  final double line;
  final Color color;
  final Animation<double> brightness;

  @override
  void paint(Canvas canvas, Size size) {
    Color dim(double by) =>
        color.withValues(alpha: color.a * by * brightness.value);
    canvas
      ..drawCircle(
        size.center(Offset.zero),
        (size.width - line) / 2,
        Paint()
          ..color = dim(Rings.pale)
          ..style = PaintingStyle.stroke
          ..strokeWidth = line,
      )
      ..drawPath(ink.draw(size.width, line), Paint()..color = dim(1));
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      line != old.line || color != old.color;
}
