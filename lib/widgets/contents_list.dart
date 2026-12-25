import 'package:flutter/widgets.dart';

import '../theme/theme.dart';
import 'app_icon.dart';

/// What is [included] in something that leaves the app, or what is not.
class ContentsList extends StatelessWidget {
  const ContentsList(
    this.title,
    this.lines, {
    super.key,
    required this.included,
  });

  final String title;

  /// Texts without a style of their own.
  final List<Widget> lines;
  final bool included;

  @override
  Widget build(BuildContext context) {
    final c = AppTheme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: Space.s4,
      children: [
        Semantics(header: true, child: Text(title, style: AppText.headline)),
        for (final line in lines)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: Space.s8,
            children: [
              AppIcon(
                included ? 'ok' : 'close',
                color: included ? c.link : c.ink2,
              ),
              Expanded(
                child: DefaultTextStyle.merge(
                  style: AppText.body.copyWith(color: included ? null : c.ink2),
                  child: line,
                ),
              ),
            ],
          ),
      ],
    );
  }
}
