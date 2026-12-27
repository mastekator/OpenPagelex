import 'dart:math';
import 'dart:ui';

import '../theme/theme.dart';
import 'ink_body.dart';
import 'ink_motion.dart';

/// A heavy drop that runs round a ring while the app waits: quick on the way down, slow on the way
/// up.
class Ring extends InkMotion {
  double _angle = 0;

  /// Where the head of the drop is, clockwise from the top.
  double get angle => _angle;

  @override
  bool get busy => true;

  @override
  void step() {
    // With this mean speed one turn takes exactly [Rings.turn].
    final mean = 2 * pi / Rings.turn / sqrt(1 - Rings.fall * Rings.fall);
    _angle += mean * (1 + Rings.fall * sin(_angle)) * inkStep;
    _angle %= 2 * pi;
  }

  /// The drop on a ring of this [size] and thickness. One outline: it is drawn over the pale ring.
  Path draw(double size, double line) {
    final radius = (size - line) / 2, middle = size / 2;
    // The quicker, the longer and thinner.
    final quick = sin(_angle - .5);
    final length = Rings.length + Rings.stretch * quick;
    final head = line * Rings.head * (1 - Rings.thin * quick);
    final tail = line * Rings.tail;
    final outer = <Offset>[], inner = <Offset>[];

    /// [behind] is the way back from the middle of the head, [half] is half of the thickness.
    void add(double behind, double half) {
      final angle = _angle - behind / radius - pi / 2;
      final way = Offset(cos(angle), sin(angle));
      final center = Offset(middle, middle);
      outer.add(center + way * (radius + half));
      inner.add(center + way * (radius - half));
    }

    for (var i = 0; i < 10; i++) {
      final turn = i / 10 * pi / 2;
      add(-head * cos(turn), head * sin(turn));
    }
    for (var i = 0; i <= 40; i++) {
      final share = i / 40, behind = length * share * radius;
      final body =
          (tail + (head - tail) * pow(1 - share, 2.2)) *
          min(1, sqrt((1 - share) * 12));
      // Never thinner than the round head.
      final round = sqrt(max(0, head * head - behind * behind));
      add(behind, max(body, round));
    }
    return Path()..addPolygon([...outer, ...inner.reversed], true);
  }
}
