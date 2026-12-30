import 'dart:async';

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
import 'words_to_fix.dart';

/// A question by ear that could not be played.
typedef SkippedCard = ({StudyCard card, SpeechResult reason});

/// What came out of a round of an exercise and what to do next. The answers are already saved.
///
/// Not to be created while building: the blots would move once more.
class ExerciseResultScreen extends StatelessWidget {
  ExerciseResultScreen(
    this.exercise, {
    super.key,
    required this.lessonId,
    required this.cards,
    required this.wrong,
    required List<SkippedCard> skipped,
    required this.isFix,
  }) : _unheard = skipped;

  /// Null for the words to fix: each of them was asked by its own exercise, some by both.
  final Exercise? exercise;

  final int lessonId;

  /// The questions that were asked.
  final List<StudyCard> cards;

  /// Those of them without a right answer.
  final List<StudyCard> wrong;
  final List<SkippedCard> _unheard;

  /// Every word once.
  late final List<Item> mistakes = {
    for (final card in wrong) card.item.id: card.item,
  }.values.toList();

  /// Not in the score. A word with a mistake in its other question is there, not here.
  late final List<SkippedCard> skipped = [
    for (final it in _unheard)
      if (!mistakes.any((item) => item.id == it.card.item.id)) it,
  ];

  /// The words with a right answer to every question.
  late final Set<int> _correct = {for (final card in cards) card.item.id}
    ..removeAll([
      for (final item in mistakes) item.id,
      for (final it in skipped) it.card.item.id,
    ]);

  /// Whether [cards] were the mistakes of the round before.
  final bool isFix;

  final _scenes = (blot: InkScene.good(), pink: InkScene.goodAsker());

  /// The score, or the text that stands for it when there are no mistakes.
  final _outcome = GlobalKey();

  int get _total => _correct.length + mistakes.length;
  bool get _isPerfect => mistakes.isEmpty && skipped.isEmpty;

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
    for (final (:card, :reason) in skipped) {
      final why = isVoiceGone && reason == SpeechResult.failed
          ? SpeechResult.noVoice
          : reason;
      (groups[why] ??= []).add(card.item);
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
    Exercise? exercise,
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
    return _SecondTapGuard(
      _total == 0 ? _nothingPlayed(context, l10n) : _score(context, l10n),
    );
  }

  /// How many of the right words are fixed for good and how many are checked on another day.
  String? _fixNote(AppLocalizations l10n, WordsToFix toFix) {
    final left = {for (final word in toFix.words) word.item.id};
    final fixed = _correct.difference(left).length;
    final waiting = _correct
        .where((id) => toFix.portion.waits[id] == FixWait.anotherDay)
        .length;
    if (left.isEmpty) return l10n.allWordsFixedText;
    if (fixed > 0) {
      return [
        l10n.wordsFixed(fixed),
        if (waiting > 0) l10n.moreLater(waiting),
      ].join(' ');
    }
    if (waiting == 0) return null;
    return _isPerfect
        ? l10n.allFixed(oneOrMany(waiting))
        : l10n.partFixed(oneOrMany(waiting));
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
    return _isPerfect
        ? l10n.allFixed(oneOrMany(fixed))
        : l10n.partFixed(oneOrMany(fixed));
  }

  /// The main button and the others, which go after the list when the text is large. [next] is what
  /// to ask after these questions, about [nextCount] words.
  (Widget, Widget?) _buttons(
    BuildContext context,
    AppLocalizations l10n, {
    required List<StudyCard> next,
    required int nextCount,
    required bool isRepeat,
  }) {
    AppButton finish(AppButtonKind kind) => AppButton(
      l10n.finish,
      kind: kind,
      onTap: () => Navigator.maybePop(context),
    );
    AppButton more(AppButtonKind kind) => AppButton(
      l10n.moreWords(nextCount),
      kind: kind,
      onTap: () => _start(context, exercise, next),
    );

    // The voice may have gone away since the answers.
    final toFix = [
      for (final card in wrong)
        if (canStart(context, exerciseOf(card))) card,
    ];
    if (toFix.isNotEmpty) {
      final ids = {for (final card in toFix) card.item.id};
      final hasOthers = next.any((card) => !ids.contains(card.item.id));
      return (
        AppButton(
          l10n.fixWords(ids.length),
          icon: 'redo',
          onTap: () => _start(context, exercise, toFix, isFix: true),
        ),
        !hasOthers
            ? finish(
                exercise == null
                    ? AppButtonKind.quiet
                    : AppButtonKind.secondary,
              )
            : ButtonPair(
                labels: [l10n.finish, l10n.moreWords(nextCount)],
                canStack: true,
                children: [
                  finish(AppButtonKind.secondary),
                  more(AppButtonKind.secondary),
                ],
              ),
      );
    }
    if (next.isEmpty) return (finish(AppButtonKind.primary), null);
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

  String _name(AppLocalizations l10n) => switch (exercise) {
    final exercise? => exerciseName(l10n, exercise),
    null => l10n.toFix,
  };

  /// Where the whole lesson is in the exercise.
  Widget _inAll(
    BuildContext context,
    AppLocalizations l10n,
    ExerciseProgress progress,
  ) {
    final correct = progress.correct.length;
    final total = progress.cards.length;
    return Semantics(
      container: true,
      child: AppCard(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: Space.s4),
          child: ExerciseBar(
            progress,
            score: correct == total
                ? l10n.allCorrect(total)
                : l10n.scoreSoFar(correct, total),
            width:
                MediaQuery.widthOf(context) -
                2 * (Space.s16 + Space.s16 + AppCard.border),
          ),
        ),
      ),
    );
  }

  Widget _score(BuildContext context, AppLocalizations l10n) {
    final sub = AppText.sub.copyWith(color: AppTheme.of(context).ink2);
    final Widget? inAll;
    final String? note;
    final (Widget, Widget?) buttons;
    var perfect = l10n.allCorrect(_total);
    if (exercise case final exercise?) {
      final progress = exerciseProgress(context, exercise, lessonId: lessonId);
      final (:cards, :isRepeat) = progress.portion;
      inAll = _inAll(context, l10n, progress);
      note = _note(l10n, progress);
      buttons = _buttons(
        context,
        l10n,
        next: canStart(context, exercise) ? cards : const [],
        nextCount: cards.length,
        isRepeat: isRepeat,
      );
    } else {
      final toFix = WordsToFix.of(context, lessonId: lessonId);
      final (:cards, :wordCount, waits: _) = toFix.portion;
      inAll = null;
      note = _fixNote(l10n, toFix);
      if (toFix.words.isEmpty) perfect = l10n.allWordsFixed;
      buttons = _buttons(
        context,
        l10n,
        next: cards,
        nextCount: wordCount,
        isRepeat: false,
      );
    }
    final (main, others) = buttons;
    // At the bottom they would take the room of the mistakes.
    final areOthersAbove = MediaQuery.textScalerOf(context).scale(1) > 1.2;
    final width = MediaQuery.widthOf(context) - 2 * Space.s16;
    final score = l10n.score(_correct.length, _total);
    return AppPage(
      bar: NavBar(title: _name(l10n), showTitle: true, readAloud: true),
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
                    perfect,
                    note,
                    pose: InkPose.good,
                    scenes: _scenes,
                  ),
                  if (inAll != null) ...[
                    const SizedBox(height: Space.s8),
                    inAll,
                  ],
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
          ?inAll,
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
              (exercise == null ? l10n.skippedToFix : l10n.skippedText)(
                oneOrMany(items.length),
                l10n.whyNotHeard(reason.name),
              ),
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
    final spelling = exercise == null
        ? const <StudyCard>[]
        : exerciseProgress(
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
        title: _name(l10n),
        showTitle: true,
        readAloud: true,
      ),
      footer: Column(
        children: [
          AppButton(
            l10n.tryAgain,
            onTap: () => _start(context, exercise, [
              for (final it in skipped) it.card,
            ], isFix: isFix),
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
        EmptyState(
          exercise == null ? l10n.byEarNeedsVoice : l10n.dictationNeedsVoice,
          switch (_groups.keys.toList()) {
            [final reason] => l10n.nothingPlayed(
              reason.name,
              l10n.whyNotHeard(reason.name),
            ),
            _ => l10n.nothingPlayedMixed,
          },
        ),
      ),
      children: const [],
    );
  }
}

/// Takes no touches at first: a second tap on the button of the last question must not press what
/// has come to its place.
class _SecondTapGuard extends StatefulWidget {
  const _SecondTapGuard(this.child);

  final Widget child;

  @override
  State<_SecondTapGuard> createState() => _SecondTapGuardState();
}

class _SecondTapGuardState extends State<_SecondTapGuard> {
  bool _isNew = true;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    // Not from now: the first frame is slow, and until then the old button is on the screen.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _timer = Timer(Motion.secondTap, () => setState(() => _isNew = false));
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      AbsorbPointer(absorbing: _isNew, child: widget.child);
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
