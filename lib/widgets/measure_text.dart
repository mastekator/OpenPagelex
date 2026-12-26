import 'dart:math';

import 'package:flutter/widgets.dart';

import '../theme/theme.dart';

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

/// Smaller only when its longest word is wider than [width], so that no word is split, but not
/// below [AppText.minSize]. Names such as `made-up-3` keep their size and go on in the next line.
/// The width has to be given: a [LayoutBuilder] here would not work where the parent asks for the
/// height.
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

  // shortcut: a long part of a usual word with a hyphen can still be split, measure the parts
  // between hyphens when such a word appears in the app.
  static final _names = RegExp(r'\S*[-\d_/]\S*');

  @override
  Widget build(BuildContext context) {
    final size = style.fontSize!;
    final scale = MediaQuery.textScalerOf(context).scale(size) / size;
    final words = text.replaceAll(_names, '');
    final fit = min(1.0, (width - 1) / measureText(context, words, style).word);
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: max(scale * fit, min(scale, AppText.minSize / size)),
      child: Text(text, style: style),
    );
  }
}
