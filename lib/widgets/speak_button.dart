import 'package:flutter/widgets.dart';

import '../app_scope.dart';
import '../l10n/app_localizations.dart';
import 'nav_bar.dart';

/// Reads [text] of the learning language aloud. Show it only if [AppScopeData.hasVoice] is true.
class SpeakButton extends StatelessWidget {
  const SpeakButton(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => NavButton.icon(
    'say',
    AppLocalizations.of(context).speakWord(text),
    onTap: () =>
        AppScope.of(context).speech.speak(text, owner: ModalRoute.of(context)),
  );
}
