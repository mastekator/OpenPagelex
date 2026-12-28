import 'package:flutter/widgets.dart';

import '../theme/theme.dart';
import 'app_icon.dart';
import 'measure_text.dart';

/// What is [included] in something that leaves the app, or what is not.
class ContentsList extends StatelessWidget {
  const ContentsList(
    this.title,
    this.lines, {
    super.key,
    required this.included,
    this.example,
  });

  final String title;

  final List<String> lines;
  final bool included;

  /// At the end of the first line.
  final Example? example;

  @override
  Widget build(BuildContext context) {
    final c = AppTheme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: Space.s4,
      children: [
        Semantics(header: true, child: Text(title, style: AppText.headline)),
        for (final (i, line) in lines.indexed)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: Space.s8,
            children: [
              AppIcon(
                included ? 'ok' : 'close',
                color: included ? c.link : c.ink2,
              ),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, box) => FittingText(
                    line,
                    example: i == 0 ? example : null,
                    style: AppText.body.copyWith(
                      color: included ? null : c.ink2,
                    ),
                    width: box.maxWidth,
                  ),
                ),
              ),
            ],
          ),
      ],
    );
  }
}
