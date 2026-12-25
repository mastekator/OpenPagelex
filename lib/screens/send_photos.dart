import 'package:flutter/cupertino.dart';

import '../ai/ai_client.dart';
import '../app_scope.dart';
import '../data/draft_photos.dart';
import '../data/models.dart';
import '../l10n/app_localizations.dart';
import '../theme/theme.dart';
import '../widgets/app_button.dart';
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
    var isSaved = false;
    if (lesson == null) {
      isSaved = await createLessonByHand(context) != null;
    } else {
      await showWordEditor(
        context,
        onSave: (word) {
          store.addItems(lesson.id, [word]);
          isSaved = true;
        },
      );
    }
    if (isSaved && context.mounted) {
      Navigator.popUntil(context, (route) => route.isFirst);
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
        _Instruction(
          l10n.wordsTask,
          full: wordsInstruction(learning.englishName, [
            for (final hint in hints) hint.englishName,
          ]),
        ),
      ],
      preview: _Thumbnails(sent),
      waiting: l10n.findingWords(sent.length),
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
  Widget build(BuildContext context) => Wrap(
    spacing: Space.s8,
    runSpacing: Space.s8,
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
  );
}

/// The [task] in short and, after a tap, the [full] text that is sent.
class _Instruction extends StatefulWidget {
  const _Instruction(this.task, {required this.full});

  final String task;
  final String full;

  @override
  State<_Instruction> createState() => _InstructionState();
}

class _InstructionState extends State<_Instruction> {
  bool _isOpen = false;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(widget.task, style: AppText.body),
        AppButton(
          _isOpen ? l10n.showLess : l10n.showInFull,
          kind: AppButtonKind.quiet,
          onTap: () => setState(() => _isOpen = !_isOpen),
        ),
        if (_isOpen)
          Text.rich(
            // Always in English, whatever the language of the app is.
            TextSpan(text: widget.full, locale: const Locale('en')),
            textDirection: TextDirection.ltr,
            style: AppText.sub.copyWith(color: AppTheme.of(context).ink2),
          ),
      ],
    );
  }
}
