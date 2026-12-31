import 'dart:math';

import 'package:flutter/widgets.dart';

import '../app_scope.dart';
import '../data/models.dart';
import '../l10n/app_localizations.dart';
import '../study/exercise.dart';
import '../study/schedule.dart';
import '../theme/theme.dart';
import '../widgets/app_button.dart';
import '../widgets/app_card.dart';
import '../widgets/app_icon.dart';
import '../widgets/app_page.dart';
import '../widgets/app_page_route.dart';
import '../widgets/ink_bars.dart';
import '../widgets/measure_text.dart';
import '../widgets/nav_bar.dart';
import '../widgets/pressable.dart';
import '../widgets/store_builder.dart';
import 'exercise_words.dart';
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

/// Asks [cards] over the tabs, or in place of the current screen if it [replaces] it. Without an
/// [exercise] these are words to fix, each asked by its own one. [isFix] when they are the mistakes
/// of the round before.
void startExercise(
  BuildContext context,
  Exercise? exercise,
  List<StudyCard> cards, {
  required int lessonId,
  bool replaces = false,
  bool isFix = false,
}) {
  final route = AppPageRoute<void>(
    fullscreenDialog: true,
    builder: (_) => ReviewScreen.exercise(
      exercise,
      lessonId: lessonId,
      cards: cards,
      isFix: isFix,
    ),
  );
  final navigator = Navigator.of(context, rootNavigator: true);
  replaces
      ? navigator.pushReplacement<void, void>(route)
      : navigator.push(route);
}

ExerciseProgress exerciseProgress(
  BuildContext context,
  Exercise exercise, {
  required int lessonId,
}) {
  final AppScopeData(:store, :now) = AppScope.of(context);
  return ExerciseProgress(
    exerciseCards(
      exercise,
      store.items(lessonId),
      mainLanguage: store.hintLanguages.first,
    ),
    store.exerciseAnswers(lessonId, exercise),
    today: dayNumber(now()),
  );
}

/// For a text that only tells one word from several: by the Russian rules 21 is like 1.
int oneOrMany(int count) => min(count, 2);

String exerciseName(AppLocalizations l10n, Exercise exercise) =>
    switch (exercise) {
      Exercise.spelling => l10n.spelling,
      Exercise.dictation => l10n.dictation,
    };

/// "34 of 120 correct".
String exerciseScore(AppLocalizations l10n, ExerciseProgress progress) {
  final correct = progress.correct.length;
  final total = progress.cards.length;
  return correct == total ? l10n.allCorrect(total) : l10n.score(correct, total);
}

/// How much of an exercise is done: a bar, the [score] and how many words need work.
class ExerciseBar extends StatelessWidget {
  const ExerciseBar(
    this.progress, {
    super.key,
    required this.score,
    required this.width,
  });

  final ExerciseProgress progress;
  final String score;

  /// Has to be given, see [FittingText].
  final double width;

  @override
  Widget build(BuildContext context) {
    final c = AppTheme.of(context);
    final needWork = progress.toFix.length + progress.waiting.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Space.s8,
      children: [
        FillBar(
          done: progress.correct.length,
          of: progress.cards.length,
          startsWithDrop: false,
          track: c.trackCard,
        ),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: Space.s12,
          runSpacing: 2,
          children: [
            Text(
              score,
              style: AppText.sub.copyWith(fontWeight: FontWeight.w700),
            ),
            if (needWork > 0)
              Row(
                mainAxisSize: MainAxisSize.min,
                spacing: Space.s4,
                children: [
                  AppIcon('redo', color: c.ink),
                  Flexible(
                    child: FittingText(
                      AppLocalizations.of(context).toFixCount(needWork),
                      style: AppText.sub.copyWith(fontWeight: FontWeight.w600),
                      width: width - AppIcon.sizeOf(context) - Space.s4,
                    ),
                  ),
                ],
              ),
          ],
        ),
      ],
    );
  }
}

/// Why the exercise has no words to ask at all. Null when it has.
String? whyNoWords(
  BuildContext context,
  Exercise exercise,
  ExerciseProgress progress, {
  required int lessonId,
}) {
  if (progress.cards.isNotEmpty) return null;
  final l10n = AppLocalizations.of(context);
  final AppScopeData(:store, :languages) = AppScope.of(context);
  return exercise == Exercise.dictation || store.items(lessonId).isEmpty
      ? l10n.emptyLesson
      : l10n.noSpelling(
          languages[store.hintLanguages.first].nameIn(l10n.localeName),
        );
}

/// Why the exercise cannot be started for now. Null when it can, or while that is not known.
String? whyNoVoice(BuildContext context, Exercise exercise) {
  final AppScopeData(:store, :languages, :hasVoice) = AppScope.of(context);
  if (exercise != Exercise.dictation || hasVoice != false) return null;
  final l10n = AppLocalizations.of(context);
  return l10n.noDictation(
    languages[store.learningLanguage!].nameIn(l10n.localeName),
  );
}

bool canStart(BuildContext context, Exercise exercise) =>
    exercise != Exercise.dictation || (AppScope.of(context).hasVoice ?? false);

/// The choice of an exercise, with what is done in each of them.
class ExercisesScreen extends StatelessWidget {
  const ExercisesScreen({
    super.key,
    required this.lessonId,
    required this.from,
  });

  final int lessonId;

  /// Title of the screen that a tap on "back" leads to.
  final String from;

  @override
  Widget build(BuildContext context) => StoreBuilder((context) {
    final l10n = AppLocalizations.of(context);
    final AppScopeData(:store, :hasVoice) = AppScope.of(context);
    final lesson = store.lessons().firstWhere((l) => l.id == lessonId);
    final [spelling, dictation] = [
      for (final exercise in [Exercise.spelling, Exercise.dictation])
        exerciseProgress(context, exercise, lessonId: lessonId),
    ];
    final asksSpelling =
        spelling.cards.isNotEmpty && !spelling.portion.isRepeat;
    return AppPage(
      title: l10n.exercises,
      leading: NavButton.back(from),
      children: [
        Text(
          // The title may be in any language, so its first letter sets the direction.
          '\u2068${lesson.title}\u2069. ${l10n.exercisesText}',
          style: AppText.sub.copyWith(color: AppTheme.of(context).ink2),
        ),
        const SizedBox(height: Space.s16),
        _ExerciseCard(
          Exercise.spelling,
          spelling,
          lessonId: lessonId,
          text: l10n.spellingText,
        ),
        const SizedBox(height: Space.s12),
        _ExerciseCard(
          Exercise.dictation,
          dictation,
          lessonId: lessonId,
          text: l10n.dictationText,
          isMain: !asksSpelling,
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
  });
}

/// How much of an exercise is done and the buttons that start it. A tap above them opens its words.
class _ExerciseCard extends StatelessWidget {
  const _ExerciseCard(
    this.exercise,
    this.progress, {
    required this.lessonId,
    required this.text,
    this.isMain = true,
  });

  final Exercise exercise;
  final ExerciseProgress progress;
  final int lessonId;

  /// What to do in it.
  final String text;

  /// Whether its button may be the main one of the screen.
  final bool isMain;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final c = AppTheme.of(context);
    final sub = AppText.sub.copyWith(color: c.ink2);
    final name = exerciseName(l10n, exercise);
    if (whyNoWords(context, exercise, progress, lessonId: lessonId)
        case final reason?) {
      return AppCard(
        isOff: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(name, style: AppText.headline),
            Text(reason, style: sub),
          ],
        ),
      );
    }
    final reason = whyNoVoice(context, exercise);
    final needWork = progress.toFix.length + progress.waiting.length;
    final (:cards, :isRepeat) = progress.portion;
    final total = progress.cards.length;
    final hasRest = cards.length < total;
    final note =
        reason ??
        (isRepeat
            ? [
                if (needWork > 0) l10n.allForToday(needWork),
                if (hasRest) l10n.oldestFirst(cards.length),
              ].join(' ')
            : '');

    VoidCallback? start(List<StudyCard> cards) => canStart(context, exercise)
        ? () => startExercise(context, exercise, cards, lessonId: lessonId)
        : null;
    final portionLabel = isRepeat
        ? l10n.practiceAgain
        : l10n.practiceWords(cards.length);
    final portion = AppButton(
      portionLabel,
      kind: isMain && !isRepeat
          ? AppButtonKind.primary
          : AppButtonKind.secondary,
      onTap: start(cards),
    );
    return Container(
      padding: const EdgeInsets.all(Space.s16),
      decoration: BoxDecoration(
        color: c.surf,
        borderRadius: Radii.blobbyCard,
        border: Border.all(color: c.edge, width: 2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: Space.s12,
        children: [
          Pressable(
            onTap: () => Navigator.push<void>(
              context,
              AppPageRoute(
                builder: (_) =>
                    ExerciseWordsScreen(exercise, lessonId: lessonId),
              ),
            ),
            focusLine: const FocusLine.tightRow(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: Space.s8,
              children: [
                Row(
                  spacing: Space.s12,
                  children: [
                    Expanded(
                      child: LayoutBuilder(
                        builder: (context, box) => Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            FittingText(
                              name,
                              style: AppText.title,
                              width: box.maxWidth,
                            ),
                            FittingText(text, style: sub, width: box.maxWidth),
                          ],
                        ),
                      ),
                    ),
                    AppIcon('chevron_right', color: c.ink2),
                  ],
                ),
                LayoutBuilder(
                  builder: (context, box) => ExerciseBar(
                    progress,
                    score: exerciseScore(l10n, progress),
                    width: box.maxWidth,
                  ),
                ),
              ],
            ),
          ),
          if (note.isNotEmpty)
            LayoutBuilder(
              builder: (context, box) =>
                  FittingText(note, style: sub, width: box.maxWidth),
            ),
          if (reason == null)
            if (hasRest)
              ButtonPair(
                labels: [portionLabel, l10n.allWords(total)],
                shares: const [2, 1],
                canStack: true,
                children: [
                  portion,
                  AppButton(
                    l10n.allWords(total),
                    semanticsLabel: l10n.allAtOnce(total),
                    kind: AppButtonKind.secondary,
                    onTap: start(progress.cards),
                  ),
                ],
              )
            else
              portion,
        ],
      ),
    );
  }
}
