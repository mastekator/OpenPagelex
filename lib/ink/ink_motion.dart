import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';

import 'ink_body.dart';

/// Ink inside one element of a screen: moves in steps of [inkStep] until it comes to rest.
abstract class InkMotion {
  double _debt = 0;

  bool get busy;

  void advance(Duration passed) {
    // After a long pause the movement goes on instead of jumping ahead.
    _debt += min(.05, passed.inMicroseconds / 1e6);
    for (; _debt >= inkStep; _debt -= inkStep) {
      step();
    }
  }

  @protected
  void step();
}

/// Runs only while the ink moves. Its listeners draw the next frame.
class InkClock extends ChangeNotifier {
  /// [advance] moves the ink on by the time that has passed and tells whether it is still moving.
  InkClock(TickerProvider vsync, this._advance) {
    _ticker = vsync.createTicker(_tick);
  }

  final bool Function(Duration passed) _advance;
  late final Ticker _ticker;
  Duration _last = Duration.zero;

  bool get isRunning => _ticker.isActive;

  void start() {
    if (_ticker.isActive) return;
    _last = Duration.zero;
    unawaited(_ticker.start());
  }

  void stop() => _ticker.stop();

  void _tick(Duration now) {
    final isMoving = _advance(now - _last);
    _last = now;
    if (!isMoving) stop();
    notifyListeners();
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }
}
