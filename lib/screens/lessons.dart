import 'package:flutter/widgets.dart';

import '../app_scope.dart';
import '../data/models.dart';
import '../ink/ink_level.dart';
import '../ink/ink_trail.dart';
import '../l10n/app_localizations.dart';
import '../study/word_level.dart';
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
import '../widgets/swipe_to_delete.dart';
import '../widgets/try_save.dart';
import '../widgets/word_levels.dart';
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
    onSource: (source) =>
        startDraft(context, source, onSaved: (id) => _open(context, id)),
    byHand: () async {
      final id = await createLessonByHand(context);
      if (id != null && context.mounted) _open(context, id);
    },
  );

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final AppScopeData(:store, :photos) = AppScope.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([store, photos]),
      builder: (context, _) {
        final lessons = store.lessons();
        final levels = store.lessonLevels();
        final drafts = [
          for (final draft in store.drafts())
            if (!photos.isEmpty(draft))
              (draft: draft, photoCount: photos.of(draft.id).length),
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
                child: SwipeToDelete(
                  key: ValueKey(draft.id),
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
                  onDelete: () =>
                      trySave(context, () => store.deleteDraft(draft.id)),
                  child: RowGroup(
                    children: [
                      AppRow(
                        switch (draft.lesson) {
                          null when draft.title.trim().isNotEmpty =>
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
                        onTap: () => openDraft(
                          context,
                          draft.id,
                          onSaved: (id) => _open(context, id),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            for (final lesson in lessons)
              Padding(
                key: ValueKey(lesson.id),
                padding: const EdgeInsets.only(bottom: Space.s8),
                child: SwipeToDelete(
                  key: ValueKey(lesson.id),
                  radius: Radii.blobbyCard,
                  confirm: () => confirmDeleteLesson(context, lesson),
                  onDelete: () =>
                      trySave(context, () => store.deleteLesson(lesson.id)),
                  child: _LessonCard(
                    lesson,
                    levels[lesson.id]!,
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

/// How far a lesson is, in words. With the number of its words where the tube alone does not tell.
String _progressLine(
  AppLocalizations l10n,
  Lesson lesson,
  Map<WordLevel, int> levels,
) {
  final total = lesson.itemCount;
  final learned = levels[WordLevel.learned]!;
  final started = total - levels[WordLevel.fresh]!;
  final (progress, showsWords) = switch (total) {
    0 => (l10n.wordCount(0), false),
    _ when started == 0 => (l10n.notStartedYet, true),
    _ when learned == total => (l10n.allWordsLearned, true),
    _ when learned == 0 => (l10n.startedOf(started, total), false),
    _ when started == total => (l10n.learnedOf(learned, total), false),
    _ => (l10n.startedLearnedOf(started, learned, total), false),
  };
  final rest = [
    if (showsWords) l10n.wordCount(total),
    if (lesson.textCount > 0) l10n.textCount(lesson.textCount),
  ].map((count) => count.replaceAll(' ', '\u00a0')).join(', ');
  return rest.isEmpty ? progress : '$progress · $rest';
}

class _LessonCard extends StatelessWidget {
  const _LessonCard(this.lesson, this.levels, {required this.onTap});

  final Lesson lesson;
  final Map<WordLevel, int> levels;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = AppTheme.of(context);
    // In large text the words need the whole width, so first the blot goes, then the arrow.
    final ems = pageEms(context);
    return AppCard(
      onTap: onTap,
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(lesson.title, style: AppText.headline),
                if (lesson.itemCount > 0)
                  Padding(
                    padding: const EdgeInsets.only(top: 7, bottom: 6),
                    child: LessonTrail(levels),
                  ),
                Text(
                  _progressLine(AppLocalizations.of(context), lesson, levels),
                  style: AppText.sub.copyWith(color: c.ink2),
                ),
              ],
            ),
          ),
          if (ems > 14 &&
              lesson.itemCount > 0 &&
              levels[WordLevel.learned] == lesson.itemCount) ...[
            const SizedBox(width: Space.s8),
            const LevelMark(WordLevel.learned, size: Sizes.levelSmall),
          ],
          if (ems > 11) ...[
            const SizedBox(width: Space.s12),
            AppIcon('chevron_right', color: c.ink2),
          ],
        ],
      ),
    );
  }
}
