import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart' show clampDouble, listEquals;
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../app_scope.dart';
import '../data/disk_full.dart';
import '../data/languages.dart';
import '../data/models.dart';
import '../l10n/app_localizations.dart';
import '../study/find_words.dart';
import '../theme/theme.dart';
import '../widgets/app_button.dart';
import '../widgets/app_page.dart';
import '../widgets/app_page_route.dart';
import '../widgets/dialogs.dart';
import '../widgets/language_text.dart';
import '../widgets/nav_bar.dart';
import '../widgets/speak_button.dart';
import '../widgets/try_save.dart';
import 'new_text.dart';

/// The panel of a word and the place it shows, which changes while the panel is open.
typedef _OpenPanel = ({GlobalKey key, ValueNotifier<FoundWords> place});

/// A text of the AI to read, saved or not saved yet. An unsaved one lives only here.
class LessonTextScreen extends StatefulWidget {
  const LessonTextScreen(this.lessonId, this.text, {super.key});

  final int lessonId;
  final LessonText text;

  @override
  State<LessonTextScreen> createState() => _LessonTextScreenState();
}

class _LessonTextScreenState extends State<LessonTextScreen> {
  late LessonText _text = widget.text;
  bool _isTranslated = false;
  bool _isReading = false;

  /// Null as soon as the panel starts to leave.
  _OpenPanel? _open;

  /// Whether the last touch above the panel has met the text on its way.
  bool _metMotion = false;

  /// Empty space under the text, so its last lines can move above the panel.
  double _room = 0;

  final _body = GlobalKey<_BodyState>();
  final _translation = GlobalKey();

  /// Where the bottom buttons start on the screen.
  double get _footerTop =>
      MediaQuery.sizeOf(context).height -
      MediaQuery.paddingOf(_body.currentContext!).bottom;

  Future<void> _scrollTo(double offset) async {
    final position = PrimaryScrollController.of(context).position;
    final target = clampDouble(offset, 0, position.maxScrollExtent);
    if (target == position.pixels) return;
    if (AppScope.of(context).reduceMotion) {
      position.jumpTo(target);
    } else {
      await position.animateTo(
        target,
        duration: Motion.scroll,
        curve: Curves.easeOutCubic,
      );
    }
  }

  Future<void> _toggleTranslation() async {
    setState(() => _isTranslated = !_isTranslated);
    if (!_isTranslated) return;
    await WidgetsBinding.instance.endOfFrame;
    // The new label may change the height of the buttons, which the page learns a frame later.
    await WidgetsBinding.instance.endOfFrame;
    final box = _translation.currentContext?.findRenderObject() as RenderBox?;
    if (!mounted || box == null) return;
    final top = box.localToGlobal(Offset.zero).dy;
    final line =
        MediaQuery.textScalerOf(context).scale(AppText.body.fontSize!) *
        AppText.body.height!;
    // The start of the translation is high enough here to show two lines.
    final lowest = _footerTop - min(box.size.height, line * 2);
    if (top <= lowest) return;
    final barBottom = MediaQuery.paddingOf(_body.currentContext!).top;
    final goal = max(barBottom, min(lowest, (barBottom + _footerTop) / 2));
    await _scrollTo(PrimaryScrollController.of(context).offset + top - goal);
  }

  Future<void> _read() async {
    setState(() => _isReading = true);
    // Without the id of a word the text never goes to the cloud voice.
    await AppScope.of(context).speech
        .speak(_text.body, owner: ModalRoute.of(context));
    if (mounted) setState(() => _isReading = false);
  }

  void _stop() =>
      AppScope.of(context).speech.stop(owner: ModalRoute.of(context));

  Future<void> _openWords(FoundWords place, List<Item> items) async {
    if (_open case final open?) {
      if (place.spot == open.place.value.spot) return;
      // The observer stops the voice only when a panel opens or closes.
      AppScope.of(context).speech.stop();
      setState(() => open.place.value = place);
      return _showAbovePanel(open);
    }
    final open = (key: GlobalKey(), place: ValueNotifier(place));
    setState(() => _open = open);
    final closed = showAppSheet<void>(
      context,
      title: items[place.words.first].term,
      under: GestureDetector(
        excludeFromSemantics: true,
        onTap: _closePanel,
        child: Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: _touchPage,
        ),
      ),
      builder: (context) {
        final panel = ValueListenableBuilder(
          key: open.key,
          valueListenable: open.place,
          // With the key a new word does not get the waiting or the failure of the last one.
          builder: (_, place, _) => _WordPanel(key: ValueKey(place.spot), [
            for (final i in place.words) items[i],
          ]),
        );
        return AppScope.of(context).reduceMotion
            ? panel
            : AnimatedSize(
                duration: Motion.scroll,
                curve: Curves.easeOutCubic,
                alignment: Alignment.topCenter,
                child: panel,
              );
      },
    );
    unawaited(_showAbovePanel(open));
    await closed;
    if (!mounted) return;
    setState(() => _open = null);
    if (_room == 0) return;
    final position = PrimaryScrollController.of(context).position;
    await _scrollTo(min(position.pixels, position.maxScrollExtent - _room));
    // The next panel may be open already.
    if (mounted && _open == null) setState(() => _room = 0);
  }

  /// A tap above the panel that has not chosen a word. If it has stopped the text, that is all.
  void _closePanel() {
    if (_open == null || _metMotion) return;
    Navigator.of(context, rootNavigator: true).maybePop();
  }

  /// Passes a touch above the panel on to the text, which scrolls and finds the word by itself.
  /// The buttons of the page get nothing.
  void _touchPage(PointerDownEvent event) {
    final scrollable = Scrollable.of(_body.currentContext!);
    final list = scrollable.context.findRenderObject();
    final page = context.findRenderObject()! as RenderBox;
    List<HitTestEntry> hits([double dy = 0]) {
      final result = BoxHitTestResult();
      result.addWithPaintTransform(
        transform: page.getTransformTo(null),
        position: event.position.translate(0, dy),
        hitTest: (result, position) => page.hitTest(result, position: position),
      );
      final path = result.path.toList();
      return path.any((hit) => hit.target == list) ? path : [];
    }

    void touch(Iterable<HitTestEntry> hits) {
      for (final hit in hits) {
        // Like GestureBinding: every target gets the touch in its own coordinates.
        final original = event.original ?? event;
        hit.target.handleEvent(
          (original as PointerDownEvent).transformed(hit.transform),
          hit,
        );
      }
    }

    _metMotion = scrollable.position.isScrollingNotifier.value;
    final path = hits();
    touch(path);
    if (path.isEmpty || path.any((hit) => hit.target is TextSpan)) return;
    // The space between two lines belongs to no word. Fonts leave no more than this on each side.
    const style = AppText.reading;
    final reach =
        MediaQuery.textScalerOf(context).scale(style.fontSize!) *
        (style.height! - 1) /
        2;
    // While the text moves, its words cannot be hit. This touch has just stopped it.
    for (final dy in [if (_metMotion) 0.0, -reach, reach]) {
      final words = hits(dy).where(
        (hit) => switch (hit.target) {
          TextSpan(:final recognizer) => recognizer != null,
          _ => false,
        },
      );
      if (words.isNotEmpty) return touch(words);
    }
  }

  /// Makes room to scroll the whole text above the panel, and moves the text if the panel hides
  /// the end of the chosen place.
  Future<void> _showAbovePanel(_OpenPanel open) async {
    final place = open.place.value;
    bool isCurrent() => _open == open && open.place.value == place;
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted || !isCurrent()) return;
    // The final height, even if the panel is still growing.
    final height = open.key.currentContext?.size?.height;
    if (height == null) return;
    final footerTop = _footerTop;
    final screen = MediaQuery.sizeOf(context).height;
    // Never less than before: the text would jump.
    final room = max(_room, height - (screen - footerTop));
    if (room > _room) {
      setState(() => _room = room);
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted || !isCurrent()) return;
    }
    // A low panel leaves a part of the bottom buttons above it.
    final top = min(screen - height, footerTop);
    final bottom = _body.currentState!.bottomOf(place);
    if (bottom <= top) return;
    final position = PrimaryScrollController.of(context).position;
    await _scrollTo(position.pixels + bottom - (top - Space.s12));
  }

  /// Returns false if the text could not be saved and the user went on reading.
  Future<bool> _save() async {
    final store = AppScope.of(context).store;
    // Null after a second tap in a row: it is saved already.
    while (_text.id == null) {
      final bool isFull;
      try {
        final id = store.addText(widget.lessonId, _text);
        setState(() => _text = _text.withId(id));
        return true;
      } on Exception catch (error, stack) {
        isFull = isDiskFullFor('a text of the AI', error, stack);
      }
      final again = await _askToRetry(isFull: isFull);
      if (!again || !mounted) return false;
    }
    return true;
  }

  Future<bool> _askToRetry({required bool isFull}) async {
    final l10n = AppLocalizations.of(context);
    final again = await showAppAlert<bool>(
      context,
      title: isFull ? l10n.noSpace : l10n.textNotSaved,
      text: isFull
          ? '${l10n.noSpaceText} ${l10n.textStaysHere}'
          : l10n.textStaysHere,
      buttons: (context) => [
        AppButton(
          l10n.tryAgain,
          work: true,
          onTap: () => Navigator.pop(context, true),
        ),
        AppButton(
          l10n.keepReading,
          kind: AppButtonKind.quiet,
          onTap: () => Navigator.pop(context),
        ),
      ],
    );
    return again ?? false;
  }

  Future<void> _leave() async {
    final l10n = AppLocalizations.of(context);
    final save = await askToSave(
      context,
      title: l10n.saveTextQuestion,
      text: l10n.saveTextText,
      canSave: true,
      stay: l10n.keepReading,
    );
    if (save == null || !mounted) return;
    if (save && !await _save() || !mounted) return;
    Navigator.pop(context);
  }

  Future<void> _delete() async {
    final l10n = AppLocalizations.of(context);
    final store = AppScope.of(context).store;
    final confirmed = await confirmDelete(
      context,
      title: l10n.deleteTextQuestion,
      text: l10n.deleteTextText,
      action: l10n.delete,
    );
    if (!confirmed || !mounted) return;
    if (trySave(context, () => store.deleteText(_text.id!))) {
      Navigator.pop(context);
    }
  }

  void _rewrite() => Navigator.push(
    context,
    AppPageRoute<void>(
      builder: (_) =>
          SendWordsScreen(widget.lessonId, _text.length, isRewrite: true),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final AppScopeData(:store, :languages, :hasSystemVoice) = AppScope.of(
      context,
    );
    final learning = languages[store.learningLanguage!];
    final items = store.items(widget.lessonId);
    final isSaved = _text.id != null;
    final translate = _isTranslated ? l10n.hideTranslation : l10n.translation;
    final last = isSaved ? l10n.delete : l10n.rewrite;
    final buttons = ButtonPair(
      labels: [translate, last],
      canStack: true,
      children: [
        AppButton(
          translate,
          kind: AppButtonKind.secondary,
          work: true,
          onTap: _toggleTranslation,
        ),
        AppButton(
          last,
          kind: isSaved ? AppButtonKind.danger : AppButtonKind.secondary,
          work: true,
          onTap: isSaved ? _delete : _rewrite,
        ),
      ],
    );
    return PopScope(
      canPop: isSaved,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _leave();
      },
      child: AppPage(
        title: _text.name,
        heading: LanguageText(_text.name, learning, style: AppText.wordL),
        work: true,
        leading: NavButton.back(l10n.texts),
        trailing: !(hasSystemVoice ?? false)
            ? null
            : _isReading
            ? NavButton(l10n.stopReading, onTap: _stop)
            : NavButton.icon('say', l10n.readText, onTap: _read),
        footer: isSaved
            ? buttons
            : Column(
                spacing: Space.s12,
                children: [
                  AppButton(l10n.saveToLesson, work: true, onTap: _save),
                  buttons,
                ],
              ),
        children: [
          Text(
            l10n.wordsUsed(_text.used, _text.total),
            style: AppText.sub.copyWith(color: AppTheme.of(context).ink2),
          ),
          const SizedBox(height: Space.s16),
          // One child of the list: the end of a long text is laid out together with its start.
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Body(
                key: _body,
                _text.body,
                learning,
                places: findWords(_text.body, [
                  for (final item in items) item.term,
                ]),
                open: _open?.place.value,
                onTap: (place) => _openWords(place, items),
              ),
              if (_isTranslated) ...[
                const SizedBox(height: Space.s24),
                LanguageText(
                  key: _translation,
                  _text.translation,
                  languages[_text.translationLanguage],
                  style: AppText.body,
                ),
              ],
              SizedBox(height: _room),
            ],
          ),
        ],
      ),
    );
  }
}

/// The text with a colored mark under every word of the lesson.
class _Body extends StatefulWidget {
  const _Body(
    this.text,
    this.language, {
    super.key,
    required this.places,
    required this.open,
    required this.onTap,
  });

  final String text;
  final Language language;
  final List<FoundWords> places;
  final FoundWords? open;
  final ValueChanged<FoundWords> onTap;

  @override
  State<_Body> createState() => _BodyState();
}

class _BodyState extends State<_Body> {
  final _paragraph = GlobalKey();

  /// One for each place, by its number.
  final _taps = <TapGestureRecognizer>[];

  @override
  void dispose() {
    for (final tap in _taps) {
      tap.dispose();
    }
    super.dispose();
  }

  /// Where the mark of [place] ends on the screen.
  double bottomOf(FoundWords place) {
    final (:start, :length) = place.spot;
    final chars = widget.text.characters;
    final from = chars.take(start).string.length;
    final text =
        _paragraph.currentContext!.findRenderObject()! as RenderParagraph;
    final range = TextRange(
      start: from,
      end: from + chars.getRange(start, start + length).string.length,
    );
    return text.localToGlobal(_markLines(text, range).last.bottomLeft).dy;
  }

  TapGestureRecognizer _tap(int index) {
    while (_taps.length <= index) {
      final i = _taps.length;
      _taps.add(
        TapGestureRecognizer()..onTap = () => widget.onTap(widget.places[i]),
      );
    }
    return _taps[index];
  }

  @override
  Widget build(BuildContext context) {
    final c = AppTheme.of(context);
    final chars = widget.text.characters.toList();
    final spans = <TextSpan>[];
    final marks = <({TextRange range, Color color})>[];
    var next = 0, offset = 0;
    void add(int end, {Color? color, Color? mark, TapGestureRecognizer? tap}) {
      final text = chars.sublist(next, end).join();
      spans.add(
        TextSpan(
          text: text,
          style: color == null ? null : TextStyle(color: color),
          recognizer: tap,
        ),
      );
      if (mark != null) {
        final range = TextRange(start: offset, end: offset + text.length);
        marks.add((range: range, color: mark));
      }
      next = end;
      offset += text.length;
    }

    for (final (i, place) in widget.places.indexed) {
      final (:start, :length) = place.spot;
      final isOpen = place.spot == widget.open?.spot;
      add(start);
      add(
        start + length,
        color: isOpen ? c.onLink : c.onMark,
        mark: isOpen ? c.link : c.mark,
        tap: _tap(i),
      );
    }
    add(chars.length);
    return CustomPaint(
      painter: _MarkPainter(_paragraph, marks),
      child: Text.rich(
        key: _paragraph,
        TextSpan(locale: widget.language.locale, children: spans),
        locale: widget.language.locale,
        textDirection: widget.language.direction,
        style: AppText.reading,
      ),
    );
  }
}

/// The mark under [range], a rectangle for each line.
List<Rect> _markLines(RenderParagraph text, TextRange range) {
  // A space may come from another font and be a box of its own: one mark for each line.
  final lines = <Rect>[];
  for (final box in text.getBoxesForSelection(
    TextSelection(baseOffset: range.start, extentOffset: range.end),
  )) {
    final rect = box.toRect();
    if (lines.isNotEmpty && rect.top < lines.last.bottom) {
      lines.last = lines.last.expandToInclude(rect);
    } else {
      lines.add(rect);
    }
  }
  return [for (final line in lines) line.inflate(Space.s4 / 2)];
}

/// Paints under the text and not with a text style, which has no round corners.
class _MarkPainter extends CustomPainter {
  _MarkPainter(this.paragraph, this.marks);

  final GlobalKey paragraph;
  final List<({TextRange range, Color color})> marks;

  @override
  void paint(Canvas canvas, Size size) {
    final text =
        paragraph.currentContext!.findRenderObject()! as RenderParagraph;
    for (final (:range, :color) in marks) {
      for (final line in _markLines(text, range)) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(line, const Radius.circular(Radii.mark)),
          Paint()..color = color,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_MarkPainter old) => !listEquals(marks, old.marks);
}

/// The words behind one mark: usually one, more if they are spelled the same.
class _WordPanel extends StatelessWidget {
  const _WordPanel(this.items, {super.key});

  final List<Item> items;

  @override
  Widget build(BuildContext context) {
    final AppScopeData(:store, :languages, :hasVoice) = AppScope.of(context);
    return AppSheet(
      children: [
        for (final (i, item) in items.indexed) ...[
          Row(
            children: [
              Expanded(
                child: LanguageText(
                  item.term,
                  languages[store.learningLanguage!],
                  style: AppText.wordL,
                ),
              ),
              if (hasVoice ?? false) SpeakButton(item.term, itemId: item.id),
              if (i == 0)
                NavButton.icon(
                  'close',
                  AppLocalizations.of(context).close,
                  onTap: () => Navigator.maybePop(context),
                ),
            ],
          ),
          Translations(item, color: AppTheme.of(context).ink),
        ],
      ],
    );
  }
}
