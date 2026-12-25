import 'package:flutter/widgets.dart';

import '../l10n/app_localizations.dart';
import '../theme/theme.dart';
import 'app_icon.dart';
import 'pressable.dart';

/// One line, always [Sizes.navBar] high, so its text grows only up to 1.5 times.
class NavBar extends StatelessWidget {
  const NavBar({
    super.key,
    this.leading,
    required this.title,
    required this.showTitle,
    this.isOnlyTitle = false,
    this.trailing,
  });

  final Widget? leading;
  final String title;
  final bool showTitle;

  /// Whether the page has no large title. Then this one is read aloud.
  final bool isOnlyTitle;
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
              // Otherwise the large title on the page is read aloud.
              middle: ExcludeSemantics(
                excluding: !isOnlyTitle,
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
       _back = false;

  /// Shows only [icon]; [label] is read aloud.
  const NavButton.icon(
    String this.icon,
    this.label, {
    super.key,
    this.color,
    required this.onTap,
  }) : strong = false,
       _back = false;

  /// Closes the screen. [label] is the title of the previous one.
  const NavButton.back(this.label, {super.key})
    : icon = 'chevron_left',
      color = null,
      strong = false,
      onTap = null,
      _back = true;

  final String label;
  final String? icon;

  /// Of the icon, when it is not on a page.
  final Color? color;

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
            if (icon case final icon?) AppIcon(icon, color: color),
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
