import 'package:flutter/semantics.dart';
import 'package:flutter/widgets.dart';

import '../l10n/app_localizations.dart';
import '../theme/theme.dart';
import 'app_icon.dart';

/// A swipe to the left deletes, after a question.
class SwipeToDelete extends StatelessWidget {
  const SwipeToDelete({
    required Key super.key,
    required this.radius,
    this.isOneButton = true,
    required this.confirm,
    required this.onDelete,
    required this.child,
  });

  /// The same as of [child].
  final BorderRadius radius;

  /// A screen reader reads [child] as one button with an action to delete. A child with more
  /// controls has to offer another way.
  final bool isOneButton;
  final Future<bool> Function() confirm;
  final VoidCallback onDelete;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = AppTheme.of(context);
    return Dismissible(
      key: key!,
      direction: DismissDirection.endToStart,
      confirmDismiss: (_) => confirm(),
      onDismissed: (_) => onDelete(),
      background: Container(
        alignment: AlignmentDirectional.centerEnd,
        padding: const EdgeInsets.symmetric(horizontal: Space.s24),
        decoration: BoxDecoration(color: c.bad, borderRadius: radius),
        child: AppIcon('bin', color: c.onBad),
      ),
      child: !isOneButton
          ? child
          : MergeSemantics(
              child: Semantics(
                customSemanticsActions: {
                  CustomSemanticsAction(
                    label: AppLocalizations.of(context).delete,
                  ): () async {
                    if (await confirm()) onDelete();
                  },
                },
                child: child,
              ),
            ),
    );
  }
}
