import 'package:flutter/widgets.dart';

import '../app_scope.dart';
import '../data/models.dart';
import '../ink/ink_body.dart';
import '../l10n/app_localizations.dart';
import '../study/exercise.dart';
import '../study/schedule.dart';
import '../theme/theme.dart';
import '../widgets/app_button.dart';
import '../widgets/app_card.dart';
import '../widgets/app_icon.dart';
import '../widgets/app_page.dart';
import '../widgets/app_page_route.dart';
import '../widgets/empty_state.dart';
import '../widgets/language_text.dart';
import '../widgets/measure_text.dart';
import '../widgets/nav_bar.dart';
import '../widgets/pressable.dart';
import '../widgets/speak_button.dart';
import '../widgets/store_builder.dart';
import '../widgets/word_levels.dart';
import '../widgets/word_row.dart';
import 'exercises.dart';
import 'no_voice.dart';
import 'word_editor.dart';

/// The words of a lesson that need work and what to ask of them now. The lesson, the list and the
/// result take the numbers from here, so they always match.
class WordsToFix {
  factory WordsToFix.of(BuildContext context, {required int lessonId}) {
    final AppScopeData(:store, :now, :hasVoice) = AppScope.of(context);
    final words = store.toFix(lessonId);
    return WordsToFix._(
      words,
      fixPortion(
        words,
        mainLanguage: store.hintLanguages.first,
        // Until it is known, nothing can be started anyway.
        canSpeak: hasVoice ?? true,
        today: dayNumber(now()),
      ),
    );
  }

  WordsToFix._(this.words, this.portion);

  final List<WordToFix> words;

  /// See [fixPortion].
  final ({List<StudyCard> cards, int wordCount, Map<int, FixWait> waits})
  portion;

  int get correctToday =>
      portion.waits.values.where((wait) => wait == FixWait.anotherDay).length;

  bool get areAllCorrectToday => correctToday == words.length;

  bool get _waitsForVoice => portion.waits.containsValue(FixWait.voice);

  /// Why nothing can be asked, when it is not for the day.
  String _reason(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    if (_waitsForVoice) return whyNoVoice(context, Exercise.dictation)!;
    return _needsTranslation(
      context,
      l10n,
      canReview: words
          .where((it) => portion.waits[it.item.id] == FixWait.translation)
          .every(_canReview),
    );
  }
}

/// Whether the review can make up for the mistakes of a word without a translation. It does not for
/// those in spelling.
bool _canReview(WordToFix word) =>
    !word.mistakes.containsKey(AnswerPlace.spelling);

String _needsTranslation(
  BuildContext context,
  AppLocalizations l10n, {
  required bool canReview,
}) {
  final AppScopeData(:store, :languages) = AppScope.of(context);
  final language = languages[store.hintLanguages.first].nameIn(l10n.localeName);
  return canReview
      ? l10n.needsTranslationOrReview(language)
      : l10n.needsTranslation(language);
}

/// How many words of a lesson need work, with the button that starts it. A tap on the text opens
/// their list. Nothing when there are none.
class WordsToFixCard extends StatelessWidget {
  const WordsToFixCard(this.lessonId, {super.key});

  final int lessonId;

  @override
  Widget build(BuildContext context) => StoreBuilder((context) {
    final toFix = WordsToFix.of(context, lessonId: lessonId);
    if (toFix.words.isEmpty) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context);
    final c = AppTheme.of(context);
    final (:cards, wordCount: toAsk, waits: _) = toFix.portion;
    final words = l10n.wordCount(toFix.words.length).replaceAll(' ', '\u00a0');
    final text = toAsk > 0
        ? toFix.correctToday == 0
              ? words
              : l10n.correctToday(words, toFix.correctToday)
        : toFix.areAllCorrectToday
        ? l10n.allDoneToday(words)
        : '$words. ${toFix._reason(context)}';
    final summary = Pressable(
      onTap: () => Navigator.of(
        context,
        rootNavigator: true,
      ).push(AppPageRoute<void>(builder: (_) => WordsToFixScreen(lessonId))),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: Sizes.touch),
        child: Row(
          spacing: Space.s4,
          children: [
            Expanded(
              child: LayoutBuilder(
                builder: (context, box) => Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    FittingText(
                      l10n.toFix,
                      style: AppText.headline,
                      width: box.maxWidth,
                    ),
                    FittingText(
                      text,
                      style: AppText.sub.copyWith(color: c.ink2),
                      width: box.maxWidth,
                    ),
                  ],
                ),
              ),
            ),
            AppIcon('chevron_right', color: c.ink2),
          ],
        ),
      ),
    );
    final button = toAsk == 0
        ? null
        : AppButton(
            l10n.fixCount(toAsk),
            semanticsLabel: l10n.fixWords(toAsk),
            kind: AppButtonKind.secondary,
            isSmall: true,
            onTap: AppScope.of(context).hasVoice == null
                ? null
                : () => startExercise(context, null, cards, lessonId: lessonId),
          );
    return Padding(
      padding: const EdgeInsets.only(top: Space.s12),
      child: AppCard(
        child: button == null
            ? summary
            // The text needs more room than what the button would leave.
            : pageEms(context) < 21
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: Space.s8,
                children: [summary, button],
              )
            : Row(
                spacing: Space.s8,
                children: [
                  Expanded(child: summary),
                  IntrinsicWidth(child: button),
                ],
              ),
      ),
    );
  });
}

/// The words of a lesson that need work: where the mistakes were and why some are not asked now.
class WordsToFixScreen extends StatelessWidget {
  const WordsToFixScreen(this.lessonId, {super.key});

  final int lessonId;

  @override
  Widget build(BuildContext context) => StoreBuilder((context) {
    final l10n = AppLocalizations.of(context);
    final hasVoice = AppScope.of(context).hasVoice;
    final sub = AppText.sub.copyWith(color: AppTheme.of(context).ink2);
    final leading = NavButton.back(l10n.lesson);
    final toFix = WordsToFix.of(context, lessonId: lessonId);
    if (toFix.words.isEmpty) {
      return AppPage(
        title: l10n.toFix,
        leading: leading,
        bottom: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.s16),
            child: EmptyState(
              l10n.allWordsFixed,
              l10n.allWordsFixedText,
              pose: InkPose.good,
            ),
          ),
        ),
        children: const [],
      );
    }
    final (:cards, wordCount: toAsk, :waits) = toFix.portion;
    final note = toAsk > 0
        ? null
        : toFix.areAllCorrectToday
        ? l10n.theseLater(oneOrMany(toFix.words.length))
        : toFix._reason(context);
    // Over the button it would take the room of the words.
    final isNoteAbove = MediaQuery.textScalerOf(context).scale(1) > 1.2;
    final footer = [
      if (note != null && !isNoteAbove)
        Text(note, textAlign: TextAlign.center, style: sub),
      if (toAsk > 0)
        AppButton(
          l10n.fixWords(toAsk),
          icon: 'redo',
          onTap: hasVoice == null
              ? null
              : () => startExercise(context, null, cards, lessonId: lessonId),
        )
      else if (toFix._waitsForVoice)
        AppButton(
          l10n.howToTurnOnAudio,
          kind: AppButtonKind.quiet,
          onTap: () => Navigator.push<void>(
            context,
            AppPageRoute(builder: (_) => const NoVoiceScreen()),
          ),
        ),
    ];
    final width = MediaQuery.widthOf(context) - 2 * Space.s16;
    return AppPage(
      title: l10n.toFix,
      leading: leading,
      footer: footer.isEmpty
          ? null
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: footer,
            ),
      children: [
        if (note != null && isNoteAbove) ...[
          FittingText(note, style: AppText.headline, width: width),
          const SizedBox(height: Space.s16),
        ],
        FittingText(l10n.leavesToFix, style: sub, width: width),
        const SizedBox(height: Space.s16),
        for (final word in toFix.words)
          Padding(
            key: ValueKey(word.item.id),
            padding: const EdgeInsets.only(bottom: Space.s8),
            child: AppCard(
              onTap: () => editWord(context, word.item),
              trailing: hasVoice ?? false
                  ? SpeakButton(word.item.term, itemId: word.item.id)
                  : null,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  WordSummary(word.item, style: AppText.wordM),
                  WordMark.mistakes(_mistakesIn(l10n, word)),
                  ?switch (waits[word.item.id]) {
                    null => null,
                    FixWait.anotherDay => WordMark.checked(l10n.checkLater),
                    FixWait.voice => WordMark.noVoice(l10n.waitsForVoice),
                    FixWait.translation => WordMark.noTranslation(
                      _needsTranslation(
                        context,
                        l10n,
                        canReview: _canReview(word),
                      ),
                    ),
                  },
                ],
              ),
            ),
          ),
      ],
    );
  });
}

String _mistakesIn(AppLocalizations l10n, WordToFix word) => l10n.mistakesIn(
  word.mistakes.length,
  [
    for (final place in AnswerPlace.values)
      if (word.mistakes.containsKey(place))
        l10n.inQuotes(switch (place) {
          AnswerPlace.recognize => directionName(l10n, Direction.recognize),
          AnswerPlace.recall => directionName(l10n, Direction.recall),
          AnswerPlace.listen => directionName(l10n, Direction.listen),
          AnswerPlace.spelling => l10n.spelling,
          AnswerPlace.dictation => l10n.dictation,
        }),
  ].join(', '),
);
