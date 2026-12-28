import 'dart:math';

import 'package:flutter/widgets.dart';

import '../theme/theme.dart';

/// A word has grown: a drop jumps from the blot to the mark of the level. The page moves at the same
/// time, so both ends of the way are found anew in every frame.
class HopPainter extends CustomPainter {
  HopPainter(
    this.clock, {
    required this.air,
    required this.from,
    required this.to,
    required this.color,
  }) : super(repaint: clock);

  /// Runs for [Motion.scene] from the answer on.
  final Animation<double> clock;

  /// Where the drop is drawn; the blot; the mark.
  final GlobalKey air, from, to;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final past = Motion.scene * clock.value - Motion.hopWait;
    final done = past.inMicroseconds / Motion.hop.inMicroseconds;
    if (done < 0 || done >= 1) return;
    RenderBox? boxOf(GlobalKey key) =>
        key.currentContext?.findRenderObject() as RenderBox?;
    final air = boxOf(this.air), from = boxOf(this.from), to = boxOf(this.to);
    if (air == null || from == null || to == null) return;
    Offset middleOf(RenderBox box) =>
        air.globalToLocal(box.localToGlobal(box.size.center(Offset.zero)));
    final way = Motion.hopEase.transform(done), high = sin(way * pi);
    canvas.drawCircle(
      Offset.lerp(middleOf(from), middleOf(to), way)! + Motion.hopArc * high,
      Sizes.hop / 2 * (.7 + .5 * high),
      Paint()..color = color,
    );
  }

  @override
  bool shouldRepaint(HopPainter old) => color != old.color;
}
