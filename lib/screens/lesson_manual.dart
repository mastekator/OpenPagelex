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
import '../widgets/language_text.dart';
import '../widgets/nav_bar.dart';
import '../widgets/pressable.dart';
import '../widgets/row_group.dart';
import '../widgets/speak_button.dart';
import 'word_editor.dart';

/// Opens [ManualLessonScreen] over the tabs and returns what it closes with.
Future<int?> createLessonByHand(BuildContext context) =>
    Navigator.of(context, rootNavigator: true).push(
      AppPageRoute<int>(
        fullscreenDialog: true,
        builder: (_) => const ManualLessonScreen(),
      ),
    );

/// A new lesson without photos and AI. Everything stays in memory until it is saved; then the
/// screen closes with the id of the lesson, but only if the user saved it to go on with it.
class ManualLessonScreen extends StatefulWidget {
  const ManualLessonScreen({super.key});

  @override
  State<ManualLessonScreen> createState() => _ManualLessonScreenState();
}

class _ManualLessonScreenState extends State<ManualLessonScreen> {
  final _title = TextEditingController();
  final _words = <ItemInput>[];

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  bool get _hasTitle => _title.text.trim().isNotEmpty;
  bool get _canSave => _hasTitle && _words.isNotEmpty;

  int _create() => AppScope.of(context).store.createLesson(_title.text, _words);

  void _save() {
    // A second tap while the screen is closing must not add another lesson.
    if (!ModalRoute.of(context)!.isCurrent) return;
    Navigator.pop(context, _create());
  }

  Future<void> _leave() async {
    final l10n = AppLocalizations.of(context);
    final save = await askToSave(
      context,
      title: _canSave ? l10n.saveLessonQuestion : l10n.lessonNotSaved,
      text: _canSave
          ? l10n.saveLessonText(_words.length)
          : _hasTitle
          ? l10n.lessonNeedsWords
          : l10n.lessonNeedsName,
      canSave: _canSave,
    );
    if (save == null || !mounted) return;
    if (save) _create();
    Navigator.pop(context);
  }

  void _add() {
    _hideKeyboard();
    showWordEditor(context, onSave: (word) => setState(() => _words.add(word)));
  }

  void _edit(int index) {
    _hideKeyboard();
    showWordEditor(
      context,
      word: _words[index],
      onSave: (word) => setState(() => _words[index] = word),
      onDelete: () => setState(() => _words.removeAt(index)),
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
          footer: AppButton(
            _words.isEmpty ? l10n.save : l10n.saveWords(_words.length),
            work: true,
            onTap: _canSave ? _save : null,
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
                    Row(
                      children: [
                        Expanded(
                          child: Pressable(
                            onTap: () => _edit(i),
                            child: Container(
                              constraints: const BoxConstraints(
                                minHeight: Sizes.row,
                              ),
                              padding: const EdgeInsets.symmetric(
                                vertical: Space.s12,
                              ),
                              alignment: AlignmentDirectional.centerStart,
                              child: WordSummary(word, style: AppText.answer),
                            ),
                          ),
                        ),
                        if (hasVoice ?? false) SpeakButton(word.term),
                      ],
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
