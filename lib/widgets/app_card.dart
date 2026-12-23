import 'package:flutter/widgets.dart';

import '../theme/theme.dart';
import 'pressable.dart';

/// Card of the study screens.
class AppCard extends StatelessWidget {
  const AppCard({super.key, this.onTap, required this.child});

  final VoidCallback? onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = AppTheme.of(context);
    final card = Container(
      constraints: const BoxConstraints(minHeight: Sizes.card),
      padding: const EdgeInsets.symmetric(
        horizontal: Space.s16,
        vertical: Space.s12,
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
    return onTap == null ? card : Pressable(onTap: onTap, child: card);
  }
}
