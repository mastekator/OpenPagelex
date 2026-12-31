import 'package:flutter/widgets.dart';

import '../theme/theme.dart';
import 'pressable.dart';

/// Card of the study screens.
class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    this.isOff = false,
    this.hasRows = false,
    this.onTap,
    this.trailing,
    required this.child,
  });

  /// Looks and is read as a disabled button, unlike a card that is only text.
  final bool isOff;

  /// [child] is rows with their own padding, as wide as the card and cut by its corners.
  final bool hasRows;

  final VoidCallback? onTap;

  /// Icon button at the end. A tap on it is not a tap on the card.
  final Widget? trailing;
  final Widget child;

  static const border = 2.0;

  @override
  Widget build(BuildContext context) {
    final c = AppTheme.of(context);
    final card = Container(
      // The last row that goes away takes the height with it.
      constraints: hasRows ? null : const BoxConstraints(minHeight: Sizes.card),
      padding: hasRows
          ? null
          : EdgeInsetsDirectional.fromSTEB(
              Space.s16,
              Space.s12,
              trailing == null ? Space.s16 : Space.s4 + Sizes.touch,
              Space.s12,
            ),
      decoration: BoxDecoration(
        color: isOff ? null : c.surf,
        borderRadius: Radii.blobbyCard,
        border: Border.all(color: isOff ? c.line : c.edge, width: border),
      ),
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        heightFactor: 1,
        child: !hasRows
            ? child
            : ClipRRect(
                borderRadius: Radii.blobbyCard - BorderRadius.circular(border),
                child: child,
              ),
      ),
    );
    final tappable = onTap == null && !isOff
        ? card
        : Pressable(
            onTap: onTap,
            focusLine: FocusLine.around(Radii.blobbyCard),
            child: card,
          );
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
