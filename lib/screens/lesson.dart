import 'dart:async';

import 'package:flutter/widgets.dart';

import '../ai/providers.dart';
import '../app_scope.dart';
import '../data/models.dart';
import '../data/store.dart';
import '../ink/ink_level.dart';
import '../l10n/app_localizations.dart';
import '../study/word_level.dart';
import '../theme/theme.dart';
import '../widgets/app_button.dart';
import '../widgets/app_card.dart';
import '../widgets/app_field.dart';
import '../widgets/app_icon.dart';
import '../widgets/app_page.dart';
import '../widgets/app_page_route.dart';
import '../widgets/dialogs.dart';
import '../widgets/language_text.dart';
import '../widgets/nav_bar.dart';
import '../widgets/part_summary.dart';
import '../widgets/pressable.dart';
import '../widgets/row_group.dart';
import '../widgets/segments.dart';
import '../widgets/speak_button.dart';
import '../widgets/store_builder.dart';
import '../widgets/swipe_to_delete.dart';
import '../widgets/try_save.dart';
import '../widgets/word_levels.dart';
import 'exercises.dart';
import 'lesson_text.dart';
import 'new_text.dart';
import 'no_voice.dart';
import 'photos.dart';
import 'review.dart';
import 'texts_offer.dart';
import 'voice_download_card.dart';
import 'word_editor.dart';
import 'words_to_fix.dart';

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
      if (lesson.textCount > 0) l10n.deleteLessonTexts(lesson.textCount),
      if (hasDraft) l10n.deleteLessonDraft,
    ].join(' '),
    action: l10n.delete,
  );
}

class LessonScreen extends StatefulWidget {
  const LessonScreen(this.id, {super.key, this.from});

  final int id;

  /// Where "back" leads, if not to the list of lessons.
  final String? from;

  @override
  State<LessonScreen> createState() => _LessonScreenState();
}

class _LessonScreenState extends State<LessonScreen> {
  Lesson? _lesson;
  List<Item> _items = const [];

  /// By the id of a word. Read together with the words, so the numbers match the list.
  Map<int, WordLevel> _levels = const {};
  List<LessonText> _texts = const [];
  bool _showsTexts = false;
  bool _offersTexts = false;

  /// The provider whose key is on the phone, as far as it has been read.
  AiProvider? _keyOf;

  /// The last reading of a key: an earlier one that ends after it is out of date.
  Future<String?>? _reading;
  bool _isSeen = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // The key can be changed only on another screen.
    final wasSeen = _isSeen;
    _isSeen = TickerMode.valuesOf(context).enabled;
    if (_isSeen && !wasSeen) unawaited(_readKey());
  }

  Future<void> _readKey() async {
    final AppScopeData(:store, :keys) = AppScope.of(context);
    final provider = chosenAi(store).provider;
    final reading = _reading = keys.read(provider.keySlot);
    final key = await reading;
    if (!mounted || reading != _reading) return;
    setState(() => _keyOf = key == null ? null : provider);
  }

  /// A deleted lesson stays as it was while its screen is closing.
  void _load(Store store) {
    final found = store.lessons().where((l) => l.id == widget.id).firstOrNull;
    if (found == null) return;
    final isFirst = _lesson == null;
    _lesson = found;
    _items = store.items(widget.id);
    _levels = store.wordLevels(widget.id);
    final texts = store.texts(widget.id);
    // A new text has been saved over this screen.
    if (!isFirst && texts.length > _texts.length) _showsTexts = true;
    _texts = texts;
    _offersTexts = store.offersTexts(widget.id);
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
                l10n.addFromPages,
                icon: 'pages',
                onTap: () => Navigator.pop(context, _addFromPages),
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
  void _addFromPages() {
    final draft = AppScope.of(context).store
        .drafts()
        .where((draft) => draft.lesson?.id == widget.id)
        .firstOrNull;
    if (draft != null) {
      openDraft(context, draft.id);
      return;
    }
    startDraft(
      context,
      title: AppLocalizations.of(context).addFromPages,
      lessonId: widget.id,
    );
  }

  void _addWord() {
    final store = AppScope.of(context).store;
    showWordEditor(
      context,
      onSave: (word) => store.addItems(widget.id, [word]),
    );
  }

  /// Over the tabs, like everything that is not a list of the lesson.
  void _push(Widget screen) => Navigator.of(
    context,
    rootNavigator: true,
  ).push(AppPageRoute<void>(builder: (_) => screen));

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

  /// Shown until it is closed or followed once, in any lesson.
  Widget _noVoiceTip(Store store) {
    final l10n = AppLocalizations.of(context);
    void markSeen() => store.setSetting(Setting.noVoiceTipSeen, '1');
    return AppCard(
      onTap: () {
        _push(const NoVoiceScreen());
        // Without space for the mark the instructions still open.
        trySave(context, markSeen, tell: false);
      },
      trailing: NavButton.icon(
        'close',
        l10n.hideTip,
        onTap: () => trySave(context, markSeen),
      ),
      child: Row(
        spacing: Space.s12,
        children: [
          // In very large text the words need the whole width.
          if (MediaQuery.textScalerOf(context).scale(1) <= 1.6)
            AppIcon('mute', color: AppTheme.of(context).ink2),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l10n.noVoiceTip, style: AppText.body),
                Text(
                  l10n.noVoiceTipAction,
                  style: AppText.headline.copyWith(
                    color: AppTheme.of(context).link,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Why there is nothing to review now.
  String _whyNothing(
    Store store, {
    required bool canSpeak,
    required bool needsMoreWords,
  }) {
    final l10n = AppLocalizations.of(context);
    if (needsMoreWords) return l10n.oneMoreWordText;
    if (_items.every((item) => item.translations.isEmpty)) {
      return l10n.noTranslations;
    }
    final tomorrow = store.tomorrow(canSpeak: canSpeak, lessonId: widget.id);
    return '${l10n.allDone}. ${l10n.tomorrow(tomorrow)}';
  }

  List<Widget> _wordList(bool hasVoice) {
    final l10n = AppLocalizations.of(context);
    return [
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
      ],
      for (final item in _items)
        Padding(
          key: ValueKey(item.id),
          padding: const EdgeInsets.only(bottom: Space.s8),
          child: _WordCard(
            item,
            _levels[item.id]!,
            hasVoice: hasVoice,
            onTap: () => editWord(context, item),
          ),
        ),
    ];
  }

  void _newText() =>
      AppScope.ifInApp(context, () => _push(NewTextScreen(widget.id)));

  List<Widget> _textList(Store store, {required bool isOffered}) {
    final l10n = AppLocalizations.of(context);
    final sub = AppText.sub.copyWith(color: AppTheme.of(context).ink2);
    final language = AppScope.of(context).languages[store.learningLanguage!];
    void open(LessonText text) => _push(LessonTextScreen(widget.id, [text]));
    Widget deletable(
      LessonText text, {
      required BorderRadius radius,
      bool hasOthers = false,
      required Widget child,
    }) => SwipeToDelete(
      key: ValueKey(text.id),
      radius: radius,
      confirm: () => confirmDeleteText(context, text, hasOthers: hasOthers),
      onDelete: () => trySave(context, () => store.deleteText(text.id!)),
      child: child,
    );
    // The parts of a series are next to each other and share a card.
    final cards = <List<LessonText>>[];
    for (final text in _texts) {
      final series = text.part?.series;
      if (series != null && series == cards.lastOrNull?.last.part?.series) {
        cards.last.add(text);
      } else {
        cards.add([text]);
      }
    }
    return [
      if (_texts.isEmpty && !isOffered) Text(l10n.noTexts, style: sub),
      for (final texts in cards)
        Padding(
          // The first part may be deleted, the series stays. Ids of texts are numbers too.
          key: switch (texts.first.part) {
            null => ValueKey(texts.first.id),
            final part => ValueKey('series ${part.series}'),
          },
          padding: const EdgeInsets.only(bottom: Space.s8),
          child: texts.first.part == null
              ? deletable(
                  texts.single,
                  radius: Radii.blobbyCard,
                  child: AppCard(
                    onTap: () => open(texts.single),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        LanguageText(
                          texts.single.name,
                          language,
                          style: AppText.wordM,
                        ),
                        Text(
                          l10n.textSummary(
                            kindName(l10n, texts.single.kind),
                            lengthName(l10n, texts.single.length).toLowerCase(),
                            texts.single.used,
                            texts.single.total,
                          ),
                          style: sub,
                        ),
                      ],
                    ),
                  ),
                )
              : AppCard(
                  hasRows: true,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final (i, text) in texts.indexed) ...[
                        if (i > 0)
                          const Padding(
                            padding: EdgeInsets.symmetric(
                              horizontal: Space.s16,
                            ),
                            child: Hairline(),
                          ),
                        deletable(
                          text,
                          radius: BorderRadius.zero,
                          hasOthers: texts.length > 1,
                          child: Pressable(
                            onTap: () => open(text),
                            focusLine: const FocusLine.wideRow(),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: Space.s16,
                                vertical: Space.s12,
                              ),
                              child: PartSummary(text),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
        ),
      AppButton(
        l10n.newText,
        kind: AppButtonKind.quiet,
        icon: 'plus',
        onTap: _items.isEmpty ? null : _newText,
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final AppScopeData(:store, :hasVoice) = AppScope.of(context);
    return StoreBuilder((context) {
      _load(store);
      final lesson = _lesson!;
      final today = hasVoice == null
          ? null
          : store.today(canSpeak: hasVoice, lessonId: widget.id);
      final count = today?.cards.length ?? 0;
      final isOffered =
          _offersTexts &&
          _items.isNotEmpty &&
          _keyOf == chosenAi(store).provider;
      final review = count == 0 ? l10n.startReview : l10n.reviewCount(count);
      return AppPage(
        title: lesson.title,
        leading: NavButton.back(widget.from ?? l10n.lessons),
        trailing: NavButton.icon(
          'more',
          l10n.lessonActions,
          onTap: () => _openMenu(lesson),
        ),
        children: [
          if (_items.isNotEmpty) ...[
            LessonLevels({
              for (final level in WordLevel.values)
                level: _levels.values.where((one) => one == level).length,
            }),
            const SizedBox(height: Space.s12),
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
            if (hasVoice != null && count == 0)
              Padding(
                padding: const EdgeInsets.only(top: Space.s8),
                child: Text(
                  _whyNothing(
                    store,
                    canSpeak: hasVoice,
                    needsMoreWords: today!.needsMoreWords,
                  ),
                  textAlign: TextAlign.center,
                  style: AppText.sub.copyWith(color: AppTheme.of(context).ink2),
                ),
              ),
            WordsToFixCard(widget.id),
            const SizedBox(height: Space.s20),
            if (hasVoice == false &&
                store.setting(Setting.noVoiceTipSeen) == null) ...[
              _noVoiceTip(store),
              const SizedBox(height: Space.s20),
            ],
          ],
          // Always one child, so that the card below keeps its state when the block goes away.
          Padding(
            padding: EdgeInsets.only(bottom: isOffered ? Space.s8 : 0),
            child: !isOffered
                ? null
                : TextsOffer(
                    hasOldTexts: _texts.isNotEmpty,
                    onCreate: _newText,
                    onDecline: () =>
                        trySave(context, () => store.declineTexts(widget.id)),
                  ),
          ),
          VoiceDownloadCard(
            widget.id,
            // Before the tabs there is as much room as after the card.
            gapInstead: isOffered ? Space.s20 - Space.s8 : 0,
            // In place of this lesson: "back" leads to the same place.
            onOpenLesson: (id) => Navigator.pushReplacement(
              context,
              AppPageRoute<void>(
                builder: (_) => LessonScreen(id, from: widget.from),
              ),
            ),
          ),
          Segments(
            [
              '${l10n.words} · ${_items.length}',
              '${l10n.texts} · ${_texts.length}',
            ],
            selected: _showsTexts ? 1 : 0,
            onSelect: (i) => setState(() => _showsTexts = i == 1),
          ),
          const SizedBox(height: Space.s12),
          ..._showsTexts
              ? _textList(store, isOffered: isOffered)
              : _wordList(hasVoice ?? false),
        ],
      );
    });
  }
}

class _WordCard extends StatelessWidget {
  const _WordCard(
    this.item,
    this.level, {
    required this.hasVoice,
    required this.onTap,
  });

  final Item item;
  final WordLevel level;
  final bool hasVoice;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    // Many words may change at once after a review.
    final mark = Transform.translate(
      offset: const Offset(-4, 0),
      child: LevelMark(level, isCalm: true),
    );
    final speaker = hasVoice ? SpeakButton(item.term, itemId: item.id) : null;
    final word = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        WordSummary(item, style: AppText.wordM),
        // Read after the word, which keeps the voices of its languages.
        Semantics(
          label: l10n.levelIs(levelName(l10n, level)),
          child: const SizedBox.shrink(),
        ),
      ],
    );
    if (pageEms(context) > 13) {
      return AppCard(
        onTap: onTap,
        trailing: speaker,
        child: Row(
          spacing: Space.s8,
          children: [
            mark,
            Expanded(child: word),
          ],
        ),
      );
    }
    // In very large text the word gets the whole width, under the mark and the speaker.
    return Stack(
      children: [
        AppCard(
          onTap: onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: Space.s4,
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: Sizes.touch),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  heightFactor: 1,
                  child: mark,
                ),
              ),
              word,
            ],
          ),
        ),
        if (speaker != null)
          PositionedDirectional(
            top: Space.s12 + 2,
            end: Space.s4,
            child: speaker,
          ),
      ],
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
    // A second tap while the panel is closing must not close the screen under it.
    if (!ModalRoute.of(context)!.isCurrent) return;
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
          readAloud: true,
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
