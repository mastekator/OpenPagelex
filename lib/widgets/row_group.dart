import 'dart:math';

import 'package:flutter/widgets.dart';

import '../theme/theme.dart';
import 'app_icon.dart';
import 'app_switch.dart';
import 'drawn_mark.dart';
import 'measure_text.dart';
import 'pressable.dart';
import 'wait_ring.dart';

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

/// Title of the [RowGroup] below it. Smaller where a word of it would be split.
class GroupTitle extends StatelessWidget {
  const GroupTitle(
    this.text, {
    super.key,
    this.style = AppText.headline,
    this.top = Space.s24,
    this.icon,
  });

  final String text;
  final TextStyle style;

  /// Space above, zero right under the title of the page.
  final double top;

  /// Before the [text].
  final String? icon;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(top: top, bottom: Space.s8),
    child: Semantics(
      header: true,
      child: Row(
        spacing: Space.s8,
        children: [
          if (icon case final icon?)
            AppIcon(icon, color: AppTheme.of(context).ink2),
          Expanded(
            child: LayoutBuilder(
              builder: (context, box) =>
                  FittingText(text, style: style, width: box.maxWidth),
            ),
          ),
        ],
      ),
    ),
  );
}

class AppRow extends StatelessWidget {
  const AppRow(
    this.title, {
    super.key,
    this.subtitle,
    this.subtitleIcon,
    this.value,
    this.icon,
    this.actions = const [],
    this.selected,
    this.toggled,
    this.strong = false,
    this.isAction = false,
    this.isWaiting = false,
    this.onTap,
  });

  final String title;
  final String? subtitle;

  /// See [FittingText.icon].
  final InlineIcon? subtitleIcon;

  /// Current value on the right, at most half of the row; with very large text or when
  /// a word would be split there it moves under the title.
  final String? value;

  /// Moves above the texts with very large text or when it would split a word of them.
  final String? icon;

  /// Buttons [Sizes.touch] wide. They replace the arrow that a tappable row has by default
  /// and move under the texts when [icon] moves above; the arrow is then left out.
  final List<Widget> actions;

  /// For a list of choices: the current one has a check mark, the others have nothing.
  /// The mark moves under the texts when an [icon] would move above them.
  final bool? selected;

  /// For a row with a switch; it moves under the texts in the same cases as [value].
  final bool? toggled;

  /// Bold title, the same as in a row with a [subtitle].
  final bool strong;

  /// Does something right here: the title has the color of a link, and there is no arrow.
  final bool isAction;

  /// The ring of waiting stands in place of [icon].
  final bool isWaiting;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => selected == null
      ? _row(context, null)
      : ChoiceMark(isSelected: selected!, builder: _row);

  Widget _row(BuildContext context, Widget? check) {
    final row = Container(
      constraints: const BoxConstraints(minHeight: Sizes.row),
      padding: const EdgeInsets.symmetric(vertical: Space.s12),
      child: LayoutBuilder(
        builder: (context, box) => _content(context, box.maxWidth, check),
      ),
    );
    return onTap == null
        ? Semantics(container: true, child: row)
        : Pressable(
            onTap: onTap,
            selected: selected,
            toggled: toggled,
            focusLine: const FocusLine.row(),
            child: row,
          );
  }

  Widget _content(BuildContext context, double width, Widget? check) {
    final c = AppTheme.of(context);
    final sub = AppText.sub.copyWith(color: c.ink2);
    final subtitle = this.subtitle;
    final titleStyle =
        (strong || subtitle != null ? AppText.headline : AppText.body).copyWith(
          color: isAction ? c.link : null,
        );
    final value = this.value;
    final icon = isWaiting
        ? WaitRing(
            size: AppIcon.sizeOf(context),
            line: Sizes.ringLineSmall,
            color: c.link,
          )
        : this.icon == null
        ? null
        : AppIcon(this.icon!, color: c.link);
    final toggle = toggled == null ? null : AppSwitch(toggled!);
    final buttons = actions.isEmpty
        ? null
        : Row(mainAxisSize: MainAxisSize.min, children: actions);
    final hasCheck = buttons == null && check != null;
    final hasArrow =
        buttons == null &&
        selected == null &&
        toggle == null &&
        !isAction &&
        onTap != null;

    final isLarge = MediaQuery.textScalerOf(context).scale(1) > 1.6;
    final word = max(
      measureText(context, title, titleStyle).word,
      subtitle == null ? 0.0 : measureText(context, subtitle, sub).word,
    );
    final iconRoom = AppIcon.sizeOf(context) + Space.s12;
    // Room taken from the texts by what gives way to them.
    final sides =
        (icon == null ? 0 : iconRoom) +
        (hasArrow || hasCheck ? iconRoom : 0) +
        (buttons == null ? 0 : actions.length * Sizes.touch + Space.s12);
    final isStacked = sides > 0 && (isLarge || word + sides > width);
    if (!isStacked) width -= sides;
    final valueSize = value == null ? null : measureText(context, value, sub);
    final aside = toggle != null
        ? Sizes.toggle.width
        : valueSize != null
        ? min(valueSize.line, width / 2)
        : null;
    final below =
        aside != null &&
        (isLarge ||
            isStacked ||
            word + Space.s12 + aside > width ||
            (valueSize?.word ?? 0) > width / 2);

    return Row(
      spacing: Space.s12,
      children: [
        if (icon != null && !isStacked) icon,
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (icon != null && isStacked) ...[
                icon,
                const SizedBox(height: Space.s12),
              ],
              FittingText(title, style: titleStyle, width: width),
              if (subtitle != null)
                FittingText(
                  subtitle,
                  icon: subtitleIcon,
                  style: sub,
                  width: width,
                ),
              if (value != null && below)
                FittingText(value, style: sub, width: width),
              if (toggle != null && below) ...[
                const SizedBox(height: Space.s12),
                toggle,
              ],
              if (buttons != null && isStacked) ...[
                const SizedBox(height: Space.s12),
                buttons,
              ],
              if (hasCheck && isStacked) ...[
                const SizedBox(height: Space.s12),
                check,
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
        if (buttons != null && !isStacked) buttons,
        if (hasCheck && !isStacked) check,
        if (hasArrow && !isStacked) AppIcon('chevron_right', color: c.ink2),
      ],
    );
  }
}
