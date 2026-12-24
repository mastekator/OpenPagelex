import 'package:flutter/cupertino.dart';

import '../app_scope.dart';
import '../data/models.dart';
import '../data/store.dart';
import '../l10n/app_localizations.dart';
import '../theme/theme.dart';
import '../widgets/app_button.dart';
import '../widgets/app_card.dart';
import '../widgets/app_icon.dart';
import '../widgets/app_page.dart';
import '../widgets/nav_bar.dart';
import 'lesson.dart';
import 'lesson_manual.dart';

class LessonsScreen extends StatelessWidget {
  const LessonsScreen({super.key});

  void _open(BuildContext context, int id) => Navigator.push(
    context,
    CupertinoPageRoute<void>(builder: (_) => LessonScreen(id)),
  );

  Future<void> _create(BuildContext context) async {
    // Over the tabs.
    final id = await Navigator.of(context, rootNavigator: true).push(
      CupertinoPageRoute<int>(
        fullscreenDialog: true,
        builder: (_) => const ManualLessonScreen(),
      ),
    );
    if (id != null && context.mounted) _open(context, id);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final store = AppScope.of(context).store;
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final lessons = store.lessons();
        return AppPage(
          title: l10n.lessons,
          trailing: NavButton.icon(
            'plus',
            l10n.newLesson,
            onTap: () => _create(context),
          ),
          children: [
            if (lessons.isEmpty) ...[
              const SizedBox(height: Space.s32),
              Text(
                l10n.noLessons,
                textAlign: TextAlign.center,
                style: AppText.title,
              ),
              const SizedBox(height: Space.s8),
              Text(
                l10n.noLessonsText,
                textAlign: TextAlign.center,
                style: AppText.sub.copyWith(color: AppTheme.of(context).ink2),
              ),
              const SizedBox(height: Space.s24),
              AppButton(l10n.newLesson, onTap: () => _create(context)),
            ],
            for (final lesson in lessons)
              Padding(
                key: ValueKey(lesson.id),
                padding: const EdgeInsets.only(bottom: Space.s8),
                child: _LessonCard(
                  lesson,
                  store: store,
                  onTap: () => _open(context, lesson.id),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// A swipe to the left deletes the lesson, after a question. A screen reader user deletes it
/// from the menu of the lesson.
class _LessonCard extends StatelessWidget {
  const _LessonCard(this.lesson, {required this.store, required this.onTap});

  final Lesson lesson;
  final Store store;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = AppTheme.of(context);
    return Dismissible(
      key: ValueKey(lesson.id),
      direction: DismissDirection.endToStart,
      confirmDismiss: (_) => confirmDeleteLesson(context, lesson),
      onDismissed: (_) => store.deleteLesson(lesson.id),
      background: Container(
        alignment: AlignmentDirectional.centerEnd,
        padding: const EdgeInsets.symmetric(horizontal: Space.s24),
        decoration: BoxDecoration(color: c.bad, borderRadius: Radii.blobbyCard),
        child: AppIcon('bin', color: c.onBad),
      ),
      child: AppCard(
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
      ),
    );
  }
}
