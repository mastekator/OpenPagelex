import 'dart:math';
import 'dart:ui';

import 'package:flutter/widgets.dart';

import '../app_scope.dart';
import '../ink/ink_body.dart';
import '../ink/ink_motion.dart';
import '../theme/theme.dart';

/// The shapes of the drops of who talks first in a dialogue and of the other one, in a square
/// of 24.
final talkDrops = [
  Path()
    ..moveTo(12, 2)
    ..cubicTo(16, 7, 20, 10, 20, 15)
    ..arcToPoint(const Offset(4, 15), radius: const Radius.elliptical(8, 7.5))
    ..cubicTo(4, 10, 8, 7, 12, 2)
    ..close(),
  Path()
    ..addOval(Rect.fromCircle(center: const Offset(10, 14.5), radius: 7.5))
    ..addOval(Rect.fromCircle(center: const Offset(19, 5.5), radius: 3.4)),
];

/// The colors of [talkDrops].
List<Color> talkColors(AppColors c) => [c.spark, c.pink];

/// The middle of the eyes of each of [talkDrops].
const _eyes = [Offset(12, 13.6), Offset(10, 13)];

/// Drops of ink that jump as if they were talking.
class Talk extends InkMotion {
  /// In seconds.
  double _time = 0;

  static double _seconds(Duration duration) => duration.inMilliseconds / 1000;

  /// How high a drop is, and its width and height. The second one is half a round behind.
  ({double up, Size shape}) poseOf(int drop) {
    final share = (_time / _seconds(Motion.talk) + drop / 2) % 1;
    const rest = (0.0, Size(1, 1));
    const poses = [
      rest,
      (Motion.talkHop, Motion.talkUp),
      (0.0, Motion.talkDown),
      rest,
    ];
    final move = share ~/ Motion.talkMove;
    if (move >= poses.length - 1) return (up: rest.$1, shape: rest.$2);
    final t = Motion.ease.transform(share / Motion.talkMove - move);
    final (from, to) = (poses[move], poses[move + 1]);
    return (
      up: lerpDouble(from.$1, to.$1, t)!,
      shape: Size.lerp(from.$2, to.$2, t)!,
    );
  }

  /// How far the mouth is open, 1 is the most.
  double get mouth {
    final moves = _time / _seconds(Motion.mouth) % 2;
    final open = Curves.easeInOut.transform(moves < 1 ? moves : 2 - moves);
    return lerpDouble(Motion.mouthLeast, 1, open)!;
  }

  @override
  bool get busy => true;

  @override
  void step() => _time += inkStep;
}

/// One of [talkDrops] before a name. It grows with the text. A screen reader gets only the name.
///
/// While its line [isSounding] it is bigger, has a face and talks. It takes no more room then: it
/// grows over what is around it.
class TalkDrop extends StatefulWidget {
  const TalkDrop(this.speaker, {super.key, this.isSounding = false});

  /// 0 or 1.
  final int speaker;
  final bool isSounding;

  @override
  State<TalkDrop> createState() => _TalkDropState();
}

class _TalkDropState extends State<TalkDrop> with TickerProviderStateMixin {
  late final _growth = AnimationController(
    vsync: this,
    duration: Motion.talkGrow,
    value: widget.isSounding ? 1 : 0,
  );
  late final _clock = InkClock(this, (passed) {
    _talk?.advance(passed);
    return widget.isSounding || _growth.isAnimating;
  });
  late final _repaint = Listenable.merge([_growth, _clock]);

  /// Null until the drop talks, and with reduced motion.
  Talk? _talk;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (AppScope.of(context).reduceMotion) {
      _clock.stop();
      _talk = null;
      _growth.value = widget.isSounding ? 1 : 0;
    } else if (widget.isSounding && _talk == null) {
      _start();
    }
  }

  @override
  void didUpdateWidget(TalkDrop old) {
    super.didUpdateWidget(old);
    if (widget.isSounding == old.isSounding) return;
    if (AppScope.of(context).reduceMotion) {
      _growth.value = widget.isSounding ? 1 : 0;
    } else if (widget.isSounding) {
      _growth.forward();
      _start();
    } else {
      _growth.reverse();
    }
  }

  void _start() {
    _talk = Talk();
    _clock.start();
  }

  @override
  void dispose() {
    _growth.dispose();
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final drop = CustomPaint(
      size: Size.square(
        min(
          Sizes.voiceDropMax,
          MediaQuery.textScalerOf(context).scale(Sizes.talkDrop),
        ),
      ),
      painter: _TalkDropPainter(
        widget.speaker,
        talkColors(AppTheme.of(context))[widget.speaker],
        _talk,
        _growth,
        Directionality.of(context),
        _repaint,
      ),
    );
    // The rest of the dialogue is not painted again with every frame.
    return widget.isSounding ? RepaintBoundary(child: drop) : drop;
  }
}

class _TalkDropPainter extends CustomPainter {
  _TalkDropPainter(
    this.speaker,
    this.color,
    this.talk,
    this.growth,
    this.direction,
    Listenable repaint,
  ) : super(repaint: repaint);

  final int speaker;
  final Color color;
  final Talk? talk;
  final Animation<double> growth;

  /// It grows to the start of the line.
  final TextDirection direction;

  @override
  void paint(Canvas canvas, Size size) {
    final grown = Motion.ease.transform(growth.value);
    final side = size.width + Sizes.talkDropGrowth * grown;
    final middle = direction == TextDirection.ltr
        ? size.width - side / 2
        : side / 2;
    final bottom = size.height + Sizes.talkDropSink * grown;
    final pose = talk?.poseOf(0) ?? (up: 0.0, shape: const Size(1, 1));
    // It lands softly when its line ends in the middle of a jump.
    final shape = Size.lerp(const Size(1, 1), pose.shape, grown)!;
    canvas
      ..translate(middle, bottom - pose.up * grown)
      ..scale(shape.width * side / 24, shape.height * side / 24)
      ..translate(-12, -24)
      ..drawPath(talkDrops[speaker], Paint()..color = color);
    if (growth.value > 0) _paintFace(canvas);
  }

  void _paintFace(Canvas canvas) {
    final shown = min(
      1.0,
      growth.value *
          (Motion.talkGrow.inMilliseconds / Motion.talkFace.inMilliseconds),
    );
    final white = Paint()..color = FaceColors.shine.withValues(alpha: shown);
    final dark = Paint()..color = FaceColors.ink.withValues(alpha: shown);
    final eyes = _eyes[speaker];
    for (final side in [-1, 1]) {
      canvas
        ..drawCircle(eyes + Offset(side * 2.9, 0), 2.1, white)
        ..drawCircle(eyes + Offset(side * 2.9 + .3, .2), 1.05, dark);
    }
    // It opens downwards.
    canvas.drawOval(
      Rect.fromLTWH(eyes.dx - 2.3, eyes.dy + 3, 4.6, 3.4 * (talk?.mouth ?? 1)),
      dark,
    );
  }

  @override
  bool shouldRepaint(_TalkDropPainter old) =>
      speaker != old.speaker ||
      color != old.color ||
      talk != old.talk ||
      direction != old.direction;
}
