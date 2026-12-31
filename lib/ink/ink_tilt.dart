import 'dart:async';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:sensors_plus/sensors_plus.dart';

import '../theme/theme.dart';
import 'ink_body.dart';

/// The room of a [blot] whose [full] way is that long. It goes neither over the edge of the
/// [screen] nor into the [obstacles].
InkRoom inkRoom(
  Rect blot,
  Size screen,
  Iterable<Rect> obstacles, {
  required double full,
}) {
  var left = blot.left, top = blot.top;
  var right = screen.width - blot.right, bottom = screen.height - blot.bottom;
  for (final o in obstacles) {
    final l = blot.left - o.right, r = o.left - blot.right;
    final t = blot.top - o.bottom, b = o.top - blot.bottom;
    // The side it is on. With both on the way it would limit a blot that passes by.
    final gap = max(max(l, r), max(t, b));
    if (gap == t) {
      top = min(top, gap);
    } else if (gap == b) {
      bottom = min(bottom, gap);
    } else if (gap == l) {
      left = min(left, gap);
    } else {
      right = min(right, gap);
    }
  }
  double share(double free) => ((free - Tilt.margin) / full).clamp(0, 1);
  return (
    left: share(left),
    top: share(top),
    right: share(right),
    bottom: share(bottom),
  );
}

/// Turns the readings of the accelerometer into the pull that the blots feel. The way the phone is
/// held at first is the zero, and a new way becomes the zero after a while. Keeps no history.
class InkTilt {
  static const _g = 9.80665;

  /// The part of the way to a goal that is done in one step.
  static final _smooth = _part(Tilt.smooth);
  static final _settle = _part(Tilt.settle), _drift = _part(Tilt.drift);
  static double _part(double seconds) => 1 - exp(-inkStep / seconds);

  /// Gravity in the axes of the screen (right, down, towards the viewer) in shares of g: the last
  /// reading, the smoothed one, the zero, and where the phone was when it last moved.
  Float64List? _held;
  final _now = Float64List(3), _zero = Float64List(3), _anchor = Float64List(3);
  double _calm = 0, _debt = 0;

  /// To the right and down, together no longer than 1.
  double x = 0, y = 0;

  /// A reading in m/s². The sensor feels the force that holds the phone, so gravity is opposite to
  /// it; its axis y goes up the screen. The signs are the same on both platforms.
  // shortcut: the axes are of a phone that is upright in portrait, turn them by the display rotation
  // if the app comes to tablets that are upright in landscape.
  void hold(double x, double y, double z) {
    final isFirst = _held == null;
    final held = _held = Float64List.fromList([-x / _g, y / _g, -z / _g]);
    if (!isFirst) return;
    for (final v in [_now, _zero, _anchor]) {
      v.setAll(0, held);
    }
    _calm = 0;
  }

  /// No pull until the next reading, which will be the zero.
  void letGo() {
    _held = null;
    x = y = 0;
  }

  /// Moves on by the time that has passed. After a long pause a second is enough for a new way.
  void advance(Duration passed) {
    _debt += (passed.inMicroseconds / 1e6).clamp(0, 1);
    for (; _debt >= inkStep; _debt -= inkStep) {
      step();
    }
  }

  /// Moves on by [inkStep] seconds.
  void step() {
    final held = _held;
    if (held == null) return;
    _calm += inkStep;
    var far = 0.0;
    for (var i = 0; i < 3; i++) {
      far += pow(_now[i] - _anchor[i], 2);
    }
    if (far > Tilt.move * Tilt.move) {
      _anchor.setAll(0, _now);
      _calm = 0;
    }
    final slow = _calm > Tilt.rest ? _settle : _drift;
    for (var i = 0; i < 3; i++) {
      _now[i] += (held[i] - _now[i]) * _smooth;
      _zero[i] += (_now[i] - _zero[i]) * slow;
    }
    // Forward and back is a turn between two axes, so a phone that lies, stands or is held at an
    // angle works the same.
    final right = _now[0] - _zero[0];
    final down = _zero[1] * _now[2] - _zero[2] * _now[1];
    final size = sqrt(right * right + down * down);
    final power = size > Tilt.dead
        ? _tanh((size - Tilt.dead) / Tilt.full) / size
        : 0.0;
    x = right * power;
    y = down * power;
  }

  static double _tanh(double v) => 1 - 2 / (exp(2 * v) + 1);
}

/// The only subscription to the accelerometer: on while somebody needs the [tilt].
class TiltSensor {
  TiltSensor({required this.onRead, required this.onLetGo});

  /// With the time since the last reading.
  final void Function(Duration passed) onRead;

  /// The next reading will be the zero.
  final void Function() onLetGo;

  final tilt = InkTilt();
  final _users = <Object>{};
  StreamSubscription<AccelerometerEvent>? _readings;
  DateTime? _last;
  Timer? _end;

  void need(Object user) {
    // iPhone would ask for a permission in the browser.
    if (kIsWeb) return;
    _users.add(user);
    _end?.cancel();
    _end = null;
    _readings ??= accelerometerEventStream(samplingPeriod: Tilt.sample).listen(
      (event) {
        final passed = event.timestamp.difference(_last ?? event.timestamp);
        _last = event.timestamp;
        tilt.hold(event.x, event.y, event.z);
        onRead(passed);
      },
      // Without the sensor there is no tilt, and the rest goes on.
      onError: (_) {
        tilt.letGo();
        onRead(Duration.zero);
      },
    );
  }

  /// One slow frame also frees it, and must not change the zero.
  void free(Object user) {
    if (_users.remove(user) && _users.isEmpty) {
      _end = Timer(Motion.unseen, letGo);
    }
  }

  void letGo() {
    _users.clear();
    _end?.cancel();
    _end = null;
    unawaited(_readings?.cancel());
    _readings = null;
    _last = null;
    tilt.letGo();
    onLetGo();
  }
}
