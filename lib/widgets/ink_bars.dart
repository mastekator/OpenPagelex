import 'package:flutter/widgets.dart';

import '../app_scope.dart';
import '../ink/ink_motion.dart';
import '../ink/ink_stage.dart';
import '../ink/ink_tubes.dart';
import '../theme/theme.dart';
import 'waiting_ink.dart';

/// Ink runs to and fro in it, because nobody knows how much is left, and is drawn to the lower end
/// when the phone is tilted. With reduced motion it lies in the middle and changes its brightness.
class WaitBar extends StatefulWidget {
  const WaitBar({super.key});

  @override
  State<WaitBar> createState() => _WaitBarState();
}

class _WaitBarState extends State<WaitBar>
    with TickerProviderStateMixin, WaitingInk {
  late final _stage = InkStage.of(context);

  @override
  final Slosh ink = Slosh();

  @override
  double get dim => Motion.dimBar;

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomPaint(
      size: const Size(double.infinity, Sizes.waitBar),
      painter: _WaitPainter(
        ink,
        AppTheme.of(context),
        tilt: () => _stage.tiltForDrawing(this),
        isStill: isStill,
        brightness: brightness,
        repaint: repaint,
      ),
    ),
  );
}

/// A tube with [done] parts of [of]. When one more is done, a portion of ink runs along the tube and
/// moves the edge on; when only [of] is another, the edge just goes to its new place. While it
/// [asks], the edge reaches for the parts that are [requested].
class FillBar extends StatefulWidget {
  const FillBar({
    super.key,
    required this.done,
    required this.of,
    this.requested,
    this.asks = false,
    this.startsWithDrop = true,
    required this.track,
  });

  final int done;
  final int of;

  /// The pale parts after the ones that are [done]. Null in a bar that never has them.
  final int? requested;
  final bool asks;

  /// Whether there is a drop of ink while nothing is done.
  final bool startsWithDrop;

  /// The color of the empty part.
  final Color track;

  @override
  State<FillBar> createState() => _FillBarState();
}

class _FillBarState extends State<FillBar> with SingleTickerProviderStateMixin {
  late final _ink = Fill(widget.done / widget.of)..ask(widget.asks);
  late final _clock = InkClock(this, (passed) {
    _ink.advance(passed);
    return _ink.busy;
  });

  void _move() {
    if (AppScope.of(context).reduceMotion) {
      _clock.stop();
      _ink.settle();
    } else if (_ink.busy) {
      _clock.start();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _move();
  }

  @override
  void didUpdateWidget(FillBar old) {
    super.didUpdateWidget(old);
    if (widget.done != old.done || widget.of != old.of) {
      _ink.go(widget.done / widget.of, withPortion: widget.done > old.done);
    }
    _ink.ask(widget.asks);
    _move();
  }

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final FillBar(:done, :of, :requested, :track, :startsWithDrop) = widget;
    return RepaintBoundary(
      child: CustomPaint(
        size: const Size(double.infinity, Sizes.progress),
        painter: _FillPainter(
          _ink,
          AppTheme.of(context),
          track: track,
          isEmpty: done == 0 && !startsWithDrop,
          pale: requested == null ? null : (done + requested) / of,
          repaint: _clock,
        ),
      ),
    );
  }
}

void _drawInk(
  Canvas canvas,
  (Path, Gloss?) ink,
  AppColors c, {
  double brightness = 1,
}) {
  final (path, gloss) = ink;
  Color dim(Color color, double by) =>
      color.withValues(alpha: color.a * by * brightness);
  canvas.drawPath(path, Paint()..color = dim(c.link, 1));
  if (gloss == null) return;
  canvas.drawLine(
    gloss.from,
    gloss.to,
    Paint()
      ..color = dim(c.gloss, gloss.opacity)
      ..strokeWidth = gloss.width
      ..strokeCap = StrokeCap.round,
  );
}

class _WaitPainter extends CustomPainter {
  _WaitPainter(
    this.ink,
    this.c, {
    required this.tilt,
    required this.isStill,
    required this.brightness,
    super.repaint,
  });

  final Slosh ink;
  final AppColors c;

  /// Asked only here: what is not seen is not drawn and needs no sensor.
  final double Function() tilt;
  final bool isStill;
  final Animation<double> brightness;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    ink.fit(size.width);
    isStill ? ink.settle() : ink.pull = tilt();
    final tube = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(size.height / 2),
    );
    canvas.drawRRect(tube, Paint()..color = c.track);
    _drawInk(canvas, ink.draw(), c, brightness: brightness.value);
  }

  @override
  bool shouldRepaint(_WaitPainter old) => c != old.c || isStill != old.isStill;
}

class _FillPainter extends CustomPainter {
  _FillPainter(
    this.ink,
    this.c, {
    required this.track,
    required this.isEmpty,
    required this.pale,
    super.repaint,
  });

  final Fill ink;
  final AppColors c;
  final Color track;
  final bool isEmpty;

  /// How far the pale part goes, a share of the tube.
  final double? pale;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    ink.fit(size.width);
    canvas.drawPath(ink.tube, Paint()..color = track);
    if (isEmpty) return;
    if (pale case final pale?) {
      canvas.drawPath(
        ink.pale(pale),
        Paint()..color = c.link.withValues(alpha: Tubes.pale),
      );
    }
    _drawInk(canvas, ink.draw(), c);
  }

  /// Also when the ink has gone to its place without the clock.
  @override
  bool shouldRepaint(_FillPainter old) => true;
}
