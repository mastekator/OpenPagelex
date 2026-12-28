import 'package:flutter/widgets.dart';

import '../app_scope.dart';
import '../theme/theme.dart';

/// A sheet of paper with eyes. It looks around while the file opens; a [isBad] one has fainted.
class FileFace extends StatefulWidget {
  const FileFace({super.key, this.isBad = false});

  final bool isBad;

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
    if (widget.isBad || AppScope.of(context).reduceMotion) {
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
        isBad: widget.isBad,
        look: _time.drive(_look),
      ),
    ),
  );
}

/// In the units of [Sizes.file].
class _FacePainter extends CustomPainter {
  _FacePainter(this.c, {required this.isBad, required this.look})
    : super(repaint: look);

  final AppColors c;
  final bool isBad;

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
    if (isBad) {
      canvas
        ..drawPath(_fainted, pen(c.ink, 3.5))
        ..drawPath(_crack, pen(c.pink, 5));
      return;
    }
    canvas.drawPath(_smile, pen(c.ink, 3.5));
    for (final x in [48.0, 76.0]) {
      final eye = Offset(x + look.value, 66);
      canvas
        ..drawCircle(eye, 9, fill(FaceColors.shine))
        ..drawCircle(eye, 9, pen(c.line, 2))
        ..drawCircle(eye + const Offset(2, 2), 4.5, fill(FaceColors.ink));
    }
  }

  @override
  bool shouldRepaint(_FacePainter old) => c != old.c || isBad != old.isBad;
}
