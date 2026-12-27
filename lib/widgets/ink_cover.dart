import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../data/languages.dart';
import '../theme/theme.dart';
import 'language_text.dart';
import 'mark_painter.dart';

/// A text under ink that takes its place from the beginning. Until the ink starts to leave, the
/// text is neither drawn nor read aloud.
class InkCover extends StatefulWidget {
  const InkCover(
    this.text,
    this.language, {
    super.key,
    required this.style,
    required this.leaving,
  });

  final String text;
  final Language language;
  final TextStyle style;

  /// From 0, all is covered, to 1, no ink is left.
  final Animation<double> leaving;

  @override
  State<InkCover> createState() => _InkCoverState();
}

class _InkCoverState extends State<InkCover> {
  final _paragraph = GlobalKey();

  @override
  Widget build(BuildContext context) {
    final InkCover(:text, :language, :style, :leaving) = widget;
    return CustomPaint(
      foregroundPainter: _InkPainter(
        _paragraph,
        leaving,
        color: AppTheme.of(context).smear,
      ),
      child: FadeTransition(
        opacity: leaving.drive(CurveTween(curve: const Interval(.6, 1))),
        child: LanguageText(key: _paragraph, text, language, style: style),
      ),
    );
  }
}

/// The ink goes to the end of every line.
class _InkPainter extends CustomPainter {
  _InkPainter(this.paragraph, this.leaving, {required this.color})
    : super(repaint: leaving);

  final GlobalKey paragraph;
  final Animation<double> leaving;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (leaving.value == 1) return;
    final text =
        paragraph.currentContext!.findRenderObject()! as RenderParagraph;
    final all = TextRange(start: 0, end: text.text.toPlainText().length);
    for (final line in textLines(text, all)) {
      final gone = line.width * leaving.value;
      canvas.drawRRect(
        Radii.smear.toRRect(
          text.textDirection == TextDirection.ltr
              ? Rect.fromLTRB(
                  line.left + gone,
                  line.top,
                  line.right,
                  line.bottom,
                )
              : Rect.fromLTRB(
                  line.left,
                  line.top,
                  line.right - gone,
                  line.bottom,
                ),
        ),
        Paint()..color = color,
      );
    }
  }

  @override
  bool shouldRepaint(_InkPainter old) =>
      leaving != old.leaving || color != old.color;
}
