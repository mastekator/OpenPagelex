import 'package:flutter/widgets.dart';

import '../app_scope.dart';
import '../data/models.dart';
import '../l10n/app_localizations.dart';
import '../theme/theme.dart';
import '../widgets/app_button.dart';
import '../widgets/app_field.dart';
import '../widgets/dialogs.dart';
import '../widgets/language_text.dart';
import '../widgets/nav_bar.dart';
import '../widgets/speak_button.dart';

/// Panel to edit [word], or to enter a new one. It saves nothing itself: [onSave] and
/// [onDelete] are called just before it closes.
Future<void> showWordEditor(
  BuildContext context, {
  ItemInput? word,
  required ValueChanged<ItemInput> onSave,
  VoidCallback? onDelete,
}) => showAppSheet<void>(
  context,
  title: AppLocalizations.of(context).word,
  builder: (_) => _WordEditor(word: word, onSave: onSave, onDelete: onDelete),
);

class _WordEditor extends StatefulWidget {
  const _WordEditor({
    required this.word,
    required this.onSave,
    required this.onDelete,
  });

  final ItemInput? word;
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

  void _save() {
    // A second tap while the panel is closing must not add another word.
    if (!ModalRoute.of(context)!.isCurrent) return;
    widget.onSave(
      ItemInput(
        _term.text.trim(),
        translations: {
          for (final MapEntry(:key, :value) in _translations.entries)
            if (value.text.trim().isNotEmpty) key: value.text.trim(),
        },
        note: _note.text.trim(),
      ),
    );
    Navigator.pop(context);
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
    if (save == null || !mounted) return;
    save ? _save() : Navigator.pop(context);
  }

  Future<void> _delete(ItemInput word) async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await confirmDelete(
      context,
      title: l10n.deleteWordQuestion(_learning.isolate(word.term)),
      // A word of an unsaved lesson has no cards yet.
      text: word is Item ? l10n.deleteWordText : null,
      action: l10n.delete,
    );
    if (!confirmed || !mounted) return;
    widget.onDelete!();
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final word = widget.word;
    final main = _translations.keys.first;
    final AppScopeData(:hasVoice, :hasSystemVoice) = AppScope.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([_term, ..._translations.values, _note]),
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
                l10n.cancel,
                onTap: () => Navigator.maybePop(context),
              ),
              title: l10n.word,
              showTitle: true,
              trailing: NavButton(
                l10n.done,
                strong: true,
                onTap: _canSave ? _save : null,
              ),
            ),
            children: [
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
              AppField(
                label: l10n.note,
                controller: _note,
                placeholder: l10n.optional,
              ),
              if (word is Item)
                Text(
                  l10n.progressStays,
                  style: AppText.foot.copyWith(
                    color: AppTheme.of(context).ink2,
                  ),
                ),
              if (word != null)
                AppButton(
                  l10n.deleteWord,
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
