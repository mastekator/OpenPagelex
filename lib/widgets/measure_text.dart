import 'dart:math';

import 'package:flutter/widgets.dart';

/// Width of the longest part that a line break cannot split and of the whole text in one line.
({double word, double line}) measureText(
  BuildContext context,
  String text,
  TextStyle style,
) {
  final painter = TextPainter(
    text: TextSpan(
      text: text,
      style: DefaultTextStyle.of(context).style
          .merge(style)
          // As [Text] does when the system asks for bold text.
          .copyWith(
            fontWeight: MediaQuery.boldTextOf(context) ? FontWeight.bold : null,
          ),
    ),
    textDirection: Directionality.of(context),
    textScaler: MediaQuery.textScalerOf(context),
  )..layout();
  final result = (
    word: painter.minIntrinsicWidth,
    line: painter.maxIntrinsicWidth,
  );
  painter.dispose();
  return result;
}

/// Smaller only when its longest word is wider than [width], so that no word is split. The width
/// has to be given: a [LayoutBuilder] here would not work where the parent asks for the height.
class FittingText extends StatelessWidget {
  const FittingText(
    this.text, {
    super.key,
    required this.style,
    required this.width,
  });

  final String text;
  final TextStyle style;
  final double width;

  @override
  Widget build(BuildContext context) {
    final size = style.fontSize!;
    final scale = MediaQuery.textScalerOf(context).scale(size) / size;
    final fit = min(1.0, (width - 1) / measureText(context, text, style).word);
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: scale * fit,
      child: Text(text, style: style),
    );
  }
}
