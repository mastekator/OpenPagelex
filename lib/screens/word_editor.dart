import 'package:flutter/widgets.dart';

import '../app_scope.dart';
import '../data/models.dart';
import '../l10n/app_localizations.dart';
import '../speech/speech.dart';
import '../study/schedule.dart';
import '../theme/theme.dart';
import '../widgets/app_button.dart';
import '../widgets/app_field.dart';
import '../widgets/dialogs.dart';
import '../widgets/language_text.dart';
import '../widgets/nav_bar.dart';
import '../widgets/note.dart';
import '../widgets/row_group.dart';
import '../widgets/speak_button.dart';
import '../widgets/try_save.dart';
import '../widgets/word_levels.dart';

/// Panel to edit a saved word, with a button that deletes it.
void editWord(BuildContext context, Item item) {
  final store = AppScope.of(context).store;
  showWordEditor(
    context,
    word: item,
    onSave: (word) => store.updateItem(item.id, word),
    onDelete: () => store.deleteItem(item.id),
  );
}

/// Panel to edit [word], or to enter a new one. It saves nothing itself: [onSave] and
/// [onDelete] are called just before it closes. If they throw, the user is told and the panel
/// stays open. [notes] stand above the fields.
///
/// As a [step] of several it has its own title and a large button to go on. The result is true
/// after that button and after deleting, false if the user has closed the panel.
Future<bool> showWordEditor(
  BuildContext context, {
  ItemInput? word,
  List<Widget> notes = const [],
  ({String title, String button})? step,
  required ValueChanged<ItemInput> onSave,
  VoidCallback? onDelete,
}) async {
  ModalRoute<Object?>? panel;
  final goOn = await showAppSheet<bool>(
    context,
    title: step?.title ?? AppLocalizations.of(context).word,
    builder: (context) {
      panel = ModalRoute.of(context);
      return _WordEditor(
        word: word,
        notes: notes,
        step: step,
        onSave: onSave,
        onDelete: onDelete,
      );
    },
  );
  if (step != null) {
    // The next panel has to wait for a frame without this one: otherwise Flutter 3.47.9 breaks
    // the tree of the screen reader when the page under both has changed.
    await panel?.completed;
    await WidgetsBinding.instance.endOfFrame;
  }
  return goOn ?? false;
}

/// Asks before [word] leaves its lesson or list. A word the AI has found is not saved yet, so it
/// is not deleted, only removed from the list.
Future<bool> confirmWordRemoval(BuildContext context, ItemInput word) {
  final l10n = AppLocalizations.of(context);
  final AppScopeData(:languages, :store) = AppScope.of(context);
  final term = languages[store.learningLanguage!].isolate(word.term);
  final isFound = word is FoundWord;
  return confirmDelete(
    context,
    title: isFound
        ? l10n.removeFromListQuestion(term)
        : l10n.deleteWordQuestion(term),
    // A word of an unsaved lesson has no cards yet.
    text: word is Item ? l10n.deleteWordText : null,
    action: isFound ? l10n.removeFound : l10n.delete,
  );
}

class _WordEditor extends StatefulWidget {
  const _WordEditor({
    required this.word,
    required this.notes,
    required this.step,
    required this.onSave,
    required this.onDelete,
  });

  final ItemInput? word;
  final List<Widget> notes;
  final ({String title, String button})? step;
  final ValueChanged<ItemInput> onSave;
  final VoidCallback? onDelete;

  @override
  State<_WordEditor> createState() => _WordEditorState();
}

class _WordEditorState extends State<_WordEditor> {
  late final _scope = AppScope.of(context);
  late final _learning = _scope.languages[_scope.store.learningLanguage!];
  late final _term = LanguageEditingController(
    _learning,
    text: widget.word?.term,
  );

  /// By language code, the main one first.
  late final _translations = {
    for (final code in _scope.store.hintLanguages)
      code: LanguageEditingController(
        _scope.languages[code],
        text: widget.word?.translations[code],
      ),
  };
  late final _note = TextEditingController(text: widget.word?.note);

  /// Null for a word that is not saved. It cannot change while the panel is open.
  late final _progress = switch (widget.word) {
    final Item item && Item(:final id) => (
      item: item,
      cards: _scope.store.cardsOf(id),
      mistakes: _scope.store.mistakesOf(id),
      today: dayNumber(_scope.now()),
    ),
    _ => null,
  };

  /// A new word is not blamed for a missing translation before the user gets to it.
  late bool _mainVisited = widget.word != null;

  @override
  void dispose() {
    _term.dispose();
    for (final controller in _translations.values) {
      controller.dispose();
    }
    _note.dispose();
    super.dispose();
  }

  bool get _canSave => _term.text.trim().isNotEmpty;

  bool get _edited =>
      _term.text.trim() != (widget.word?.term ?? '') ||
      _note.text.trim() != (widget.word?.note ?? '') ||
      _translations.entries.any(
        (e) => e.value.text.trim() != (widget.word?.translations[e.key] ?? ''),
      );

  void _save({bool goOn = true}) {
    // A second tap while the panel is closing must not add another word.
    if (!ModalRoute.of(context)!.isCurrent) return;
    final word = ItemInput(
      _term.text.trim(),
      translations: {
        for (final MapEntry(:key, :value) in _translations.entries)
          if (value.text.trim().isNotEmpty) key: value.text.trim(),
      },
      note: _note.text.trim(),
    );
    if (trySave(context, () => widget.onSave(word))) {
      Navigator.pop(context, goOn);
    }
  }

  Future<void> _leave() async {
    final l10n = AppLocalizations.of(context);
    final word = widget.word;
    final save = await askToSave(
      context,
      title: _canSave ? l10n.saveWordQuestion : l10n.wordNotSaved,
      text: !_canSave
          ? l10n.wordNeedsTerm
          : word == null
          ? l10n.newWordNotSaved
          : l10n.editedWord(_learning.isolate(word.term)),
      canSave: _canSave,
    );
    // Meanwhile the word could be saved, or the question asked again.
    if (save == null || !mounted || !ModalRoute.of(context)!.isCurrent) return;
    save ? _save(goOn: false) : Navigator.pop(context);
  }

  Future<void> _delete(ItemInput word) async {
    if (!await confirmWordRemoval(context, word) || !mounted) return;
    if (trySave(context, widget.onDelete!)) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final _WordEditor(:word, :step) = widget;
    final main = _translations.keys.first;
    final AppScopeData(:hasVoice, :hasSystemVoice) = AppScope.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([
        _term,
        ..._translations.values,
        _note,
        _scope.speech,
      ]),
      builder: (context, _) {
        final term = _term.text.trim();
        // An edited word is not saved yet.
        final itemId = word is Item && word.term == term ? word.id : null;
        final canSpeak = itemId == null ? hasSystemVoice : hasVoice;
        return PopScope(
          canPop: !_edited,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) _leave();
          },
          child: AppSheet(
            bar: NavBar(
              leading: NavButton(
                step == null ? l10n.cancel : l10n.close,
                onTap: () => Navigator.maybePop(context),
              ),
              title: step?.title ?? l10n.word,
              showTitle: true,
              readAloud: true,
              trailing: step == null
                  ? NavButton(
                      l10n.done,
                      strong: true,
                      onTap: _canSave ? _save : null,
                    )
                  : null,
            ),
            children: [
              ...widget.notes,
              if (_progress case (
                :final item,
                :final cards,
                :final mistakes,
                :final today,
              ))
                WordLevels(
                  item,
                  cards,
                  hasMain: item.translations.containsKey(main),
                  mistakes: mistakes,
                  today: today,
                ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: AppField(
                      label: _learning.label,
                      controller: _term,
                      language: _learning,
                      strong: true,
                      autocorrect: false,
                      autofocus: word == null,
                      next: true,
                    ),
                  ),
                  if ((canSpeak ?? false) && _canSave)
                    SpeakButton(term, itemId: itemId),
                ],
              ),
              if (itemId != null &&
                  (_scope.speech.hasCloudVoice ?? false) &&
                  _scope.speech.hasRecording(itemId, term))
                _RecordAgain(itemId, term),
              for (final MapEntry(key: code, value: controller)
                  in _translations.entries)
                Focus(
                  canRequestFocus: false,
                  skipTraversal: true,
                  onFocusChange: (focused) {
                    if (code == main && !focused) {
                      setState(() => _mainVisited = true);
                    }
                  },
                  child: AppField(
                    label: code == main
                        ? l10n.mainLanguage(controller.language.label)
                        : controller.language.label,
                    controller: controller,
                    language: controller.language,
                    autocorrect: false,
                    next: true,
                    error:
                        code == main &&
                            _mainVisited &&
                            controller.text.trim().isEmpty
                        ? l10n.noMainTranslation
                        : null,
                  ),
                ),
              AppField(label: l10n.note, controller: _note),
              if (word is Item)
                Text(
                  l10n.progressStays,
                  style: AppText.foot.copyWith(
                    color: AppTheme.of(context).ink2,
                  ),
                ),
              if (step != null)
                AppButton(
                  step.button,
                  work: true,
                  onTap: _canSave ? _save : null,
                ),
              if (word != null)
                AppButton(
                  word is FoundWord ? l10n.removeFromList : l10n.deleteWord,
                  kind: AppButtonKind.danger,
                  onTap: () => _delete(word),
                ),
            ],
          ),
        );
      },
    );
  }
}

/// Asks for a new recording of a saved word at once, whatever happens to the panel later.
class _RecordAgain extends StatefulWidget {
  const _RecordAgain(this.itemId, this.term);

  final int itemId;
  final String term;

  @override
  State<_RecordAgain> createState() => _RecordAgainState();
}

class _RecordAgainState extends State<_RecordAgain> {
  late final _speech = AppScope.of(context).speech;
  bool _isWaiting = false, _isDone = false;
  SpeechResult? _failure;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Of a panel that was closed meanwhile.
    final running = _speech.recordingAgain(widget.itemId, widget.term);
    if (running != null && !_isWaiting) _wait(running);
  }

  Future<void> _wait(Future<SpeechResult?> result) async {
    setState(() => _isWaiting = true);
    final failure = await result;
    if (!mounted) return;
    setState(() {
      _isWaiting = false;
      _isDone = failure == null;
      _failure = failure;
    });
    final panel = ModalRoute.of(context)!;
    final state = WidgetsBinding.instance.lifecycleState;
    if (_isDone &&
        // Neither closed nor under a question.
        panel.isCurrent &&
        (state == null || state == AppLifecycleState.resumed)) {
      await _speech.speak(widget.term, itemId: widget.itemId, owner: panel);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    if (_isWaiting) {
      return MergeSemantics(
        child: Semantics(
          liveRegion: true,
          child: AppRow(
            l10n.recordingAgain,
            subtitle: l10n.oldRecordingPlays,
            isWaiting: true,
          ),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_isDone) Note.good(l10n.newRecordingReady),
        if (_failure case final failure?)
          Note.failure(
            '${l10n.downloadStopped(failure.name)}.',
            l10n.oldRecordingStays,
          ),
        AppRow(
          l10n.recordAgain,
          subtitle: l10n.recordAgainText,
          icon: 'redo',
          isAction: true,
          onTap: () => _wait(_speech.recordAgain(widget.itemId, widget.term)),
        ),
      ],
    );
  }
}
