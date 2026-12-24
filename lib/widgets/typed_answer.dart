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
    final sign = TextStyle(color: colors.face);
    final letter = sign.copyWith(
      decoration: TextDecoration.underline,
      decorationColor: colors.face,
      decorationThickness: 2,
    );
    return CustomPaint(
      painter: _PlatePainter(
        _paragraph,
        TextSelection(
          baseOffset: before.length,
          extentOffset: before.length + hit.string.length,
        ),
        colors.text,
      ),
      child: Text.rich(
        key: _paragraph,
        TextSpan(
          locale: language.locale,
          children: [
            TextSpan(text: before),
            for (final char in hit)
              _isSpace(char)
                  ? TextSpan(text: '⎵', semanticsLabel: char, style: sign)
                  : TextSpan(text: char, style: letter),
            TextSpan(text: chars.getRange(spot.start + spot.length).string),
          ],
        ),
        locale: language.locale,
        textDirection: language.direction,
        style: style,
      ),
    );
  }
}

/// One plate under [range]. The background of a text style would be uneven: ⎵ comes from another
/// font.
class _PlatePainter extends CustomPainter {
  _PlatePainter(this.paragraph, this.range, this.color);

  final GlobalKey paragraph;
  final TextSelection range;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final text =
        paragraph.currentContext!.findRenderObject()! as RenderParagraph;
    final lines = <double, Rect>{};
    for (final box in text.getBoxesForSelection(
      range,
      boxHeightStyle: BoxHeightStyle.max,
    )) {
      final rect = box.toRect();
      lines[rect.top] = lines[rect.top]?.expandToInclude(rect) ?? rect;
    }
    for (final line in lines.values) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(line, const Radius.circular(Radii.mark)),
        Paint()..color = color,
      );
    }
  }

  @override
  bool shouldRepaint(_PlatePainter old) =>
      range != old.range || color != old.color;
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
