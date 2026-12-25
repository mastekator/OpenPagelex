import 'package:flutter/widgets.dart';
import 'package:flutter/semantics.dart';

import '../app_scope.dart';
import '../data/models.dart';
import '../l10n/app_localizations.dart';
import '../theme/theme.dart';
import '../widgets/app_button.dart';
import '../widgets/app_card.dart';
import '../widgets/app_icon.dart';
import '../widgets/app_page.dart';
import '../widgets/app_page_route.dart';
import '../widgets/dialogs.dart';
import '../widgets/empty_state.dart';
import '../widgets/nav_bar.dart';
import '../widgets/row_group.dart';
import 'lesson.dart';
import 'lesson_manual.dart';
import 'photos.dart';

class LessonsScreen extends StatelessWidget {
  const LessonsScreen({super.key});

  void _open(BuildContext context, int id) => Navigator.push(
    context,
    AppPageRoute<void>(builder: (_) => LessonScreen(id)),
  );

  void _create(BuildContext context) => choosePhotoSource(
    context,
    title: AppLocalizations.of(context).newLesson,
    onSource: (source) => startDraft(context, source),
    byHand: () => _openSaved(context, createLessonByHand(context)),
  );

  /// Goes on to the lesson if [screen] closes with one.
  Future<void> _openSaved(BuildContext context, Future<int?> screen) async {
    final id = await screen;
    if (id != null && context.mounted) _open(context, id);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final AppScopeData(:store, :photos) = AppScope.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([store, photos]),
      builder: (context, _) {
        final lessons = store.lessons();
        // An empty one exists only while its first photo is being taken.
        final drafts = [
          for (final draft in store.drafts())
            if (photos.of(draft.id).length case final count
                when draft.isManual || count > 0 || draft.wordCount > 0)
              (draft: draft, photoCount: count),
        ];
        return AppPage(
          title: l10n.lessons,
          trailing: NavButton.icon(
            'plus',
            l10n.newLesson,
            onTap: () => _create(context),
          ),
          children: [
            if (lessons.isEmpty && drafts.isEmpty) ...[
              EmptyState(l10n.noLessons, l10n.noLessonsText),
              AppButton(l10n.newLesson, onTap: () => _create(context)),
            ],
            for (final (:draft, :photoCount) in drafts)
              Padding(
                key: ValueKey(draft.id),
                padding: const EdgeInsets.only(bottom: Space.s12),
                child: _SwipeToDelete(
                  id: draft.id,
                  radius: BorderRadius.circular(Radii.work),
                  confirm: () => confirmDelete(
                    context,
                    title: l10n.deleteDraftQuestion,
                    text: photoCount == 0 && draft.wordCount == 0
                        ? null
                        : [
                            if (photoCount > 0) l10n.deleteDraftText,
                            if (draft.wordCount > 0)
                              draft.isManual
                                  ? l10n.deleteManualWords
                                  : l10n.deleteDraftWords,
                          ].join(' '),
                    action: l10n.delete,
                  ),
                  onDelete: () => store.deleteDraft(draft.id),
                  child: RowGroup(
                    children: [
                      AppRow(
                        switch (draft.lesson) {
                          null
                              when draft.isManual &&
                                  draft.title.trim().isNotEmpty =>
                            draft.title.trim(),
                          null => l10n.draft,
                          final lesson => l10n.draftFor(
                            '\u2068${lesson.title}\u2069',
                          ),
                        },
                        subtitle: switch (draft) {
                          Draft(isManual: true, wordCount: 0) =>
                            l10n.manualDraftEmpty,
                          Draft(isManual: true, :final wordCount) =>
                            l10n.manualDraftWords(wordCount),
                          Draft(wordCount: 0) => l10n.draftPhotos(photoCount),
                          Draft(:final wordCount) => l10n.draftWords(wordCount),
                        },
                        icon: draft.isManual ? 'pen' : 'pic',
                        onTap: () =>
                            _openSaved(context, openDraft(context, draft.id)),
                      ),
                    ],
                  ),
                ),
              ),
            for (final lesson in lessons)
              Padding(
                key: ValueKey(lesson.id),
                padding: const EdgeInsets.only(bottom: Space.s8),
                child: _SwipeToDelete(
                  id: lesson.id,
                  radius: Radii.blobbyCard,
                  confirm: () => confirmDeleteLesson(context, lesson),
                  onDelete: () => store.deleteLesson(lesson.id),
                  child: _LessonCard(
                    lesson,
                    onTap: () => _open(context, lesson.id),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// A swipe to the left deletes, after a question. A screen reader has an action for it.
class _SwipeToDelete extends StatelessWidget {
  const _SwipeToDelete({
    required this.id,
    required this.radius,
    required this.confirm,
    required this.onDelete,
    required this.child,
  });

  final int id;

  /// The same as of [child].
  final BorderRadius radius;
  final Future<bool> Function() confirm;
  final VoidCallback onDelete;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = AppTheme.of(context);
    return Dismissible(
      key: ValueKey(id),
      direction: DismissDirection.endToStart,
      confirmDismiss: (_) => confirm(),
      onDismissed: (_) => onDelete(),
      background: Container(
        alignment: AlignmentDirectional.centerEnd,
        padding: const EdgeInsets.symmetric(horizontal: Space.s24),
        decoration: BoxDecoration(color: c.bad, borderRadius: radius),
        child: AppIcon('bin', color: c.onBad),
      ),
      child: MergeSemantics(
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
  }
}

class _LessonCard extends StatelessWidget {
  const _LessonCard(this.lesson, {required this.onTap});

  final Lesson lesson;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = AppTheme.of(context);
    return AppCard(
      onTap: onTap,
      child: Row(
        spacing: Space.s12,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(lesson.title, style: AppText.headline),
                Text(
                  AppLocalizations.of(context).wordCount(lesson.itemCount),
                  style: AppText.sub.copyWith(color: c.ink2),
                ),
              ],
            ),
          ),
          AppIcon('chevron_right', color: c.ink2),
        ],
      ),
    );
  }
}
