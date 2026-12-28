import 'package:flutter/widgets.dart';

import '../app_scope.dart';
import '../data/models.dart';
import '../l10n/app_localizations.dart';
import '../study/exercise.dart';
import '../theme/theme.dart';
import '../widgets/app_button.dart';
import '../widgets/app_page.dart';
import '../widgets/ink_bars.dart';
import '../widgets/measure_text.dart';
import '../widgets/nav_bar.dart';
import '../widgets/row_group.dart';
import '../widgets/speak_button.dart';
import '../widgets/store_builder.dart';
import '../widgets/word_row.dart';
import 'exercises.dart';
import 'word_editor.dart';

/// The words of a lesson by what the answers in one exercise say about them.
class ExerciseWordsScreen extends StatelessWidget {
  const ExerciseWordsScreen(this.exercise, {super.key, required this.lessonId});

  final Exercise exercise;
  final int lessonId;

  @override
  Widget build(BuildContext context) => StoreBuilder((context) {
    final l10n = AppLocalizations.of(context);
    final AppScopeData(:store, :languages, :hasVoice) = AppScope.of(context);
    final c = AppTheme.of(context);
    final sub = AppText.sub.copyWith(color: c.ink2);
    final progress = exerciseProgress(context, exercise, lessonId: lessonId);
    final title = exerciseName(l10n, exercise);
    final leading = NavButton.back(l10n.exercises);
    if (whyNoWords(context, exercise, progress, lessonId: lessonId)
        case final reason?) {
      return AppPage(
        title: title,
        work: true,
        leading: leading,
        children: [Text(reason, style: sub)],
      );
    }
    final ExerciseProgress(:toFix, :waiting, :notAsked, :correct) = progress;
    final (:cards, :isRepeat) = progress.portion;
    final total = progress.cards.length;
    final without = store.items(lessonId).length - total;
    final hasRest = cards.length < total;
    final reason = whyNoVoice(context, exercise);
    final note =
        reason ??
        (!isRepeat
            ? null
            : waiting.isNotEmpty
            ? l10n.allForToday(waiting.length)
            : hasRest
            ? l10n.oldestFirst(cards.length)
            : null);
    // Over the buttons it would take the room of the words.
    final isNoteAbove = MediaQuery.textScalerOf(context).scale(1) > 1.2;

    VoidCallback? start(List<StudyCard> cards) => canStart(context, exercise)
        ? () => startExercise(context, exercise, cards, lessonId: lessonId)
        : null;
    final footer = [
      if (note != null && !isNoteAbove)
        Padding(
          padding: const EdgeInsets.only(bottom: Space.s8),
          child: Text(note, textAlign: TextAlign.center, style: sub),
        ),
      if (reason == null) ...[
        AppButton(
          isRepeat ? l10n.practiceAgain : l10n.practiceWords(cards.length),
          kind: isRepeat ? AppButtonKind.secondary : AppButtonKind.primary,
          work: true,
          onTap: start(cards),
        ),
        if (!isRepeat && hasRest)
          AppButton(
            l10n.allAtOnce(total),
            kind: AppButtonKind.quiet,
            onTap: start(progress.cards),
          ),
      ],
    ];

    List<Widget> group(String icon, String name, List<Item> items) => [
      if (items.isNotEmpty) ...[
        GroupTitle('$name · ${items.length}', icon: icon),
        RowGroup(
          children: [
            for (final item in items)
              WordRow(
                item,
                key: ValueKey(item.id),
                marks: [
                  if (waiting.contains(item)) WordMark.checked(l10n.checkLater),
                ],
                onTap: () => editWord(context, item),
                trailing: hasVoice ?? false
                    ? SpeakButton(item.term, itemId: item.id)
                    : null,
              ),
          ],
        ),
      ],
    ];
    return AppPage(
      title: title,
      work: true,
      leading: leading,
      footer: footer.isEmpty
          ? null
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: footer,
            ),
      children: [
        FillBar(
          done: correct.length,
          of: total,
          startsWithDrop: false,
          track: c.track,
        ),
        const SizedBox(height: Space.s8),
        Text(exerciseScore(l10n, progress), style: AppText.headline),
        if (without > 0)
          Padding(
            padding: const EdgeInsets.only(top: Space.s8),
            child: Text(
              l10n.wordsWithoutTranslation(
                without,
                languages[store.hintLanguages.first].nameIn(l10n.localeName),
              ),
              style: sub,
            ),
          ),
        if (note != null && isNoteAbove)
          Padding(
            padding: const EdgeInsets.only(top: Space.s8),
            child: LayoutBuilder(
              builder: (context, box) =>
                  FittingText(note, style: sub, width: box.maxWidth),
            ),
          ),
        ...group('redo', l10n.toFix, [...toFix, ...waiting]),
        ...group('drop', l10n.notYet, notAsked),
        ...group('ok', l10n.correctWords, correct),
      ],
    );
  });
}
