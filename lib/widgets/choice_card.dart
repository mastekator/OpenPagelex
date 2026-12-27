import 'dart:math';

import 'package:flutter/widgets.dart';

import '../theme/theme.dart';
import 'app_icon.dart';
import 'drawn_mark.dart';
import 'measure_text.dart';
import 'pressable.dart';
import 'soft_edge.dart';

/// One of a few choices with an explanation. The color of the chosen one spreads from the finger.
class ChoiceCard extends StatelessWidget {
  const ChoiceCard(
    this.title, {
    super.key,
    required this.subtitle,
    required this.isSelected,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final bool isSelected;
  final VoidCallback onTap;

  static const _border = 1.5, _thickBorder = 3.0;

  @override
  Widget build(BuildContext context) {
    final c = AppTheme.of(context);
    final plate = BoxDecoration(
      color: isSelected ? c.linkSoft : c.surf,
      borderRadius: BorderRadius.circular(Radii.work),
      border: isSelected
          ? Border.all(color: c.link, width: _thickBorder)
          : Border.all(color: c.line, width: _border),
    );
    return Pressable(
      onTap: onTap,
      selected: isSelected,
      child: SoftEdge(
        shape: SoftPlate.shapeOf(plate),
        isFirm: true,
        isColored: isSelected,
        builder: (context, edge) => SoftPlate(
          edge,
          decoration: plate,
          under: c.surf,
          child: Container(
            constraints: const BoxConstraints(minHeight: Sizes.card),
            // The same with both borders, so that the texts stay in their place.
            padding: const EdgeInsets.symmetric(
              horizontal: _thickBorder + Space.s16,
              vertical: _thickBorder + Space.s12,
            ),
            child: ChoiceMark(
              isSelected: isSelected,
              builder: (context, mark) => LayoutBuilder(
                builder: (context, box) =>
                    _content(context, box.maxWidth, mark),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// The mark has its room also when there is none.
  Widget _content(BuildContext context, double width, Widget? mark) {
    const style = AppText.headline;
    final sub = AppText.sub.copyWith(color: AppTheme.of(context).ink2);
    final word = max(
      measureText(context, title, style).word,
      measureText(context, subtitle, sub).word,
    );
    final size = AppIcon.sizeOf(context);
    final isStacked =
        MediaQuery.textScalerOf(context).scale(1) > 1.6 ||
        word + Space.s12 + size > width;
    if (!isStacked) width -= Space.s12 + size;
    final room = SizedBox.square(dimension: size, child: mark);
    return Row(
      spacing: Space.s12,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              FittingText(title, style: style, width: width),
              FittingText(subtitle, style: sub, width: width),
              if (isStacked) ...[const SizedBox(height: Space.s12), room],
            ],
          ),
        ),
        if (!isStacked) room,
      ],
    );
  }
}
