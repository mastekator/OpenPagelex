import 'package:flutter/foundation.dart' show listEquals;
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
import 'new_text.dart';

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

  /// The place whose panel is open.
  FoundWords? _open;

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
    if (_open != null) return;
    setState(() => _open = place);
    await showAppSheet<void>(
      context,
      title: items[place.words.first].term,
      dims: false,
      builder: (_) => _WordPanel([for (final i in place.words) items[i]]),
    );
    if (mounted) setState(() => _open = null);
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
    store.deleteText(_text.id!);
    Navigator.pop(context);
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
          onTap: () => setState(() => _isTranslated = !_isTranslated),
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
          _Body(
            _text.body,
            learning,
            places: findWords(_text.body, [
              for (final item in items) item.term,
            ]),
            open: _open,
            onTap: (place) => _openWords(place, items),
          ),
          if (_isTranslated) ...[
            const SizedBox(height: Space.s24),
            LanguageText(
              _text.translation,
              languages[_text.translationLanguage],
              style: AppText.body,
            ),
          ],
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
      for (final line in lines) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            line.inflate(Space.s4 / 2),
            const Radius.circular(Radii.mark),
          ),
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
  const _WordPanel(this.items);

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
