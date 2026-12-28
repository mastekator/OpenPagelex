import 'package:flutter/widgets.dart';

import '../theme/theme.dart';
import 'measure_text.dart';

/// Text where the parts between asterisks are bold. With a [style] they keep its size and color.
/// No word is split, see [FittingText].
class MarkedText extends StatelessWidget {
  const MarkedText(this.text, {super.key, this.style, this.textAlign});

  final String text;
  final TextStyle? style;
  final TextAlign? textAlign;

  @override
  Widget build(BuildContext context) {
    final style = this.style ?? AppText.body;
    final bold =
        this.style?.copyWith(fontWeight: AppText.headline.fontWeight) ??
        AppText.headline;
    final parts = [
      for (final (i, part) in text.split('*').indexed)
        (part, i.isEven ? style : bold),
    ];
    return LayoutBuilder(
      builder: (context, box) => MediaQuery.withClampedTextScaling(
        maxScaleFactor: FittingText.maxScale(
          context,
          // As a whole: a mark after a bold word belongs to it, and bold is the wider of the two.
          [(text.replaceAll('*', ''), parts.length > 1 ? bold : style)],
          size: style.fontSize!,
          width: box.maxWidth,
        ),
        child: Text.rich(
          TextSpan(
            children: [
              for (final (part, style) in parts)
                TextSpan(text: part, style: style),
            ],
          ),
          style: style,
          textAlign: textAlign,
        ),
      ),
    );
  }
}

/// Numbered instructions. Names of buttons between asterisks are bold.
class Steps extends StatelessWidget {
  const Steps(this.steps, {super.key});

  final List<String> steps;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (final (i, step) in steps.indexed)
        Padding(
          padding: const EdgeInsets.only(top: Space.s8),
          child: MergeSemantics(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: Space.s8,
              children: [
                Text('${i + 1}.', style: AppText.body),
                Expanded(child: MarkedText(step)),
              ],
            ),
          ),
        ),
    ],
  );
}
