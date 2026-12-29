import 'package:flutter/widgets.dart';

import '../ai/ai_answer.dart';
import '../ai/ai_client.dart';
import '../ai/providers.dart';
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
import '../widgets/part_summary.dart';
import '../widgets/row_group.dart';
import 'ai_request.dart';
import 'lesson_text.dart';
import 'model_hint.dart';

/// The user chooses the kind of the new text and how long it will be.
class NewTextScreen extends StatefulWidget {
  const NewTextScreen(this.lessonId, {super.key});

  final int lessonId;

  @override
  State<NewTextScreen> createState() => _NewTextScreenState();
}

class _NewTextScreenState extends State<NewTextScreen> {
  var _kind = TextKind.story;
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
                    kind: _kind,
                    parts: _parts,
                  )
                : SendWordsScreen(widget.lessonId, _length, kind: _kind),
          ),
        ),
      ),
      children: [
        ModelHint(otherwise: Text(l10n.newTextIntro, style: AppText.body)),
        GroupTitle(l10n.textKind),
        ChoiceTiles([
          for (final kind in TextKind.values)
            (
              title: kindName(l10n, kind),
              subtitle: switch (kind) {
                TextKind.story => l10n.oneNarrator,
                TextKind.dialogue => l10n.womanAndMan,
              },
              picture: KindPicture(AppTheme.of(context), kind),
              isSelected: kind == _kind,
              onTap: () => setState(() => _kind = kind),
            ),
        ]),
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
    this.kind = TextKind.story,
    this.parts = 1,
    this.isRewrite = false,
  });

  final int lessonId;
  final TextLength length;
  final TextKind kind;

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
    return AiRequestScreen<({List<TextAnswer> texts, AiChoice author})>(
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
        GroupTitle(l10n.kindAndLength),
        Text(
          '${kindName(l10n, kind)}, '
          '${isSeries ? l10n.ofParts(parts) : lengthName(l10n, length).toLowerCase()}',
          style: AppText.body,
        ),
        if (isSeries)
          Text(
            l10n.oneRequest,
            style: AppText.sub.copyWith(color: AppTheme.of(context).ink2),
          ),
        GroupTitle(l10n.languages),
        Text('${learning.label} → ${hint.label}', style: AppText.body),
        GroupTitle(l10n.instructions),
        Instruction(
          isSeries
              ? other.isEmpty
                    ? l10n.seriesTask(kind.name, parts)
                    : l10n.seriesTaskTwoLists(kind.name, parts)
              : other.isEmpty
              ? l10n.textTask(kind.name)
              : l10n.textTaskTwoLists(kind.name),
          full: textInstruction(
            learning.englishName,
            hint.englishName,
            length,
            kind: kind,
            twoLists: other.isNotEmpty,
            parts: parts,
          ),
        ),
      ],
      waiting: isSeries ? l10n.writingSeries : l10n.writingText(kind.name),
      waitingText: isSeries
          ? l10n.writingSeriesWait(parts)
          : l10n.writingTextWait,
      noKeyText: l10n.noKeyForText,
      unfitModelText: l10n.unfitModelForText,
      isText: true,
      closesAll: !isRewrite,
      writeStory: kind == TextKind.story
          ? null
          : () => Navigator.pushReplacement(
              context,
              AppPageRoute<void>(
                builder: (_) => SendWordsScreen(
                  lessonId,
                  length,
                  parts: parts,
                  isRewrite: isRewrite,
                ),
              ),
            ),
      request: (provider, model, cancel) async => (
        author: (provider: provider, model: model),
        texts: await ai.writeText(
          provider: provider,
          model: model,
          items: main,
          other: other,
          learning: learning.englishName,
          hint: (code: hint.code, name: hint.englishName),
          kind: kind,
          length: length,
          parts: parts,
          cancel: cancel,
        ),
      ),
      next: (answer) =>
          LessonTextScreen(lessonId, askedParts: parts, author: answer.author, [
            for (final answer in answer.texts)
              LessonText(
                title: answer.title,
                body: answer.text,
                translation: answer.translation,
                translationLanguage: hint.code,
                length: length,
                used: usedWords([
                  findWords(
                    answer.text,
                    terms,
                    names: [?answer.dialogue?.woman, ?answer.dialogue?.man],
                  ),
                ]),
                total: items.length,
                dialogue: answer.dialogue,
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

/// A sheet of ink with lines of a story, or two drops with what each of the two says.
class KindPicture extends CustomPainter {
  const KindPicture(this.c, this.kind);

  final AppColors c;
  final TextKind kind;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / Sizes.kindPicture.width);
    final lines = Path();
    switch (kind) {
      case TextKind.story:
        // From the edge, like the texts under it.
        canvas
          ..translate(-15, 0)
          ..drawPath(
            Path()
              ..moveTo(20, 5)
              ..cubicTo(34, 1, 66, 2, 78, 5)
              ..relativeCubicTo(5, 9, 4, 36, 1, 45)
              ..relativeCubicTo(-14, 4, -46, 4, -60, 0)
              ..relativeCubicTo(-4, -10, -4, -36, 1, -45)
              ..close(),
            Paint()..color = c.blot,
          );
        lines
          ..moveTo(31, 17)
          ..relativeLineTo(35, 0)
          ..moveTo(31, 28)
          ..relativeLineTo(35, 0)
          ..moveTo(31, 39)
          ..relativeLineTo(20, 0);
      case TextKind.dialogue:
        canvas
          ..drawPath(
            Path()
              ..moveTo(10, 5)
              ..relativeCubicTo(12, -4, 38, -4, 47, 0)
              ..relativeCubicTo(5, 7, 5, 20, 0, 26)
              ..relativeCubicTo(-9, 3, -23, 3, -32, 2)
              ..relativeCubicTo(-4, 5, -9, 7, -15, 7)
              ..relativeCubicTo(3, -3, 4, -6, 3, -9)
              ..relativeCubicTo(-7, -4, -8, -20, -3, -26)
              ..close(),
            Paint()..color = c.blot,
          )
          ..drawPath(
            Path()
              ..moveTo(42, 24)
              ..relativeCubicTo(12, -4, 34, -3, 43, 0)
              ..relativeCubicTo(5, 7, 4, 18, 0, 23)
              ..relativeCubicTo(0, 3, 1, 5, 3, 7)
              ..relativeCubicTo(-6, 0, -10, -2, -13, -5)
              ..relativeCubicTo(-10, 2, -24, 2, -32, -1)
              ..relativeCubicTo(-5, -6, -5, -18, -1, -24)
              ..close(),
            Paint()..color = c.pink,
          );
        lines
          ..moveTo(20, 14)
          ..relativeLineTo(26, 0)
          ..moveTo(54, 34)
          ..relativeLineTo(20, 0);
    }
    canvas.drawPath(
      lines,
      Paint()
        ..color = c.onBlot
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(KindPicture old) => c != old.c || kind != old.kind;
}
