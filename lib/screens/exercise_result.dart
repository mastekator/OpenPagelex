import 'package:flutter/widgets.dart';

import '../app_scope.dart';
import '../data/models.dart';
import '../ink/ink_body.dart';
import '../l10n/app_localizations.dart';
import '../study/exercise.dart';
import '../theme/theme.dart';
import '../widgets/app_button.dart';
import '../widgets/app_card.dart';
import '../widgets/app_page.dart';
import '../widgets/app_page_route.dart';
import '../widgets/empty_state.dart';
import '../widgets/language_text.dart';
import '../widgets/nav_bar.dart';
import '../widgets/row_group.dart';
import '../widgets/speak_button.dart';
import 'exercises.dart';

/// What came out of an exercise. Nothing of it is saved.
class ExerciseResultScreen extends StatelessWidget {
  const ExerciseResultScreen(
    this.exercise, {
    super.key,
    required this.exercises,
    required this.correct,
    required this.mistakes,
    required this.skipped,
    required this.isVoiceGone,
  });

  final Exercise exercise;

  /// Where the exercise was chosen.
  final ExercisesScreen exercises;
  final int correct;
  final List<Item> mistakes;

  /// Words of a dictation that could not be played: they are not in the score.
  final List<Item> skipped;

  /// Whether they were skipped because the phone has no voice.
  final bool isVoiceGone;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final total = correct + mistakes.length;
    return total == 0
        ? _nothingPlayed(context, l10n)
        : _score(context, l10n, total);
  }

  Widget _score(BuildContext context, AppLocalizations l10n, int total) {
    final isPerfect = correct == total && skipped.isEmpty;
    return AppPage(
      bar: NavBar(
        title: exerciseName(l10n, exercise),
        showTitle: true,
        readAloud: true,
      ),
      title: isPerfect ? null : l10n.score(correct, total),
      bottom: isPerfect
          ? _Centered(
              EmptyState(
                l10n.allCorrect(total),
                l10n.readyForClass,
                pose: InkPose.good,
              ),
            )
          : null,
      footer: Column(
        children: [
          AppButton(l10n.finish, onTap: () => Navigator.maybePop(context)),
          AppButton(
            l10n.startOver,
            kind: AppButtonKind.quiet,
            onTap: () => exercises.start(context, exercise),
          ),
        ],
      ),
      children: [
        if (mistakes.isNotEmpty) ...[
          GroupTitle(l10n.mistakes, style: AppText.card, top: 0),
          for (final item in mistakes) _WordCard(item),
        ],
        if (skipped.isNotEmpty) ...[
          GroupTitle(
            l10n.skippedWords(skipped.length),
            style: AppText.card,
            top: mistakes.isEmpty ? 0 : Space.s24,
          ),
          Text(
            isVoiceGone
                ? l10n.skippedNoVoice(skipped.length)
                : l10n.skippedNoAnswer(skipped.length),
            style: AppText.sub.copyWith(color: AppTheme.of(context).ink2),
          ),
          const SizedBox(height: Space.s12),
          for (final item in skipped) _WordCard(item),
        ],
      ],
    );
  }

  Widget _nothingPlayed(
    BuildContext context,
    AppLocalizations l10n,
  ) => PopScope(
    // The cross and the system "back" both lead to the choice of an exercise.
    canPop: false,
    onPopInvokedWithResult: (didPop, _) {
      if (didPop) return;
      Navigator.pushReplacement<void, void>(
        context,
        AppPageRoute(builder: (_) => exercises),
      );
    },
    child: AppPage(
      bar: NavBar(
        leading: NavButton.icon(
          'close',
          l10n.exercises,
          onTap: () => Navigator.maybePop(context),
        ),
        title: exerciseName(l10n, exercise),
        showTitle: true,
        readAloud: true,
      ),
      footer: Column(
        children: [
          AppButton(
            l10n.tryAgain,
            onTap: () => exercises.start(context, exercise),
          ),
          if (exercises.cards(context, Exercise.spelling).isNotEmpty)
            AppButton(
              l10n.toSpelling,
              kind: AppButtonKind.quiet,
              onTap: () => exercises.start(context, Exercise.spelling),
            ),
        ],
      ),
      bottom: _Centered(
        EmptyState(
          l10n.dictationNeedsVoice,
          isVoiceGone ? l10n.nothingPlayedNoVoice : l10n.nothingPlayedNoAnswer,
        ),
      ),
      children: const [],
    ),
  );
}

/// In the middle of a page, between its bar and its buttons.
class _Centered extends StatelessWidget {
  const _Centered(this.child);

  final Widget child;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: EdgeInsets.fromLTRB(
        Space.s16,
        0,
        Space.s16,
        MediaQuery.paddingOf(context).bottom,
      ),
      child: child,
    ),
  );
}

class _WordCard extends StatelessWidget {
  const _WordCard(this.item);

  final Item item;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: Space.s8),
    child: AppCard(
      trailing: AppScope.of(context).hasVoice ?? false
          ? SpeakButton(item.term, itemId: item.id)
          : null,
      child: WordSummary(item, style: AppText.wordM),
    ),
  );
}
