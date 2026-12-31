import 'package:flutter/widgets.dart';

import '../theme/theme.dart';
import 'pressable.dart';
import 'running_drop.dart';

/// Switches between parts of a page.
class Segments extends StatelessWidget {
  const Segments(
    this.labels, {
    super.key,
    required this.selected,
    required this.onSelect,
  });

  final List<String> labels;
  final int selected;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final c = AppTheme.of(context);
    // A dark surface would be lost on the dark track.
    final (face, text) = c.brightness == Brightness.dark
        ? (c.ink, c.bg)
        : (c.surf, c.ink);
    return Container(
      padding: const EdgeInsets.all(Space.s4),
      decoration: BoxDecoration(
        color: c.track,
        borderRadius: BorderRadius.circular(Radii.study),
      ),
      child: DisplayTextScale(
        child: RunningDrop(
          place: selected,
          places: labels.length,
          builder: (drop, repaint) => Stack(
            children: [
              Positioned.fill(
                child: RepaintBoundary(
                  child: CustomPaint(
                    painter: DropPainter(
                      drop,
                      places: labels.length,
                      color: face,
                      radius: Radii.study - Space.s4,
                      repaint: repaint,
                    ),
                  ),
                ),
              ),
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final (i, label) in labels.indexed)
                      Expanded(
                        child: Pressable(
                          selected: i == selected,
                          onTap: () => onSelect(i),
                          focusLine: FocusLine.around(
                            BorderRadius.circular(Radii.study - Space.s4),
                          ),
                          child: Container(
                            constraints: const BoxConstraints(
                              minHeight: Sizes.touch,
                            ),
                            padding: const EdgeInsets.all(Space.s8),
                            alignment: Alignment.center,
                            child: Text(
                              label,
                              textAlign: TextAlign.center,
                              style: AppText.headline.copyWith(
                                color: drop.covers(i) ? text : c.ink,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
