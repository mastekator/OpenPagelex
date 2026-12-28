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
import '../widgets/empty_state.dart';
import '../widgets/language_text.dart';
import '../widgets/measure_text.dart';
import '../widgets/nav_bar.dart';
import '../widgets/reader_focus.dart';
import '../widgets/row_group.dart';
import '../widgets/speak_button.dart';
import 'exercises.dart';

/// A word of a dictation that could not be played.
typedef SkippedWord = ({Item item, SpeechResult reason});

/// What came out of a round of an exercise and what to do next. The answers are already saved.
///
/// Not to be created while building: the blots would move once more.
class ExerciseResultScreen extends StatelessWidget {
  ExerciseResultScreen(
    this.exercise, {
    super.key,
    required this.lessonId,
    required this.cards,
    required this.correct,
    required this.mistakes,
    required this.skipped,
    required this.isFix,
  });

  final Exercise exercise;

  final int lessonId;

  /// The words that were asked.
  final List<StudyCard> cards;
  final int correct;
  final List<Item> mistakes;

  /// Not in the score.
  final List<SkippedWord> skipped;

  /// Whether [cards] were the mistakes of the round before.
  final bool isFix;

  final _scenes = (blot: InkScene.good(), pink: InkScene.goodAsker());

  /// The score, or the text that stands for it when there are no mistakes.
  final _outcome = GlobalKey();

  int get _total => correct + mistakes.length;
  bool get _isPerfect => correct == _total && skipped.isEmpty;

  /// Null when no word was played.
  Moment? get moment => _total == 0
      ? null
      : _isPerfect && !isFix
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

  /// Moves the focus of a screen reader to the outcome when the screen has opened. Earlier the
  /// system would take the focus back to the beginning of the new screen.
  void focusWhenOpen(ModalRoute<void> route) {
    final opening = route.animation!;
    // For its first frame Flutter lays the screen out unseen, as if it were already open.
    bool isOpen() => opening.isCompleted && !route.offstage;
    if (isOpen()) return moveReaderFocus(_outcome);
    void onStatus(AnimationStatus _) {
      if (!isOpen()) return;
      opening.removeStatusListener(onStatus);
      moveReaderFocus(_outcome);
    }

    opening.addStatusListener(onStatus);
  }

  void _start(
    BuildContext context,
    Exercise exercise,
    List<StudyCard> cards, {
    bool isFix = false,
  }) => startExercise(
    context,
    exercise,
    cards,
    lessonId: lessonId,
    replaces: true,
    isFix: isFix,
  );

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return _total == 0 ? _nothingPlayed(context, l10n) : _score(context, l10n);
  }

  /// What is said about the words that are checked on another day, or that nothing is left to do.
  String? _note(AppLocalizations l10n, ExerciseProgress progress) {
    final waiting = {for (final item in progress.waiting) item.id};
    if (_isPerfect && progress.correct.length == progress.cards.length) {
      return l10n.readyForClass;
    }
    if (progress.portion.isRepeat && waiting.isNotEmpty) {
      return l10n.allForToday(waiting.length);
    }
    // A word with a mistake before midnight and a right answer after it does not wait.
    final fixed = cards.where((card) => waiting.contains(card.item.id)).length;
    if (!isFix || fixed == 0) return null;
    return _isPerfect ? l10n.allFixed(fixed) : l10n.partFixed(fixed);
  }

  /// The main button and the others, which go after the list when the text is large.
  (Widget, Widget?) _buttons(
    BuildContext context,
    AppLocalizations l10n,
    ExerciseProgress progress,
  ) {
    AppButton finish(AppButtonKind kind) => AppButton(
      l10n.finish,
      kind: kind,
      onTap: () => Navigator.maybePop(context),
    );
    final (cards: next, :isRepeat) = progress.portion;
    AppButton more(AppButtonKind kind) => AppButton(
      l10n.moreWords(next.length),
      kind: kind,
      onTap: () => _start(context, exercise, next),
    );

    // The voice has gone away since the answers.
    if (!canStart(context, exercise)) {
      return (finish(AppButtonKind.primary), null);
    }
    if (mistakes.isNotEmpty) {
      final wrong = {for (final item in mistakes) item.id};
      final toFix = [
        for (final card in cards)
          if (wrong.contains(card.item.id)) card,
      ];
      final hasOthers = next.any((card) => !wrong.contains(card.item.id));
      return (
        AppButton(
          l10n.fixWords(toFix.length),
          icon: 'redo',
          onTap: () => _start(context, exercise, toFix, isFix: true),
        ),
        !hasOthers
            ? finish(AppButtonKind.secondary)
            : ButtonPair(
                labels: [l10n.finish, l10n.moreWords(next.length)],
                canStack: true,
                children: [
                  finish(AppButtonKind.secondary),
                  more(AppButtonKind.secondary),
                ],
              ),
      );
    }
    return isRepeat
        ? (
            finish(AppButtonKind.primary),
            AppButton(
              l10n.practiceAgain,
              kind: AppButtonKind.quiet,
              onTap: () => _start(context, exercise, next),
            ),
          )
        : (more(AppButtonKind.primary), finish(AppButtonKind.quiet));
  }

  Widget _score(BuildContext context, AppLocalizations l10n) {
    final sub = AppText.sub.copyWith(color: AppTheme.of(context).ink2);
    final progress = exerciseProgress(context, exercise, lessonId: lessonId);
    final correctInAll = progress.correct.length;
    final total = progress.cards.length;
    final note = _note(l10n, progress);
    final (main, others) = _buttons(context, l10n, progress);
    // At the bottom they would take the room of the mistakes.
    final areOthersAbove = MediaQuery.textScalerOf(context).scale(1) > 1.2;
    final width = MediaQuery.widthOf(context) - 2 * Space.s16;
    final inAll = Semantics(
      container: true,
      child: AppCard(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: Space.s4),
          child: ExerciseBar(
            progress,
            score: correctInAll == total
                ? l10n.allCorrect(total)
                : l10n.scoreSoFar(correctInAll, total),
            width: width - 2 * (Space.s16 + AppCard.border),
          ),
        ),
      ),
    );
    final score = l10n.score(correct, _total);
    return AppPage(
      bar: NavBar(
        title: exerciseName(l10n, exercise),
        showTitle: true,
        readAloud: true,
      ),
      title: _isPerfect ? null : score,
      heading: DisplayTextScale(
        child: Text(score, key: _outcome, style: AppText.largeTitle),
      ),
      bottom: _isPerfect
          ? _Centered(
              Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  EmptyState(
                    key: _outcome,
                    l10n.allCorrect(_total),
                    note,
                    pose: InkPose.good,
                    scenes: _scenes,
                  ),
                  const SizedBox(height: Space.s8),
                  inAll,
                  if (areOthersAbove && others != null) ...[
                    const SizedBox(height: Space.s16),
                    others,
                  ],
                ],
              ),
            )
          : null,
      footer: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          main,
          if (!areOthersAbove && others != null) ...[
            if (mistakes.isNotEmpty) const SizedBox(height: Space.s12),
            others,
          ],
        ],
      ),
      children: [
        if (!_isPerfect) ...[
          if (note != null) ...[
            FittingText(note, style: sub, width: width),
            const SizedBox(height: Space.s16),
          ],
          inAll,
        ],
        if (mistakes.isNotEmpty) ...[
          GroupTitle(l10n.mistakes, style: AppText.card),
          for (final item in mistakes) _WordCard(item),
        ],
        if (skipped.isNotEmpty) ...[
          GroupTitle(l10n.skippedWords(skipped.length), style: AppText.card),
          for (final (i, MapEntry(key: reason, value: items))
              in _groups.entries.indexed) ...[
            if (i > 0) const SizedBox(height: Space.s16),
            FittingText(
              l10n.skippedText(items.length, l10n.whyNotHeard(reason.name)),
              style: sub,
              width: width,
            ),
            const SizedBox(height: Space.s12),
            for (final item in items) _WordCard(item),
          ],
        ],
        if (!_isPerfect && areOthersAbove && others != null) ...[
          const SizedBox(height: Space.s16),
          others,
        ],
      ],
    );
  }

  Widget _nothingPlayed(BuildContext context, AppLocalizations l10n) {
    final spelling = exerciseProgress(
      context,
      Exercise.spelling,
      lessonId: lessonId,
    ).portion.cards;
    return AppPage(
      bar: NavBar(
        leading: NavButton.icon(
          'close',
          l10n.close,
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
            onTap: () => _start(context, exercise, cards, isFix: isFix),
          ),
          if (spelling.isNotEmpty)
            AppButton(
              l10n.toSpelling,
              kind: AppButtonKind.quiet,
              onTap: () => _start(context, Exercise.spelling, spelling),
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
    );
  }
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
