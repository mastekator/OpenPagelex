import 'package:flutter/widgets.dart';

import '../theme/theme.dart';
import 'pressable.dart';

/// Card of the study screens.
class AppCard extends StatelessWidget {
  const AppCard({super.key, this.onTap, this.trailing, required this.child});

  final VoidCallback? onTap;

  /// Icon button at the end. A tap on it is not a tap on the card.
  final Widget? trailing;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = AppTheme.of(context);
    final card = Container(
      constraints: const BoxConstraints(minHeight: Sizes.card),
      padding: EdgeInsetsDirectional.fromSTEB(
        Space.s16,
        Space.s12,
        trailing == null ? Space.s16 : Space.s4 + Sizes.touch,
        Space.s12,
      ),
      decoration: BoxDecoration(
        color: c.surf,
        borderRadius: Radii.blobbyCard,
        border: Border.all(color: c.edge, width: 2),
      ),
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        heightFactor: 1,
        child: child,
      ),
    );
    final tappable = onTap == null
        ? card
        : Pressable(onTap: onTap, child: card);
    if (trailing == null) return tappable;
    return Stack(
      children: [
        tappable,
        PositionedDirectional(
          top: 0,
          bottom: 0,
          end: Space.s4,
          child: Center(widthFactor: 1, child: trailing),
        ),
      ],
    );
  }
}
