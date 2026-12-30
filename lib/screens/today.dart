import 'dart:math';

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../app_scope.dart';
import '../data/models.dart';
import '../ink/ink_body.dart';
import '../ink/ink_level.dart';
import '../ink/ink_scene.dart';
import '../ink/ink_stage.dart';
import '../l10n/app_localizations.dart';
import '../speech/sounds.dart';
import '../study/word_level.dart';
import '../theme/theme.dart';
import '../widgets/app_button.dart';
import '../widgets/app_card.dart';
import '../widgets/app_icon.dart';
import '../widgets/app_page.dart';
import '../widgets/app_page_route.dart';
import '../widgets/empty_state.dart';
import '../widgets/reader_focus.dart';
import '../widgets/row_group.dart';
import '../widgets/store_builder.dart';
import '../widgets/try_save.dart';
import 'exercises.dart';
import 'lesson.dart';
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

class _TodayScreenState extends State<TodayScreen>
    with SingleTickerProviderStateMixin {
  /// `minLeft` of `Store.overview` that is drawn now.
  double _left = 1;

  /// What it was when a review began from here. Not null until the review has gone from sight.
  double? _before;

  /// The last review begun from here: another one may begin while it still closes.
  Future<void>? _session;
  _Scenes? _scenes;

  final _more = GlobalKey(), _number = GlobalKey(), _listTitle = GlobalKey();

  /// Runs once more cards are taken. Nothing moves at its end.
  late final _taken = AnimationController(
    vsync: this,
    duration: Motion.comes * 2,
    value: 1,
  );
  late final _newCardsCome = CurvedAnimation(
    parent: _taken,
    curve: const Interval(.5, 1),
  );
  _ListWay? _listWay;

  @override
  void dispose() {
    _newCardsCome.dispose();
    _taken.dispose();
    super.dispose();
  }

  /// Takes a set of [count] new cards on a finished day.
  void _takeMore(int count) {
    final AppScopeData(:store, :hasVoice, :reduceMotion) = AppScope.of(context);
    final source = centerOnPage(_more.currentContext!, ModalRoute.of(context));
    var isTaken = false;
    final isSaved = trySave(
      context,
      () => isTaken = store.takeMoreCards(canSpeak: hasVoice!),
    );
    // Not taken after a second quick press or on a new day: the page shows what there is.
    if (!isSaved || !isTaken) return;
    final scroll = PrimaryScrollController.of(context);
    final title = _listTitle.currentContext?.findRenderObject() as RenderBox?;
    final pose = InkPose.day(
      1,
      numberOutside: !_Pool.isInside(context, 1, count),
    );
    final small = _Pool.smallPose(count);
    setState(() {
      _scenes = (
        blot: InkScene.fill(
          pose,
          InkPose.dayWidth(0, 1) / InkPose.dayWidth(1, 1),
          source,
          onFirst: () => _play(Moment.moreCards),
        ),
        pink: InkScene.fillSmall(small, 0),
        amber: InkScene.fillSmall(small, 1),
      );
      _listWay = title == null || scroll.offset > 0 || reduceMotion
          ? null
          : _ListWay(title.localToGlobal(Offset.zero).dy, _taken);
    });
    if (reduceMotion) {
      // No drop will come.
      _play(Moment.moreCards);
    } else {
      _taken.forward(from: 0);
    }
    // With a large text the button is far below the blot.
    scroll.jumpTo(0);
    moveReaderFocus(_number);
  }

  Future<void> _review({int? lessonId}) async {
    setState(() {
      _before = _left;
      _scenes = null;
    });
    final session = _session = startReview(context, lessonId: lessonId);
    await session;
    if (!mounted || session != _session) return;
    setState(() => _before = null);
    if (_scenes != null) _play(_left == 0 ? Moment.day : Moment.session);
  }

  /// What is heard and felt with the movement of the blot of the day.
  void _play(Moment moment) {
    // The user may already be on the way to another screen.
    if (!mounted || !isOnTop(context)) return;
    final AppScopeData(:sounds, :haptics, :reduceMotion) = AppScope.of(context);
    sounds.play(moment, reduceMotion: reduceMotion);
    haptics.play(moment, reduceMotion: reduceMotion);
  }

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
          onFirst: () => _play(Moment.launch),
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
      numberKey: _number,
    );
  }

  @override
  Widget build(BuildContext context) {
    // On another tab Today is not built, but the app has already started there.
    if (AppScope.of(context).hasVoice != null &&
        !TickerMode.valuesOf(context).enabled) {
      InkStage.of(context).takeLaunch();
    }
    // Also rebuilds on a new day.
    return StoreBuilder(
      (context) => AppPage(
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
                    l10n.addPages,
                    icon: 'plus',
                    onTap: () => startDraft(context, title: l10n.newLesson),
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

    final (:cards, :byLesson, :done, :minLeft, :isFinished, :needsMoreWords) =
        store.overview(canSpeak: hasVoice);
    final sub = AppText.sub.copyWith(color: AppTheme.of(context).ink2);
    if (isFinished) {
      final more = store.moreCards(canSpeak: hasVoice);
      final limit = store.newPerDay;
      final count = min(more, limit);
      return [
        _pool(minLeft, 0),
        const SizedBox(height: Space.s20),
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
        if (store.grownToday() case final grown when grown > 0) ...[
          const SizedBox(height: Space.s12),
          BlotText(child: _Grown(grown)),
        ],
        const SizedBox(height: Space.s20),
        if (count > 0) ...[
          BlotObstacle(
            child: AppButton(
              l10n.moreNewCards(count),
              key: _more,
              kind: AppButtonKind.secondary,
              onTap: () => _takeMore(count),
            ),
          ),
          const SizedBox(height: Space.s8),
        ],
        Text(
          switch (count) {
            0 => more == 0 ? l10n.noNewCards : l10n.newCardsOff,
            // Not a plural form: in Russian 21 has the same one as 1.
            1 => [if (more == 1) l10n.lastNewCard, l10n.cardReturns].join(' '),
            _ => [
              if (more <= limit) l10n.lastNewCards,
              l10n.cardsReturn,
            ].join(' '),
          },
          textAlign: TextAlign.center,
          style: sub,
        ),
        const SizedBox(height: Space.s8),
        GroupTitle(
          l10n.practiceBeforeClass,
          key: _listTitle,
          style: AppText.card,
        ),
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
      final untranslated = lessons.reversed
          .where(
            (lesson) =>
                store.items(lesson.id).any((item) => item.translations.isEmpty),
          )
          .firstOrNull;
      if (untranslated != null) {
        return [
          needsMoreWords
              ? EmptyState(l10n.oneMoreTranslation, l10n.oneMoreWordText)
              : EmptyState(l10n.wordsNotTranslated, l10n.noTranslations),
          AppButton(
            l10n.openLesson,
            onTap: () => Navigator.push(
              context,
              AppPageRoute<void>(
                builder: (_) => LessonScreen(untranslated.id, from: l10n.today),
              ),
            ),
          ),
        ];
      }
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
        FadeTransition(
          opacity: _newCardsCome,
          alwaysIncludeSemantics: true,
          child: Padding(
            padding: const EdgeInsets.only(top: Space.s8),
            child: Text(text, textAlign: TextAlign.center, style: sub),
          ),
        ),
      _InList(
        _listWay,
        child: GroupTitle(l10n.reviewOneLesson, style: AppText.card),
      ),
      // No number: lessons share the limit of new cards, so the numbers would not add up.
      for (final lesson in lessons)
        if ((byLesson[lesson.id] ?? 0) > 0)
          _InList(
            _listWay,
            key: ValueKey(lesson.id),
            child: _LessonCard(
              lesson,
              onTap: () => _review(lessonId: lesson.id),
            ),
          ),
    ];
  }
}

/// How the list of lessons goes to its new place after more cards are taken. Only a drawing tells
/// how far that is: the title comes first and measures it for the cards.
class _ListWay {
  _ListWay(this.from, Animation<double> clock)
    : progress = clock.drive(
        CurveTween(
          curve: Interval(
            0,
            Motion.lessons.inMilliseconds / (Motion.comes * 2).inMilliseconds,
            curve: Motion.ease,
          ),
        ),
      );

  /// The top of the title on the phone screen before that.
  final double from;
  final Animation<double> progress;
  double? length;
}

/// The title or a card of the list on its [way]. Touches go to its new place at once.
class _InList extends SingleChildRenderObjectWidget {
  const _InList(this.way, {super.key, required Widget super.child});

  final _ListWay? way;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderInList(way);

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) =>
      (renderObject as _RenderInList).way = way;
}

class _RenderInList extends RenderProxyBox {
  _RenderInList(this._way);

  _ListWay? _way;

  set way(_ListWay? way) {
    if (way == _way) return;
    if (attached) {
      _way?.progress.removeListener(markNeedsPaint);
      way?.progress.addListener(markNeedsPaint);
    }
    _way = way;
    markNeedsPaint();
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _way?.progress.addListener(markNeedsPaint);
  }

  @override
  void detach() {
    _way?.progress.removeListener(markNeedsPaint);
    super.detach();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (_way case final way?) {
      way.length ??= way.from - localToGlobal(Offset.zero).dy;
      offset += Offset(0, way.length! * (1 - way.progress.value));
    }
    super.paint(context, offset);
  }
}

/// How many words have a higher level than in the morning, with a mark for each of up to three.
class _Grown extends StatelessWidget {
  const _Grown(this.count);

  final int count;

  @override
  Widget build(BuildContext context) => Wrap(
    alignment: WrapAlignment.center,
    crossAxisAlignment: WrapCrossAlignment.center,
    spacing: Space.s8,
    children: [
      Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final level in WordLevel.values.sublist(4 - min(3, count)))
            Align(
              widthFactor: level == WordLevel.learned
                  ? 1
                  : 1 - Sizes.levelOver / Sizes.levelSmall,
              alignment: Alignment.centerLeft,
              child: LevelMark(level, size: Sizes.levelSmall),
            ),
        ],
      ),
      Text(
        AppLocalizations.of(context).grewToday(count),
        textAlign: TextAlign.center,
        style: AppText.headline,
      ),
    ],
  );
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
    required this.numberKey,
  });

  /// `minLeft` of `Store.overview`.
  final double left;

  /// Zero is not shown.
  final int count;
  final _Scenes? scenes;

  /// See [Blot.isHeld].
  final bool isHeld;
  final GlobalKey numberKey;

  /// Whether the number is inside the big blot.
  static bool isInside(BuildContext context, double left, int count) =>
      count > 0 && left >= .75 && count < 1000 && !_isTextLarge(context);

  static bool _isTextLarge(BuildContext context) =>
      MediaQuery.textScalerOf(context).scale(1) > 1.2;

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
    // The pink one ends where the big one does, not to lie on the text below.
    final pinkTop = switch (count) {
      0 => Sizes.poolTop + blotWidth - pinkWidth,
      _ when _isTextLarge(context) => blotWidth - pinkWidth,
      _ => null,
    };
    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: count == 0 ? 0 : Sizes.pool),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned(
            left: 0,
            top: pinkTop,
            bottom: pinkTop == null ? 0 : null,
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
              SizedBox(height: count == 0 ? Sizes.poolTop : 0),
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
                        readerKey: numberKey,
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
                  child: _Number(
                    count,
                    readerKey: numberKey,
                    style: AppText.numOutside,
                  ),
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
    required this.readerKey,
    required this.style,
    this.color,
    this.isInside = false,
  });

  final int count;

  /// Of what a screen reader reads.
  final GlobalKey readerKey;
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
        key: readerKey,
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
