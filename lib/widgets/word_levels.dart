import 'dart:math';

import 'package:flutter/widgets.dart';

import '../app_scope.dart';
import '../data/models.dart';
import '../ink/ink_body.dart';
import '../ink/ink_level.dart';
import '../ink/ink_stage.dart';
import '../ink/ink_trail.dart';
import '../l10n/app_localizations.dart';
import '../study/exercise.dart';
import '../study/word_level.dart';
import '../theme/theme.dart';
import 'measure_text.dart';
import 'note.dart';

String levelName(AppLocalizations l10n, WordLevel level) => switch (level) {
  WordLevel.fresh => l10n.levelFresh,
  WordLevel.started => l10n.levelStarted,
  WordLevel.growing => l10n.levelGrowing,
  WordLevel.learned => l10n.levelLearned,
};

/// How many letters of the usual text go into the width of the page: large text changes the layout
/// like a narrow phone does.
double pageEms(BuildContext context) =>
    MediaQuery.widthOf(context) /
    MediaQuery.textScalerOf(context).scale(AppText.body.fontSize!);

/// The words of a lesson by their level. Not for a lesson without words.
class LessonLevels extends StatelessWidget {
  const LessonLevels(this.counts, {super.key});

  final Map<WordLevel, int> counts;

  /// The same order as in the tube.
  static const _order = [
    WordLevel.learned,
    WordLevel.growing,
    WordLevel.started,
    WordLevel.fresh,
  ];

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final c = AppTheme.of(context);
    final total = counts.values.reduce((a, b) => a + b);
    final isLearned = counts[WordLevel.learned] == total;
    final isNarrow = pageEms(context) <= 13;
    const blot = Padding(
      padding: EdgeInsets.all(6),
      child: Blot(Ink.blot, pose: InkPose.good, width: Sizes.learnedBlot),
    );
    return Semantics(
      container: true,
      explicitChildNodes: !isLearned,
      label: l10n.wordLevels,
      child: Container(
        padding: const EdgeInsets.all(Space.s16),
        decoration: BoxDecoration(
          color: c.surf,
          borderRadius: Radii.blobby,
          border: Border.all(color: c.edge, width: 2),
        ),
        child: Row(
          children: [
            if (isLearned && !isNarrow) ...[
              blot,
              const SizedBox(width: Space.s16),
            ],
            Expanded(
              // The tube keeps its ink when the last word is learned.
              key: const ValueKey('levels'),
              child: LayoutBuilder(
                builder: (context, constraints) => Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (isLearned && isNarrow) const Center(child: blot),
                    LessonTrail(
                      counts,
                      key: const ValueKey('trail'),
                      height: Sizes.trailLarge,
                    ),
                    if (isLearned) ...[
                      const SizedBox(height: Space.s8),
                      DisplayTextScale(
                        child: Text(l10n.allWordsLearned, style: AppText.card),
                      ),
                      const SizedBox(height: 2),
                      FittingText(
                        l10n.learnedComeBack,
                        style: AppText.sub.copyWith(color: c.ink2),
                        width: constraints.maxWidth,
                      ),
                    ] else ...[
                      const SizedBox(height: Space.s8),
                      LessonProgress(
                        counts,
                        style: AppText.headline,
                        width: constraints.maxWidth,
                      ),
                      const SizedBox(height: Space.s12),
                      _numbers(context, constraints.maxWidth),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// In a row, two by two or one under another.
  Widget _numbers(BuildContext context, double width) {
    final ems = pageEms(context);
    final isRow = ems > 19;
    final column = ems > 8 ? (width - Space.s8) / 2 : width;
    return Wrap(
      alignment: isRow ? WrapAlignment.spaceBetween : WrapAlignment.start,
      spacing: Space.s8,
      runSpacing: Space.s8,
      children: [
        for (final level in _order)
          SizedBox(
            width: isRow ? null : column,
            child: _number(context, level, column, isLine: !isRow && ems > 17),
          ),
      ],
    );
  }

  /// The name is under the number, or beside it in a [isLine] if there is room.
  Widget _number(
    BuildContext context,
    WordLevel level,
    double width, {
    required bool isLine,
  }) {
    final l10n = AppLocalizations.of(context);
    final ink2 = AppTheme.of(context).ink2;
    final count = counts[level]!;
    // The number may be longer than its half of a narrow card.
    final number = FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: Space.s4,
        children: [
          LevelMark(level),
          DisplayTextScale(
            child: Text(
              '$count',
              style: AppText.card.copyWith(
                color: count == 0 ? ink2 : null,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
    final name = FittingText(
      levelName(l10n, level),
      style: AppText.foot.copyWith(color: ink2),
      width: width,
    );
    return Semantics(
      container: true,
      label: '$count ${levelName(l10n, level)}',
      excludeSemantics: true,
      child: isLine
          ? Wrap(
              spacing: Space.s4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [number, name],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [number, name],
            ),
    );
  }
}

/// How far a lesson is, in words: what its tube shows. A dot of the ink is before each number. Not
/// for a lesson without words.
class LessonProgress extends StatelessWidget {
  const LessonProgress(
    this.counts, {
    super.key,
    this.rest = const [],
    required this.style,
    required this.width,
  });

  final Map<WordLevel, int> counts;

  /// What else the lesson has, after the progress.
  final List<String> rest;
  final TextStyle style;

  /// The words get smaller to stay whole in it, see [FittingText].
  final double width;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final c = AppTheme.of(context);
    final total = counts.values.reduce((a, b) => a + b);
    final learned = counts[WordLevel.learned]!;
    final covered = total - counts[WordLevel.fresh]!;
    final parts = [
      if (covered == 0)
        (null, l10n.notStartedYet)
      else if (learned == total)
        (c.inkLearned, l10n.allWordsLearned)
      else ...[
        (
          c.inkCovered,
          covered == total && total > 1
              ? l10n.coveredAll(total)
              : l10n.coveredOf(covered, total),
        ),
        if (learned > 0) (c.inkLearned, l10n.andLearned(learned)),
      ],
    ];
    final after = rest.isEmpty
        ? ''
        : '${parts.length > 1 ? '\n' : '\u00a0· '}${rest.join(', ')}';
    final size = style.fontSize!;
    final scaler = MediaQuery.textScalerOf(context);
    final scale = scaler.scale(size) / size;
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: FittingText.maxScale(
        context,
        // What comes after a part is on its line.
        [
          for (final (_, text) in parts)
            ('$text${text == parts.last.$2 ? after : ','}', style),
        ],
        size: size,
        // With room for the dot.
        width: width - Sizes.inkDotMax - size * scale * Sizes.inkDotGap,
      ),
      child: Builder(
        builder: (context) {
          final scale = MediaQuery.textScalerOf(context).scale(size) / size;
          return Text.rich(
            TextSpan(
              children: [
                for (final (i, (dot, text)) in parts.indexed) ...[
                  if (i > 0) const TextSpan(text: ', '),
                  if (dot == null)
                    TextSpan(text: text)
                  else ...[
                    _dotted(dot, text.split(' ').first, scale),
                    // Nothing when a space that is not a break ties it all.
                    TextSpan(
                      text: text.substring(text.split(' ').first.length),
                    ),
                  ],
                ],
                TextSpan(text: after),
              ],
            ),
            semanticsLabel: '${parts.map((part) => part.$2).join(', ')}$after',
            style: style,
          );
        },
      ),
    );
  }

  /// The [word] with its dot in one piece, so that no line ends between them.
  InlineSpan _dotted(Color color, String word, double scale) {
    final size = style.fontSize!;
    return WidgetSpan(
      alignment: PlaceholderAlignment.baseline,
      baseline: TextBaseline.alphabetic,
      child: Text.rich(
        TextSpan(
          children: [
            WidgetSpan(
              alignment: PlaceholderAlignment.aboveBaseline,
              baseline: TextBaseline.alphabetic,
              child: Container(
                width: min(size * Sizes.inkDot, Sizes.inkDotMax / scale),
                height: min(size * Sizes.inkDot, Sizes.inkDotMax / scale),
                margin: EdgeInsetsDirectional.only(end: size * Sizes.inkDotGap),
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
            ),
            TextSpan(text: word),
          ],
        ),
        style: style,
        softWrap: false,
        // The text around it makes it larger.
        textScaler: TextScaler.noScaling,
      ),
    );
  }
}

/// The level of a saved word, over the fields of its panel, what the level comes from and whether
/// the word needs work.
class WordLevels extends StatelessWidget {
  const WordLevels(
    this.item,
    this.cards, {
    super.key,
    required this.hasMain,
    required this.mistakes,
    required this.today,
  });

  final Item item;
  final Map<Direction, Progress> cards;

  /// Whether the word has a translation into the main language: Recall and Spelling need it.
  final bool hasMain;

  /// Those that are not made up for on the day [today].
  final Map<AnswerPlace, OpenMistake> mistakes;
  final int today;

  /// Where the mistakes were and when the word leaves the list.
  String _toFix(BuildContext context, AppLocalizations l10n) {
    final when = mistakes.values.every((it) => it.rightOn == today)
        ? l10n.leavesLater
        : !hasMain &&
              mistakes.keys.any((it) => it.exercise == Exercise.spelling)
        ? '${needsTranslation(context, [(item, mistakes.keys)])}.'
        : _leavesAfter(l10n);
    return '${mistakesIn(l10n, mistakes.keys)}. $when';
  }

  String _leavesAfter(AppLocalizations l10n) {
    // An answer in an exercise makes up for the review too.
    final left = [
      for (final place in AnswerPlace.values)
        if (mistakes.containsKey(place) &&
            !mistakes.keys.any((it) => it != place && it.counts(place)))
          place,
    ];
    final where = {
      for (final place in left)
        switch (place) {
          AnswerPlace.recognize ||
          AnswerPlace.recall => l10n.inReviewOrSpelling,
          AnswerPlace.listen => l10n.inListenOrDictation,
          AnswerPlace.spelling => l10n.inSpelling,
          AnswerPlace.dictation => l10n.inDictation,
        },
    };
    return l10n.leavesAfter(
      left.length,
      where.length == 1
          ? where.single
          : l10n.bothPlaces(where.first, where.last),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final c = AppTheme.of(context);
    final sub = AppText.sub.copyWith(color: c.ink);
    final level = wordLevel(cards.values);
    final levels = {
      for (final direction in Direction.values)
        // A word that nothing can read aloud has no listening card.
        if (cards[direction] case final card?) direction: cardLevel(card),
    };
    final weakest = [
      for (final MapEntry(:key, :value) in levels.entries)
        if (value == level) directionName(l10n, key),
    ];
    final isUneven = levels.values.any((one) => one.index > level.index);
    final em = MediaQuery.textScalerOf(context).scale(AppText.body.fontSize!);
    Widget mark(WordLevel level, double size) =>
        LevelMark(level, size: size, line: c.ink2);

    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: l10n.wordLevel,
      child: Container(
        padding: const EdgeInsets.fromLTRB(
          Space.s16,
          Space.s12,
          Space.s16,
          Space.s16,
        ),
        decoration: BoxDecoration(
          color: c.linkSoft,
          borderRadius: BorderRadius.circular(Radii.work),
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            final isColumn = width + 2 * Space.s16 <= 20 * em;
            final grow = min(em / AppText.body.fontSize!, Sizes.levelGrow);
            final headWidth = Sizes.levelLarge * max(1, grow) + Space.s12;
            // In very large text the words need the whole width.
            final isStacked = width - headWidth < 5.5 * em;
            final textWidth = isStacked ? width : width - headWidth;
            final name = MergeSemantics(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  DisplayTextScale(
                    child: FittingText(
                      levelName(l10n, level),
                      style: AppText.title,
                      width: textWidth,
                    ),
                  ),
                  FittingText(
                    l10n.levelMeaning(level.name),
                    style: sub,
                    width: textWidth,
                  ),
                ],
              ),
            );
            final directions = [
              for (final MapEntry(:key, :value) in levels.entries)
                _DirectionLevel(
                  directionName(l10n, key),
                  levelName(l10n, value),
                  mark: mark(value, Sizes.levelSmall),
                  isRow: isColumn,
                ),
            ];
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (isStacked) ...[
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: mark(level, Sizes.levelLarge),
                  ),
                  name,
                ] else
                  Row(
                    spacing: Space.s12,
                    children: [
                      mark(level, Sizes.levelLarge),
                      Expanded(child: name),
                    ],
                  ),
                const SizedBox(height: Space.s12),
                if (isColumn)
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: Space.s4,
                    children: directions,
                  )
                else
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    spacing: Space.s8,
                    runSpacing: Space.s8,
                    children: directions,
                  ),
                for (final text in [
                  if (isUneven)
                    weakest.length == 1
                        ? l10n.weakestSide(weakest.single)
                        : l10n.weakestSides(weakest.first, weakest.last),
                  if (levels[Direction.recall] == WordLevel.fresh && !hasMain)
                    l10n.recallNeedsMain,
                ])
                  Padding(
                    padding: const EdgeInsets.only(top: Space.s12),
                    child: FittingText(text, style: sub, width: width),
                  ),
                if (mistakes.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: Space.s12),
                    child: Note.toFix('${l10n.toFix}.', _toFix(context, l10n)),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _DirectionLevel extends StatelessWidget {
  const _DirectionLevel(
    this.name,
    this.level, {
    required this.mark,
    required this.isRow,
  });

  final String name;
  final String level;
  final Widget mark;
  final bool isRow;

  @override
  Widget build(BuildContext context) {
    List<Widget> texts(double width) => [
      FittingText(name, style: AppText.foot, width: width),
      FittingText(
        level,
        style: AppText.foot.copyWith(fontWeight: FontWeight.w700),
        width: width,
      ),
    ];
    return Semantics(
      container: true,
      label: '$name: $level',
      excludeSemantics: true,
      child: isRow
          ? Row(
              spacing: Space.s8,
              children: [
                mark,
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, constraints) => Wrap(
                      spacing: Space.s8,
                      children: texts(constraints.maxWidth),
                    ),
                  ),
                ),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // The ink does not go to the edge of its box.
                Transform.translate(offset: const Offset(-3, 0), child: mark),
                const SizedBox(height: 2),
                ...texts(double.infinity),
              ],
            ),
    );
  }
}

String directionName(AppLocalizations l10n, Direction direction) =>
    switch (direction) {
      Direction.recognize => l10n.recognize,
      Direction.recall => l10n.recall,
      Direction.listen => l10n.listen,
    };

/// What to do about [words] with their mistakes that have no translation into the main language. It
/// is true for all of them.
String needsTranslation(
  BuildContext context,
  Iterable<(Item, Iterable<AnswerPlace>)> words,
) {
  final l10n = AppLocalizations.of(context);
  final AppScopeData(:store, :languages) = AppScope.of(context);
  final hints = store.hintLanguages;
  final language = languages[hints.first].nameIn(l10n.localeName);
  return words.every((it) => canReviewFix(it.$1, it.$2, hints))
      ? l10n.needsTranslationOrReview(language)
      : l10n.needsTranslation(language);
}

/// Where the mistakes were.
String mistakesIn(AppLocalizations l10n, Iterable<AnswerPlace> places) =>
    l10n.mistakesIn(
      places.length,
      [
        for (final place in AnswerPlace.values)
          if (places.contains(place))
            l10n.inQuotes(switch (place) {
              AnswerPlace.recognize => directionName(l10n, Direction.recognize),
              AnswerPlace.recall => directionName(l10n, Direction.recall),
              AnswerPlace.listen => directionName(l10n, Direction.listen),
              AnswerPlace.spelling => l10n.spelling,
              AnswerPlace.dictation => l10n.dictation,
            }),
      ].join(', '),
    );
