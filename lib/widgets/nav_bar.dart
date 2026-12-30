import 'dart:math';

import 'package:flutter/widgets.dart';

import '../l10n/app_localizations.dart';
import '../theme/theme.dart';
import 'app_icon.dart';
import 'measure_text.dart';
import 'pressable.dart';
import 'wait_ring.dart';

/// A line [Sizes.navBar] high, so its text grows only up to 1.5 times. A title that is
/// [readAloud] and does not fit between the buttons goes under them. A back button whose label does
/// not fit says only "Back".
class NavBar extends StatelessWidget {
  const NavBar({
    super.key,
    this.leading,
    required this.title,
    required this.showTitle,
    this.readAloud = false,
    this.trailing,
  });

  final NavButton? leading;
  final String title;
  final bool showTitle;

  /// Whether [title] is read aloud. Off when the large title on the page
  /// says the same. When it is on, the bar may get higher than [Sizes.navBar].
  final bool readAloud;
  final NavButton? trailing;

  @override
  Widget build(BuildContext context) => MediaQuery.withClampedTextScaling(
    maxScaleFactor: 1.5,
    child: LayoutBuilder(
      builder: (context, box) {
        final width = box.maxWidth - 2 * Space.s8;
        final limit = box.maxWidth * .4;
        NavButton? fitting(NavButton? button, double room) =>
            button != null && button._back && button.width(context) > room
            ? NavButton.back(AppLocalizations.of(context).back)
            : button;
        double taken(NavButton? button) =>
            min(limit, fitting(button, limit)?.width(context) ?? 0);
        final isBelow =
            readAloud &&
            measureText(context, title, AppText.headline).line + 2 * Space.s8 >
                width - taken(leading) - taken(trailing);
        // Without a title between them the buttons share the whole line.
        final room = !isBelow
            ? limit
            : leading == null || trailing == null
            ? width
            : width / 2;
        Widget? side(NavButton? button) => button == null
            ? null
            : ConstrainedBox(
                constraints: BoxConstraints(maxWidth: room),
                child: fitting(button, room),
              );
        final heading = ExcludeSemantics(
          excluding: !readAloud,
          child: AnimatedOpacity(
            opacity: showTitle ? 1 : 0,
            duration: const Duration(milliseconds: 200),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.s8),
              child: Semantics(
                // Otherwise a panel takes the title over and gets the focus as a whole.
                container: true,
                header: true,
                child: Text(
                  title,
                  maxLines: isBelow ? null : 1,
                  overflow: isBelow ? null : TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: AppText.headline,
                ),
              ),
            ),
          ),
        );
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: Space.s8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                height: Sizes.navBar,
                child: NavigationToolbar(
                  // Counted only when the title overlaps a button, not when it
                  // stops right next to one. So the gap is the title's own padding.
                  middleSpacing: 0,
                  leading: side(leading),
                  middle: isBelow ? null : heading,
                  trailing: side(trailing),
                ),
              ),
              if (isBelow) heading,
            ],
          ),
        );
      },
    ),
  );
}

/// Text or icon button of the navigation line.
class NavButton extends StatelessWidget {
  /// Without [onTap] it is disabled.
  const NavButton(
    this.label, {
    super.key,
    this.strong = false,
    this.wraps = false,
    required this.onTap,
  }) : icon = null,
       color = null,
       isWaiting = false,
       _back = false;

  /// Shows only [icon]; [label] is read aloud.
  const NavButton.icon(
    String this.icon,
    this.label, {
    super.key,
    this.color,
    this.isWaiting = false,
    required this.onTap,
  }) : strong = false,
       wraps = false,
       _back = false;

  /// Closes the screen. [label] is the title of the previous one.
  const NavButton.back(this.label, {super.key})
    : icon = 'chevron_left',
      color = null,
      strong = false,
      wraps = false,
      isWaiting = false,
      onTap = null,
      _back = true;

  final String label;
  final String? icon;

  /// Of the icon, when it is not on a page.
  final Color? color;

  /// Whether a ring runs around the icon.
  final bool isWaiting;

  /// Bold, for the button that saves.
  final bool strong;

  /// Whether a long label goes to the next line instead of being cut. Not for a [NavBar],
  /// which has one line.
  final bool wraps;
  final VoidCallback? onTap;
  final bool _back;

  bool get _iconOnly => icon != null && !_back;

  /// Of the [label], without a color.
  TextStyle get style => AppText.body.copyWith(
    fontWeight: strong ? FontWeight.w700 : FontWeight.w500,
  );

  /// The width it takes when nothing limits it.
  double width(BuildContext context) {
    final text = _iconOnly ? 0.0 : measureText(context, label, style).line;
    final rest = icon == null ? 2 * Space.s8 : AppIcon.sizeOf(context);
    return max(Sizes.touch, text + rest);
  }

  @override
  Widget build(BuildContext context) {
    final c = AppTheme.of(context);
    final color = this.color ?? (onTap == null && !_back ? c.line : c.link);
    final back = AppLocalizations.of(context).back;
    return Pressable(
      onTap: _back ? () => Navigator.maybePop(context) : onTap,
      label: _iconOnly ? label : null,
      // A screen reader would say the same word twice.
      hint: _back && label != back ? back : null,
      child: Container(
        constraints: const BoxConstraints(
          minWidth: Sizes.touch,
          minHeight: Sizes.touch,
        ),
        // On a page the text starts in line with the title; an icon has its own margin.
        padding: icon == null
            ? const EdgeInsets.symmetric(horizontal: Space.s8)
            : null,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (icon case final icon?)
              isWaiting
                  ? WaitRing(
                      color: color,
                      child: Transform.scale(
                        scale: .74,
                        child: AppIcon(icon, color: color),
                      ),
                    )
                  : AppIcon(icon, color: color),
            if (!_iconOnly)
              Flexible(
                child: Text(
                  label,
                  maxLines: wraps ? null : 1,
                  overflow: wraps ? null : TextOverflow.ellipsis,
                  style: style.copyWith(color: color),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
