import 'package:flutter/cupertino.dart';
import 'package:flutter/gestures.dart' show HorizontalDragGestureRecognizer;

import '../app_scope.dart';

/// Whether the user sees the screen of [context]: neither another tab nor a screen or a panel, also
/// one over all tabs, hides it.
bool isOnTop(BuildContext context) =>
    TickerMode.valuesOf(context).enabled &&
    ModalRoute.of(context)!.isCurrent &&
    (ModalRoute.of(Navigator.of(context).context)?.isCurrent ?? true);

/// Opens a screen of the app. With reduced motion screens change at once, but the swipe back
/// still follows the finger.
///
/// Flutter has no swipe back for a screen that asks before it closes or that comes from below.
/// There the same swipe does what the button of the screen does, and the screen stays in place
/// until the finger is up.
class AppPageRoute<T> extends CupertinoPageRoute<T> {
  AppPageRoute({
    required super.builder,
    super.fullscreenDialog,
    this.hasEdgeSwipe = true,
  });

  /// False for a [fullscreenDialog] that needs the edge for itself.
  final bool hasEdgeSwipe;

  // Both are the same as in the swipe of Flutter.
  static const _edgeWidth = 20.0;
  static const _flingVelocity = 1.0; // Widths of the screen in a second.

  /// How far to the right the finger has gone.
  double _swiped = 0;

  late final _edgeSwipe = HorizontalDragGestureRecognizer(debugOwner: this)
    ..onStart = ((_) => _swiped = 0)
    ..onUpdate = ((drag) => _swiped += drag.primaryDelta!)
    ..onEnd = ((drag) => _onSwipeEnd(drag.primaryVelocity!));

  bool get _isAtRest => isCurrent && animation!.isCompleted;

  void _onSwipeEnd(double velocity) {
    final width = navigator!.context.size!.width;
    final isBack = velocity.abs() >= width * _flingVelocity
        ? velocity > 0
        : _swiped > width / 2;
    // Something may have opened or closed under the finger.
    if (isBack && _isAtRest) navigator!.maybePop();
  }

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => super.buildTransitions(
    context,
    animation,
    secondaryAnimation,
    !hasEdgeSwipe
        ? child
        : Stack(
            fit: StackFit.passthrough,
            children: [
              child,
              Positioned(
                left: 0,
                width: _edgeWidth,
                top: 0,
                bottom: 0,
                child: Listener(
                  behavior: HitTestBehavior.translucent,
                  onPointerDown: (event) {
                    final isNative = !fullscreenDialog && popGestureEnabled;
                    if (!isFirst && !isNative && _isAtRest) {
                      _edgeSwipe.addPointer(event);
                    }
                  },
                ),
              ),
            ],
          ),
  );

  @override
  void dispose() {
    _edgeSwipe.dispose();
    super.dispose();
  }

  @override
  Duration get transitionDuration =>
      navigator!.context
          .getInheritedWidgetOfExactType<AppScopeData>()!
          .reduceMotion
      ? Duration.zero
      : super.transitionDuration;

  @override
  bool didPop(T? result) {
    // Flutter asks for the duration only when the screen opens; the setting may have changed.
    controller!.reverseDuration = transitionDuration;
    return super.didPop(result);
  }
}
