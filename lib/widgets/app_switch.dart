import 'dart:ui' show lerpDouble;

import 'package:flutter/widgets.dart';

import '../app_scope.dart';
import '../theme/theme.dart';

/// Off is an outline with a small knob, on is solid with a large one, so the state is clear
/// without color. Only a picture: the row around it takes the tap and is read aloud.
class AppSwitch extends StatelessWidget {
  const AppSwitch(this.value, {super.key});

  final bool value;

  @override
  Widget build(BuildContext context) {
    final c = AppTheme.of(context);
    final still = AppScope.of(context).reduceMotion;
    return TweenAnimationBuilder(
      // A new state has no movement to finish.
      key: ValueKey(still),
      tween: Tween<double>(end: value ? 1 : 0),
      duration: still ? Duration.zero : Motion.toggle,
      curve: Curves.easeOutCubic,
      builder: (_, on, _) {
        final knob = lerpDouble(Sizes.knobOff, Sizes.knobOn, on)!;
        return Container(
          width: Sizes.toggle.width,
          height: Sizes.toggle.height,
          padding: EdgeInsets.symmetric(horizontal: (Sizes.knobOn - knob) / 2),
          alignment: Alignment(on * 2 - 1, 0),
          decoration: ShapeDecoration(
            color: c.link.withValues(alpha: on),
            shape: StadiumBorder(
              side: BorderSide(
                color: Color.lerp(c.line, c.link, on)!,
                width: 2,
              ),
            ),
          ),
          child: DecoratedBox(
            decoration: ShapeDecoration(
              color: Color.lerp(c.line, c.onLink, on),
              shape: const CircleBorder(),
            ),
            child: SizedBox.square(dimension: knob),
          ),
        );
      },
    );
  }
}
