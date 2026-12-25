import 'package:flutter/cupertino.dart';

import '../app_scope.dart';

/// Opens a screen of the app. With reduced motion screens change at once, but the swipe back
/// still follows the finger.
class AppPageRoute<T> extends CupertinoPageRoute<T> {
  AppPageRoute({required super.builder, super.fullscreenDialog});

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
