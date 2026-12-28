import 'package:flutter/widgets.dart';

import '../ink/ink_body.dart';
import '../ink/ink_scene.dart';
import '../ink/ink_stage.dart';
import '../theme/theme.dart';
import 'measure_text.dart';

/// Two blots and a text, above the buttons that say what to do.
class EmptyState extends StatelessWidget {
  const EmptyState(
    this.title,
    this.text, {
    super.key,
    this.pose = InkPose.calm,
    this.scenes,
  });

  final String title;
  final String? text;
  final InkPose pose;

  /// A movement of each blot. See [InkScene]: not to be created while building.
  final ({InkScene blot, InkScene pink})? scenes;

  @override
  Widget build(BuildContext context) => Semantics(
    // Without its own node VoiceOver's frame also covers the buttons below.
    container: true,
    child: Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: Space.s8,
        vertical: Space.s24,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Stack(
            children: [
              // Room for the pink one: outside of the stack it would get no touches.
              Padding(
                padding: const EdgeInsets.fromLTRB(44, 0, 44, 6),
                child: Blot(
                  Ink.blot,
                  pose: pose,
                  width: Sizes.emptyBlot,
                  scene: scenes?.blot,
                ),
              ),
              Positioned(
                right: 0,
                bottom: 0,
                child: Blot(
                  Ink.pink,
                  pose: pose,
                  width: Sizes.emptyPink,
                  scene: scenes?.pink,
                ),
              ),
            ],
          ),
          const SizedBox(height: Space.s20 - 6),
          BlotObstacle(
            child: DisplayTextScale(
              child: Text(
                title,
                textAlign: TextAlign.center,
                style: AppText.title,
              ),
            ),
          ),
          if (text case final text?) ...[
            const SizedBox(height: Space.s8),
            BlotObstacle(
              child: DefaultTextStyle.merge(
                textAlign: TextAlign.center,
                child: FittingText(
                  text,
                  style: AppText.sub.copyWith(color: AppTheme.of(context).ink2),
                  // It stands on a page, with the padding of both.
                  width:
                      MediaQuery.widthOf(context) - 2 * (Space.s16 + Space.s8),
                ),
              ),
            ),
          ],
        ],
      ),
    ),
  );
}
