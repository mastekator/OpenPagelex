import 'package:flutter/widgets.dart';

import '../app_scope.dart';
import '../data/models.dart';
import '../l10n/app_localizations.dart';
import '../study/exercise.dart';
import '../theme/theme.dart';
import '../widgets/app_button.dart';
import '../widgets/app_card.dart';
import '../widgets/app_icon.dart';
import '../widgets/app_page.dart';
import '../widgets/app_page_route.dart';
import '../widgets/nav_bar.dart';
import 'no_voice.dart';
import 'review.dart';

/// Opens the exercises of a lesson over the tabs. [from] is the title of the current screen.
void showExercises(
  BuildContext context, {
  required int lessonId,
  required String from,
}) => Navigator.of(context, rootNavigator: true).push(
  AppPageRoute<void>(
    builder: (_) => ExercisesScreen(lessonId: lessonId, from: from),
  ),
);

String exerciseName(AppLocalizations l10n, Exercise exercise) =>
    switch (exercise) {
      Exercise.spelling => l10n.spelling,
      Exercise.dictation => l10n.dictation,
    };

/// The choice of an exercise. The exercise takes its place, so that closing leads to the lesson.
class ExercisesScreen extends StatelessWidget {
  const ExercisesScreen({
    super.key,
    required this.lessonId,
    required this.from,
  });

  final int lessonId;

  /// Title of the screen that a tap on "back" leads to.
  final String from;

  List<StudyCard> cards(BuildContext context, Exercise exercise) {
    final store = AppScope.of(context).store;
    return exerciseCards(
      exercise,
      store.items(lessonId),
      mainLanguage: store.hintLanguages.first,
    );
  }

  /// Puts [exercise] in place of the current screen.
  void start(BuildContext context, Exercise exercise) =>
      Navigator.pushReplacement<void, void>(
        context,
        AppPageRoute(
          fullscreenDialog: true,
          builder: (_) => ReviewScreen.exercise(exercise, exercises: this),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final AppScopeData(:store, :languages, :hasVoice) = AppScope.of(context);
    final lesson = store.lessons().firstWhere((l) => l.id == lessonId);
    final spelling = cards(context, Exercise.spelling).length;
    final main = languages[store.hintLanguages.first].nameIn(l10n.localeName);

    Widget card(Exercise exercise, String text, {String? off, bool on = true}) {
      final isOn = on && off == null;
      final ink2 = AppTheme.of(context).ink2;
      return AppCard(
        isOff: !isOn,
        onTap: isOn ? () => start(context, exercise) : null,
        child: Row(
          spacing: Space.s12,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(exerciseName(l10n, exercise), style: AppText.headline),
                  Text(off ?? text, style: AppText.sub.copyWith(color: ink2)),
                ],
              ),
            ),
            if (isOn) AppIcon('chevron_right', color: ink2),
          ],
        ),
      );
    }

    return AppPage(
      title: l10n.exercises,
      leading: NavButton.back(from),
      children: [
        Text(
          // The title may be in any language, so its first letter sets the direction.
          '\u2068${lesson.title}\u2069. ${l10n.exercisesText(lesson.itemCount)}',
          style: AppText.sub.copyWith(color: AppTheme.of(context).ink2),
        ),
        const SizedBox(height: Space.s16),
        card(
          Exercise.spelling,
          [
            l10n.spellingText,
            if (spelling < lesson.itemCount)
              l10n.spellingPart(spelling, lesson.itemCount, main),
          ].join('\n'),
          off: spelling == 0 ? l10n.noSpelling(main) : null,
        ),
        const SizedBox(height: Space.s8),
        card(
          Exercise.dictation,
          l10n.dictationText,
          off: hasVoice ?? true
              ? null
              : l10n.noDictation(
                  languages[store.learningLanguage!].nameIn(l10n.localeName),
                ),
          // Not known yet: no reason to show.
          on: hasVoice ?? false,
        ),
        if (hasVoice == false)
          AppButton(
            l10n.howToTurnOnAudio,
            kind: AppButtonKind.quiet,
            onTap: () => Navigator.push<void>(
              context,
              AppPageRoute(builder: (_) => const NoVoiceScreen()),
            ),
          ),
      ],
    );
  }
}
