import 'package:flutter/cupertino.dart';

import '../ai/ai_client.dart';
import '../app_scope.dart';
import '../data/draft_photos.dart';
import '../data/models.dart';
import '../l10n/app_localizations.dart';
import '../theme/theme.dart';
import '../widgets/row_group.dart';
import 'ai_request.dart';
import 'check.dart';
import 'lesson_manual.dart';
import 'photos.dart' show openDraft;
import 'word_editor.dart';

/// Sends the photos of a draft to the AI and keeps the words it finds in the draft.
class SendPhotosScreen extends StatelessWidget {
  const SendPhotosScreen(this.draftId, {super.key, this.onSaved});

  final int draftId;

  /// See [openDraft].
  final ValueChanged<int>? onSaved;

  /// The photos stay in the draft.
  Future<void> _enterByHand(BuildContext context) async {
    final store = AppScope.of(context).store;
    final lesson = store
        .drafts()
        .firstWhere((draft) => draft.id == draftId)
        .lesson;
    int? savedTo;
    if (lesson == null) {
      savedTo = await createLessonByHand(context);
    } else {
      await showWordEditor(
        context,
        onSave: (word) {
          store.addItems(lesson.id, [word]);
          savedTo = lesson.id;
        },
      );
    }
    if (savedTo case final id? when context.mounted) {
      Navigator.popUntil(context, (route) => route.isFirst);
      onSaved?.call(id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final AppScopeData(:store, :photos, :languages, :ai) = AppScope.of(context);
    final sent = photos.of(draftId);
    final learning = languages[store.learningLanguage!];
    final hints = [for (final code in store.hintLanguages) languages[code]];
    return AiRequestScreen<WordsAnswer>(
      data: [
        GroupTitle(l10n.photoCount(sent.length)),
        _Thumbnails(sent),
        GroupTitle(l10n.languages),
        Text(
          '${learning.label} → ${hints.map((l) => l.label).join(', ')}',
          style: AppText.body,
        ),
        GroupTitle(l10n.instructions),
        Instruction(
          l10n.wordsTask,
          full: wordsInstruction(learning.englishName, [
            for (final hint in hints) hint.englishName,
          ]),
        ),
      ],
      preview: _Thumbnails(sent),
      waiting: l10n.findingWords(sent.length),
      waitingText: l10n.findingWordsText(sent.length),
      noKeyText: l10n.noKeyText,
      unfitModelText: l10n.unfitModelForPhotos,
      sendLessText: sent.length > 1 ? l10n.sendFewerPhotos : null,
      kept: l10n.photosKept,
      hasNotice: true,
      request: (provider, model, cancel) async {
        final answer = await ai.readWords(
          provider: provider,
          model: model,
          photos: [for (final photo in sent) photo.file.readAsBytesSync()],
          learning: learning.englishName,
          hints: [
            for (final hint in hints) (code: hint.code, name: hint.englishName),
          ],
          cancel: cancel,
        );
        return answer.words.isEmpty ? null : answer;
      },
      save: (answer) => store.saveDraftWords(draftId, answer),
      next: (_) => CheckScreen(draftId, onSaved: onSaved),
      byHand: () => _enterByHand(context),
    );
  }
}

class _Thumbnails extends StatelessWidget {
  const _Thumbnails(this.photos);

  final List<DraftPhoto> photos;

  @override
  // One line, so that the message below it stays above the buttons.
  Widget build(BuildContext context) => FittedBox(
    fit: BoxFit.scaleDown,
    alignment: AlignmentDirectional.centerStart,
    child: Row(
      spacing: Space.s8,
      children: [
        for (final photo in photos)
          Container(
            width: Sizes.thumb,
            height: Sizes.thumb / Sizes.photoTile,
            decoration: BoxDecoration(
              color: AppTheme.of(context).surf,
              borderRadius: BorderRadius.circular(Radii.mark),
              border: Border.all(color: AppTheme.of(context).hair),
            ),
            child: Image(image: photo.thumbnail, excludeFromSemantics: true),
          ),
      ],
    ),
  );
}
