import 'dart:math';

import 'package:flutter/widgets.dart';

import '../app_scope.dart';
import '../theme/theme.dart';

/// Runs around [child] while the voice is loading. With reduced motion it stays in its place and
/// changes its brightness.
class WaitRing extends StatefulWidget {
  const WaitRing({
    super.key,
    this.size = Sizes.ring,
    required this.color,
    required this.child,
  });

  final double size;
  final Color color;
  final Widget child;

  @override
  State<WaitRing> createState() => _WaitRingState();
}

class _WaitRingState extends State<WaitRing>
    with SingleTickerProviderStateMixin {
  late final _run = AnimationController(vsync: this);
  late final _brightness = _run.drive(
    Tween(begin: 1.0, end: .35).chain(CurveTween(curve: Curves.easeInOut)),
  );
  bool? _isStill;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final isStill = AppScope.of(context).reduceMotion;
    if (isStill == _isStill) return;
    _isStill = isStill;
    _run
      ..value = 0
      ..repeat(
        reverse: isStill,
        period: isStill ? Motion.breathe : Motion.turn,
      );
  }

  @override
  void dispose() {
    _run.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ring = CustomPaint(painter: _RingPainter(widget.color));
    return SizedBox.square(
      dimension: widget.size,
      child: Stack(
        fit: StackFit.expand,
        children: [
          _isStill!
              ? FadeTransition(opacity: _brightness, child: ring)
              : RotationTransition(turns: _run, child: ring),
          Center(child: widget.child),
        ],
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.color);

  final Color color;

  /// Without the right quarter.
  @override
  void paint(Canvas canvas, Size size) => canvas.drawArc(
    (Offset.zero & size).deflate(Sizes.ringLine / 2),
    pi / 4,
    pi * 1.5,
    false,
    Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = Sizes.ringLine,
  );

  @override
  bool shouldRepaint(_RingPainter old) => color != old.color;
}
