import 'package:flutter/widgets.dart';

import '../theme/theme.dart';
import 'app_icon.dart';
import 'pressable.dart';

/// Rows of the work screens on one surface, with hairlines between them.
class RowGroup extends StatelessWidget {
  const RowGroup({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => RowSurface(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, row) in children.indexed) ...[
          if (i > 0) const Hairline(),
          row,
        ],
      ],
    ),
  );
}

class RowSurface extends StatelessWidget {
  const RowSurface({super.key, required this.child});

  final Widget child;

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
      child: child,
    );
  }
}

class Hairline extends StatelessWidget {
  const Hairline({super.key});

  @override
  Widget build(BuildContext context) =>
      SizedBox(height: 1, child: ColoredBox(color: AppTheme.of(context).hair));
}

/// Title of the [RowGroup] below it.
class GroupTitle extends StatelessWidget {
  const GroupTitle(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: Space.s24, bottom: Space.s8),
    child: Semantics(header: true, child: Text(text, style: AppText.headline)),
  );
}

class AppRow extends StatelessWidget {
  const AppRow(
    this.title, {
    super.key,
    this.subtitle,
    this.value,
    this.icon,
    this.trailing,
    this.selected,
    this.strong = false,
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

  /// For a list of choices: the current one has a check mark, the others have nothing.
  final bool? selected;

  /// Bold title, the same as in a row with a [subtitle].
  final bool strong;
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
                    style: strong || subtitle != null ? AppText.headline : null,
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
            else if (selected ?? false)
              AppIcon('ok', color: c.link)
            else if (selected == null && onTap != null)
              AppIcon('chevron_right', color: c.ink2),
          ],
        ),
      ),
    );
    return onTap == null
        ? Semantics(container: true, child: row)
        : Pressable(onTap: onTap, selected: selected, child: row);
  }
}
