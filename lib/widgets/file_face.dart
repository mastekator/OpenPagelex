import 'package:flutter/widgets.dart';

import '../app_scope.dart';
import '../theme/theme.dart';

/// What has happened to the file. A sheet that is [opening] looks around, a [calm] one does not, a
/// [locked] one sleeps, a [bad] one has fainted and a [lost] one looks up at a cloud.
enum FileMood { opening, calm, locked, bad, lost }

/// A sheet of paper with eyes.
class FileFace extends StatefulWidget {
  const FileFace(this.mood, {super.key});

  final FileMood mood;

  @override
  State<FileFace> createState() => _FileFaceState();
}

class _FileFaceState extends State<FileFace>
    with SingleTickerProviderStateMixin {
  late final _time = AnimationController(vsync: this, duration: Motion.look);

  static final _look = TweenSequence([
    TweenSequenceItem(tween: ConstantTween(0.0), weight: 20),
    for (final (from, to) in [(0.0, -5.0), (-5.0, 4.0), (4.0, 0.0)]) ...[
      TweenSequenceItem(
        tween: Tween(
          begin: from,
          end: to,
        ).chain(CurveTween(curve: Curves.easeInOut)),
        weight: to == 0 ? 10 : 15,
      ),
      if (to != 0) TweenSequenceItem(tween: ConstantTween(to), weight: 20),
    ],
  ]);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (widget.mood != .opening || AppScope.of(context).reduceMotion) {
      _time.value = 0;
    } else if (!_time.isAnimating) {
      _time.repeat();
    }
  }

  @override
  void dispose() {
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomPaint(
      size: MediaQuery.textScalerOf(context).scale(1) > DisplayTextScale.large
          ? Sizes.fileSmall
          : Sizes.file,
      painter: _FacePainter(
        AppTheme.of(context),
        mood: widget.mood,
        look: _time.drive(_look),
      ),
    ),
  );
}

/// In the units of [Sizes.file].
class _FacePainter extends CustomPainter {
  _FacePainter(this.c, {required this.mood, required this.look})
    : super(repaint: look);

  final AppColors c;
  final FileMood mood;

  /// How far the eyes are moved.
  final Animation<double> look;

  static final _sheet = Path()
    ..moveTo(22, 14)
    ..relativeCubicTo(18, -3, 38, -3, 56, -1)
    ..relativeLineTo(24, 23)
    ..relativeCubicTo(2, 28, 2, 60, -1, 88)
    ..relativeCubicTo(-24, 4, -54, 4, -79, 1)
    ..relativeCubicTo(-4, -34, -4, -76, 0, -111)
    ..close();
  static final _fold = Path()
    ..moveTo(78, 13)
    ..relativeCubicTo(1, 9, 1, 16, 0, 23)
    ..relativeCubicTo(8, 1, 16, 1, 24, 0)
    ..close();
  static final _smile = Path()
    ..moveTo(56, 84)
    ..relativeQuadraticBezierTo(6, 5, 12, 0);
  static final _frown = Path()
    ..moveTo(57, 86)
    ..relativeQuadraticBezierTo(5, -5, 10, 0);
  static final _asleep = Path()
    ..moveTo(40, 66)
    ..relativeQuadraticBezierTo(8, 7, 16, 0)
    ..moveTo(68, 66)
    ..relativeQuadraticBezierTo(8, 7, 16, 0)
    ..moveTo(58, 82)
    ..relativeLineTo(8, 0);
  static final _lock = Path()
    ..moveTo(78, 98)
    ..relativeCubicTo(10, -2, 28, -2, 37, 0)
    ..relativeCubicTo(2, 9, 2, 21, -1, 30)
    ..relativeCubicTo(-10, 2, -25, 2, -35, 0)
    ..relativeCubicTo(-3, -9, -3, -21, -1, -30)
    ..close();
  static final _bow = Path()
    ..moveTo(86, 98)
    ..relativeLineTo(0, -8)
    ..relativeCubicTo(0, -14, 21, -14, 21, 0)
    ..relativeLineTo(0, 8);
  static final _cloud = Path()
    ..moveTo(84, 44)
    ..relativeCubicTo(-9, 0, -11, -13, -1, -15)
    ..relativeCubicTo(1, -13, 20, -14, 23, -3)
    ..relativeCubicTo(12, -2, 14, 17, 2, 18)
    ..close();
  static final _fainted = Path()
    ..moveTo(42, 60)
    ..relativeLineTo(12, 12)
    ..moveTo(54, 60)
    ..relativeLineTo(-12, 12)
    ..moveTo(70, 60)
    ..relativeLineTo(12, 12)
    ..moveTo(82, 60)
    ..relativeLineTo(-12, 12)
    ..moveTo(52, 86)
    ..relativeQuadraticBezierTo(4, -5, 8, 0)
    ..relativeQuadraticBezierTo(4, 5, 8, 0)
    ..relativeQuadraticBezierTo(4, -5, 8, 0);
  static final _crack = Path()
    ..moveTo(98, 32)
    ..relativeLineTo(-14, 12)
    ..relativeLineTo(12, 9)
    ..relativeLineTo(-10, 12);

  @override
  void paint(Canvas canvas, Size size) {
    Paint fill(Color color) => Paint()..color = color;
    Paint pen(Color color, double width) => Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas
      ..scale(size.width / Sizes.file.width, size.height / Sizes.file.height)
      ..drawPath(_sheet, fill(c.surf))
      ..drawPath(_sheet, pen(c.line, 3))
      ..drawPath(_fold, fill(c.linkSoft))
      ..drawPath(_fold, pen(c.line, 3));
    final mouth = pen(c.ink, 3.5);
    switch (mood) {
      case .opening || .calm:
        canvas.drawPath(_smile, mouth);
        _drawEyes(canvas, fill, pen, const Offset(2, 2));
      case .locked:
        canvas
          ..drawPath(_asleep, mouth)
          ..drawPath(_lock, fill(c.amber))
          ..drawPath(_bow, pen(c.amberLo, 6)..strokeCap = StrokeCap.butt)
          ..drawLine(
            const Offset(96.5, 108),
            const Offset(96.5, 117),
            pen(c.onPri, 5),
          );
      case .bad:
        canvas
          ..drawPath(_fainted, mouth)
          ..drawPath(_crack, pen(c.pink, 5));
      case .lost:
        canvas.drawPath(_frown, mouth);
        _drawEyes(canvas, fill, pen, const Offset(3, -5));
        canvas
          ..drawPath(_cloud, fill(c.spark))
          ..drawLine(
            const Offset(84, 48),
            const Offset(110, 20),
            pen(c.pink, 5),
          );
    }
  }

  void _drawEyes(
    Canvas canvas,
    Paint Function(Color color) fill,
    Paint Function(Color color, double width) pen,
    Offset pupil,
  ) {
    for (final x in [48.0, 76.0]) {
      final eye = Offset(x + look.value, 66);
      canvas
        ..drawCircle(eye, 9, fill(FaceColors.shine))
        ..drawCircle(eye, 9, pen(c.line, 2))
        ..drawCircle(eye + pupil, 4.5, fill(FaceColors.ink));
    }
  }

  @override
  bool shouldRepaint(_FacePainter old) => c != old.c || mood != old.mood;
}
