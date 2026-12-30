import 'package:flutter/widgets.dart';

import '../app_scope.dart';
import '../data/models.dart';
import '../l10n/app_localizations.dart';
import '../study/answer_check.dart';
import '../theme/theme.dart';
import '../widgets/app_button.dart';
import '../widgets/app_field.dart';
import '../widgets/app_page.dart';
import '../widgets/app_switch.dart';
import '../widgets/dialogs.dart';
import '../widgets/measure_text.dart';
import '../widgets/nav_bar.dart';
import '../widgets/note.dart';
import '../widgets/pressable.dart';
import '../widgets/row_group.dart';
import '../widgets/speak_button.dart';
import '../widgets/swipe_to_delete.dart';
import '../widgets/try_save.dart';
import '../widgets/word_row.dart';
import 'photos.dart' show openDraft;
import 'word_editor.dart';

/// Keeps its identity while [word] is replaced by edited ones.
class _Row {
  _Row(this.word);

  FoundWord word;
}

/// The words the AI has found, to be corrected and saved as a lesson or into one. Every change
/// goes into the draft right away: the phone may close the app at any moment.
class CheckScreen extends StatefulWidget {
  const CheckScreen(this.draftId, {super.key, this.onSaved});

  final int draftId;

  /// See [openDraft].
  final ValueChanged<int>? onSaved;

  @override
  State<CheckScreen> createState() => _CheckScreenState();
}

class _CheckScreenState extends State<CheckScreen> {
  late final _store = AppScope.of(context).store;
  late final _hints = _store.hintLanguages;
  late final _answer = _store.draftWords(widget.draftId)!;

  /// The lesson to add the words to, null for a new one.
  late final _lesson = _store
      .drafts()
      .firstWhere((draft) => draft.id == widget.draftId)
      .lesson;
  late final _title = TextEditingController(text: _answer.title)
    ..addListener(_onTitle);
  late String _savedTitle = _answer.title;

  /// The user knows that the title is not saved: not to be told on every letter.
  bool _isTitleLost = false;
  late final _rows = [for (final word in _answer.words) _Row(word)];
  late Map<String, Lesson> _known = _findKnown();

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  /// Reads every saved word, so only after a word of the list has changed.
  Map<String, Lesson> _findKnown() =>
      _store.lessonsWithTerms([for (final row in _rows) row.word.term]);

  bool _isIncluded(_Row row) =>
      !_known.containsKey(row.word.term) || (row.word.isOn ?? false);

  /// Different translations from the photos, only into the present hint languages.
  Iterable<MapEntry<String, List<String>>> _others(FoundWord word) => [
    for (final code in _hints)
      if (word.otherTranslations[code] case final texts?) MapEntry(code, texts),
  ];

  bool _isDoubtful(_Row row) =>
      row.word.doubt != null ||
      _others(row.word).isNotEmpty ||
      _known.containsKey(row.word.term) && row.word.isOn == null;

  void _saveDraft(List<FoundWord> words, {bool notify = true}) {
    _store.saveDraftWords(
      widget.draftId,
      WordsAnswer(
        title: _title.text,
        words: words,
        isComplete: _answer.isComplete,
      ),
      notify: notify,
    );
    _savedTitle = _title.text;
    _isTitleLost = false;
  }

  /// The field also reports every move of the cursor.
  void _onTitle() {
    if (_title.text == _savedTitle) return;
    if (!trySave(
      context,
      () => _saveDraft([for (final row in _rows) row.word], notify: false),
      tell: !_isTitleLost,
    )) {
      _isTitleLost = true;
    }
  }

  /// The draft goes first: if it cannot be saved, the panel of the word stays open.
  void _add(ItemInput input) {
    final word = _checked(input);
    _saveDraft([for (final row in _rows) row.word, word]);
    setState(() {
      _rows.add(_Row(word));
      _known = _findKnown();
    });
  }

  void _replace(_Row row, FoundWord word) {
    _saveDraft([for (final r in _rows) r == row ? word : r.word]);
    setState(() {
      final isRenamed = word.term != row.word.term;
      row.word = word;
      if (isRenamed) _known = _findKnown();
    });
  }

  void _remove(_Row row) {
    _saveDraft([
      for (final r in _rows)
        if (r != row) r.word,
    ]);
    setState(() => _rows.remove(row));
  }

  /// The user has seen the word: nothing is doubtful about it any more. The decision about a
  /// known word is only for this word, so another term needs a new one.
  FoundWord _checked(ItemInput input, [FoundWord? old]) {
    final isSame =
        old != null && normalizeAnswer(old.term) == normalizeAnswer(input.term);
    return FoundWord(
      input.term,
      translations: input.translations,
      note: input.note,
      otherTranslations: const {},
      doubt: null,
      isOn: isSame
          ? old.isOn ?? (_known.containsKey(old.term) ? false : null)
          : null,
    );
  }

  void _toggle(_Row row) {
    final word = row.word;
    _replace(
      row,
      FoundWord(
        word.term,
        translations: word.translations,
        note: word.note,
        otherTranslations: word.otherTranslations,
        doubt: word.doubt,
        isOn: !(word.isOn ?? false),
      ),
    );
  }

  void _addNew() {
    _hideKeyboard();
    showWordEditor(context, onSave: _add);
  }

  Future<bool> _edit(_Row row, {({String title, String button})? step}) async {
    // While the last panel was closing, the words could be saved or another panel opened.
    if (!ModalRoute.of(context)!.isCurrent) return false;
    _hideKeyboard();
    final l10n = AppLocalizations.of(context);
    final word = row.word;
    return showWordEditor(
      context,
      word: word,
      step: step,
      notes: [
        if (word.doubt case final reason?)
          Note.warning('${l10n.aiNotSureText}\n\u2068$reason\u2069'),
        for (final text in _otherTexts(word)) Note.warning(text),
        if (_known[word.term] case final lesson?)
          Note.book(
            word.isOn ?? false
                ? l10n.alreadyIn(_isolate(lesson.title))
                : l10n.alreadyInText(_isolate(lesson.title)),
          ),
      ],
      onSave: (input) => _replace(row, _checked(input, word)),
      onDelete: () => _remove(row),
    );
  }

  /// Leads through the words that are doubtful now. A word may become doubtful again on the
  /// way, that is for the next time.
  Future<void> _checkDoubtful() async {
    final l10n = AppLocalizations.of(context);
    final rows = _rows.where(_isDoubtful).toList();
    for (final (i, row) in rows.indexed) {
      final goOn = await _edit(
        row,
        step: (
          title: l10n.checkStep(i + 1, rows.length),
          button: i + 1 < rows.length ? l10n.next : l10n.done,
        ),
      );
      if (!goOn || !mounted) return;
    }
  }

  void _save() {
    // A second tap while the screen is closing must not save the words again.
    if (!ModalRoute.of(context)!.isCurrent) return;
    final words = [
      for (final row in _rows)
        if (_isIncluded(row)) row.word,
    ];
    late final int id;
    final isSaved = trySave(context, () {
      if (_lesson case final lesson?) {
        id = lesson.id;
        _store.addItems(id, words, draftId: widget.draftId);
      } else {
        id = _store.createLesson(_title.text, words, draftId: widget.draftId);
      }
    });
    if (!isSaved) return;
    Navigator.pop(context);
    widget.onSaved?.call(id);
  }

  Future<void> _leave() async {
    final l10n = AppLocalizations.of(context);
    final keep = await askToKeepDraft(
      context,
      title: _rows.isEmpty ? l10n.keepDraftQuestion : l10n.keepWordsQuestion,
      // Without words the draft opens with its photos, to be sent again.
      text: _rows.isEmpty
          ? l10n.keepPhotosText
          : l10n.keepWordsText(_rows.length),
      stay: l10n.keepChecking,
    );
    if (keep == null || !mounted) return;
    void close() => Navigator.pop(context);
    final isDone = keep
        // Again, now for the list of lessons too.
        ? trySave(context, () => _saveDraft([for (final r in _rows) r.word]))
        // The draft stays in the list if it cannot be deleted. The user can still leave.
        : trySave(
            context,
            () => _store.deleteDraft(widget.draftId),
            onClosed: close,
          );
    if (isDone) close();
  }

  /// Otherwise it comes back for the name after every word.
  void _hideKeyboard() => FocusManager.instance.primaryFocus?.unfocus();

  /// A title may be in any language, so its first letter sets the direction.
  String _isolate(String title) => '\u2068$title\u2069';

  List<String> _otherTexts(FoundWord word) {
    final l10n = AppLocalizations.of(context);
    final languages = AppScope.of(context).languages;
    return [
      for (final MapEntry(key: code, value: texts) in _others(word))
        l10n.otherTranslation(
          languages[code].nameIn(l10n.localeName),
          texts.map(languages[code].isolate).join(', '),
        ),
    ];
  }

  Widget _row(_Row row, {required bool hasVoice}) {
    final l10n = AppLocalizations.of(context);
    final word = row.word;
    final lesson = _known[word.term];
    final isIncluded = _isIncluded(row);
    return SwipeToDelete(
      key: ObjectKey(row),
      radius: BorderRadius.circular(Radii.mark),
      // The panel of the word has a button for it.
      isOneButton: false,
      confirm: () => confirmWordRemoval(context, word),
      onDelete: () => trySave(context, () => _remove(row)),
      child: WordRow(
        word,
        isOff: !isIncluded,
        marks: [
          if (word.doubt != null) WordMark.doubt(l10n.aiNotSure),
          for (final text in _otherTexts(word)) WordMark.doubt(text),
          if (lesson != null)
            WordMark.known(l10n.alreadyIn(_isolate(lesson.title))),
        ],
        onTap: () => _edit(row),
        trailing: lesson != null
            ? Pressable(
                label: l10n.addAnyway,
                toggled: isIncluded,
                onTap: () => trySave(context, () => _toggle(row)),
                child: SizedBox(
                  height: Sizes.touch,
                  child: Center(child: AppSwitch(isIncluded)),
                ),
              )
            : hasVoice
            ? SpeakButton(word.term)
            : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final hasVoice = AppScope.of(context).hasSystemVoice ?? false;
    final toCheck = _rows.where(_isDoubtful).length;
    final toSave = _rows.where(_isIncluded).length;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _leave();
      },
      child: AppPage(
        title: l10n.checkWords,
        work: true,
        leading: NavButton(
          l10n.close,
          onTap: () => Navigator.maybePop(context),
        ),
        // The list is long: a letter in the title changes only the button.
        footer: ListenableBuilder(
          listenable: _title,
          builder: (context, _) => AppButton(
            toSave == 0 ? l10n.save : l10n.saveWords(toSave),
            work: true,
            onTap:
                toSave > 0 && (_lesson != null || _title.text.trim().isNotEmpty)
                ? _save
                : null,
          ),
        ),
        children: [
          if (!_answer.isComplete) ...[
            Note.warning(l10n.notAllFound),
            const SizedBox(height: Space.s16),
          ],
          if (_lesson case final lesson?)
            RowGroup(
              children: [AppRow(l10n.lessonName, subtitle: lesson.title)],
            )
          else
            AppField(
              label: l10n.lessonName,
              controller: _title,
              placeholder: l10n.lessonNameExample,
            ),
          _ListTitle(
            l10n.wordCount(_rows.length),
            button: toCheck == 0
                ? null
                : NavButton(
                    l10n.checkCount(toCheck),
                    strong: true,
                    wraps: true,
                    onTap: _checkDoubtful,
                  ),
          ),
          if (_rows.isNotEmpty)
            RowGroup(
              children: [
                for (final row in _rows) _row(row, hasVoice: hasVoice),
              ],
            ),
          AppButton(
            l10n.addWord,
            kind: AppButtonKind.quiet,
            icon: 'plus',
            onTap: _addNew,
          ),
        ],
      ),
    );
  }
}

/// [button] is in the line of the title, or below when both do not fit there. Its text is in line
/// with the edge of the list, without the margin of the button.
class _ListTitle extends StatelessWidget {
  const _ListTitle(this.text, {required this.button});

  final String text;
  final NavButton? button;

  @override
  Widget build(BuildContext context) {
    final title = GroupTitle(text);
    final button = this.button;
    if (button == null) return title;
    return LayoutBuilder(
      builder: (context, box) {
        final width =
            measureText(context, text, title.style).line +
            button.width(context);
        if (width + 1 > box.maxWidth) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              title,
              Transform.translate(
                offset: const Offset(-Space.s8, 0),
                // No word is split.
                child: MediaQuery.withClampedTextScaling(
                  maxScaleFactor: FittingText.maxScale(
                    context,
                    [(button.label, button.style)],
                    size: button.style.fontSize!,
                    width: box.maxWidth - 2 * Space.s8,
                  ),
                  child: button,
                ),
              ),
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Expanded(child: title),
            Transform.translate(
              offset: const Offset(Space.s8, 0),
              child: button,
            ),
          ],
        );
      },
    );
  }
}
