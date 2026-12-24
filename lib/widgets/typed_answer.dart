import 'dart:math';
import 'dart:ui' show BoxHeightStyle;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../data/languages.dart';
import '../l10n/app_localizations.dart';
import '../study/answer_check.dart';
import '../theme/theme.dart';
import 'app_button.dart';
import 'language_text.dart';
import 'measure_text.dart';

/// "I don't know" and "Check" side by side: one under the other they would hide the field on a
/// small phone with the keyboard open. The labels get smaller only when a word does not fit.
class TypingButtons extends StatelessWidget {
  const TypingButtons(
    this.field, {
    super.key,
    required this.onDontKnow,
    required this.onCheck,
  });

  final TextEditingController field;
  final VoidCallback onDontKnow;
  final VoidCallback onCheck;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final dontKnow = AppButton(
      l10n.dontKnow,
      kind: AppButtonKind.secondary,
      onTap: onDontKnow,
    );
    final check = ListenableBuilder(
      listenable: field,
      builder: (_, _) => AppButton(
        l10n.check,
        onTap: normalizeAnswer(field.text).isEmpty ? null : onCheck,
      ),
    );
    return DisplayTextScale(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final room =
              (constraints.maxWidth - Space.s12) / 2 - 2 * AppButton.padding;
          final longest = [
            for (final label in [l10n.dontKnow, l10n.check])
              measureText(context, label, AppText.button).word,
          ].reduce(max);
          final size = AppText.button.fontSize!;
          final scale = MediaQuery.textScalerOf(context).scale(size) / size;
          return MediaQuery.withClampedTextScaling(
            maxScaleFactor: scale * min(1, (room - 1) / longest),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: Space.s12,
                children: [
                  Expanded(child: dontKnow),
                  Expanded(child: check),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

/// The plate of an answer, chosen or typed. A raised one stands on a thick edge.
BoxDecoration answerDecoration({
  required Color? color,
  required Color border,
  required BorderRadius radius,
  bool isRaised = true,
}) {
  final side = BorderSide(color: border, width: 2);
  return BoxDecoration(
    color: color,
    borderRadius: radius,
    border: Border(
      top: side,
      left: side,
      right: side,
      bottom: isRaised ? side.copyWith(width: 6) : side,
    ),
  );
}

/// What the user typed, after it is checked.
class TypedText extends StatelessWidget {
  const TypedText(
    this.text,
    this.language, {
    super.key,
    required this.colors,
    this.typo,
  });

  final String text;
  final Language language;
  final ({Color face, Color text}) colors;
  final AnswerWithTypo? typo;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    child: Container(
      constraints: const BoxConstraints(minHeight: Sizes.optionLong),
      padding: const EdgeInsets.symmetric(
        horizontal: Space.s16,
        vertical: Space.s12,
      ),
      decoration: answerDecoration(
        color: colors.face,
        border: colors.text,
        radius: Radii.options.first,
      ),
      child: DefaultTextStyle.merge(
        textAlign: TextAlign.center,
        style: TextStyle(color: colors.text),
        child: Column(
          children: [
            Text(AppLocalizations.of(context).youTyped, style: AppText.foot),
            HighlightedText(
              text,
              language,
              spot: switch (typo) {
                final typo? when typo.highlightTyped => typo.inTyped,
                _ => null,
              },
              colors: colors,
              style: AppText.wordM,
            ),
          ],
        ),
      ),
    ),
  );
}

/// A word with the place of a typo, which is seen without colors too.
///
/// It is one paragraph and one font: otherwise letters that join would come apart.
class HighlightedText extends StatefulWidget {
  const HighlightedText(
    this.text,
    this.language, {
    super.key,
    required this.spot,
    required this.colors,
    required this.style,
  });

  final String text;
  final Language language;
  final TextSpot? spot;

  /// Of the panel under the text. The highlight swaps them.
  final ({Color face, Color text}) colors;
  final TextStyle style;

  @override
  State<HighlightedText> createState() => _HighlightedTextState();
}

class _HighlightedTextState extends State<HighlightedText> {
  final _paragraph = GlobalKey();

  @override
  Widget build(BuildContext context) {
    final HighlightedText(:text, :language, :spot, :colors, :style) = widget;
    if (spot == null) return LanguageText(text, language, style: style);
    final chars = text.characters;
    final before = chars.getRange(0, spot.start).string;
    final hit = chars.getRange(spot.start, spot.start + spot.length);
    final letters = hit.string.trim();
    final start = before.length + hit.string.indexOf(letters);
    return Padding(
      padding: const EdgeInsets.only(bottom: _PlatePainter.below),
      child: CustomPaint(
        foregroundPainter: _PlatePainter(
          _paragraph,
          plate: TextRange(
            start: before.length,
            end: before.length + hit.string.length,
          ),
          underline: TextRange(start: start, end: start + letters.length),
          colors: colors,
        ),
        child: Text.rich(
          key: _paragraph,
          TextSpan(
            locale: language.locale,
            children: [
              TextSpan(text: before),
              for (final char in hit)
                _isSpace(char)
                    ? TextSpan(text: '⎵', semanticsLabel: char)
                    : TextSpan(text: char),
              TextSpan(text: chars.getRange(spot.start + spot.length).string),
            ],
          ),
          locale: language.locale,
          textDirection: language.direction,
          style: style,
        ),
      ),
    );
  }
}

/// Covers [plate] of the paragraph with one plate and draws the text again on it, in the color of
/// the panel. A tail of a letter that sticks out of the plate keeps the usual color.
///
/// Text styles cannot do it: ⎵ comes from another font, so the background would be uneven, and
/// the place and the thickness of an underline depend on the font too.
class _PlatePainter extends CustomPainter {
  _PlatePainter(
    this.paragraph, {
    required this.plate,
    required this.underline,
    required this.colors,
  });

  static const _line = 2.0;

  /// How far the plate goes below the text: the underline and the edge under it.
  static const below = _line + Space.s4;

  final GlobalKey paragraph;
  final TextRange plate;
  final TextRange underline;
  final ({Color face, Color text}) colors;

  /// One for each line of text.
  static Iterable<Rect> _rects(RenderParagraph text, TextRange range) {
    final lines = <double, Rect>{};
    for (final box in text.getBoxesForSelection(
      TextSelection(baseOffset: range.start, extentOffset: range.end),
      boxHeightStyle: BoxHeightStyle.max,
    )) {
      final rect = box.toRect();
      lines[rect.top] = lines[rect.top]?.expandToInclude(rect) ?? rect;
    }
    return lines.values;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final text =
        paragraph.currentContext!.findRenderObject()! as RenderParagraph;
    final span = text.text as TextSpan;
    final onPlate =
        TextPainter(
          text: TextSpan(
            style: span.style!.copyWith(color: colors.face),
            children: span.children,
          ),
          textAlign: text.textAlign,
          textDirection: text.textDirection,
          textScaler: text.textScaler,
          locale: text.locale,
          strutStyle: text.strutStyle,
          textWidthBasis: text.textWidthBasis,
          textHeightBehavior: text.textHeightBehavior,
        )..layout(
          minWidth: text.constraints.minWidth,
          maxWidth: text.constraints.maxWidth,
        );
    for (final Rect(:left, :top, :right, :bottom) in _rects(text, plate)) {
      final shape = RRect.fromLTRBR(
        left,
        top,
        right,
        bottom + below,
        const Radius.circular(Radii.mark),
      );
      canvas
        ..drawRRect(shape, Paint()..color = colors.text)
        ..save()
        ..clipRRect(shape);
      onPlate.paint(canvas, Offset.zero);
      canvas.restore();
    }
    for (final Rect(:left, :right, :width, :bottom) in _rects(
      text,
      underline,
    )) {
      // From edge to edge it would cut the plate in two.
      final inset = width / 5;
      canvas.drawRect(
        Rect.fromLTRB(left + inset, bottom, right - inset, bottom + _line),
        Paint()..color = colors.face,
      );
    }
    onPlate.dispose();
  }

  @override
  bool shouldRepaint(_PlatePainter old) =>
      plate != old.plate || underline != old.underline || colors != old.colors;
}

/// What is wrong, in words. [typed] is the text that was checked against [right].
String typoReason(
  AppLocalizations l10n,
  AnswerWithTypo typo, {
  required String right,
  required String typed,
}) {
  String at(String text, TextSpot spot) =>
      text.characters.getRange(spot.start, spot.start + spot.length).string;
  final x = at(right, typo.inRight), y = at(typed, typo.inTyped);
  switch (typo.kind) {
    case TypoKind.missing:
      return l10n.typoMissing(_kind(x), x);
    case TypoKind.extra:
      return l10n.typoExtra(_kind(y), y);
    case TypoKind.swapped when x.characters.any((c) => _kind(c) != 'letter'):
      // A letter first: "t" and the space.
      final [a, b] = x.characters.toList()
        ..sort((a, b) => _order(a).compareTo(_order(b)));
      return l10n.typoSwapped(_kind(a), a, _kind(b), b);
    case TypoKind.replaced || TypoKind.swapped:
      return l10n.typoReplaced(_kind(x), x, _kind(y), y);
  }
}

bool _isSpace(String text) => text.trim().isEmpty;

final _letter = RegExp(r'\p{L}', unicode: true);

/// The names are those of the messages in the arb files.
String _kind(String text) => _isSpace(text)
    ? 'space'
    : normalizeAnswer(text) == '-'
    ? 'hyphen'
    : _letter.hasMatch(text)
    ? 'letter'
    : 'sign';

int _order(String char) =>
    ['letter', 'sign', 'space', 'hyphen'].indexOf(_kind(char));
