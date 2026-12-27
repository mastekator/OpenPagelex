import 'dart:math';
import 'dart:typed_data';
import 'dart:ui';

import '../theme/theme.dart';
import 'ink_body.dart';
import 'ink_motion.dart';

/// The color that spreads over an option from the place of a touch. It is over when the option is
/// covered.
class InkSpill extends InkMotion {
  /// Without [from] it starts in the middle.
  InkSpill([this._from]);

  final Offset? _from;
  Offset _at = Offset.zero;

  /// The way to the farthest corner. Zero until the first [fit].
  double _far = 0;

  static const _count = 28;

  /// How far the points of the edge have come and their speed.
  final _way = Float64List(_count)..fillRange(0, _count, 6);
  final _v = Float64List(_count);

  /// False as well when nobody has drawn it: the option is not on the screen.
  @override
  bool get busy => _far > 0 && _way.reduce(min) < _far * 1.06;

  /// An answer may change the height of an option.
  void fit(Size size) {
    _at = _from ?? size.center(Offset.zero);
    final box = Offset.zero & size;
    _far = [
      for (final corner in [
        box.topLeft,
        box.topRight,
        box.bottomLeft,
        box.bottomRight,
      ])
        (corner - _at).distance,
    ].reduce(max);
  }

  static double _angle(int i) => i / _count * 2 * pi;

  @override
  void step() {
    const spring = Springs.spill;
    for (var i = 0; i < _count; i++) {
      final a = _angle(i);
      // Further to some sides, so that the edge is not a circle.
      final to =
          _far * (1.5 + .22 * sin(2 * a + 1) + .16 * sin(3 * a + _at.dx));
      final near =
          _way[(i + 1) % _count] +
          _way[(i + _count - 1) % _count] -
          2 * _way[i];
      final pull =
          spring.k * (to - _way[i]) - spring.c * _v[i] + spring.near * near;
      _v[i] += pull * inkStep;
    }
    for (var i = 0; i < _count; i++) {
      _way[i] += _v[i] * inkStep;
    }
  }

  Path get path {
    final at = [
      for (var i = 0; i < _count; i++)
        _at + Offset(sin(_angle(i)), -cos(_angle(i))) * _way[i],
    ];
    final start = (at.last + at.first) / 2;
    final path = Path()..moveTo(start.dx, start.dy);
    for (final (i, point) in at.indexed) {
      final to = (point + at[(i + 1) % _count]) / 2;
      path.quadraticBezierTo(point.dx, point.dy, to.dx, to.dy);
    }
    return path..close();
  }
}
