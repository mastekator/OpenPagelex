import 'package:flutter/widgets.dart';

import '../app_scope.dart';
import '../l10n/app_localizations.dart';
import '../speech/voice_request.dart';
import '../theme/theme.dart';
import '../widgets/app_button.dart';
import '../widgets/app_page.dart';
import '../widgets/app_page_route.dart';
import '../widgets/contents_list.dart';
import '../widgets/measure_text.dart';
import '../widgets/nav_bar.dart';
import '../widgets/note.dart';
import '../widgets/try_save.dart';

/// Asks whether the cloud voice, which is on, may read texts too. Sends nothing. The answer is
/// saved: true is the cloud voice, false is the voice of the phone. Null is no answer, so the user
/// has to be asked again. [back] is the title of this screen.
Future<bool?> askAboutTexts(BuildContext context, {required String back}) =>
    Navigator.push(
      context,
      AppPageRoute<bool>(builder: (_) => _TextsConsentScreen(back: back)),
    );

/// The button of a saved text that reads it aloud, inside a sentence.
InlineIcon readTextIcon(AppLocalizations l10n) =>
    (name: 'say', label: l10n.readTextButton(l10n.readText));

/// Its texts repeat section 5 of the design document: change them only together.
class _TextsConsentScreen extends StatefulWidget {
  const _TextsConsentScreen({required this.back});

  final String back;

  @override
  State<_TextsConsentScreen> createState() => _TextsConsentScreenState();
}

class _TextsConsentScreenState extends State<_TextsConsentScreen> {
  bool _busy = false;
  bool _failed = false;

  Future<void> _turnOn() async {
    final AppScopeData(:keys, :speech) = AppScope.of(context);
    setState(() {
      _busy = true;
      _failed = false;
    });
    try {
      await keys.agreeToTexts(voiceProvider);
      // It is the consent on the phone that counts. There is none if the key has gone.
      await speech.readCloudKey();
    } on Exception {
      // Shown below.
    }
    if (!mounted) return;
    final mayRead = speech.mayReadTexts;
    if (mayRead && trySave(context, () => speech.setReadsTexts(true))) {
      Navigator.pop(context, true);
      return;
    }
    setState(() {
      _busy = false;
      _failed = !mayRead;
    });
  }

  void _usePhone() {
    final speech = AppScope.of(context).speech;
    void close() => Navigator.pop(context, false);
    // The phone reads this time even if it cannot remember that.
    if (trySave(context, () => speech.setReadsTexts(false), onClosed: close)) {
      close();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final AppScopeData(:store, :languages, :hasSystemVoice) = AppScope.of(
      context,
    );
    final learning = languages[store.learningLanguage!];
    return PopScope(
      // The consent is being saved: too late to change one's mind here.
      canPop: !_busy,
      child: AppPage(
        title: l10n.textsVoice,
        work: true,
        leading: NavButton.back(widget.back),
        children: [
          LayoutBuilder(
            builder: (context, box) => FittingText(
              l10n.textsConsent(FittingText.iconMark),
              icon: readTextIcon(l10n),
              style: AppText.body,
              width: box.maxWidth,
            ),
          ),
          const SizedBox(height: Space.s8),
          Text(l10n.textsConsentOnce, style: AppText.body),
          const SizedBox(height: Space.s24),
          ContentsList(l10n.sent, included: true, [
            Text(l10n.sentText),
            Text(l10n.sentSpeakers),
            Text(l10n.sentLanguage(learning.label)),
            Text(l10n.sentInstruction),
          ]),
          const SizedBox(height: Space.s24),
          ContentsList(l10n.notSent, included: false, [
            Text(l10n.notSentTextWords),
            Text(l10n.notSentTitles),
            Text(l10n.notSentProgress),
          ]),
          const SizedBox(height: Space.s16),
          Text(l10n.textSentOnce, style: AppText.body),
          const SizedBox(height: Space.s16),
          Note.warning(l10n.googleVoiceNotice),
          // Not in the footer: nobody agrees before the last line is on the screen.
          const SizedBox(height: Space.s24),
          if (_failed) ...[
            Note.failure(l10n.notTurnedOn, l10n.notTurnedOnText),
            const SizedBox(height: Space.s8),
          ],
          AppButton(l10n.turnOn, work: true, busy: _busy, onTap: _turnOn),
          if (hasSystemVoice ?? true) ...[
            const SizedBox(height: Space.s8),
            AppButton(
              l10n.usePhoneVoice,
              kind: AppButtonKind.secondary,
              work: true,
              onTap: _busy ? null : _usePhone,
            ),
          ] else
            AppButton(
              l10n.cancel,
              kind: AppButtonKind.quiet,
              onTap: _busy ? null : () => Navigator.pop(context),
            ),
        ],
      ),
    );
  }
}
