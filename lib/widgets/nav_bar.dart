import 'package:flutter/widgets.dart';

import '../l10n/app_localizations.dart';
import '../theme/theme.dart';
import 'app_icon.dart';
import 'pressable.dart';
import 'wait_ring.dart';

/// One line, always [Sizes.navBar] high, so its text grows only up to 1.5 times.
class NavBar extends StatelessWidget {
  const NavBar({
    super.key,
    this.leading,
    required this.title,
    required this.showTitle,
    this.readAloud = false,
    this.trailing,
  });

  final Widget? leading;
  final String title;
  final bool showTitle;

  /// Whether [title] is read aloud. Off when the large title on the page
  /// says the same.
  final bool readAloud;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => MediaQuery.withClampedTextScaling(
    maxScaleFactor: 1.5,
    child: SizedBox(
      height: Sizes.navBar,
      child: LayoutBuilder(
        builder: (context, box) {
          Widget side(Widget child) => ConstrainedBox(
            constraints: BoxConstraints(maxWidth: box.maxWidth * .4),
            child: child,
          );
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.s8),
            child: NavigationToolbar(
              // Counted only when the title overlaps a button, not when it
              // stops right next to one. So the gap is the title's own padding.
              middleSpacing: 0,
              leading: leading == null ? null : side(leading!),
              middle: ExcludeSemantics(
                excluding: !readAloud,
                child: AnimatedOpacity(
                  opacity: showTitle ? 1 : 0,
                  duration: const Duration(milliseconds: 200),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: Space.s8),
                    child: Semantics(
                      header: true,
                      child: Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.headline,
                      ),
                    ),
                  ),
                ),
              ),
              trailing: trailing == null ? null : side(trailing!),
            ),
          );
        },
      ),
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
       _back = false;

  /// Closes the screen. [label] is the title of the previous one.
  const NavButton.back(this.label, {super.key})
    : icon = 'chevron_left',
      color = null,
      strong = false,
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
  final VoidCallback? onTap;
  final bool _back;

  @override
  Widget build(BuildContext context) {
    final c = AppTheme.of(context);
    final color = this.color ?? (onTap == null && !_back ? c.line : c.link);
    final iconOnly = icon != null && !_back;
    return Pressable(
      onTap: _back ? () => Navigator.maybePop(context) : onTap,
      label: iconOnly ? label : null,
      hint: _back ? AppLocalizations.of(context).back : null,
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
            if (!iconOnly)
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.body.copyWith(
                    color: color,
                    fontWeight: strong ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
