import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';

import '../theme/theme.dart';
import 'ink_body.dart';

typedef InkColors = ({Color body, Color belly, Color cheek});

InkColors inkColors(AppColors c, Ink who) => switch (who) {
  Ink.blot => (body: c.blot, belly: c.blotLo, cheek: c.pink),
  Ink.pink => (body: c.pink, belly: c.pinkLo, cheek: c.pinkLo),
  Ink.amber => (body: c.amber, belly: c.amberLo, cheek: c.pink),
};

void _curve(Path path, List<Offset> at, int i) {
  final p = at[i], middle = (p + at[(i + 1) % inkPoints]) / 2;
  path.quadraticBezierTo(p.dx, p.dy, middle.dx, middle.dy);
}

/// A smooth closed line along [inkPoints] points.
Path inkRing(List<Offset> at) {
  final start = (at.last + at.first) / 2;
  final ring = Path()..moveTo(start.dx, start.dy);
  for (var i = 0; i < inkPoints; i++) {
    _curve(ring, at, i);
  }
  return ring;
}

/// Plain fills and strokes only: no blur, layers or clipping, so it stays cheap.
class InkPainter extends CustomPainter {
  InkPainter(
    this.body,
    this.colors, {
    required this.width,
    this.onPaint,
    super.repaint,
  });

  final InkBody body;
  final InkColors colors;

  /// The side of the square place: [hitTest] is not told the size.
  final double width;

  /// Called with the width of the place just before the blot is drawn.
  final ValueChanged<double>? onPaint;

  @override
  bool shouldRepaint(InkPainter old) =>
      body != old.body || colors != old.colors;

  /// Only what is drawn now, so the empty corners of the place cover nobody. Drops do not count.
  @override
  bool hitTest(Offset position) {
    final (:center, :xx, :xy, :yy) = _stand(Size.square(width));
    final unit = width / 120 * body.scale;
    return unit > 0 &&
        inkRing(_outline(xx, xy, yy)).contains((position - center) / unit);
  }

  /// Where the shape is in its place and how it is stretched, for drawing and for touches.
  ({Offset center, double xx, double xy, double yy}) _stand(Size size) {
    // On the way the blot stretches; below the ground a hop becomes a squash.
    final squash = (max(0.0, body.jump) / 60).clamp(0.0, .3);
    final vx = body.vx, vy = body.vy + body.jumpV;
    final speed = sqrt(vx * vx + vy * vy);
    final stretch = (speed / 2600).clamp(0.0, .3);
    final dx = speed > 0 ? vx / speed : 0.0, dy = speed > 0 ? vy / speed : 0.0;
    // A symmetric matrix: longer along the movement, thinner across it.
    final xx = (1 + stretch * (dx * dx - dy * dy / 2)) * (1 + squash * .8);
    final xy = 1.5 * stretch * dx * dy;
    final yy = (1 + stretch * (dy * dy - dx * dx / 2)) * (1 - squash);
    final y = 3 + min(0.0, body.jump) + squash * 49 + body.now.melt * 15;
    final lean = body.lean;
    return (
      center:
          size.center(Offset(lean.x, lean.y) * body.tilt.way) +
          Offset(body.x, body.y + y * body.scale) * (size.width / 120),
      xx: xx,
      xy: xy,
      yy: yy,
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    onPaint?.call(size.width);
    final pose = body.now, vx = body.vx, vy = body.vy + body.jumpV;
    final (:center, :xx, :xy, :yy) = _stand(size);
    canvas
      ..save()
      ..translate(center.dx, center.dy)
      ..scale(size.width / 120);
    final fill = Paint()..color = colors.body;
    for (final d in body.drops) {
      if (!d.isWaiting) _drop(canvas, d, fill);
    }
    canvas.scale(body.scale);
    _shape(canvas, _outline(xx, xy, yy), pose.melt, fill);
    canvas
      // The face runs slightly ahead of the body.
      ..translate((vx * .006).clamp(-6.0, 6.0), (vy * .006).clamp(-5.0, 5.0))
      ..transform(
        Float64List.fromList([
          ...[xx, xy, 0, 0],
          ...[xy, yy, 0, 0],
          ...[0, 0, 1, 0],
          ...[0, 0, 0, 1],
        ]),
      );
    _face(canvas, pose);
    canvas.restore();
  }

  List<Offset> _outline(double xx, double xy, double yy) =>
      List.generate(inkPoints, (i) {
        final x = body.ring[i] * inkSin[i], y = -body.ring[i] * inkCos[i];
        return Offset(xx * x + xy * y, xy * x + yy * y);
      });

  void _shape(Canvas canvas, List<Offset> at, double melt, Paint fill) {
    canvas.drawPath(inkRing(at), fill);

    // The darker belly follows the same outline, so nothing has to be clipped.
    const right = inkPoints ~/ 4, left = inkPoints - right;
    final low = Path()..moveTo(at[right].dx, at[right].dy);
    for (var i = right + 1; i < left; i++) {
      _curve(low, at, i);
    }
    low
      ..lineTo(at[left].dx, at[left].dy)
      ..quadraticBezierTo(
        0,
        max(at[right].dy, at[left].dy) + 62 * (1 - .35 * melt),
        at[right].dx,
        at[right].dy,
      );
    canvas.drawPath(low, Paint()..color = colors.belly);
  }

  void _drop(Canvas canvas, InkDrop d, Paint fill) {
    final r = max(.1, d.r), far = sqrt(d.x * d.x + d.y * d.y);
    final angle = atan2(d.x, -d.y), edge = body.edge(angle);
    final gap = far - edge - r, reach = r * .7;
    // Round while joined, so the neck meets it exactly.
    final stretch =
        (sqrt(d.vx * d.vx + d.vy * d.vy) / 900).clamp(0.0, .5) *
        ((gap - reach) / (r * 3)).clamp(0.0, 1.0);
    if (d.isDown) {
      // It gets wide and flat while it soaks away.
      final wide = 2 * r * sqrt(max(0, d.wet));
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(d.x, d.y),
          width: wide * (2 - d.wet),
          height: wide * (.2 + .8 * d.wet),
        ),
        fill,
      );
      return;
    }
    canvas
      ..save()
      ..translate(d.x, d.y)
      ..rotate(atan2(d.vy, d.vx))
      ..drawOval(
        Rect.fromCenter(
          center: Offset.zero,
          width: 2 * r * (1 + stretch),
          height: 2 * r * (1 - stretch * .4),
        ),
        fill,
      )
      ..restore();
    if (gap > reach || far < edge * .8) return;

    // The neck: two curves from the edge to the drop, thinner with distance. It snaps while it is
    // still thick, or it would be a line. Both ends leave along the outline, so there are no corners.
    final q = 1 - max(0.0, gap) / (r * 1.2);
    final foot = min(.75, r * (.5 + .7 * q) / edge);
    final top = 1.25 * sqrt(q), mid = r * q * .7;
    final n1 = far - r * cos(top), m1 = r * sin(top);
    final l1 = max(0.0, m1 - mid * .6) / max(.4, cos(top)) * .8;
    List<Offset> side(int sign) {
      final base = body.edge(angle + sign * foot) - 1.5;
      final n0 = base * cos(foot), m0 = base * sin(foot);
      final l0 = ((m0 - mid * .6) / cos(foot)).clamp(0.0, max(0.0, r + gap));
      return [
        // Along the line from the blot to the drop, then across it.
        for (final (n, m) in [
          (n0, m0),
          (n0 + l0 * sin(foot), m0 - l0 * cos(foot)),
          (n1 - l1 * sin(top), m1 - l1 * cos(top)),
          (n1, m1),
        ])
          Offset(
            (d.x * n - d.y * m * sign) / far,
            (d.y * n + d.x * m * sign) / far,
          ),
      ];
    }

    final a = side(1), b = side(-1);
    canvas.drawPath(
      Path()
        ..moveTo(a[0].dx, a[0].dy)
        ..cubicTo(a[1].dx, a[1].dy, a[2].dx, a[2].dy, a[3].dx, a[3].dy)
        ..lineTo(d.x, d.y)
        ..lineTo(b[3].dx, b[3].dy)
        ..cubicTo(b[2].dx, b[2].dy, b[1].dx, b[1].dy, b[0].dx, b[0].dy)
        ..lineTo(0, 0)
        ..close(),
      fill,
    );
  }

  void _face(Canvas canvas, InkPose p) {
    final fill = Paint();
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    void oval(double x, double y, double rx, double ry, Color color) =>
        canvas.drawOval(
          Rect.fromCenter(center: Offset(x, y), width: rx * 2, height: ry * 2),
          fill..color = color,
        );
    void stroke(Path path, Color color, double width) => canvas.drawPath(
      path,
      line
        ..color = color
        ..strokeWidth = width,
    );

    final shift = 14 * p.melt;
    stroke(
      Path()
        ..moveTo(-38, -8 + shift)
        ..quadraticBezierTo(-34, -20 + shift, -25, -27 + shift),
      FaceColors.shine,
      5.5,
    );
    final r = p.eyeR, lid = p.lid.clamp(0.0, 1.15), height = min(1.0, lid);
    final lean = body.lean, gaze = r * Tilt.gaze;
    for (final side in const [-1, 1]) {
      if (p.blush > .02) {
        oval(
          side * (p.gap + r + 4),
          max(p.eyeY + r * .9, p.mouthY),
          6,
          4,
          colors.cheek.withValues(alpha: p.blush.clamp(0, 1)),
        );
      }
      final x = side * p.gap;
      if (lid > .22) {
        final pupil = r * .55;
        oval(x, p.eyeY, r, r * lid, FaceColors.shine);
        oval(
          x + r * .2 + gaze * lean.eyesX,
          p.eyeY + gaze * lean.eyesY * height,
          pupil,
          pupil * height,
          FaceColors.ink,
        );
      } else {
        final up = r * 1.5 * (1 - lid / .22), y = p.eyeY + up * .3;
        stroke(
          Path()
            ..moveTo(x - r, y)
            ..quadraticBezierTo(x, p.eyeY - up, x + r, y),
          FaceColors.ink,
          r * .46,
        );
      }
    }
    final w = p.mouthW, y = p.mouthY, open = max(0.0, p.open);
    final sag = (6 - 3 * min(1, open / 15)) * min(1, w / 7);
    if (open > .6) {
      final low = y + 5 + open;
      canvas.drawPath(
        Path()
          ..moveTo(-w, y)
          ..quadraticBezierTo(0, y + sag, w, y)
          ..quadraticBezierTo(w * .85, low, 0, low)
          ..quadraticBezierTo(-w * .85, low, -w, y),
        fill..color = FaceColors.ink,
      );
    }
    stroke(
      Path()
        ..moveTo(-w, y)
        ..quadraticBezierTo(0, y + sag * 1.6, w, y),
      FaceColors.ink,
      2.8,
    );
    if (open > 7) {
      oval(0, y + 2.5 + open * .8, w * .48, open * .17, FaceColors.tongue);
    }
  }
}
