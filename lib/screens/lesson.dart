import 'package:flutter/widgets.dart';

import '../app_scope.dart';
import '../data/models.dart';
import '../data/store.dart';
import '../l10n/app_localizations.dart';
import '../theme/theme.dart';
import '../widgets/app_button.dart';
import '../widgets/app_card.dart';
import '../widgets/app_field.dart';
import '../widgets/app_page.dart';
import '../widgets/dialogs.dart';
import '../widgets/language_text.dart';
import '../widgets/nav_bar.dart';
import '../widgets/row_group.dart';
import '../widgets/speak_button.dart';
import '../widgets/try_save.dart';
import 'exercises.dart';
import 'photos.dart';
import 'review.dart';
import 'word_editor.dart';

Future<bool> confirmDeleteLesson(BuildContext context, Lesson lesson) {
  final l10n = AppLocalizations.of(context);
  final hasDraft = AppScope.of(context).store
      .drafts()
      .any((draft) => draft.lesson?.id == lesson.id);
  return confirmDelete(
    context,
    // The title may be in any language, so its first letter sets the direction.
    title: l10n.deleteLessonQuestion('\u2068${lesson.title}\u2069'),
    text: [
      l10n.deleteLessonText(lesson.itemCount),
      if (hasDraft) l10n.deleteLessonDraft,
    ].join(' '),
    action: l10n.delete,
  );
}

class LessonScreen extends StatefulWidget {
  const LessonScreen(this.id, {super.key});

  final int id;

  @override
  State<LessonScreen> createState() => _LessonScreenState();
}

class _LessonScreenState extends State<LessonScreen> {
  Lesson? _lesson;
  List<Item> _items = const [];

  /// A deleted lesson stays as it was while its screen is closing.
  void _load(Store store) {
    final found = store.lessons().where((l) => l.id == widget.id).firstOrNull;
    if (found == null) return;
    _lesson = found;
    _items = store.items(widget.id);
  }

  Future<void> _openMenu(Lesson lesson) async {
    final l10n = AppLocalizations.of(context);
    // The panel closes with what to do next.
    final action = await showAppSheet<VoidCallback>(
      context,
      title: lesson.title,
      builder: (context) => AppSheet(
        title: lesson.title,
        children: [
          Column(
            children: [
              AppRow(
                l10n.addByPhoto,
                icon: 'cam',
                onTap: () => Navigator.pop(context, _addByPhoto),
              ),
              const Hairline(),
              AppRow(
                l10n.addWord,
                icon: 'plus',
                onTap: () => Navigator.pop(context, _addWord),
              ),
              const Hairline(),
              AppRow(
                l10n.rename,
                icon: 'pen',
                onTap: () => Navigator.pop(context, () => _rename(lesson)),
              ),
            ],
          ),
          AppButton(
            l10n.deleteLesson,
            kind: AppButtonKind.danger,
            onTap: () => Navigator.pop(context, () => _delete(lesson)),
          ),
        ],
      ),
    );
    if (mounted) action?.call();
  }

  /// A lesson has one draft at most: the one that is already started opens.
  void _addByPhoto() {
    final draft = AppScope.of(context).store
        .drafts()
        .where((draft) => draft.lesson?.id == widget.id)
        .firstOrNull;
    if (draft != null) {
      openDraft(context, draft.id);
      return;
    }
    choosePhotoSource(
      context,
      title: AppLocalizations.of(context).addByPhoto,
      onSource: (source) => startDraft(context, source, lessonId: widget.id),
    );
  }

  void _addWord() {
    final store = AppScope.of(context).store;
    showWordEditor(
      context,
      onSave: (word) => store.addItems(widget.id, [word]),
    );
  }

  void _editWord(Item item) {
    final store = AppScope.of(context).store;
    showWordEditor(
      context,
      word: item,
      onSave: (word) => store.updateItem(item.id, word),
      onDelete: () => store.deleteItem(item.id),
    );
  }

  void _rename(Lesson lesson) {
    final store = AppScope.of(context).store;
    showAppSheet<void>(
      context,
      title: AppLocalizations.of(context).rename,
      builder: (_) => _RenameForm(
        title: lesson.title,
        onSave: (title) => store.renameLesson(lesson.id, title),
      ),
    );
  }

  Future<void> _delete(Lesson lesson) async {
    final store = AppScope.of(context).store;
    if (!await confirmDeleteLesson(context, lesson) || !mounted) return;
    if (trySave(context, () => store.deleteLesson(lesson.id))) {
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final AppScopeData(:store, :hasVoice) = AppScope.of(context);
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        _load(store);
        final lesson = _lesson!;
        final count = hasVoice == null
            ? 0
            : store.today(canSpeak: hasVoice, lessonId: widget.id).cards.length;
        final review = count == 0 ? l10n.startReview : l10n.reviewCount(count);
        return AppPage(
          title: lesson.title,
          leading: NavButton.back(l10n.lessons),
          trailing: NavButton.icon(
            'more',
            l10n.lessonActions,
            onTap: () => _openMenu(lesson),
          ),
          children: [
            if (_items.isEmpty) ...[
              Text(
                l10n.emptyLesson,
                style: AppText.sub.copyWith(color: AppTheme.of(context).ink2),
              ),
              AppButton(
                l10n.addWord,
                kind: AppButtonKind.quiet,
                icon: 'plus',
                onTap: _addWord,
              ),
            ] else ...[
              ButtonPair(
                labels: [review, l10n.exercises],
                canStack: true,
                children: [
                  AppButton(
                    review,
                    onTap: count == 0
                        ? null
                        : () => startReview(context, lessonId: widget.id),
                  ),
                  AppButton(
                    l10n.exercises,
                    kind: AppButtonKind.secondary,
                    onTap: () => showExercises(
                      context,
                      lessonId: widget.id,
                      from: l10n.lesson,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: Space.s20),
            ],
            for (final item in _items)
              Padding(
                key: ValueKey(item.id),
                padding: const EdgeInsets.only(bottom: Space.s8),
                child: AppCard(
                  onTap: () => _editWord(item),
                  trailing: hasVoice ?? false
                      ? SpeakButton(item.term, itemId: item.id)
                      : null,
                  child: WordSummary(item, style: AppText.wordM),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _RenameForm extends StatefulWidget {
  const _RenameForm({required this.title, required this.onSave});

  final String title;
  final ValueChanged<String> onSave;

  @override
  State<_RenameForm> createState() => _RenameFormState();
}

class _RenameFormState extends State<_RenameForm> {
  late final _title = TextEditingController(text: widget.title);

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  void _save() {
    if (trySave(context, () => widget.onSave(_title.text))) {
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return ListenableBuilder(
      listenable: _title,
      builder: (context, _) => AppSheet(
        bar: NavBar(
          leading: NavButton(
            l10n.cancel,
            onTap: () => Navigator.maybePop(context),
          ),
          title: l10n.rename,
          showTitle: true,
          trailing: NavButton(
            l10n.done,
            strong: true,
            onTap: _title.text.trim().isEmpty ? null : _save,
          ),
        ),
        children: [
          AppField(label: l10n.lessonName, controller: _title, autofocus: true),
        ],
      ),
    );
  }
}
