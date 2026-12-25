import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../app_scope.dart';
import '../l10n/app_localizations.dart';
import '../theme/theme.dart';
import '../widgets/app_button.dart';
import '../widgets/app_page.dart';
import '../widgets/nav_bar.dart';
import '../widgets/note.dart';
import '../widgets/row_group.dart';
import '../widgets/steps.dart';
import 'voice.dart';

/// How to install a voice of the learning language or turn on the cloud one.
class NoVoiceScreen extends StatelessWidget {
  const NoVoiceScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final AppScopeData(
      :store,
      :languages,
      :speech,
      :hasVoice,
      :hasSystemVoice,
    ) = AppScope.of(
      context,
    );
    // As the settings of the phone call it.
    final name = languages[store.learningLanguage!].nameIn(l10n.localeName);
    final isIphone = defaultTargetPlatform == TargetPlatform.iOS;
    // The user may have just come back with a voice or turned the cloud one on.
    final isOn = hasVoice ?? false;
    final notes = [
      if (!isOn) l10n.voiceTurnsOn,
      if (!isIphone) l10n.namesDiffer,
    ];
    return AppPage(
      // The good news is at the top: the page starts there again.
      key: ValueKey(isOn),
      title: l10n.howToTurnOnAudio,
      work: true,
      leading: NavButton.back(l10n.back),
      children: [
        if (isOn)
          Note.good(l10n.audioIsOn)
        else
          Text(
            isIphone ? l10n.noVoiceIphone(name) : l10n.noVoiceAndroid(name),
            style: AppText.body,
          ),
        if (!(hasSystemVoice ?? false)) ...[
          GroupTitle(l10n.installVoice),
          Steps(
            isIphone
                ? [
                    l10n.voiceIphoneStep1,
                    l10n.voiceIphoneStep2,
                    l10n.voiceIphoneStep3(name),
                  ]
                : [
                    l10n.voiceAndroidStep1,
                    l10n.voiceAndroidStep2,
                    l10n.voiceAndroidStep3(name),
                  ],
          ),
          if (notes.isNotEmpty) ...[
            const SizedBox(height: Space.s16),
            Text(
              notes.join(' '),
              style: AppText.sub.copyWith(color: AppTheme.of(context).ink2),
            ),
          ],
          if (!isIphone) ...[
            const SizedBox(height: Space.s16),
            AppButton(
              l10n.openVoiceSettings,
              kind: AppButtonKind.secondary,
              icon: 'out',
              work: true,
              onTap: speech.openSettings,
            ),
          ],
        ],
        if (!isOn) ...[
          GroupTitle(l10n.orTurnOnGemini),
          Text(l10n.orTurnOnGeminiText, style: AppText.body),
          const SizedBox(height: Space.s16),
          AppButton(
            l10n.turnOnGemini,
            kind: AppButtonKind.secondary,
            work: true,
            onTap: () => turnOnCloudVoice(context, back: l10n.back),
          ),
        ],
      ],
    );
  }
}
