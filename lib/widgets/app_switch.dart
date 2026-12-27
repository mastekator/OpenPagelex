import 'package:flutter/widgets.dart';

import '../ink/ink_drop.dart';
import '../theme/theme.dart';
import 'running_drop.dart';

/// Off is an outline with a small knob, on is solid with a large one, so the state is clear
/// without color. Only a picture: the row around it takes the tap and is read aloud.
class AppSwitch extends StatelessWidget {
  const AppSwitch(this.value, {super.key});

  final bool value;

  @override
  Widget build(BuildContext context) => RunningDrop(
    place: value ? 1 : 0,
    places: 2,
    builder: (drop, repaint) => RepaintBoundary(
      child: CustomPaint(
        size: Sizes.toggle,
        painter: _SwitchPainter(drop, AppTheme.of(context), repaint: repaint),
      ),
    ),
  );
}

/// The knob is a drop; the ink follows it into the tube and drains back.
class _SwitchPainter extends CustomPainter {
  const _SwitchPainter(this.drop, this.c, {required super.repaint});

  final Drop drop;
  final AppColors c;

  static const _line = 2.0;

  @override
  void paint(Canvas canvas, Size size) {
    final box = Offset.zero & size, half = size.height / 2;
    Rect knob(double x, double size) =>
        Rect.fromCircle(center: Offset(x, half), radius: size / 2);
    const inset = _line + Sizes.knobOn / 2;
    drop.fit(
      knob(inset, Sizes.knobOff),
      knob(size.width - inset, Sizes.knobOn),
    );
    final on = drop.share.clamp(0.0, 1.0);
    final isFull = on == 1 && !drop.busy;
    final tube = RRect.fromRectAndRadius(box, Radius.circular(half));
    final ink = Paint()..color = c.link;

    final edge = tube.deflate(_line / 2);
    if (isFull) canvas.drawRRect(edge, ink);
    canvas.drawRRect(
      edge,
      Paint()
        ..color = isFull ? c.link : c.line
        ..style = PaintingStyle.stroke
        ..strokeWidth = _line,
    );
    // The front of the ink is round and a little ahead of the knob.
    final front =
        (drop.rect.right + Drops.ahead + Drops.aheadOn * on) *
        (on / Drops.wet).clamp(0, 1);
    if (!isFull && front > 0) {
      canvas
        ..save()
        ..clipRRect(tube)
        ..drawRRect(
          RRect.fromLTRBR(
            -size.width,
            0,
            front,
            size.height,
            Radius.circular(half),
          ),
          ink,
        )
        ..restore();
    }
    drop.paint(canvas, on > Drops.wet ? c.onLink : c.line, Sizes.knobOn / 2);
  }

  @override
  bool shouldRepaint(_SwitchPainter old) => true;
}
