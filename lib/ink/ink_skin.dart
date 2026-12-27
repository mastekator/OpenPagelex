import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/painting.dart';

import '../theme/theme.dart';
import 'ink_body.dart';
import 'ink_motion.dart';

typedef _Point = ({Offset at, Offset out});

/// A button or an option at rest: its corners, its border and how high the darker bottom is. The
/// part of the bottom border that is thicker than the top one gets thinner under the finger.
typedef SkinShape = ({BorderRadius radius, EdgeInsets border, double lip});

/// The soft edge of a big button while a finger holds it and until it calms
/// down. At rest it has exactly its [SkinShape].
class InkSkin extends InkMotion {
  InkSkin(Size size, this.shape) {
    fit(size);
  }

  final SkinShape shape;

  /// Height of the light rim at rest.
  static const double rim = 4;

  /// How far the edge may go from its place.
  static const double _limit = 12;

  Size _size = Size.zero;
  late List<_Point> _points;

  /// How far each point goes inside to land on the inner side of an even border, on the face, or on
  /// the outline moved down by [rim].
  late Float64List _toWall, _toFace, _toRim;

  /// Distance from the place at rest, outwards; its speed; the push of the finger.
  late Float64List _off, _v, _push;
  Offset? _finger;

  /// 0 at rest, 1 when pressed.
  double depth = 0;
  double _depthV = 0;

  /// About how far, in points, the farthest part is from where it will stop.
  double _unrest = 0;

  @override
  bool get busy => _unrest > .05;

  /// Starts over when the button has got another size.
  void fit(Size size) {
    if (size == _size) return;
    _size = size;
    final outer = shape.radius.toRRect(Offset.zero & size).scaleRadii();
    _points = _outline(outer);
    final wall = EdgeInsets.all(shape.border.top);
    _toWall = _insets([inside(size, shape.radius, wall)]);
    _toFace = _insets([
      inside(size, shape.radius, shape.border),
      outer.shift(Offset(0, -shape.lip)),
    ]);
    _toRim = _insets([outer.shift(const Offset(0, rim))]);
    _off = Float64List(_points.length);
    _v = Float64List(_points.length);
    _push = Float64List(_points.length);
    if (_finger case final finger?) press(finger);
  }

  /// What is inside a [border], the same as [Border] draws it.
  static RRect inside(Size size, BorderRadius radius, EdgeInsets border) {
    final EdgeInsets(:left, :top, :right, :bottom) = border;
    Radius less(Radius radius, double x, double y) =>
        Radius.elliptical(max(0, radius.x - x), max(0, radius.y - y));
    return RRect.fromRectAndCorners(
      border.deflateRect(Offset.zero & size),
      topLeft: less(radius.topLeft, left, top),
      topRight: less(radius.topRight, right, top),
      bottomRight: less(radius.bottomRight, right, bottom),
      bottomLeft: less(radius.bottomLeft, left, bottom),
    ).scaleRadii();
  }

  void press(Offset finger) {
    _finger = finger;
    var mean = 0.0;
    for (final (i, p) in _points.indexed) {
      final d = (p.at - finger).distance / 52;
      mean += (_push[i] = exp(-d * d)) / _points.length;
    }
    // In under the finger, out at the sides.
    for (var i = 0; i < _push.length; i++) {
      _push[i] = 700 - 3600 * (_push[i] - mean);
    }
    _unrest = double.infinity;
  }

  void release() {
    if (_finger == null) return;
    _finger = null;
    for (var i = 0; i < _push.length; i++) {
      _v[i] -= _push[i] * .02;
      _push[i] = 0;
    }
    _unrest = double.infinity;
  }

  @override
  void step() {
    const dt = inkStep, spring = Springs.skin;
    final left = (_finger == null ? 0 : 1) - depth;
    _depthV += (Springs.press.k * left - Springs.press.c * _depthV) * dt;
    depth += _depthV * dt;
    _unrest = left.abs() + _depthV.abs() * .02;
    final n = _off.length;
    for (var i = 0; i < n; i++) {
      final near = _off[(i + n - 1) % n] + _off[(i + 1) % n] - 2 * _off[i];
      final pull = spring.near * near - spring.k * _off[i] + _push[i];
      _v[i] += (pull - spring.c * _v[i]) * dt;
      _unrest = max(_unrest, pull.abs() / spring.k + _v[i].abs() * .02);
    }
    for (var i = 0; i < n; i++) {
      _off[i] += _v[i] * dt;
    }
  }

  /// The whole button: its top sinks with [depth].
  Path get body => _path(depth);

  /// The body without its border.
  Path get bodyInBorder => _path(depth, walls: 1);

  /// That without the darker bottom, which gets thinner with [depth].
  Path get face => _path(depth, walls: 1, lips: _lipShare);

  /// The face without the light rim.
  Path get faceBelowRim => _path(depth + 1, walls: 1, lips: _lipShare);

  double get _lipShare => 1 - .75 * depth.clamp(0, 1.2);

  /// A smooth curve through all the points.
  Path _path(double rims, {double walls = 0, double lips = 0}) {
    final n = _points.length;
    final at = [
      for (final (i, p) in _points.indexed)
        p.at +
            p.out *
                (_off[i].clamp(-_limit, _limit) -
                    rims * _toRim[i] -
                    walls * _toWall[i] -
                    lips * (_toFace[i] - _toWall[i])),
    ];
    final path = Path()..moveTo(at[0].dx, at[0].dy);
    for (var i = 0; i < n; i++) {
      final from = at[i], to = at[(i + 1) % n];
      final a = from + (to - at[(i + n - 1) % n]) / 6;
      final b = to - (at[(i + 2) % n] - from) / 6;
      path.cubicTo(a.dx, a.dy, b.dx, b.dy, to.dx, to.dy);
    }
    return path..close();
  }

  /// Clockwise from the left: seven points on each corner, one about every 9 pt
  /// on the straight sides.
  static List<_Point> _outline(RRect s) {
    final corners = [
      (Offset(s.left + s.tlRadiusX, s.top + s.tlRadiusY), s.tlRadius),
      (Offset(s.right - s.trRadiusX, s.top + s.trRadiusY), s.trRadius),
      (Offset(s.right - s.brRadiusX, s.bottom - s.brRadiusY), s.brRadius),
      (Offset(s.left + s.blRadiusX, s.bottom - s.blRadiusY), s.blRadius),
    ];
    _Point on(int corner, int i) {
      final (center, radius) = corners[corner % 4];
      final out = Offset.fromDirection(pi + (corner % 4 + i / 6) * pi / 2);
      return (at: center + out.scale(radius.x, radius.y), out: out);
    }

    final points = <_Point>[];
    for (var c = 0; c < 4; c++) {
      for (var i = 0; i < 6; i++) {
        points.add(on(c, i));
      }
      final from = on(c, 6), to = on(c + 1, 0).at;
      final parts = max(1, (to - from.at).distance ~/ 9);
      // Without a straight side the next corner starts at the same point.
      if ((to - from.at).distance < .5) continue;
      for (var i = 0; i < parts; i++) {
        points.add((at: Offset.lerp(from.at, to, i / parts)!, out: from.out));
      }
    }
    return points;
  }

  /// How far to go to be inside all of [inner].
  Float64List _insets(List<RRect> inner) =>
      Float64List.fromList([for (final p in _points) _inset(p, inner)]);

  static double _inset(_Point p, List<RRect> inner) {
    bool isInside(double way) =>
        inner.every((shape) => shape.contains(p.at - p.out * way));
    if (isInside(0)) return 0;
    var outside = 0.0, inside = 16.0;
    for (var i = 0; i < 16; i++) {
      final middle = (outside + inside) / 2;
      if (isInside(middle)) {
        inside = middle;
      } else {
        outside = middle;
      }
    }
    return inside;
  }
}
