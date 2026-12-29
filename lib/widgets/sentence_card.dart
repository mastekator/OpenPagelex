import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../app_scope.dart';
import '../l10n/app_localizations.dart';
import '../study/sentence_question.dart';
import '../theme/theme.dart';
import 'ink_cover.dart';
import 'language_text.dart';
import 'mark_painter.dart';

/// A sentence with its word highlighted, or with ink in its place, and its translation, which is
/// under ink too or comes with the answer. A seen word is a key that reads it aloud. A screen reader
/// is not told about the key: the button beside the sentence does the same.
class SentenceCard extends StatefulWidget {
  const SentenceCard(
    this.sentence, {
    super.key,
    required this.paragraph,
    required this.isAnswered,
    required this.translationKey,
    required this.wordComing,
    required this.onSay,
  });

  final AskedSentence sentence;

  /// Of the sentence without its translation.
  final GlobalKey paragraph;

  final bool isAnswered;

  /// Of the translation under ink. Null if there is no place for it before the answer.
  final GlobalKey? translationKey;

  /// From 0, only ink, to 1, the word in its place after the answer. Null if the word is seen
  /// from the beginning.
  final Animation<double>? wordComing;

  /// Reads the word aloud and completes when it is no longer read. Null if there is no voice: then
  /// the word does not look like a key.
  final Future<void> Function()? onSay;

  /// With a larger text the translation would push the answers off the screen: the answer panel
  /// has it instead.
  static bool hasTranslation(BuildContext context) =>
      MediaQuery.textScalerOf(context).scale(1) <= 1.3;

  @override
  State<SentenceCard> createState() => _SentenceCardState();
}

class _SentenceCardState extends State<SentenceCard>
    with SingleTickerProviderStateMixin {
  static const _padding = EdgeInsets.fromLTRB(
    Space.s16,
    Sizes.sentenceTop,
    Space.s16,
    Space.s16,
  );

  /// Stands for the word. A line may end before and after it, but not between it and a point.
  static const _missing = '\u3012';

  /// Goes before it, without any room and never on another line: at the start of a line half of
  /// the spacing of the first character moves the line, and here there is none.
  static const _lead = '$_missing\u2060';

  /// Stand on both sides of the word together with its room, so that a line ends there as it would
  /// without them: never between the word and its room or a point, and between letters only in a
  /// language that has no spaces.
  static const _side = '*', _room = '\u2060';

  /// Only the room is needed: the characters themselves have no size.
  static const _roomSize = .01;

  /// How deep the key of [_place] is: from 0 to 1, pressed.
  late final _sunk = AnimationController(vsync: this, duration: Motion.key);

  /// The place of the word that is or was the last to be down.
  int? _place;

  /// The place under a finger, and the one that is being read.
  int? _touched, _read;
  int _turn = 0;

  /// Where the seen word is.
  var _ranges = const <TextRange>[];

  bool get _isMissing => widget.wordComing != null && !widget.isAnswered;

  @override
  void didUpdateWidget(SentenceCard old) {
    super.didUpdateWidget(old);
    if (widget.sentence == old.sentence) return;
    _turn++;
    _touched = _read = null;
    _sunk.value = 0;
  }

  @override
  void dispose() {
    _sunk.dispose();
    super.dispose();
  }

  TickerFuture _sink(double depth, Duration duration) => _sunk.animateTo(
    depth,
    duration: AppScope.of(context).reduceMotion ? Duration.zero : duration,
  );

  void _move() {
    final place = _touched ?? _read;
    if (place != null && place != _place) {
      _sunk.value = 0;
      _place = place;
    }
    _sink(place == null ? 0 : 1, Motion.key);
  }

  Future<void> _say() async {
    final place = _touched, turn = ++_turn;
    // The question has changed under the finger.
    if (place == null) return;
    final isAgain = _read == place;
    _touched = null;
    _read = place;
    if (isAgain && !AppScope.of(context).reduceMotion) {
      unawaited(_sink(0, Motion.keyAgain).then((_) => _move()));
    } else {
      _move();
    }
    await widget.onSay!();
    if (!mounted || turn != _turn) return;
    _read = null;
    _move();
  }

  /// The place of the word that a touch at [position] of the card is for: the nearest one. A key
  /// that is down is touched where it was.
  int? _placeAt(Offset position) {
    final text =
        widget.paragraph.currentContext!.findRenderObject()! as RenderParagraph;
    final point = position - _padding.topLeft;
    final least = defaultTargetPlatform == TargetPlatform.android
        ? Sizes.touchAndroid
        : Sizes.touch;
    int? nearest;
    var distance = double.infinity;
    for (final (i, range) in _ranges.indexed) {
      for (final key in WordKeyPainter.keysOf(text, range)) {
        final area = Rect.fromCenter(
          center: key.center,
          width: max(least, key.width),
          height: max(least, key.height),
        );
        final away = Offset(
          point.dx - point.dx.clamp(key.left, key.right),
          point.dy - point.dy.clamp(key.top, key.bottom),
        ).distance;
        if (!area.contains(point) || away >= distance) continue;
        nearest = i;
        distance = away;
      }
    }
    return nearest;
  }

  /// The sentence with the word in all its places, or with room for ink there. A word that is down
  /// is not in it: [isSunk] is the same sentence with nothing else.
  Widget _text(
    BuildContext context, {
    required bool isMissing,
    bool isSunk = false,
    Key? key,
  }) {
    final SentenceCard(:sentence, :paragraph, :wordComing, :onSay) = widget;
    final c = AppTheme.of(context);
    final AppScopeData(:store, :languages) = AppScope.of(context);
    final language = languages[store.learningLanguage!];
    final l10n = AppLocalizations.of(context);
    final locale = Localizations.localeOf(context);
    final size = MediaQuery.textScalerOf(context)
        .scale(AppText.sentence.fontSize!);
    final coming = isMissing ? 1.0 : wordComing?.value ?? 1;
    final sunk = _sunk.value;
    final hidden = c.onMark.withValues(alpha: 0);
    final onMark = c.onMark.withValues(alpha: coming);
    final chars = sentence.body.characters.toList();
    final spans = <TextSpan>[];
    final marks = <TextMark>[];
    const room = TextSpan(
      text: _room,
      semanticsLabel: '',
      style: TextStyle(
        fontSize: _roomSize,
        letterSpacing: Sizes.keySide + Sizes.keyGap,
      ),
    );
    var next = 0, offset = 0;
    void add(int end, {bool isWord = false}) {
      final isGap = isWord && isMissing;
      final text = isGap ? _missing : chars.sublist(next, end).join();
      final isDown = isWord && !isGap && sunk > 0 && marks.length == _place;
      if (isWord) {
        final lead = isGap ? _lead : _side;
        spans.add(
          // Only read aloud.
          TextSpan(
            text: lead,
            semanticsLabel: isGap ? l10n.missingWord : '${l10n.highlighted} ',
            locale: locale,
            style: const TextStyle(fontSize: _roomSize),
          ),
        );
        offset += lead.length;
        if (!isGap) {
          spans.add(room);
          offset += _room.length;
        }
        final range = TextRange(start: offset, end: offset + text.length);
        marks.add((range: range, color: Color.lerp(c.blot, c.mark, coming)!));
      }
      spans.add(
        TextSpan(
          text: text,
          semanticsLabel: isGap ? '' : null,
          style: isGap
              ? TextStyle(
                  fontSize: _roomSize,
                  letterSpacing: size * (Sizes.missing + 2 * Sizes.missingSide),
                )
              : isWord
              ? TextStyle(
                  color: isDown == isSunk ? onMark : hidden,
                  fontWeight: FontWeight.w700,
                )
              : null,
        ),
      );
      next = end;
      offset += text.length;
      if (isWord && !isGap) {
        spans
          ..add(room)
          ..add(
            const TextSpan(
              text: _side,
              semanticsLabel: '',
              style: TextStyle(fontSize: _roomSize),
            ),
          );
        offset += _room.length + _side.length;
      }
    }

    for (final (:start, :length) in sentence.places) {
      add(start);
      add(start + length, isWord: true);
    }
    add(chars.length);
    final ranges = [for (final mark in marks) mark.range];
    if (!isMissing) _ranges = ranges;
    return CustomPaint(
      painter: isSunk
          ? null
          : isMissing
          ? _MissingPainter(paragraph, ranges, ink: c.spark, line: c.ink)
          : onSay == null
          ? MarkPainter(paragraph, marks, underline: onMark)
          : WordKeyPainter(
              paragraph,
              marks,
              edge: c.key.withValues(alpha: coming),
              down: c.keyDown,
              place: _place,
              sunk: sunk,
            ),
      child: Text.rich(
        key: key,
        TextSpan(locale: language.locale, children: spans),
        locale: language.locale,
        textDirection: language.direction,
        // A line with nothing but the ink is as high as any other.
        strutStyle: isMissing
            ? StrutStyle.fromTextStyle(
                DefaultTextStyle.of(context).style.merge(AppText.sentence),
              )
            : null,
        style: isSunk
            ? AppText.sentence.copyWith(color: hidden)
            : AppText.sentence,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = AppTheme.of(context);
    final languages = AppScope.of(context).languages;
    final SentenceCard(
      :sentence,
      :isAnswered,
      :translationKey,
      :wordComing,
      :onSay,
      :paragraph,
    ) = widget;
    final subStyle = AppText.sub.copyWith(color: c.ink2);
    final card = Container(
      padding: _padding,
      decoration: BoxDecoration(color: c.surf, borderRadius: Radii.sentence),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: Space.s8,
        children: [
          Stack(
            fit: StackFit.passthrough,
            children: [
              AnimatedBuilder(
                animation: Listenable.merge([wordComing, _sunk]),
                builder: (context, _) => Stack(
                  fit: StackFit.passthrough,
                  children: [
                    _text(context, key: paragraph, isMissing: _isMissing),
                    if (_sunk.value > 0)
                      Transform.translate(
                        offset: Offset(0, Sizes.keyEdge * _sunk.value),
                        child: ExcludeSemantics(
                          child: _text(context, isMissing: false, isSunk: true),
                        ),
                      ),
                  ],
                ),
              ),
              // With a short word there may be fewer lines: the card keeps its height.
              if (wordComing != null && isAnswered)
                Opacity(opacity: 0, child: _text(context, isMissing: true)),
            ],
          ),
          if (sentence.translation case final translation?
              when SentenceCard.hasTranslation(context))
            if (translationKey case final key?)
              InkCover(
                translation,
                languages[sentence.translationLanguage],
                style: subStyle,
                paragraph: key,
                isAnswered: isAnswered,
              )
            else if (isAnswered)
              LanguageText(
                translation,
                languages[sentence.translationLanguage],
                style: subStyle,
              ),
        ],
      ),
    );
    return Stack(
      fit: StackFit.passthrough,
      children: [
        card,
        // Over the card: the areas may go a little over the translation, which has touches of its
        // own.
        if (onSay != null && !_isMissing)
          Positioned.fill(
            child: GestureDetector(
              excludeFromSemantics: true,
              onTapDown: (details) {
                _touched = _placeAt(details.localPosition);
                _move();
              },
              onTapUp: (_) => _say(),
              // Comes also while the card is being taken away under a finger.
              onTapCancel: () => scheduleMicrotask(() {
                if (!mounted) return;
                _touched = null;
                _move();
              }),
              child: CustomPaint(painter: _KeyAreas(_placeAt)),
            ),
          ),
      ],
    );
  }
}

/// Draws nothing. Takes only the touches that are for a word: the others go to what is under it.
class _KeyAreas extends CustomPainter {
  _KeyAreas(this.placeAt);

  final int? Function(Offset position) placeAt;

  @override
  bool hitTest(Offset position) => placeAt(position) != null;

  @override
  void paint(Canvas canvas, Size size) {}

  @override
  bool shouldRepaint(_KeyAreas old) => false;
}

/// The word as a small key in every place: a face with an outline and a lower edge, which goes away
/// when the key is down.
class WordKeyPainter extends CustomPainter {
  WordKeyPainter(
    this.paragraph,
    this.marks, {
    required this.edge,
    required this.down,
    required this.place,
    required this.sunk,
  });

  final GlobalKey paragraph;
  final List<TextMark> marks;

  /// Color of the outline and the lower edge.
  final Color edge;

  /// Color of the face that is down.
  final Color down;

  /// Which of [marks] is down, and how far, from 0 to 1.
  final int? place;
  final double sunk;

  /// The key of a word on each of its lines, when it is up, without its lower edge. The space where
  /// a phrase goes on to the next line is not in it.
  static List<Rect> keysOf(RenderParagraph text, TextRange range) {
    final all = text.text.toPlainText(includeSemanticsLabels: false);
    final lines = <Rect>[];
    for (final word in RegExp(r'\S+').allMatches(range.textInside(all))) {
      for (final line in textLines(
        text,
        TextRange(start: range.start + word.start, end: range.start + word.end),
      )) {
        if (lines.isNotEmpty && line.top < lines.last.bottom) {
          lines.last = lines.last.expandToInclude(line);
        } else {
          lines.add(line);
        }
      }
    }
    return [
      for (final line in lines)
        Rect.fromLTRB(
          line.left - Sizes.keySide,
          line.top - Sizes.keyOver,
          line.right + Sizes.keySide,
          line.bottom + Sizes.keyOver,
        ),
    ];
  }

  @override
  void paint(Canvas canvas, Size size) {
    final text =
        paragraph.currentContext!.findRenderObject()! as RenderParagraph;
    for (final (i, (:range, :color)) in marks.indexed) {
      final depth = i == place ? sunk : 0.0;
      for (final key in keysOf(text, range)) {
        final up = Radii.key.toRRect(key);
        final face = up.shift(Offset(0, Sizes.keyEdge * depth));
        canvas
          ..drawRRect(
            up.shift(const Offset(0, Sizes.keyEdge)),
            Paint()..color = edge,
          )
          ..drawRRect(face, Paint()..color = Color.lerp(color, down, depth)!)
          ..drawRRect(
            face.deflate(Sizes.keyLine / 2),
            Paint()
              ..color = edge
              ..style = PaintingStyle.stroke
              ..strokeWidth = Sizes.keyLine,
          );
      }
    }
  }

  @override
  bool shouldRepaint(WordKeyPainter old) =>
      edge != old.edge ||
      down != old.down ||
      place != old.place ||
      sunk != old.sunk ||
      !listEquals(marks, old.marks);
}

/// Ink on a line in the place of every missing word.
class _MissingPainter extends CustomPainter {
  _MissingPainter(
    this.paragraph,
    this.places, {
    required this.ink,
    required this.line,
  });

  final GlobalKey paragraph;
  final List<TextRange> places;
  final Color ink, line;

  /// The width and the height that the shapes are drawn in.
  static const _box = Size(74, 30);
  static final _blot = Path()
    ..moveTo(14, 24)
    ..cubicTo(5, 23, 4, 13, 12, 11)
    ..cubicTo(12, 3, 22, 1, 27, 6)
    ..cubicTo(32, 0, 42, 0, 45, 6)
    ..cubicTo(52, 1, 63, 5, 60, 12)
    ..cubicTo(67, 15, 63, 24, 55, 23)
    ..cubicTo(50, 26, 44, 22, 38, 24)
    ..cubicTo(31, 27, 22, 26, 14, 24)
    ..close()
    ..addOval(Rect.fromCircle(center: const Offset(69.5, 8), radius: 2.6));

  @override
  void paint(Canvas canvas, Size size) {
    final text =
        paragraph.currentContext!.findRenderObject()! as RenderParagraph;
    for (final place in places) {
      for (final room in textLines(text, place)) {
        final em = room.width / (Sizes.missing + 2 * Sizes.missingSide);
        canvas
          ..save()
          // The room has no height and lies on the line of the text.
          ..translate(
            room.left + Sizes.missingSide * em,
            room.bottom - Sizes.missingOver * em,
          )
          ..scale(
            Sizes.missing * em / _box.width,
            (Sizes.missingOver + Sizes.missingUnder) * em / _box.height,
          )
          ..drawLine(
            const Offset(2, 27.5),
            const Offset(72, 27.5),
            Paint()
              ..color = line
              ..strokeWidth = 3
              ..strokeCap = StrokeCap.round,
          )
          ..drawPath(_blot, Paint()..color = ink)
          ..restore();
      }
    }
  }

  @override
  bool shouldRepaint(_MissingPainter old) =>
      ink != old.ink || line != old.line || !listEquals(places, old.places);
}

/// Points at the blot above the card. Its origin is the corner of the card.
class SentenceTailPainter extends CustomPainter {
  SentenceTailPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) => canvas.drawPath(
    (Path()
          ..moveTo(0, 16)
          ..cubicTo(4, 10, 5, 4, 2, 0)
          ..cubicTo(12, 3, 21, 9, 26, 16)
          ..close())
        .shift(const Offset(44, -13)),
    Paint()..color = color,
  );

  @override
  bool shouldRepaint(SentenceTailPainter old) => color != old.color;
}
