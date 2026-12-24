import 'dart:math';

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

  /// Current value on the right, at most half of the row; with very large text or when
  /// it would split a word of the title it moves under the title.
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
          else if (selected == null && onTap != null)
            AppIcon('chevron_right', color: c.ink2),
        ],
      ),
    );
    return onTap == null
        ? Semantics(container: true, child: row)
        : Pressable(onTap: onTap, selected: selected, child: row);
  }

  Widget _texts(BuildContext context, double width) {
    final sub = AppText.sub.copyWith(color: AppTheme.of(context).ink2);
    final titleStyle = strong || subtitle != null
        ? AppText.headline
        : AppText.body;
    final value = this.value;
    final valueBelow =
        value != null &&
        (MediaQuery.textScalerOf(context).scale(1) > 1.6 ||
            _measure(context, title, titleStyle).word +
                    Space.s12 +
                    min(_measure(context, value, sub).line, width / 2) >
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
              if (value != null && valueBelow) Text(value, style: sub),
            ],
          ),
        ),
        if (value != null && !valueBelow)
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: width / 2),
            child: Text(value, textAlign: TextAlign.end, style: sub),
          ),
      ],
    );
  }

  /// Width of the longest word and of the whole text in one line.
  static ({double word, double line}) _measure(
    BuildContext context,
    String text,
    TextStyle style,
  ) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: DefaultTextStyle.of(context).style.merge(style),
      ),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    final result = (
      word: painter.minIntrinsicWidth,
      line: painter.maxIntrinsicWidth,
    );
    painter.dispose();
    return result;
  }
}
