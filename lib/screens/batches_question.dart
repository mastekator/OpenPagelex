import 'package:flutter/widgets.dart';

import '../app_scope.dart';
import '../l10n/app_localizations.dart';
import '../speech/voice_request.dart';
import '../theme/theme.dart';
import '../widgets/app_button.dart';
import '../widgets/contents_list.dart';
import '../widgets/dialogs.dart';
import '../widgets/measure_text.dart';
import '../widgets/try_save.dart';

/// Asks whether a tap on a word in a text may send other words of the lesson with it. Sends
/// nothing. The answer is saved and returned. Null is no answer, so the user has to be asked again.
Future<bool?> askAboutBatches(BuildContext context) => showAppSheet<bool>(
  context,
  title: AppLocalizations.of(context).severalWordsQuestion,
  builder: (_) => const _BatchesQuestion(),
);

/// Its texts repeat section 5 of the design document: change them only together.
class _BatchesQuestion extends StatelessWidget {
  const _BatchesQuestion();

  void _answer(BuildContext context, {required bool isYes}) {
    final speech = AppScope.of(context).speech;
    void close() => Navigator.pop(context, isYes);
    // Without a saved "yes" there is no consent. A "no" is in force even if it is not saved.
    if (trySave(
      context,
      () => speech.setSendsBatches(isYes),
      onClosed: isYes ? null : close,
    )) {
      close();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final AppScopeData(:store, :languages) = AppScope.of(context);
    final learning = languages[store.learningLanguage!];
    return AppSheet(
      title: l10n.severalWordsQuestion,
      children: [
        FittingParagraph(l10n.severalWordsText(voiceBatchSize)),
        const SizedBox(height: Space.s4),
        ContentsList(l10n.sent, included: true, [
          l10n.sentLessonWords(voiceBatchSize),
          l10n.sentLanguage(learning.nameIn(l10n.localeName)),
          l10n.sentInstructionShort,
        ]),
        const SizedBox(height: Space.s4),
        ContentsList(l10n.notSent, included: false, [
          l10n.notSentNotes,
          l10n.notSentTappedText,
          l10n.notSentLessonProgress,
        ]),
        const SizedBox(height: Space.s4),
        FittingParagraph(l10n.severalWordsOnlyTexts),
        // They scroll with the text: nobody agrees before the last line is on the screen.
        const SizedBox(height: Space.s4),
        AppButton(
          l10n.severalWordsYes(voiceBatchSize),
          work: true,
          onTap: () => _answer(context, isYes: true),
        ),
        AppButton(
          l10n.severalWordsNo,
          kind: AppButtonKind.secondary,
          work: true,
          onTap: () => _answer(context, isYes: false),
        ),
      ],
    );
  }
}
