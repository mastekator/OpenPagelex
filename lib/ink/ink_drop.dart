import 'dart:math';
import 'dart:ui';

import '../theme/theme.dart';
import 'ink_body.dart';
import 'ink_motion.dart';
import 'ink_tubes.dart';

/// A drop under the chosen one of several places in a row. It runs to another place: the front
/// edge is quick, the back one is slow and thin, then the drop gathers.
///
/// Both edges are measured in numbers of places, so the drop keeps its place in any layout.
class Drop extends InkMotion {
  Drop(this._place) : _left = _place.toDouble(), _right = _place.toDouble();

  int _place;
  double _left, _right, _leftSpeed = 0, _rightSpeed = 0;
  bool _goesRight = true;

  /// Which end is thin: 1 is the left one, 0 is the right one, between them it changes sides.
  double _tail = 1;

  Rect _first = Rect.zero, _second = Rect.zero;

  @override
  bool get busy =>
      _left != _place ||
      _right != _place ||
      _leftSpeed != 0 ||
      _rightSpeed != 0;

  void go(int place) {
    final goesRight = _left + _right < 2 * place;
    // A drop at rest has no tail that could jump to the other side.
    if (!busy) _tail = goesRight ? 1 : 0;
    _goesRight = goesRight;
    _place = place;
  }

  /// To the end of the movement at once.
  void settle() {
    _left = _right = _place.toDouble();
    _leftSpeed = _rightSpeed = 0;
  }

  @override
  void step() {
    const dt = inkStep, lead = Springs.dropLead, trail = Springs.dropTrail;
    final left = _goesRight ? trail : lead, right = _goesRight ? lead : trail;
    _leftSpeed += (left.k * (_place - _left) - left.c * _leftSpeed) * dt;
    _left += _leftSpeed * dt;
    _rightSpeed += (right.k * (_place - _right) - right.c * _rightSpeed) * dt;
    _right += _rightSpeed * dt;
    _tail += ((_goesRight ? 1 : 0) - _tail) * dt / Drops.turn;
    final way = (_second.center.dx - _first.center.dx).abs();
    if (((_left - _place).abs() + (_right - _place).abs()) * way <= .1 &&
        (_leftSpeed.abs() + _rightSpeed.abs()) * way <= 1) {
      settle();
    }
  }

  /// Where the drop rests in the first two places; the others follow at the same distance.
  void fit(Rect first, Rect second) {
    _first = first;
    _second = second;
  }

  /// How far the middle of the drop is on the way from the first place to the second.
  double get share {
    final from = _first.center.dx;
    return (rect.center.dx - from) / (_second.center.dx - from);
  }

  Rect get rect {
    final left = lerpDouble(_first.left, _second.left, _left)!;
    final right = lerpDouble(_first.right, _second.right, _right)!;
    return Rect.fromLTRB(left, _first.top, right, _first.bottom);
  }

  /// Whether the drop is under the middle of this place.
  bool covers(int place) {
    if (!busy) return place == _place;
    final middle = lerpDouble(
      _first.center.dx,
      _second.center.dx,
      place.toDouble(),
    )!;
    return rect.left <= middle && middle <= rect.right;
  }

  void paint(Canvas canvas, Color color, double radius) {
    final paint = Paint()..color = color;
    final Rect(:left, :width) = rect;
    final rest = Rect.lerp(_first, _second, share.clamp(0, 1))!;
    if (!busy) {
      final shape = Rect.fromLTWH(left, rest.top, width, rest.height);
      canvas.drawRRect(
        RRect.fromRectAndRadius(shape, Radius.circular(radius)),
        paint,
      );
      return;
    }
    final length = max(4.0, width), half = rest.height / 2;
    final stretch = length / rest.width - 1;
    final neck = Drops.neck * stretch.clamp(0, 1);
    final swell = 1 - min(0, stretch) * Drops.swell;
    final round = min(radius, min(length, rest.height) / 2);
    final top = <Offset>[], bottom = <Offset>[];
    for (var i = 0; i <= 60; i++) {
      // More points at the round ends.
      final u = .5 - .5 * cos(i / 60 * pi), x = length * u;
      final thin =
          _tail * pow(1 - u, Drops.taper) + (1 - _tail) * pow(u, Drops.taper);
      final y =
          (half - roundEnd(min(x, length - x), round)) *
          swell *
          (1 - neck * thin);
      top.add(Offset(left + x, rest.center.dy - y));
      bottom.add(Offset(left + x, rest.center.dy + y));
    }
    canvas.drawPath(
      Path()..addPolygon([...top, ...bottom.reversed], true),
      paint,
    );
  }
}
