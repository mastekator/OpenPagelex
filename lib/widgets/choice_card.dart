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

  @override
  Widget build(BuildContext context) => _Plate(
    isSelected: isSelected,
    onTap: onTap,
    builder: (context, mark) => LayoutBuilder(
      builder: (context, box) => _content(context, box.maxWidth, mark),
    ),
  );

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

/// A choice with a picture above its name.
typedef ChoiceTile = ({
  String title,
  String subtitle,
  CustomPainter picture,
  bool isSelected,
  VoidCallback onTap,
});

/// Two choices next to each other, or one under the other if a word would not fit.
class ChoiceTiles extends StatelessWidget {
  const ChoiceTiles(this.tiles, {super.key});

  final List<ChoiceTile> tiles;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final sub = AppText.sub.copyWith(color: AppTheme.of(context).ink2);
      final needed = [
        // The picture has an empty edge of its own next to the mark.
        Sizes.kindPicture.width + AppIcon.sizeOf(context),
        for (final (:title, :subtitle, picture: _, isSelected: _, onTap: _)
            in tiles) ...[
          measureText(context, title, AppText.headline).word,
          measureText(context, subtitle, sub).word,
        ],
      ].reduce(max);
      final half = (box.maxWidth - Space.s8) / 2 - 2 * _Plate.side;
      final isRow = needed <= half;
      final width = isRow ? half : box.maxWidth - 2 * _Plate.side;
      final plates = [
        for (final (:title, :subtitle, :picture, :isSelected, :onTap) in tiles)
          _Plate(
            isSelected: isSelected,
            onTap: onTap,
            builder: (context, mark) => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    CustomPaint(size: Sizes.kindPicture, painter: picture),
                    const Spacer(),
                    SizedBox.square(
                      dimension: AppIcon.sizeOf(context),
                      child: mark,
                    ),
                  ],
                ),
                const SizedBox(height: Space.s8),
                FittingText(title, style: AppText.headline, width: width),
                FittingText(subtitle, style: sub, width: width),
              ],
            ),
          ),
      ];
      return isRow
          ? IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: Space.s8,
                children: [for (final plate in plates) Expanded(child: plate)],
              ),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: Space.s8,
              children: plates,
            );
    },
  );
}

/// The plate of a choice. [builder] gets the mark, or null if this is not the chosen one.
class _Plate extends StatelessWidget {
  const _Plate({
    required this.isSelected,
    required this.onTap,
    required this.builder,
  });

  final bool isSelected;
  final VoidCallback onTap;
  final Widget Function(BuildContext context, Widget? mark) builder;

  static const _border = 1.5, _thickBorder = 3.0;

  /// From the edge to the contents, the same with both borders, so that the texts stay in their
  /// place.
  static const side = _thickBorder + Space.s16;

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
      focusLine: FocusLine.around(plate.borderRadius! as BorderRadius),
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
            padding: const EdgeInsets.symmetric(
              horizontal: side,
              vertical: _thickBorder + Space.s12,
            ),
            child: ChoiceMark(isSelected: isSelected, builder: builder),
          ),
        ),
      ),
    );
  }
}
