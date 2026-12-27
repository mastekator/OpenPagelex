import 'dart:async';

import 'package:flutter/widgets.dart';

import '../app_scope.dart';
import '../theme/theme.dart';
import 'app_icon.dart';

/// Draws the tick or the cross with a pen. The same shapes as in `assets/icons/`.
class MarkStroke extends CustomPainter {
  MarkStroke(
    this.stroke, {
    this.isTick = true,
    required this.color,
    this.width = 2.2,
  }) : super(repaint: stroke);

  /// From 0 to 1.
  final Animation<double> stroke;
  final bool isTick;
  final Color color;

  /// Of the line, when the mark is 24 wide. The icons have the default one.
  final double width;

  static final _tick = Path()
    ..moveTo(5, 12.5)
    ..lineTo(9.5, 17)
    ..lineTo(19, 7.5);
  static final _cross = Path()
    ..moveTo(6, 6)
    ..lineTo(18, 18)
    ..moveTo(18, 6)
    ..lineTo(6, 18);

  @override
  void paint(Canvas canvas, Size size) {
    final pen = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.scale(size.width / 24);
    for (final line in (isTick ? _tick : _cross).computeMetrics()) {
      canvas.drawPath(line.extractPath(0, line.length * stroke.value), pen);
    }
  }

  @override
  bool shouldRepaint(MarkStroke old) =>
      stroke != old.stroke ||
      isTick != old.isTick ||
      color != old.color ||
      width != old.width;
}

/// Makes the check mark of a choice. It is drawn with a pen when the choice is made here, and just
/// stands there when it was made before.
class ChoiceMark extends StatefulWidget {
  const ChoiceMark({
    super.key,
    required this.isSelected,
    required this.builder,
  });

  final bool isSelected;

  /// Gets null instead of the mark when this is not selected.
  final Widget Function(BuildContext context, Widget? mark) builder;

  @override
  State<ChoiceMark> createState() => _ChoiceMarkState();
}

class _ChoiceMarkState extends State<ChoiceMark>
    with SingleTickerProviderStateMixin {
  /// Null until the first choice made here.
  AnimationController? _pen;
  bool _isStill = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _isStill = AppScope.of(context).reduceMotion;
    if (_isStill) _pen?.stop();
  }

  @override
  void didUpdateWidget(ChoiceMark old) {
    super.didUpdateWidget(old);
    if (widget.isSelected == old.isSelected) return;
    if (!widget.isSelected) {
      _pen?.stop();
    } else if (!_isStill) {
      final pen = _pen ??=
          AnimationController(vsync: this, duration: Motion.stroke)
            ..addStatusListener((status) {
              if (status.isCompleted) setState(() {});
            });
      unawaited(pen.forward(from: 0));
    }
  }

  @override
  void dispose() {
    _pen?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.isSelected) return widget.builder(context, null);
    final color = AppTheme.of(context).link;
    final pen = _pen;
    return widget.builder(
      context,
      pen == null || !pen.isAnimating
          ? AppIcon('ok', color: color)
          : RepaintBoundary(
              child: CustomPaint(
                size: Size.square(AppIcon.sizeOf(context)),
                painter: MarkStroke(
                  pen.drive(CurveTween(curve: Curves.easeOut)),
                  color: color,
                ),
              ),
            ),
    );
  }
}
