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
    this.trailing,
  });

  final Widget? leading;
  final String title;
  final bool showTitle;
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
              // The large title on the page is the one that is read aloud.
              middle: ExcludeSemantics(
                child: AnimatedOpacity(
                  opacity: showTitle ? 1 : 0,
                  duration: const Duration(milliseconds: 200),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: Space.s8),
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.headline,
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
  const NavButton(this.label, {super.key, required this.onTap})
    : icon = null,
      _back = false;

  /// Shows only [icon]; [label] is read aloud.
  const NavButton.icon(
    String this.icon,
    this.label, {
    super.key,
    required this.onTap,
  }) : _back = false;

  /// Closes the screen. [label] is the title of the previous one.
  const NavButton.back(this.label, {super.key})
    : icon = 'chevron_left',
      onTap = null,
      _back = true;

  final String label;
  final String? icon;
  final VoidCallback? onTap;
  final bool _back;

  @override
  Widget build(BuildContext context) {
    final color = AppTheme.of(context).link;
    final iconOnly = icon != null && !_back;
    return Pressable(
      onTap: _back ? () => Navigator.maybePop(context) : onTap,
      label: iconOnly ? label : null,
      hint: _back ? AppLocalizations.of(context).back : null,
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          minWidth: Sizes.touch,
          minHeight: Sizes.touch,
        ),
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
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
