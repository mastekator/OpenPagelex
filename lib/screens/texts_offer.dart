import 'package:flutter/widgets.dart';

import '../l10n/app_localizations.dart';
import '../theme/theme.dart';
import '../widgets/app_button.dart';
import '../widgets/app_card.dart';
import '../widgets/measure_text.dart';

/// Suggests writing texts, so that a review can ask the words of the lesson in sentences.
class TextsOffer extends StatelessWidget {
  const TextsOffer({
    super.key,
    required this.hasOldTexts,
    required this.onCreate,
    required this.onDecline,
  });

  /// The lesson has texts, but a review can take no sentence from them.
  final bool hasOldTexts;
  final VoidCallback onCreate, onDecline;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final c = AppTheme.of(context);
    // In a narrow card or in large text the words need the whole width.
    final page = MediaQuery.widthOf(context) - 2 * Space.s16;
    final isNarrow = page / MediaQuery.textScalerOf(context).scale(1) < 272;
    // Without the padding and the border of the card.
    final width = page - 2 * (Space.s16 + 2);
    final picture = isNarrow ? 0.0 : Sizes.offerPicture.width + Space.s12;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            spacing: Space.s12,
            children: [
              if (!isNarrow)
                CustomPaint(size: Sizes.offerPicture, painter: _Picture(c)),
              Expanded(
                child: FittingText(
                  l10n.wordsInSentences,
                  style: AppText.card,
                  width: width - picture,
                ),
              ),
            ],
          ),
          const SizedBox(height: Space.s8),
          FittingText(
            hasOldTexts ? l10n.offerNewText : l10n.offerTexts,
            style: AppText.body,
            width: width,
          ),
          const SizedBox(height: Space.s12),
          ButtonPair(
            labels: [l10n.createTexts, l10n.notNow],
            style: AppText.buttonSmall,
            canStack: true,
            shares: const [17, 12],
            children: [
              AppButton(
                l10n.createTexts,
                kind: AppButtonKind.secondary,
                isSmall: true,
                onTap: onCreate,
              ),
              AppButton(
                l10n.notNow,
                kind: AppButtonKind.quiet,
                onTap: onDecline,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// A sheet of ink with lines of text; one of the words is a drop.
class _Picture extends CustomPainter {
  const _Picture(this.c);

  final AppColors c;

  @override
  void paint(Canvas canvas, Size size) {
    const box = Size(120, 64);
    canvas
      ..translate(0, (size.height - box.height * size.width / box.width) / 2)
      ..scale(size.width / box.width)
      ..drawPath(
        Path()
          ..moveTo(15, 7)
          ..cubicTo(34, 2, 86, 2, 104, 7)
          ..cubicTo(110, 18, 110, 45, 105, 55)
          ..cubicTo(85, 61, 35, 61, 15, 55)
          ..cubicTo(9, 44, 9, 18, 15, 7)
          ..close(),
        Paint()..color = c.blot,
      )
      ..drawPath(
        Path()
          ..moveTo(26, 20)
          ..relativeLineTo(20, 0)
          ..moveTo(88, 20)
          ..relativeLineTo(6, 0)
          ..moveTo(26, 34)
          ..relativeLineTo(42, 0)
          ..moveTo(26, 47)
          ..relativeLineTo(26, 0),
        Paint()
          ..color = c.onBlot
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4
          ..strokeCap = StrokeCap.round,
      )
      ..drawPath(
        Path()
          ..moveTo(56, 14)
          ..cubicTo(63, 10, 73, 10, 79, 13)
          ..cubicTo(82, 17, 81, 23, 78, 26)
          ..cubicTo(71, 28, 63, 28, 56, 26)
          ..cubicTo(53, 22, 53, 17, 56, 14)
          ..close(),
        Paint()..color = c.amber,
      );
  }

  @override
  bool shouldRepaint(_Picture old) => c != old.c;
}
