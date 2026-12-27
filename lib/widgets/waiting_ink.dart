import 'package:flutter/widgets.dart';

import '../app_scope.dart';
import '../ink/ink_motion.dart';
import '../theme/theme.dart';

/// Moves [ink] while it is seen. With reduced motion the ink stands and changes its [brightness].
mixin WaitingInk<T extends StatefulWidget>
    on State<T>, TickerProviderStateMixin<T> {
  InkMotion get ink;

  /// The lowest [brightness].
  double get dim;

  late final _clock = InkClock(this, (passed) {
    ink.advance(passed);
    return ink.busy;
  });
  late final _breath = AnimationController(
    vsync: this,
    duration: Motion.breathe,
  );
  late final Animation<double> brightness = _breath.drive(
    Tween(begin: 1.0, end: dim).chain(CurveTween(curve: Curves.easeInOut)),
  );
  late final Listenable repaint = Listenable.merge([_clock, _breath]);
  bool? _isStill;

  bool get isStill => _isStill!;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final isStill = AppScope.of(context).reduceMotion;
    if (isStill == _isStill) return;
    _isStill = isStill;
    if (isStill) {
      _clock.stop();
      _breath.repeat(reverse: true);
    } else {
      _breath.value = 0;
      _clock.start();
    }
  }

  @override
  void dispose() {
    _clock.dispose();
    _breath.dispose();
    super.dispose();
  }
}
