import 'package:flutter/widgets.dart';

import '../app_scope.dart';
import '../data/models.dart';
import '../ink/ink_body.dart';
import '../ink/ink_scene.dart';
import '../l10n/app_localizations.dart';
import '../speech/sounds.dart';
import '../speech/speech.dart';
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

/// A word of a dictation that could not be played.
typedef SkippedWord = ({Item item, SpeechResult reason});

/// What came out of an exercise. Nothing of it is saved.
///
/// Not to be created while building: the blots would move once more.
class ExerciseResultScreen extends StatelessWidget {
  ExerciseResultScreen(
    this.exercise, {
    super.key,
    required this.exercises,
    required this.correct,
    required this.mistakes,
    required this.skipped,
  });

  final Exercise exercise;

  /// Where the exercise was chosen.
  final ExercisesScreen exercises;
  final int correct;
  final List<Item> mistakes;

  /// Not in the score.
  final List<SkippedWord> skipped;

  final _scenes = (blot: InkScene.good(), pink: InkScene.goodAsker());

  int get _total => correct + mistakes.length;
  bool get _isPerfect => correct == _total && skipped.isEmpty;

  /// Null when no word was played.
  Moment? get moment => _total == 0
      ? null
      : _isPerfect
      ? Moment.perfect
      : Moment.result;

  /// [skipped] by the reason.
  Map<SpeechResult, List<Item>> get _groups {
    // The voice of the phone fails first, and only then it turns out that there is none.
    final isVoiceGone = skipped.any(
      (word) => word.reason == SpeechResult.noVoice,
    );
    final groups = <SpeechResult, List<Item>>{};
    for (final (:item, :reason) in skipped) {
      final why = isVoiceGone && reason == SpeechResult.failed
          ? SpeechResult.noVoice
          : reason;
      (groups[why] ??= []).add(item);
    }
    return groups;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return _total == 0 ? _nothingPlayed(context, l10n) : _score(context, l10n);
  }

  Widget _score(BuildContext context, AppLocalizations l10n) {
    return AppPage(
      bar: NavBar(
        title: exerciseName(l10n, exercise),
        showTitle: true,
        readAloud: true,
      ),
      title: _isPerfect ? null : l10n.score(correct, _total),
      bottom: _isPerfect
          ? _Centered(
              EmptyState(
                l10n.allCorrect(_total),
                l10n.readyForClass,
                pose: InkPose.good,
                scenes: _scenes,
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
          for (final (i, MapEntry(key: reason, value: items))
              in _groups.entries.indexed) ...[
            if (i > 0) const SizedBox(height: Space.s16),
            Text(
              l10n.skippedText(items.length, l10n.whyNotHeard(reason.name)),
              style: AppText.sub.copyWith(color: AppTheme.of(context).ink2),
            ),
            const SizedBox(height: Space.s12),
            for (final item in items) _WordCard(item),
          ],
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
        EmptyState(l10n.dictationNeedsVoice, switch (_groups.keys.toList()) {
          [final reason] => l10n.nothingPlayed(
            reason.name,
            l10n.whyNotHeard(reason.name),
          ),
          _ => l10n.nothingPlayedMixed,
        }),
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
