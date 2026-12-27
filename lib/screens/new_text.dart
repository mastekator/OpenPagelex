import 'package:flutter/widgets.dart';

import '../ai/ai_answer.dart';
import '../ai/ai_client.dart';
import '../app_scope.dart';
import '../data/models.dart';
import '../l10n/app_localizations.dart';
import '../study/find_words.dart';
import '../study/words_for_text.dart';
import '../theme/theme.dart';
import '../widgets/app_button.dart';
import '../widgets/app_page.dart';
import '../widgets/app_page_route.dart';
import '../widgets/choice_card.dart';
import '../widgets/language_text.dart';
import '../widgets/nav_bar.dart';
import '../widgets/row_group.dart';
import 'ai_request.dart';
import 'lesson_text.dart';

String lengthName(AppLocalizations l10n, TextLength length) => switch (length) {
  TextLength.short => l10n.shortText,
  TextLength.medium => l10n.mediumText,
};

/// The user chooses how long the new text will be.
class NewTextScreen extends StatefulWidget {
  const NewTextScreen(this.lessonId, {super.key});

  final int lessonId;

  @override
  State<NewTextScreen> createState() => _NewTextScreenState();
}

class _NewTextScreenState extends State<NewTextScreen> {
  var _length = TextLength.short;

  /// Chosen beforehand if a review cannot take sentences from the texts of the lesson yet.
  late bool _isSeries =
      _parts > 1 && !AppScope.of(context).store.hasSentences(widget.lessonId);

  late final _parts = partsOfSeries(
    AppScope.of(context).store.items(widget.lessonId).length,
  );

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AppPage(
      title: l10n.newText,
      work: true,
      leading: NavButton(l10n.cancel, onTap: () => Navigator.maybePop(context)),
      footer: AppButton(
        l10n.next,
        work: true,
        onTap: () => Navigator.push(
          context,
          AppPageRoute<void>(
            builder: (_) => _isSeries
                ? SendWordsScreen(
                    widget.lessonId,
                    TextLength.short,
                    parts: _parts,
                  )
                : SendWordsScreen(widget.lessonId, _length),
          ),
        ),
      ),
      children: [
        Text(l10n.newTextIntro, style: AppText.body),
        GroupTitle(l10n.textLength),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: Space.s8,
          children: [
            for (final length in TextLength.values)
              ChoiceCard(
                lengthName(l10n, length),
                subtitle: l10n.aboutWords(length.words),
                isSelected: !_isSeries && length == _length,
                onTap: () => setState(() {
                  _isSeries = false;
                  _length = length;
                }),
              ),
            if (_parts > 1)
              ChoiceCard(
                l10n.series,
                subtitle: l10n.seriesParts(_parts),
                isSelected: _isSeries,
                onTap: () => setState(() => _isSeries = true),
              ),
          ],
        ),
      ],
    );
  }
}

/// Sends the words of a lesson to the AI and opens the text it has written.
class SendWordsScreen extends StatelessWidget {
  const SendWordsScreen(
    this.lessonId,
    this.length, {
    super.key,
    this.parts = 1,
    this.isRewrite = false,
  });

  final int lessonId;
  final TextLength length;

  /// More than one is a series, where each part has this [length].
  final int parts;

  /// Opened over a text that is not saved. It is replaced only when there is a new one.
  final bool isRewrite;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final AppScopeData(:store, :languages, :ai) = AppScope.of(context);
    final items = store.items(lessonId);
    final (:main, :other, :isRepeat) = wordsForText(
      items,
      store.texts(lessonId),
    );
    final learning = languages[store.learningLanguage!];
    final hint = languages[store.hintLanguages.first];
    final isSeries = parts > 1;
    final terms = [for (final item in items) item.term];
    return AiRequestScreen<List<TextAnswer>>(
      data: [
        GroupTitle(
          other.isNotEmpty
              ? isRepeat
                    ? l10n.lessOftenInTexts(main.length)
                    : l10n.notInTextsYet(main.length)
              : items.every((item) => item.translations.containsKey(hint.code))
              ? l10n.wordsWithTranslation(items.length)
              : l10n.wordCount(items.length),
        ),
        _Words(main, hint: hint.code),
        if (other.isNotEmpty) ...[
          GroupTitle(
            isRepeat
                ? l10n.moreOftenInTexts(other.length)
                : l10n.alreadyInTexts(other.length),
          ),
          _Words(other, hint: hint.code),
        ],
        GroupTitle(l10n.languagesAndLength),
        Text(
          '${learning.label} → ${hint.label}, '
          '${isSeries ? l10n.ofParts(parts) : lengthName(l10n, length).toLowerCase()}',
          style: AppText.body,
        ),
        if (isSeries)
          Text(
            l10n.oneRequest,
            style: AppText.sub.copyWith(color: AppTheme.of(context).ink2),
          ),
        GroupTitle(l10n.instructions),
        Instruction(
          isSeries
              ? other.isEmpty
                    ? l10n.seriesTask(parts)
                    : l10n.seriesTaskTwoLists(parts)
              : other.isEmpty
              ? l10n.textTask
              : l10n.textTaskTwoLists,
          full: textInstruction(
            learning.englishName,
            hint.englishName,
            length,
            twoLists: other.isNotEmpty,
            parts: parts,
          ),
        ),
      ],
      waiting: isSeries ? l10n.writingSeries : l10n.writingText,
      waitingText: isSeries
          ? l10n.writingSeriesWait(parts)
          : l10n.writingTextWait,
      noKeyText: l10n.noKeyForText,
      unfitModelText: l10n.unfitModelForText,
      closesAll: !isRewrite,
      request: (provider, model, cancel) => ai.writeText(
        provider: provider,
        model: model,
        items: main,
        other: other,
        learning: learning.englishName,
        hint: (code: hint.code, name: hint.englishName),
        length: length,
        parts: parts,
        cancel: cancel,
      ),
      next: (answers) => LessonTextScreen(lessonId, askedParts: parts, [
        for (final answer in answers)
          LessonText(
            title: answer.title,
            body: answer.text,
            translation: answer.translation,
            translationLanguage: hint.code,
            length: length,
            used: usedWords([findWords(answer.text, terms)]),
            total: items.length,
            sentences: answer.sentences,
          ),
      ]),
    );
  }
}

/// The words with the translations that are sent, the first few until the user asks for all.
class _Words extends StatefulWidget {
  const _Words(this.items, {required this.hint});

  final List<Item> items;
  final String hint;

  @override
  State<_Words> createState() => _WordsState();
}

class _WordsState extends State<_Words> {
  static const _few = 5;

  bool _isOpen = false;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final AppScopeData(:store, :languages) = AppScope.of(context);
    final style = AppText.sub.copyWith(color: AppTheme.of(context).ink2);
    final items = widget.items;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        RowGroup(
          children: [
            for (final item in _isOpen ? items : items.take(_few))
              Semantics(
                container: true,
                child: Container(
                  constraints: const BoxConstraints(minHeight: Sizes.touch),
                  padding: const EdgeInsets.symmetric(vertical: Space.s8),
                  alignment: AlignmentDirectional.centerStart,
                  // The translation goes under the word if there is no room next to it.
                  child: SizedBox(
                    width: double.infinity,
                    child: Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: Space.s12,
                      children: [
                        LanguageText(
                          item.term,
                          languages[store.learningLanguage!],
                          style: AppText.answer,
                        ),
                        if (item.translations[widget.hint] case final text?)
                          LanguageText(
                            text,
                            languages[widget.hint],
                            style: style,
                          )
                        else
                          Text(l10n.noTranslation, style: style),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
        if (items.length > _few)
          AppButton(
            _isOpen ? l10n.showLess : l10n.showAll(items.length),
            kind: AppButtonKind.quiet,
            onTap: () => setState(() => _isOpen = !_isOpen),
          ),
      ],
    );
  }
}
