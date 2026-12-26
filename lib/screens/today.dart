import 'dart:math';

import 'package:flutter/widgets.dart';
import 'package:image_picker/image_picker.dart';

import '../app_scope.dart';
import '../data/models.dart';
import '../ink/ink_body.dart';
import '../ink/ink_scene.dart';
import '../ink/ink_stage.dart';
import '../l10n/app_localizations.dart';
import '../speech/sounds.dart';
import '../theme/theme.dart';
import '../widgets/app_button.dart';
import '../widgets/app_card.dart';
import '../widgets/app_icon.dart';
import '../widgets/app_page.dart';
import '../widgets/empty_state.dart';
import '../widgets/row_group.dart';
import 'exercises.dart';
import 'lesson_manual.dart';
import 'photos.dart';
import 'review.dart';
import 'word_editor.dart';

class TodayScreen extends StatefulWidget {
  const TodayScreen({super.key});

  @override
  State<TodayScreen> createState() => _TodayScreenState();
}

/// A movement of each blot.
typedef _Scenes = ({InkScene blot, InkScene pink, InkScene amber});

class _TodayScreenState extends State<TodayScreen> {
  /// `minLeft` of `Store.overview` that is drawn now.
  double _left = 1;

  /// What it was when a review began from here. Not null until the review has gone from sight.
  double? _before;

  /// The last review begun from here: another one may begin while it still closes.
  Future<void>? _session;
  _Scenes? _scenes;

  Future<void> _review({int? lessonId}) async {
    setState(() {
      _before = _left;
      _scenes = null;
    });
    final session = _session = startReview(context, lessonId: lessonId);
    await session;
    if (!mounted || session != _session) return;
    setState(() => _before = null);
    // The user may already be on the way to another screen.
    if (_scenes == null || !_isOnTop) return;
    final AppScopeData(:sounds, :reduceMotion) = AppScope.of(context);
    sounds.play(
      _left == 0 ? Moment.day : Moment.session,
      reduceMotion: reduceMotion,
    );
  }

  /// Neither another tab nor a screen over all tabs hides it.
  bool get _isOnTop =>
      TickerMode.valuesOf(context).enabled &&
      ModalRoute.of(context)!.isCurrent &&
      (ModalRoute.of(Navigator.of(context).context)?.isCurrent ?? true);

  /// The blots of the day with the movement that has to be seen now.
  Widget _pool(double left, int count) {
    _left = left;
    if (InkStage.of(context).takeLaunch() &&
        TickerMode.valuesOf(context).enabled) {
      final width = MediaQuery.widthOf(context);
      final small = _Pool.smallPose(count);
      _scenes = (
        blot: InkScene.launch(
          InkPose.day(
            left,
            numberOutside: !_Pool.isInside(context, left, count),
          ),
          InkPose.dayWidth(left, width),
        ),
        pink: InkScene.launchSmall(small, 0),
        amber: InkScene.launchSmall(small, 1),
      );
    } else if (_before case final before?) {
      final small = _Pool.smallPose(count);
      _scenes = left >= before
          ? null
          : (
              blot: InkScene.drain(
                InkPose.day(
                  left,
                  numberOutside: !_Pool.isInside(context, left, count),
                ),
                before - left,
              ),
              pink: InkScene.drainSmall(small, 0),
              amber: InkScene.drainSmall(small, 1),
            );
    }
    return _Pool(
      left: left,
      count: count,
      scenes: _scenes,
      isHeld: _before != null,
    );
  }

  @override
  Widget build(BuildContext context) {
    // Also rebuilds on a new day.
    final store = AppScope.of(context).store;
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) => AppPage(
        title: AppLocalizations.of(context).today,
        centerTitle: true,
        navBar: false,
        children: _content(context),
      ),
    );
  }

  List<Widget> _content(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final AppScopeData(:store, :photos, :hasVoice, :postponedBecause) =
        AppScope.of(context);
    final lessons = store.lessons();
    if (lessons.isEmpty) {
      InkStage.of(context).takeLaunch();
      return [
        // Only here: with lessons every prepared photo would count the whole day again.
        ListenableBuilder(
          listenable: photos,
          builder: (_, _) {
            final draft = store
                .drafts()
                .where((draft) => !photos.isEmpty(draft))
                .lastOrNull;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (draft == null) ...[
                  EmptyState(l10n.startWithPage, l10n.startWithPageText),
                  AppButton(
                    l10n.photograph,
                    icon: 'cam',
                    onTap: () => startDraft(context, ImageSource.camera),
                  ),
                ] else ...[
                  EmptyState(l10n.draftStarted, l10n.draftStartedText),
                  AppButton(
                    l10n.continueDraft,
                    onTap: () => openDraft(context, draft.id),
                  ),
                ],
                AppButton(
                  l10n.enterByHand,
                  kind: AppButtonKind.quiet,
                  onTap: () => createLessonByHand(context),
                ),
              ],
            );
          },
        ),
      ];
    }
    // Without the voice known the number and the saved share would be wrong.
    if (hasVoice == null) return const [];

    final (:cards, :byLesson, :done, :minLeft, :isFinished) = store.overview(
      canSpeak: hasVoice,
    );
    final sub = AppText.sub.copyWith(color: AppTheme.of(context).ink2);
    if (isFinished) {
      return [
        _pool(minLeft, 0),
        BlotText(
          child: DisplayTextScale(
            child: Text(
              l10n.allDone,
              textAlign: TextAlign.center,
              style: AppText.title,
            ),
          ),
        ),
        const SizedBox(height: Space.s8),
        BlotText(
          child: Text(
            [
              if (done > 0) l10n.reviewedToday(done),
              l10n.tomorrow(store.tomorrow(canSpeak: hasVoice)),
            ].join(' '),
            textAlign: TextAlign.center,
            style: sub,
          ),
        ),
        GroupTitle(l10n.practiceBeforeClass, style: AppText.card),
        for (final lesson in lessons)
          if (lesson.itemCount > 0)
            _LessonCard(
              lesson,
              onTap: () =>
                  showExercises(context, lessonId: lesson.id, from: l10n.today),
            ),
      ];
    }
    if (cards.isEmpty) {
      InkStage.of(context).takeLaunch();
      return [
        EmptyState(l10n.oneMoreWord, l10n.oneMoreWordText),
        AppButton(
          l10n.addWord,
          icon: 'plus',
          onTap: () => showWordEditor(
            context,
            onSave: (word) => store.addItems(lessons.last.id, [word]),
          ),
        ),
      ];
    }

    final newCount = cards
        .where((card) => card.progress.introducedOn == null)
        .length;
    final isOnlyListen = cards.every(
      (card) => card.direction == Direction.listen,
    );
    return [
      _pool(minLeft, cards.length),
      const SizedBox(height: Space.s12),
      BlotObstacle(child: AppButton(l10n.startReview, onTap: _review)),
      for (final text in [
        if (newCount > 0) l10n.newCards(newCount),
        if (postponedBecause case final reason? when isOnlyListen)
          l10n.onlyListenLeft(reason.name),
      ])
        Padding(
          padding: const EdgeInsets.only(top: Space.s8),
          child: Text(text, textAlign: TextAlign.center, style: sub),
        ),
      GroupTitle(l10n.reviewOneLesson, style: AppText.card),
      // No number: lessons share the limit of new cards, so the numbers would not add up.
      for (final lesson in lessons)
        if ((byLesson[lesson.id] ?? 0) > 0)
          _LessonCard(lesson, onTap: () => _review(lessonId: lesson.id)),
    ];
  }
}

class _LessonCard extends StatelessWidget {
  _LessonCard(this.lesson, {required this.onTap})
    : super(key: ValueKey(lesson.id));

  final Lesson lesson;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: Space.s8),
    child: AppCard(
      onTap: onTap,
      child: Row(
        spacing: Space.s12,
        children: [
          Expanded(child: Text(lesson.title, style: AppText.headline)),
          AppIcon('chevron_right', color: AppTheme.of(context).ink2),
        ],
      ),
    ),
  );
}

/// The blots of the day: the big one shows how much is left and holds the number while it is
/// big enough.
class _Pool extends StatelessWidget {
  const _Pool({
    required this.left,
    required this.count,
    required this.scenes,
    required this.isHeld,
  });

  /// `minLeft` of `Store.overview`.
  final double left;

  /// Zero is not shown.
  final int count;
  final _Scenes? scenes;

  /// See [Blot.isHeld].
  final bool isHeld;

  /// Whether the number is inside the big blot.
  static bool isInside(BuildContext context, double left, int count) =>
      count > 0 &&
      left >= .75 &&
      count < 1000 &&
      MediaQuery.textScalerOf(context).scale(1) <= 1.2;

  static InkPose smallPose(int count) =>
      count == 0 ? InkPose.good : InkPose.calm;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.widthOf(context);
    final isInside = _Pool.isInside(context, left, count);
    final blotWidth = InkPose.dayWidth(left, width);
    final small = .68 + .32 * left;
    final pinkWidth = min(Sizes.pink, Sizes.pinkShare * width) * small;
    final pose = smallPose(count);
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: Sizes.pool),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned(
            left: 0,
            top: count == 0 ? 120 : null,
            bottom: count == 0 ? null : 0,
            child: Blot(
              Ink.pink,
              pose: pose,
              width: pinkWidth,
              scene: scenes?.pink,
              isHeld: isHeld,
            ),
          ),
          Positioned(
            right: 0,
            top: Space.s4,
            child: Blot(
              Ink.amber,
              pose: pose,
              width: min(Sizes.amber, Sizes.amberShare * width) * small,
              scene: scenes?.amber,
              isHeld: isHeld,
            ),
          ),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Stack(
                children: [
                  Blot(
                    Ink.blot,
                    pose: InkPose.day(left, numberOutside: !isInside),
                    width: blotWidth,
                    scene: scenes?.blot,
                    isHeld: isHeld,
                  ),
                  if (isInside)
                    // Between the mouth and the bottom edge at any size of the blot.
                    Positioned(
                      left: blotWidth * .16,
                      right: blotWidth * .16,
                      top: blotWidth * .46,
                      bottom: blotWidth * .15,
                      child: _Number(
                        count,
                        style: AppText.num,
                        color: AppTheme.of(context).onBlot,
                        isInside: true,
                      ),
                    ),
                ],
              ),
              if (count > 0 && !isInside) ...[
                const SizedBox(height: Space.s12),
                // Clear of the pink blot with any text size.
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: pinkWidth),
                  child: _Number(count, style: AppText.numOutside),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

/// Never wraps: shrinks to fit its place.
class _Number extends StatelessWidget {
  const _Number(
    this.count, {
    required this.style,
    this.color,
    this.isInside = false,
  });

  final int count;
  final TextStyle style;
  final Color? color;

  /// See [BlotText.isInside].
  final bool isInside;

  @override
  Widget build(BuildContext context) {
    final cards = AppLocalizations.of(context).cardsUnderNumber(count);
    return BlotText(
      isInside: isInside,
      child: Semantics(
        container: true,
        label: '$count $cards',
        excludeSemantics: true,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.bottomCenter,
          child: Column(
            children: [
              Text('$count', style: style.copyWith(color: color)),
              Text(cards, style: AppText.card.copyWith(color: color)),
            ],
          ),
        ),
      ),
    );
  }
}
