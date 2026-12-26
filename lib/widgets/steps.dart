import 'package:flutter/widgets.dart';

import '../theme/theme.dart';

/// Text where the parts between asterisks are bold. With a [style] they keep its size and color.
class MarkedText extends StatelessWidget {
  const MarkedText(this.text, {super.key, this.style, this.textAlign});

  final String text;
  final TextStyle? style;
  final TextAlign? textAlign;

  @override
  Widget build(BuildContext context) => Text.rich(
    TextSpan(
      children: [
        for (final (i, part) in text.split('*').indexed)
          TextSpan(
            text: part,
            style: i.isEven
                ? null
                : style?.copyWith(fontWeight: AppText.headline.fontWeight) ??
                      AppText.headline,
          ),
      ],
    ),
    style: style ?? AppText.body,
    textAlign: textAlign,
  );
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
