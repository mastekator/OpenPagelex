import 'dart:math';
import 'dart:ui';

import '../theme/theme.dart';
import 'ink_body.dart';
import 'ink_motion.dart';

/// The ink at the upper edge of a panel that comes from below: the panel stops, the ink goes on a
/// little and lies down.
class InkBrim extends InkMotion {
  /// [_panel] is the height of the panel.
  InkBrim(this._panel);

  final double _panel;
  double _time = 0, _at = 0, _v = 0;
  bool _isLeaving = false;

  static final _way =
      Motion.panel.inMicroseconds / Duration.microsecondsPerSecond;

  /// How high the edge stands in its middle. Exactly zero at rest.
  double get height => busy ? _at.clamp(0, Brims.most) : 0;

  @override
  bool get busy =>
      (_time < _way && !_isLeaving) || _at.abs() > .2 || _v.abs() > 2;

  /// The panel goes back: nothing pushes the ink any more.
  void leave() => _isLeaving = true;

  @override
  void step() {
    _time += inkStep;
    // The panel moves by Curves.easeOutCubic, which is 1 - (1 - t)³.
    final left = max(0.0, 1 - _time / _way);
    final brake = _isLeaving || pow(left, 3) > Brims.from
        ? 0.0
        : min(Brims.hardest, 6 * left * _panel / (_way * _way));
    const spring = Springs.brim;
    _v += (spring.k * (brake * Brims.share - _at) - spring.c * _v) * inkStep;
    _at += _v * inkStep;
  }

  /// The ink over a panel of this [width], whose upper edge is at zero.
  Path draw(double width) {
    const start = Radii.study;
    final length = width - 2 * start;
    final path = Path()..moveTo(start, 1);
    for (var i = 0; i <= 60; i++) {
      final share = i / 60;
      final up = height * pow(max(0, sin(share * pi)), 1.5);
      path.lineTo(start + length * share, -up);
    }
    return path
      ..lineTo(start + length, 1)
      ..close();
  }
}
