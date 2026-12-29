import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../app_scope.dart';
import '../data/languages.dart';
import '../ink/ink_puddle.dart';
import '../theme/theme.dart';
import 'language_text.dart';

/// A text under one blot that takes its place from the beginning. Until the answer it is neither
/// drawn nor read aloud, and a touch only shakes the ink. After the answer only the text is here: how
/// the ink leaves is drawn over the page.
class InkCover extends StatefulWidget {
  const InkCover(
    this.text,
    this.language, {
    super.key,
    required this.paragraph,
    required this.style,
    required this.isAnswered,
  });

  final String text;
  final Language language;

  /// Of the laid out text.
  final GlobalKey paragraph;
  final TextStyle style;
  final bool isAnswered;

  @override
  State<InkCover> createState() => _InkCoverState();
}

class _InkCoverState extends State<InkCover>
    with SingleTickerProviderStateMixin {
  late final _shake = AnimationController(vsync: this, duration: Motion.flinch);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (AppScope.of(context).reduceMotion) _shake.value = 0;
  }

  @override
  void didUpdateWidget(InkCover old) {
    super.didUpdateWidget(old);
    if (widget.isAnswered) _shake.value = 0;
  }

  @override
  void dispose() {
    _shake.dispose();
    super.dispose();
  }

  void _flinch() {
    if (_shake.isAnimating || AppScope.of(context).reduceMotion) return;
    _shake.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final InkCover(:text, :language, :paragraph, :style, :isAnswered) = widget;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      excludeFromSemantics: true,
      onTap: isAnswered ? null : _flinch,
      child: CustomPaint(
        foregroundPainter: isAnswered
            ? null
            : InkCoverPainter(paragraph, _shake, AppTheme.of(context)),
        child: Opacity(
          opacity: isAnswered ? 1 : 0,
          child: LanguageText(key: paragraph, text, language, style: style),
        ),
      ),
    );
  }
}

/// The ink before the answer.
class InkCoverPainter extends CustomPainter {
  InkCoverPainter(this.paragraph, this.shake, this.colors)
    : super(repaint: shake);

  final GlobalKey paragraph;
  final Animation<double> shake;
  final AppColors colors;

  @override
  void paint(Canvas canvas, Size size) {
    final text =
        paragraph.currentContext!.findRenderObject()! as RenderParagraph;
    if (text.textDirection == TextDirection.rtl) turnOver(canvas, size.width);
    InkPuddle.over(text).paint(canvas, colors, shake: shake.value);
  }

  @override
  bool shouldRepaint(InkCoverPainter old) => colors != old.colors;
}
