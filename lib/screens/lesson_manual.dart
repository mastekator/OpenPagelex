import 'package:flutter/widgets.dart';

import '../app_scope.dart';
import '../data/models.dart';
import '../l10n/app_localizations.dart';
import '../theme/theme.dart';
import '../widgets/app_button.dart';
import '../widgets/app_field.dart';
import '../widgets/app_page.dart';
import '../widgets/app_page_route.dart';
import '../widgets/dialogs.dart';
import '../widgets/nav_bar.dart';
import '../widgets/row_group.dart';
import '../widgets/speak_button.dart';
import '../widgets/try_save.dart';
import '../widgets/word_row.dart';
import 'word_editor.dart';

/// Opens [ManualLessonScreen] over the tabs and returns what it closes with.
Future<int?> createLessonByHand(BuildContext context, {int? draftId}) =>
    Navigator.of(context, rootNavigator: true).push(
      AppPageRoute<int>(
        fullscreenDialog: true,
        builder: (_) => ManualLessonScreen(draftId: draftId),
      ),
    );

/// A new lesson without photos and AI. Every change goes into a draft right away: the phone may
/// close the app at any moment. The screen closes with the id of the lesson if it was saved.
class ManualLessonScreen extends StatefulWidget {
  const ManualLessonScreen({super.key, this.draftId});

  /// What was entered before, null to start from nothing.
  final int? draftId;

  @override
  State<ManualLessonScreen> createState() => _ManualLessonScreenState();
}

class _ManualLessonScreenState extends State<ManualLessonScreen> {
  late final _store = AppScope.of(context).store;

  /// Null while nothing is entered.
  late int? _draftId = widget.draftId;
  late final _opened = switch (widget.draftId) {
    null => null,
    final id => _store.manualDraft(id),
  };
  late final _title = TextEditingController(text: _opened?.title)
    ..addListener(_onTitle);
  late String _savedTitle = _opened?.title ?? '';

  /// The user knows that the title is not saved: not to be told on every letter.
  bool _isTitleLost = false;
  late List<ItemInput> _words = _opened?.words ?? const [];

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  bool get _hasTitle => _title.text.trim().isNotEmpty;
  bool get _canSave => _hasTitle && _words.isNotEmpty;

  void _saveDraft(List<ItemInput> words, {bool notify = true}) {
    _draftId = _store.saveManualDraft(
      _draftId,
      _title.text,
      words,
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
      () => _saveDraft(_words, notify: false),
      tell: !_isTitleLost,
    )) {
      _isTitleLost = true;
    }
  }

  /// The draft goes first: if it cannot be saved, the panel of the word stays open.
  void _setWords(List<ItemInput> words) {
    _saveDraft(words);
    setState(() => _words = words);
  }

  /// The keyboard may still correct the title while the screen is closing. That must not bring
  /// the draft back.
  void _close([int? lessonId]) {
    _title.removeListener(_onTitle);
    Navigator.pop(context, lessonId);
  }

  void _save() {
    // A second tap while the screen is closing must not add another lesson.
    if (!ModalRoute.of(context)!.isCurrent) return;
    int? id;
    if (trySave(
      context,
      () => id = _store.createLesson(_title.text, _words, draftId: _draftId),
    )) {
      _close(id);
    }
  }

  Future<void> _leave() async {
    final l10n = AppLocalizations.of(context);
    final keep = await askToKeepDraft(
      context,
      title: l10n.keepDraftQuestion,
      text: l10n.keepDraftText,
      stay: l10n.keepEditing,
    );
    if (keep == null || !mounted) return;
    if (keep) {
      // Again, now for the list of lessons too.
      if (trySave(context, () => _saveDraft(_words))) _close();
      return;
    }
    final id = _draftId;
    // The draft stays in the list if it cannot be deleted. The user can still leave.
    if (id == null ||
        trySave(context, () => _store.deleteDraft(id), onClosed: _close)) {
      _close();
    }
  }

  void _add() {
    _hideKeyboard();
    showWordEditor(context, onSave: (word) => _setWords([..._words, word]));
  }

  void _edit(int index) {
    _hideKeyboard();
    showWordEditor(
      context,
      word: _words[index],
      onSave: (word) => _setWords([..._words]..[index] = word),
      onDelete: () => _setWords([..._words]..removeAt(index)),
    );
  }

  /// Otherwise it comes back for the name after every word.
  void _hideKeyboard() => FocusManager.instance.primaryFocus?.unfocus();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final hasVoice = AppScope.of(context).hasSystemVoice;
    return ListenableBuilder(
      listenable: _title,
      builder: (context, _) => PopScope(
        canPop: !_hasTitle && _words.isEmpty,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _leave();
        },
        child: AppPage(
          title: l10n.newLesson,
          work: true,
          leading: NavButton(
            l10n.cancel,
            onTap: () => Navigator.maybePop(context),
          ),
          footer: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: Space.s8,
            children: [
              if (_words.isNotEmpty && !_hasTitle)
                Semantics(
                  liveRegion: true,
                  // Grows as the button does, to leave room for the field above the keyboard.
                  child: DisplayTextScale(
                    child: Text(
                      l10n.addLessonName,
                      textAlign: TextAlign.center,
                      style: AppText.foot.copyWith(
                        color: AppTheme.of(context).warn,
                      ),
                    ),
                  ),
                ),
              AppButton(
                _words.isEmpty ? l10n.save : l10n.saveWords(_words.length),
                work: true,
                onTap: _canSave ? _save : null,
              ),
            ],
          ),
          children: [
            AppField(
              label: l10n.lessonName,
              controller: _title,
              placeholder: l10n.lessonNameExample,
            ),
            GroupTitle(l10n.words),
            if (_words.isEmpty)
              Text(
                l10n.firstWord,
                style: AppText.sub.copyWith(color: AppTheme.of(context).ink2),
              )
            else
              RowGroup(
                children: [
                  for (final (i, word) in _words.indexed)
                    WordRow(
                      word,
                      onTap: () => _edit(i),
                      trailing: hasVoice ?? false
                          ? SpeakButton(word.term)
                          : null,
                    ),
                ],
              ),
            AppButton(
              l10n.addWord,
              kind: AppButtonKind.quiet,
              icon: 'plus',
              onTap: _add,
            ),
          ],
        ),
      ),
    );
  }
}
