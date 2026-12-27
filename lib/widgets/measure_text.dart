import 'dart:math';

import 'package:flutter/widgets.dart';

import '../data/languages.dart';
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
    this.lead,
    this.language,
    required this.style,
    required this.width,
  });

  /// In bold before the [text], in the same size.
  final String? lead;
  final String text;

  /// Of a word or a translation: see `LanguageText`.
  final Language? language;
  final TextStyle style;
  final double width;

  // shortcut: a long part of a usual word with a hyphen can still be split, measure the parts
  // between hyphens when such a word appears in the app.
  static final _names = RegExp(r'\S*[-\d_/]\S*');

  static const _bold = TextStyle(fontWeight: FontWeight.w600);

  @override
  Widget build(BuildContext context) {
    final size = style.fontSize!;
    final scale = MediaQuery.textScalerOf(context).scale(size) / size;
    double wordOf(String text, TextStyle style) =>
        measureText(context, text.replaceAll(_names, ''), style).word;
    final lead = this.lead;
    final word = max(
      wordOf(text, style),
      lead == null ? 0.0 : wordOf(lead, style.merge(_bold)),
    );
    final fit = min(1.0, (width - 1) / word);
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: max(scale * fit, min(scale, AppText.minSize / size)),
      child: Text.rich(
        TextSpan(
          locale: language?.locale,
          children: [
            if (lead != null) TextSpan(text: '$lead ', style: _bold),
            TextSpan(text: text, locale: language?.locale),
          ],
        ),
        locale: language?.locale,
        textDirection: language?.direction,
        style: style,
      ),
    );
  }
}
