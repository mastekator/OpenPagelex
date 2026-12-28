import 'dart:math';
import 'dart:ui';

import 'package:flutter/widgets.dart';

import '../app_scope.dart';
import '../study/word_level.dart';
import '../theme/theme.dart';
import 'ink_body.dart';
import 'ink_motion.dart';
import 'ink_painter.dart';

/// The level of a word: a dashed drop, a full drop, a blot with eyes, a laughing blot with rays.
/// A new level flows from what is seen now. Screen readers do not see it: the screen has the words.
class LevelMark extends StatefulWidget {
  const LevelMark(
    this.level, {
    super.key,
    this.size = Sizes.level,
    this.line,
    this.isCalm = false,
  });

  final WordLevel level;

  /// Before it grows with the text.
  final double size;

  /// The dashed line; [AppColors.line] when it is null.
  final Color? line;

  /// No bounce when the level is higher. A lower level never bounces.
  final bool isCalm;

  @override
  State<LevelMark> createState() => _LevelMarkState();
}

class _LevelMarkState extends State<LevelMark>
    with SingleTickerProviderStateMixin {
  late final _ink = Level(widget.level);
  late final _clock = InkClock(this, (passed) {
    _ink.advance(passed);
    return _ink.busy;
  });
  late bool _isStill;

  void _move() {
    if (_isStill) {
      _clock.stop();
      _ink.settle();
    } else if (_ink.busy) {
      _clock.start();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _isStill = AppScope.of(context).reduceMotion;
    _move();
  }

  @override
  void didUpdateWidget(LevelMark old) {
    super.didUpdateWidget(old);
    if (widget.level == old.level) return;
    _ink.go(widget.level, isCalm: widget.isCalm);
    _move();
  }

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = AppTheme.of(context);
    final grow = MediaQuery.textScalerOf(context)
        .scale(1)
        .clamp(1.0, Sizes.levelGrow);
    return RepaintBoundary(
      child: CustomPaint(
        size: Size.square(widget.size * grow),
        painter: _LevelPainter(
          _ink,
          level: widget.level,
          isStill: _isStill,
          ink: c.spark,
          line: widget.line ?? c.line,
          repaint: _clock,
        ),
      ),
    );
  }
}

/// The numbers of a shape in a box of 32 by 32: the radius, the tip of a drop, the eight rays, the
/// height of the center; from the outline to full ink; how much of each face is seen.
typedef _Shape = ({
  double r,
  double tip,
  double ray,
  double y,
  double ink,
  double eyes,
  double joy,
});

/// The shape between the levels, from 0 to 3.
class Level extends InkMotion {
  Level(WordLevel level) : _goal = level.index.toDouble() {
    settle();
  }

  static const _shapes = <_Shape>[
    (r: 7.4, tip: 5.6, ray: 0, y: 19, ink: 0, eyes: 0, joy: 0),
    (r: 7.4, tip: 5.6, ray: 0, y: 19, ink: 1, eyes: 0, joy: 0),
    (r: 11, tip: 1.4, ray: 0, y: 17, ink: 1, eyes: 1, joy: 0),
    (r: 12.6, tip: 0, ray: 1.9, y: 16, ink: 1, eyes: 0, joy: 1),
  ];

  final _spring = InkSpring();
  double _goal;
  var _force = Springs.level;

  /// Goes a little past the last level when it grows. The limits keep the shape in its box.
  double get at => _spring.at.clamp(-.02, 3.25);

  @override
  bool get busy => (_spring.at - _goal).abs() > .002 || _spring.v.abs() > .01;

  void go(WordLevel level, {required bool isCalm}) {
    final goal = level.index.toDouble();
    _force = goal > _goal && !isCalm ? Springs.levelUp : Springs.level;
    _goal = goal;
  }

  /// To the end of the movement at once.
  void settle() => _spring
    ..at = _goal
    ..v = 0;

  @override
  void step() {
    _spring.step(_goal, _force.k, _force.c);
    if (!busy) settle();
  }

  _Shape get _shape {
    final i = at.floor().clamp(0, 2), k = at - i;
    final a = _shapes[i], b = _shapes[i + 1];
    // Past the ends the numbers of the outline go on.
    double mix(double a, double b) => a + (b - a) * k;
    return (
      r: mix(a.r, b.r),
      tip: mix(a.tip, b.tip),
      ray: mix(a.ray, b.ray),
      y: mix(a.y, b.y),
      ink: clampDouble(mix(a.ink, b.ink), 0, 1),
      eyes: clampDouble(mix(a.eyes, b.eyes), 0, 1),
      joy: clampDouble(mix(a.joy, b.joy), 0, 1),
    );
  }

  /// In a box of 32 by 32.
  void paint(Canvas canvas, {required Color ink, required Color line}) {
    final s = _shape;
    Path ring(double size) => inkRing(
      List.generate(inkPoints, (i) {
        final angle = 2 * pi * i / inkPoints;
        final fromTop = min(angle, 2 * pi - angle) / .34;
        final r =
            s.r +
            s.tip * exp(-fromTop * fromTop) +
            s.ray * cos(8 * angle) +
            .3 * sin(2 * angle + 1);
        return Offset(16 + r * size * inkSin[i], s.y - r * size * inkCos[i]);
      }),
    );
    Color seen(Color color, double by) => color.withValues(alpha: color.a * by);
    Paint stroke(Color color, double width) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = width
      ..color = color;

    if (s.ink < 1) {
      final dashes = Path();
      for (final metric in ring(1).computeMetrics()) {
        for (var x = 0.0; x < metric.length; x += 6) {
          dashes.addPath(metric.extractPath(x, x + 3.4), Offset.zero);
        }
      }
      canvas.drawPath(dashes, stroke(seen(line, 1 - s.ink), 2));
    }
    if (s.ink > 0) canvas.drawPath(ring(sqrt(s.ink)), Paint()..color = ink);

    final y = s.y;
    if (s.eyes > 0) {
      final white = Paint()..color = seen(FaceColors.shine, s.eyes);
      final dark = seen(FaceColors.ink, s.eyes);
      for (final x in const [12.3, 19.7]) {
        canvas
          ..drawCircle(Offset(x, y - 1.6), 3, white)
          ..drawCircle(Offset(x + .6, y - 1.2), 1.7, Paint()..color = dark);
      }
      canvas.drawPath(
        Path()
          ..moveTo(13.6, y + 4.2)
          ..relativeQuadraticBezierTo(2.4, 1.9, 4.8, 0),
        stroke(dark, 1.7),
      );
    }
    if (s.joy > 0) {
      final dark = seen(FaceColors.ink, s.joy);
      final eyes = Path();
      for (final x in const [9.2, 18.0]) {
        eyes
          ..moveTo(x, y - 1.4)
          ..relativeQuadraticBezierTo(2.4, -3.6, 4.8, 0);
      }
      canvas
        ..drawPath(eyes, stroke(dark, 1.7))
        ..drawPath(
          Path()
            ..moveTo(11.4, y + 2.2)
            ..relativeQuadraticBezierTo(4.6, 1.5, 9.2, 0)
            ..relativeQuadraticBezierTo(-.6, 5.6, -4.6, 5.6)
            ..relativeQuadraticBezierTo(-4, 0, -4.6, -5.6),
          Paint()..color = dark,
        );
    }
  }
}

class _LevelPainter extends CustomPainter {
  _LevelPainter(
    this.shape, {
    required this.level,
    required this.isStill,
    required this.ink,
    required this.line,
    super.repaint,
  });

  final Level shape;
  final WordLevel level;
  final bool isStill;
  final Color ink;
  final Color line;

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..save()
      ..scale(size.width / 32);
    shape.paint(canvas, ink: ink, line: line);
    canvas.restore();
  }

  /// With reduced motion the shape changes without the clock.
  @override
  bool shouldRepaint(_LevelPainter old) =>
      level != old.level ||
      isStill != old.isStill ||
      ink != old.ink ||
      line != old.line;
}
