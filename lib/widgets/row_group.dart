import 'dart:math';

import 'package:flutter/widgets.dart';

import '../theme/theme.dart';
import 'app_icon.dart';
import 'app_switch.dart';
import 'measure_text.dart';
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

  static const _border = 1.5;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: Space.s16),
    decoration: _decoration(AppTheme.of(context)),
    child: child,
  );

  static BoxDecoration _decoration(AppColors c) => BoxDecoration(
    color: c.surf,
    borderRadius: BorderRadius.circular(Radii.work),
    border: Border.all(color: c.edge, width: _border),
  );
}

/// A row lifted out of its [RowSurface] by dragging: a card as wide as the whole surface.
class LiftedRow extends StatelessWidget {
  const LiftedRow({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = AppTheme.of(context);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(
          left: -Space.s16 - RowSurface._border,
          right: -Space.s16 - RowSurface._border,
          child: DecoratedBox(
            decoration: RowSurface._decoration(c)
                .copyWith(boxShadow: [c.shadow]),
          ),
        ),
        child,
        // Hides the hairline above the row and keeps its height; the border runs here.
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: 1,
          child: ColoredBox(color: Color.alphaBlend(c.edge, c.surf)),
        ),
      ],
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
  const GroupTitle(
    this.text, {
    super.key,
    this.style = AppText.headline,
    this.top = Space.s24,
  });

  final String text;
  final TextStyle style;

  /// Space above, zero right under the title of the page.
  final double top;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(top: top, bottom: Space.s8),
    child: Semantics(header: true, child: Text(text, style: style)),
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
    this.toggled,
    this.strong = false,
    this.onTap,
  });

  final String title;
  final String? subtitle;

  /// Current value on the right, at most half of the row; with very large text or when
  /// it would split a word of the title it moves under the title.
  final String? value;
  final String? icon;

  /// Replaces the arrow that a tappable row has by default.
  final Widget? trailing;

  /// For a list of choices: the current one has a check mark, the others have nothing.
  final bool? selected;

  /// For a row with a switch; it moves under the texts in the same cases as [value].
  final bool? toggled;

  /// Bold title, the same as in a row with a [subtitle].
  final bool strong;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = AppTheme.of(context);
    final row = Container(
      constraints: const BoxConstraints(minHeight: Sizes.row),
      padding: const EdgeInsets.symmetric(vertical: Space.s12),
      child: Row(
        spacing: Space.s12,
        children: [
          if (icon case final icon?) AppIcon(icon, color: c.link),
          Expanded(
            child: LayoutBuilder(
              builder: (context, box) => _texts(context, box.maxWidth),
            ),
          ),
          if (trailing case final trailing?)
            trailing
          else if (selected ?? false)
            AppIcon('ok', color: c.link)
          else if (selected == null && toggled == null && onTap != null)
            AppIcon('chevron_right', color: c.ink2),
        ],
      ),
    );
    return onTap == null
        ? Semantics(container: true, child: row)
        : Pressable(
            onTap: onTap,
            selected: selected,
            toggled: toggled,
            child: row,
          );
  }

  Widget _texts(BuildContext context, double width) {
    final sub = AppText.sub.copyWith(color: AppTheme.of(context).ink2);
    final titleStyle = strong || subtitle != null
        ? AppText.headline
        : AppText.body;
    final value = this.value;
    final toggle = toggled == null ? null : AppSwitch(toggled!);
    // Room taken from the title by what stands on the right.
    final aside = toggle != null
        ? Sizes.toggle.width
        : value != null
        ? min(measureText(context, value, sub).line, width / 2)
        : null;
    final below =
        aside != null &&
        (MediaQuery.textScalerOf(context).scale(1) > 1.6 ||
            measureText(context, title, titleStyle).word + Space.s12 + aside >
                width);
    return Row(
      spacing: Space.s12,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: titleStyle),
              if (subtitle case final subtitle?) Text(subtitle, style: sub),
              if (value != null && below) Text(value, style: sub),
              if (toggle != null && below) ...[
                const SizedBox(height: Space.s12),
                toggle,
              ],
            ],
          ),
        ),
        if (value != null && !below)
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: width / 2),
            child: Text(value, textAlign: TextAlign.end, style: sub),
          ),
        if (toggle != null && !below) toggle,
      ],
    );
  }
}
