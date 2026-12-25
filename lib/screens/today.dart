import 'dart:math';

import 'package:flutter/widgets.dart';
import 'package:image_picker/image_picker.dart';

import '../app_scope.dart';
import '../data/models.dart';
import '../ink/ink_body.dart';
import '../ink/ink_stage.dart';
import '../l10n/app_localizations.dart';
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

class TodayScreen extends StatelessWidget {
  const TodayScreen({super.key});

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
    final AppScopeData(:store, :photos, :hasVoice, :speechFailed) = AppScope.of(
      context,
    );
    final lessons = store.lessons();
    if (lessons.isEmpty) {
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
        _Pool(left: minLeft, count: 0),
        DisplayTextScale(
          child: Text(
            l10n.allDone,
            textAlign: TextAlign.center,
            style: AppText.title,
          ),
        ),
        const SizedBox(height: Space.s8),
        Text(
          [
            if (done > 0) l10n.reviewedToday(done),
            l10n.tomorrow(store.tomorrow(canSpeak: hasVoice)),
          ].join(' '),
          textAlign: TextAlign.center,
          style: sub,
        ),
        GroupTitle(l10n.practiceBeforeClass, style: AppText.card),
        for (final lesson in lessons)
          if (lesson.itemCount > 0)
            _LessonCard(
              lesson,
              onTap: () =>
                  showExercises(context, lessonId: lesson.id, from: l10n.today),
              end: AppIcon('chevron_right', color: AppTheme.of(context).ink2),
            ),
      ];
    }
    if (cards.isEmpty) {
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
    final toReview = [
      for (final lesson in lessons)
        if (byLesson[lesson.id] case final count? when count > 0)
          (lesson: lesson, count: count),
    ];
    return [
      _Pool(left: minLeft, count: cards.length),
      const SizedBox(height: Space.s12),
      AppButton(l10n.startReview, onTap: () => startReview(context)),
      for (final text in [
        if (newCount > 0) l10n.newCards(newCount),
        if (isOnlyListen && speechFailed) l10n.onlyListenLeft,
      ])
        Padding(
          padding: const EdgeInsets.only(top: Space.s8),
          child: Text(text, textAlign: TextAlign.center, style: sub),
        ),
      GroupTitle(l10n.reviewOneLesson, style: AppText.card),
      for (final (i, (:lesson, :count)) in toReview.indexed)
        _LessonCard(
          lesson,
          onTap: () => startReview(context, lessonId: lesson.id),
          end: _Badge(count, color: i),
        ),
    ];
  }
}

class _LessonCard extends StatelessWidget {
  _LessonCard(this.lesson, {required this.onTap, required this.end})
    : super(key: ValueKey(lesson.id));

  final Lesson lesson;
  final VoidCallback onTap;
  final Widget end;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: Space.s8),
    child: AppCard(
      onTap: onTap,
      child: Row(
        spacing: Space.s12,
        children: [
          Expanded(child: Text(lesson.title, style: AppText.headline)),
          end,
        ],
      ),
    ),
  );
}

/// The blots of the day: the big one shows how much is left and holds the number while it is
/// big enough.
class _Pool extends StatelessWidget {
  const _Pool({required this.left, required this.count});

  /// See `Store.minLeft`.
  final double left;

  /// Zero is not shown.
  final int count;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.widthOf(context);
    final scale = MediaQuery.textScalerOf(context).scale(1);
    final isInside = count > 0 && left >= .75 && count < 1000 && scale <= 1.2;
    final blotWidth = InkPose.dayWidth(left, width);
    final small = .68 + .32 * left;
    final pinkWidth = min(Sizes.pink, Sizes.pinkShare * width) * small;
    final pose = count == 0 ? InkPose.good : InkPose.calm;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: Sizes.pool),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned(
            left: 0,
            top: count == 0 ? 120 : null,
            bottom: count == 0 ? null : 0,
            child: Blot(Ink.pink, pose: pose, width: pinkWidth),
          ),
          Positioned(
            right: 0,
            top: Space.s4,
            child: Blot(
              Ink.amber,
              pose: pose,
              width: min(Sizes.amber, Sizes.amberShare * width) * small,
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
  const _Number(this.count, {required this.style, this.color});

  final int count;
  final TextStyle style;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final cards = AppLocalizations.of(context).cardsUnderNumber(count);
    return Semantics(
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
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge(this.count, {required this.color});

  final int count;

  /// The number of the row: rows take three colors in turn.
  final int color;

  @override
  Widget build(BuildContext context) {
    final c = AppTheme.of(context);
    final (back, text) = [
      (c.badge, c.onBadge),
      (c.pink, c.onPink),
      (c.amber, c.onAmber),
    ][color % 3];
    return Container(
      constraints: const BoxConstraints(minWidth: 42, minHeight: 40),
      padding: const EdgeInsets.symmetric(horizontal: Space.s8),
      decoration: BoxDecoration(color: back, borderRadius: Radii.badge),
      child: Center(
        widthFactor: 1,
        heightFactor: 1,
        child: Text(
          '$count',
          semanticsLabel:
              '$count ${AppLocalizations.of(context).cardsUnderNumber(count)}',
          textScaler: MediaQuery.textScalerOf(context)
              .clamp(maxScaleFactor: 1.6),
          style: AppText.card.copyWith(color: text),
        ),
      ),
    );
  }
}
