import 'package:flutter/widgets.dart';

import '../app_scope.dart';
import '../l10n/app_localizations.dart';
import '../speech/speech.dart';
import 'nav_bar.dart';

/// Reads [text] of the learning language aloud. Show it only if [AppScopeData.hasVoice] is true,
/// or [AppScopeData.hasSystemVoice] for a word without an [itemId].
class SpeakButton extends StatelessWidget {
  const SpeakButton(this.text, {super.key, this.itemId, this.color});

  final String text;

  /// See [Speech.speak].
  final int? itemId;

  /// Of the icon on a colored panel.
  final Color? color;

  @override
  Widget build(BuildContext context) => NavButton.icon(
    'say',
    AppLocalizations.of(context).speakWord(text),
    color: color,
    onTap: () =>
        AppScope.of(context).speech
            .speak(text, itemId: itemId, owner: ModalRoute.of(context)),
  );
}
