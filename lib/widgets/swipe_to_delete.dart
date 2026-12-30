import 'package:flutter/semantics.dart';
import 'package:flutter/widgets.dart';

import '../l10n/app_localizations.dart';
import '../theme/theme.dart';
import 'app_icon.dart';

/// A swipe to the left deletes, after a question.
class SwipeToDelete extends StatefulWidget {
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

  /// Returns whether it worked. If not, the row comes back.
  final bool Function() onDelete;
  final Widget child;

  @override
  State<SwipeToDelete> createState() => _SwipeToDeleteState();
}

class _SwipeToDeleteState extends State<SwipeToDelete> {
  /// A row that is swiped away can come back only as a new one.
  int _failures = 0;

  /// The system took the touch, such as for "back" from the edge of an Android screen.
  /// [Dismissible] takes it for the end of a swipe.
  bool _isCanceled = false;

  @override
  Widget build(BuildContext context) {
    final c = AppTheme.of(context);
    final SwipeToDelete(:radius, :isOneButton, :confirm, :onDelete, :child) =
        widget;
    final row = Dismissible(
      key: ValueKey(_failures),
      direction: DismissDirection.endToStart,
      confirmDismiss: (_) async => !_isCanceled && await confirm(),
      // A hidden tab stops the animation of the row, and a closed screen drops it. The user has
      // already agreed, so nothing waits for it.
      resizeDuration: null,
      onDismissed: (_) {
        if (!onDelete()) setState(() => _failures++);
      },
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
    return Listener(
      onPointerDown: (_) => _isCanceled = false,
      onPointerCancel: (_) => _isCanceled = true,
      child: row,
    );
  }
}
