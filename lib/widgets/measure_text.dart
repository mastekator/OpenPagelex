import 'dart:math';

import 'package:flutter/widgets.dart';

import '../data/languages.dart';
import '../theme/theme.dart';
import 'app_icon.dart';

/// Width of the longest part that a line break cannot split and of the whole text in one line, and
/// the height in lines of [maxWidth].
({double word, double line, double height}) measureText(
  BuildContext context,
  String text,
  TextStyle style, {
  double maxWidth = double.infinity,
}) {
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
  )..layout(maxWidth: maxWidth);
  final result = (
    word: painter.minIntrinsicWidth,
    line: painter.maxIntrinsicWidth,
    height: painter.height,
  );
  painter.dispose();
  return result;
}

/// An icon inside a sentence. [label] stands there for a screen reader.
typedef InlineIcon = ({String name, String label});

/// A word of the user at the end of a text of the app.
typedef Example = ({String word, Language language});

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
    this.icon,
    this.iconColor,
    this.example,
    required this.style,
    this.textAlign,
    required this.width,
  });

  /// In bold before the [text], in the same size.
  final String? lead;
  final String text;

  /// Of a word or a translation: see `LanguageText`.
  final Language? language;

  /// Drawn in place of [iconMark] in the [text]. Only for sentences of the app: words of the user
  /// may have any character.
  final InlineIcon? icon;

  /// That of a link when it is null.
  final Color? iconColor;

  /// In bold after the [text] and a colon, in the same size.
  final Example? example;
  final TextStyle style;
  final TextAlign? textAlign;
  final double width;

  static const iconMark = '\uFFFC';

  // shortcut: a long part of a usual word with a hyphen can still be split, measure the parts
  // between hyphens when such a word appears in the app.
  // A number alone, also with marks as in `0:57.`, is not a name: with a space that is not a break
  // it is a part of a word.
  static final _names = RegExp(r'(?![\d.,:;!?()«»“”%]+(?!\S))\S*[-\d_/]\S*');

  static const _bold = TextStyle(fontWeight: FontWeight.w600);

  /// The most that a text of these [parts] and of the font [size] may grow.
  static double maxScale(
    BuildContext context,
    Iterable<(String, TextStyle)> parts, {
    required double size,
    required double width,
  }) {
    final scale = MediaQuery.textScalerOf(context).scale(size) / size;
    final word = [
      for (final (text, style) in parts)
        measureText(context, text.replaceAll(_names, ''), style).word,
    ].reduce(max);
    final fit = min(1.0, (width - 1) / word);
    return max(scale * fit, min(scale, AppText.minSize / size));
  }

  @override
  Widget build(BuildContext context) {
    final size = style.fontSize!;
    final lead = this.lead;
    final icon = this.icon;
    final example = this.example;
    final text = example == null ? this.text : '${this.text}: ';
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: maxScale(
        context,
        [
          (text, style),
          for (final bold in [lead, example?.language.isolate(example.word)])
            if (bold != null) (bold, style.merge(_bold)),
        ],
        size: size,
        width: width,
      ),
      child: Text.rich(
        TextSpan(
          locale: language?.locale,
          children: [
            if (lead != null) TextSpan(text: '$lead ', style: _bold),
            if (icon == null)
              TextSpan(text: text, locale: language?.locale)
            else
              for (final (i, part) in text.split(iconMark).indexed) ...[
                if (i > 0)
                  WidgetSpan(
                    alignment: PlaceholderAlignment.middle,
                    // Grows with the text by itself.
                    child: AppIcon(
                      icon.name,
                      color: iconColor ?? AppTheme.of(context).link,
                      size: size * 1.25,
                    ),
                  ),
                TextSpan(text: part),
              ],
            if (example case (:final word, :final language)?)
              TextSpan(
                text: language.isolate(word),
                locale: language.locale,
                style: _bold,
              ),
          ],
        ),
        semanticsLabel: icon == null
            ? null
            : [?lead, text.replaceAll(iconMark, icon.label)].join(' '),
        locale: language?.locale,
        textDirection: language?.direction,
        textAlign: textAlign,
        style: style,
      ),
    );
  }
}

/// A text of the app in a column that gives the width by itself, see [FittingText].
class FittingParagraph extends StatelessWidget {
  const FittingParagraph(
    this.text, {
    super.key,
    this.icon,
    this.style = AppText.body,
    this.textAlign,
  });

  final String text;
  final InlineIcon? icon;
  final TextStyle style;
  final TextAlign? textAlign;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) => FittingText(
      text,
      icon: icon,
      style: style,
      textAlign: textAlign,
      width: box.maxWidth,
    ),
  );
}
