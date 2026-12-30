import 'package:flutter/widgets.dart';

import '../app_scope.dart';
import '../l10n/app_localizations.dart';
import '../theme/theme.dart';
import 'app_icon.dart';
import 'pressable.dart';

/// Leads back to the line of a dialogue that sounds. The arrow shows where it is.
class LineButton extends StatelessWidget {
  const LineButton({super.key, required this.isUp, required this.onTap});

  final bool isUp;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = AppTheme.of(context);
    final isNarrow = MediaQuery.widthOf(context) < Sizes.narrow;
    final largest = isNarrow ? Sizes.lineTextSmall : Sizes.lineText;
    return Pressable(
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: Sizes.touch),
        padding: EdgeInsetsDirectional.fromSTEB(
          isNarrow ? Space.s12 : Space.s16,
          Space.s8,
          isNarrow ? Space.s16 : Space.s20,
          Space.s8,
        ),
        decoration: BoxDecoration(
          color: c.link,
          borderRadius: Radii.lineButton,
          boxShadow: [c.shadow],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: Space.s8,
          children: [
            AnimatedRotation(
              turns: isUp ? 0 : .5,
              duration: AppScope.of(context).reduceMotion
                  ? Duration.zero
                  : Motion.comes,
              curve: Curves.easeOutCubic,
              child: AppIcon('arrow', color: c.onLink, size: Sizes.lineArrow),
            ),
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  AppLocalizations.of(context).toCurrentLine,
                  textScaler: MediaQuery.textScalerOf(
                    context,
                  ).clamp(maxScaleFactor: largest / AppText.headline.fontSize!),
                  style: AppText.headline.copyWith(color: c.onLink),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
