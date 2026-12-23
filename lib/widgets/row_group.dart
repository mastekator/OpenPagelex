import 'package:flutter/widgets.dart';

import '../theme/theme.dart';
import 'app_icon.dart';
import 'pressable.dart';

/// Rows of the work screens on one surface, with hairlines between them.
class RowGroup extends StatelessWidget {
  const RowGroup({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final c = AppTheme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: Space.s16),
      decoration: BoxDecoration(
        color: c.surf,
        borderRadius: BorderRadius.circular(Radii.work),
        border: Border.all(color: c.edge, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, row) in children.indexed) ...[
            if (i > 0) SizedBox(height: 1, child: ColoredBox(color: c.hair)),
            row,
          ],
        ],
      ),
    );
  }
}

class AppRow extends StatelessWidget {
  const AppRow(
    this.title, {
    super.key,
    this.subtitle,
    this.value,
    this.icon,
    this.trailing,
    this.onTap,
  });

  final String title;
  final String? subtitle;

  /// Current value on the right, at most half of the row; with very large text it
  /// moves under the title.
  final String? value;
  final String? icon;

  /// Replaces the arrow that a tappable row has by default.
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = AppTheme.of(context);
    final sub = AppText.sub.copyWith(color: c.ink2);
    final valueBelow = MediaQuery.textScalerOf(context).scale(1) > 1.6;
    final row = Container(
      constraints: const BoxConstraints(minHeight: Sizes.row),
      padding: const EdgeInsets.symmetric(vertical: Space.s12),
      child: LayoutBuilder(
        builder: (context, box) => Row(
          spacing: Space.s12,
          children: [
            if (icon case final icon?) AppIcon(icon, color: c.link),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: subtitle == null ? null : AppText.headline,
                  ),
                  if (subtitle case final subtitle?) Text(subtitle, style: sub),
                  if (value case final value? when valueBelow)
                    Text(value, style: sub),
                ],
              ),
            ),
            if (value case final value? when !valueBelow)
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: box.maxWidth / 2),
                child: Text(value, textAlign: TextAlign.end, style: sub),
              ),
            if (trailing case final trailing?)
              trailing
            else if (onTap != null)
              AppIcon('chevron_right', color: c.ink2),
          ],
        ),
      ),
    );
    return onTap == null
        ? Semantics(container: true, child: row)
        : Pressable(onTap: onTap, child: row);
  }
}
