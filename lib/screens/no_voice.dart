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

/// How to install a voice of the learning language.
class NoVoiceScreen extends StatelessWidget {
  const NoVoiceScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final AppScopeData(:store, :languages, :speech, :hasVoice) = AppScope.of(
      context,
    );
    final language = languages[store.learningLanguage!];
    final name = language.nameIn(l10n.localeName);
    final isIphone = defaultTargetPlatform == TargetPlatform.iOS;
    return AppPage(
      title: l10n.howToTurnOnAudio,
      work: true,
      leading: NavButton.back(l10n.back),
      children: hasVoice ?? false
          // The user has just come back with a voice.
          ? [Note.good(l10n.audioIsOn)]
          : [
              Text(
                isIphone
                    ? l10n.noVoiceIphone(language.label)
                    : l10n.noVoiceAndroid(language.label),
                style: AppText.body,
              ),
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
              const SizedBox(height: Space.s16),
              Text(
                isIphone
                    ? l10n.voiceTurnsOn
                    : '${l10n.voiceTurnsOn} ${l10n.namesDiffer}',
                style: AppText.sub.copyWith(color: AppTheme.of(context).ink2),
              ),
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
    );
  }
}
