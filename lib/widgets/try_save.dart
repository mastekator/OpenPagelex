import 'package:flutter/widgets.dart';

import '../data/disk_full.dart';
import '../l10n/app_localizations.dart';
import 'app_button.dart';
import 'dialogs.dart';

/// Runs [save], which changes the `Store`, and returns whether it worked. If not, tells the user
/// why, unless [tell] is false; [onClosed] is called when that message is closed.
bool trySave(
  BuildContext context,
  VoidCallback save, {
  bool tell = true,
  VoidCallback? onClosed,
}) {
  try {
    save();
    return true;
  } on Exception catch (error, stack) {
    final isFull = isDiskFullFor('a change of the user', error, stack);
    if (tell) _tell(context, isFull: isFull, onClosed: onClosed);
    return false;
  }
}

Future<void> _tell(
  BuildContext context, {
  required bool isFull,
  VoidCallback? onClosed,
}) async {
  final l10n = AppLocalizations.of(context);
  await showAppAlert<void>(
    context,
    title: isFull ? l10n.noSpace : l10n.changeNotSaved,
    text: isFull ? l10n.noSpaceText : l10n.changeNotSavedText,
    buttons: (context) => [
      AppButton(
        l10n.ok,
        kind: AppButtonKind.quiet,
        onTap: () => Navigator.pop(context),
      ),
    ],
  );
  if (context.mounted) onClosed?.call();
}
