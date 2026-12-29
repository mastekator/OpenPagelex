import 'dart:math';

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../theme/theme.dart';
import 'ink_puddle.dart';

/// The ink over a translation flies to the blot after an answer. The page moves at the same time, so
/// both ends of the way are found anew in every frame.
class InkFlight {
  /// The ink over [_text], which is seen now, to the blot at [_blot], which may come later.
  InkFlight(this._text, this._blot) : _puddle = InkPuddle.over(_text);

  final RenderParagraph _text;
  final GlobalKey _blot;
  final InkPuddle _puddle;
  final _landed = <InkLump>{};

  /// Null while the ink waits in its place.
  double? _start;

  /// Times are in seconds since the answer.
  void begin(double time) => _start = time;

  /// The mouth of the blot, seen from the text. Null when one of them has left the screen.
  Offset? get _goal {
    final blot = _blot.currentContext?.findRenderObject() as RenderBox?;
    if (blot == null || !_text.attached) return null;
    final Size(:width, :height) = blot.size;
    final goal = _text.globalToLocal(
      blot.localToGlobal(Offset(width / 2, height * .52)),
    );
    return _isTurned ? Offset(_text.size.width - goal.dx, goal.dy) : goal;
  }

  bool get _isTurned => _text.textDirection == TextDirection.rtl;

  /// The sizes of the drops that have come since the last call, and where from: 0 is from above,
  /// then clockwise.
  List<({double angle, double r})> takeLanded(double time) {
    final start = _start, goal = _goal;
    if (start == null || goal == null) return const [];
    return [
      for (final lump in _puddle.lumps)
        if (time - start >= lump.end && _landed.add(lump))
          () {
            final way = lump.center - goal;
            return (
              angle: atan2(_isTurned ? -way.dx : way.dx, -way.dy),
              r: lump.r,
            );
          }(),
    ];
  }

  void _paint(Canvas canvas, AppColors c, double time, RenderBox air) {
    final start = _start, goal = _goal;
    if (goal == null || start == null && time > seconds(Motion.drinkWait)) {
      return;
    }
    final past = start == null ? 0.0 : time - start;
    if (_puddle.lumps.every((lump) => past >= lump.end)) return;
    final at = air.globalToLocal(_text.localToGlobal(Offset.zero));
    canvas
      ..save()
      ..translate(at.dx, at.dy);
    if (_isTurned) turnOver(canvas, _text.size.width);
    start == null
        ? _puddle.paint(canvas, c)
        : _puddle.paintLeaving(canvas, c, past, goal);
    canvas.restore();
  }
}

class InkFlightPainter extends CustomPainter {
  InkFlightPainter(this.clock, this.flight, this.air, this.colors)
    : super(repaint: clock);

  /// Runs for [Motion.scene] from the answer on.
  final Animation<double> clock;
  final InkFlight? flight;

  /// Where the ink is drawn.
  final GlobalKey air;
  final AppColors colors;

  @override
  void paint(Canvas canvas, Size size) => flight?._paint(
    canvas,
    colors,
    clock.value * seconds(Motion.scene),
    air.currentContext!.findRenderObject()! as RenderBox,
  );

  @override
  bool shouldRepaint(InkFlightPainter old) =>
      flight != old.flight || colors != old.colors;
}
