import 'package:flutter/widgets.dart';

import '../app_scope.dart';
import '../l10n/app_localizations.dart';
import '../study/sentence_question.dart';
import '../theme/theme.dart';
import 'ink_cover.dart';
import 'mark_painter.dart';

/// A sentence with its word highlighted and its translation under ink.
class SentenceCard extends StatelessWidget {
  const SentenceCard(
    this.sentence, {
    super.key,
    required this.paragraph,
    required this.inkLeaving,
  });

  final AskedSentence sentence;

  /// Of the sentence without its translation.
  final GlobalKey paragraph;

  /// See [InkCover.leaving].
  final Animation<double> inkLeaving;

  /// With a larger text the translation would push the answers off the screen: the answer panel
  /// has it instead.
  static bool hasTranslation(BuildContext context) =>
      MediaQuery.textScalerOf(context).scale(1) <= 1.3;

  static const _padding = EdgeInsets.fromLTRB(
    Space.s16,
    Sizes.sentenceTop,
    Space.s16,
    Space.s16,
  );

  @override
  Widget build(BuildContext context) {
    final c = AppTheme.of(context);
    final AppScopeData(:store, :languages) = AppScope.of(context);
    final language = languages[store.learningLanguage!];
    final chars = sentence.body.characters.toList();
    final spans = <TextSpan>[];
    final marks = <TextMark>[];
    var next = 0, offset = 0;
    void add(int end, {bool isWord = false}) {
      final text = chars.sublist(next, end).join();
      if (isWord) {
        spans.add(
          // Only read aloud.
          TextSpan(
            text: '',
            semanticsLabel: '${AppLocalizations.of(context).highlighted} ',
            locale: Localizations.localeOf(context),
          ),
        );
        final range = TextRange(start: offset, end: offset + text.length);
        marks.add((range: range, color: c.mark));
      }
      spans.add(
        TextSpan(
          text: text,
          style: isWord
              ? TextStyle(color: c.onMark, fontWeight: FontWeight.w700)
              : null,
        ),
      );
      next = end;
      offset += text.length;
    }

    for (final (:start, :length) in sentence.places) {
      add(start);
      add(start + length, isWord: true);
    }
    add(chars.length);
    return CustomPaint(
      painter: _TailPainter(c.surf),
      child: Container(
        padding: _padding,
        decoration: BoxDecoration(color: c.surf, borderRadius: Radii.sentence),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: Space.s8,
          children: [
            CustomPaint(
              painter: MarkPainter(paragraph, marks, underline: c.onMark),
              child: Text.rich(
                key: paragraph,
                TextSpan(locale: language.locale, children: spans),
                locale: language.locale,
                textDirection: language.direction,
                style: AppText.sentence,
              ),
            ),
            if (sentence.translation case final translation?
                when hasTranslation(context))
              InkCover(
                translation,
                languages[sentence.translationLanguage],
                style: AppText.sub.copyWith(color: c.ink2),
                leaving: inkLeaving,
              ),
          ],
        ),
      ),
    );
  }
}

/// Points at the blot above the card.
class _TailPainter extends CustomPainter {
  _TailPainter(this.color);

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
  bool shouldRepaint(_TailPainter old) => color != old.color;
}
