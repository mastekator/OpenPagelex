import 'package:flutter/widgets.dart';

import '../theme/theme.dart';

/// Text where the parts between asterisks are bold.
class MarkedText extends StatelessWidget {
  const MarkedText(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Text.rich(
    TextSpan(
      children: [
        for (final (i, part) in text.split('*').indexed)
          TextSpan(text: part, style: i.isOdd ? AppText.headline : null),
      ],
    ),
    style: AppText.body,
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
