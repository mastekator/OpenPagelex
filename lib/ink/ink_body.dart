import 'dart:math';

import 'package:flutter/foundation.dart';

import '../theme/theme.dart';

/// The characters: the main blue one, the pink one that asks, the yellow one.
enum Ink { blot, pink, amber }

/// The physics runs in equal steps, so it is the same at any frame rate.
const inkStep = 1 / 240;

/// Points in the outline, clockwise from the top.
const inkPoints = 48;

const _tau = pi * 2;
const _radius = 49.0;

/// Place of [InkPose.lid] among the values of a pose.
const _lid = 6;

double _bell(double d, double w) => exp(-(d / w) * (d / w));
double _turn(double a) => a > pi
    ? a - _tau
    : a < -pi
    ? a + _tau
    : a;
double _lerp(double a, double b, double k) => a + (b - a) * k;

final _angle = Float64List.fromList([
  for (var i = 0; i < inkPoints; i++) _turn(i / inkPoints * _tau),
]);
final inkSin = Float64List.fromList([for (final a in _angle) sin(a)]);
final inkCos = Float64List.fromList([for (final a in _angle) cos(a)]);

/// Shape and face as plain numbers, so any pose can flow into any other.
@immutable
class InkPose {
  const InkPose({
    this.egg = 1,
    this.arms = 0,
    this.melt = 0,
    this.gap = 15,
    this.eyeY = -5,
    this.eyeR = 12,
    this.lid = 1,
    this.mouthY = 17,
    this.mouthW = 8,
    this.open = 0,
    this.blush = 0,
    this.joyful = false,
  });

  /// The Today blot. [left] is the share of cards still to do, 1..0. While the
  /// number is inside the blot, the face is small and high.
  factory InkPose.day(double left, {required bool numberOutside}) {
    final done = 1 - left.clamp(0.0, 1.0);
    final g = numberOutside ? 1.0 : 0.0;
    final y = _lerp(36, 53, g) - 63;
    return InkPose(
      egg: 1 - done,
      arms: 5.5 * ((done - .5) / .5).clamp(0, 1),
      gap: _lerp(13, 15, g),
      eyeY: y,
      eyeR: _lerp(7.5, 11, g),
      lid: done < 1 ? 1 : 0,
      mouthY: y + _lerp(12, 14, g),
      mouthW: _lerp(7, 14, done),
      open: 15 * ((done - .3) / .7).clamp(0, 1),
      blush: ((done - .3) / .3).clamp(0, 1),
      joyful: done == 1,
    );
  }

  /// Width of the Today blot in points.
  static double dayWidth(double left, double screenWidth) =>
      min(Sizes.blot, Sizes.blotShare * screenWidth) *
      _lerp(.44, 1, left.clamp(0, 1));

  static const calm = InkPose();
  static const good = InkPose(
    egg: 0,
    arms: 6,
    eyeY: -12,
    eyeR: 9.5,
    lid: 0,
    mouthY: -2,
    mouthW: 12,
    open: 15,
    blush: 1,
    joyful: true,
  );
  static const bad = InkPose(
    egg: .3,
    melt: .3,
    eyeY: 0,
    eyeR: 10.5,
    mouthY: 18,
    mouthW: 6,
  );
  static const puddle = InkPose(
    egg: 0,
    melt: 1,
    eyeY: 0,
    eyeR: 9,
    lid: .8,
    mouthY: 12,
    mouthW: 5,
  );
  static const shut = InkPose(lid: 0, mouthW: 4);

  /// Drop-shaped top; eight rays; how much it has spread into a puddle.
  final double egg, arms, melt;

  /// Eyes: half the distance between them, height, radius, how open they are.
  final double gap, eyeY, eyeR, lid;
  final double mouthY, mouthW, open, blush;

  /// Six drops hover around.
  final bool joyful;

  List<double> get _values => [
    egg,
    arms,
    melt,
    gap,
    eyeY,
    eyeR,
    lid,
    mouthY,
    mouthW,
    open,
    blush,
  ];

  factory InkPose._of(List<double> v) => InkPose(
    egg: v[0],
    arms: v[1],
    melt: v[2],
    gap: v[3],
    eyeY: v[4],
    eyeR: v[5],
    lid: v[6],
    mouthY: v[7],
    mouthW: v[8],
    open: v[9],
    blush: v[10],
  );

  @override
  bool operator ==(Object other) =>
      other is InkPose &&
      joyful == other.joyful &&
      listEquals(_values, other._values);

  @override
  int get hashCode => Object.hash(joyful, Object.hashAll(_values));
}

/// A loose drop. It returns to the blot, or hovers at [home].
class InkDrop {
  InkDrop(this.x, this.y, this.vx, this.vy, this.r, {this.home});

  double x, y, vx, vy, r;
  (double, double, double)? home;
  double _age = 0, _back = .2;
}

const _homes = [
  (-74.0, -40.0, 6.0),
  (-42.0, -74.0, 4.5),
  (14.0, -85.0, 6.5),
  (63.0, -62.0, 5.0),
  (80.0, -10.0, 4.0),
  (-82.0, 8.0, 3.5),
];

/// A character: a closed ring of points on springs, a face and loose drops.
/// It outlives screens. A screen changes only the goal, so every movement starts
/// from the current shape and speed. Lengths are in 1/120 of the width.
class InkBody {
  InkBody(Ink who)
    : _phase = switch (who) {
        Ink.blot => 0,
        Ink.pink => 2.1,
        Ink.amber => 4.2,
      } {
    settle(InkPose.calm);
  }

  final double _phase;
  InkPose _pose = InkPose.calm;
  List<double> _goal = InkPose.calm._values;
  final _face = Float64List(11), _faceV = Float64List(11);
  final _v = Float64List(inkPoints), _target = Float64List(inkPoints);
  final _off = Float64List(inkPoints);
  double _time = 0, _scaleV = 0, _squintEnd = 0;

  /// Steps of a scene that are still to come, with their time.
  final _queue = <(double, void Function())>[];

  /// Distance of every point of the outline from the center.
  final ring = Float64List(inkPoints);
  final drops = <InkDrop>[];

  /// Size of the body: 1 fills its place.
  double scale = 1;

  /// Hop: height (negative is up) and speed.
  double jump = 0, jumpV = 0;

  /// Offset from its place while it flies there, and the speed.
  double x = 0, y = 0, vx = 0, vy = 0;

  /// The face and shape at this moment.
  InkPose get now => InkPose._of(_face);

  InkPose get pose => _pose;

  set pose(InkPose pose) {
    _pose = pose;
    _goal = pose._values;
    if (!pose.joyful) {
      for (final d in drops.where((d) => d.home != null)) {
        d
          ..home = null
          .._age = 0
          .._back = 0;
      }
    } else if (drops.every((d) => d.home == null)) {
      for (final h in _homes) {
        drops.add(InkDrop(h.$1 / 2, h.$2 / 2, 0, 0, h.$3, home: h));
      }
    }
  }

  /// Starts a scene instead of the rest of the previous one.
  void play(void Function(InkBody body) scene) {
    cancel();
    scene(this);
  }

  /// Does [step] in [delay] seconds, unless another scene starts before.
  void later(double delay, void Function() step) =>
      _queue.add((_time + delay, step));

  /// Drops the steps that are still to come.
  void cancel() => _queue.clear();

  /// Jumps to the end of any movement.
  void settle(InkPose pose) {
    cancel();
    drops.clear();
    this.pose = pose;
    for (final d in drops) {
      d
        ..x = d.home!.$1
        ..y = d.home!.$2;
    }
    _face.setAll(0, _goal);
    _faceV.fillRange(0, _faceV.length, 0);
    _v.fillRange(0, inkPoints, 0);
    scale = 1;
    _scaleV = jump = jumpV = x = y = vx = vy = _squintEnd = 0;
    final p = now;
    for (var i = 0; i < inkPoints; i++) {
      ring[i] = _outline(i, p);
    }
  }

  /// The place got [ratio] times narrower. The blot looks the same and then
  /// grows or shrinks to the new place.
  void resize(double ratio) {
    scale *= ratio;
    _scaleV *= ratio;
    x *= ratio;
    y *= ratio;
    vx *= ratio;
    vy *= ratio;
    for (final d in drops) {
      d
        ..x *= ratio
        ..y *= ratio
        ..vx *= ratio
        ..vy *= ratio
        ..r *= ratio;
    }
  }

  void hop(double power) => jumpV -= power;

  /// Small and under its place, where it grows and rises to.
  void sink() {
    scale = .35;
    y = 75;
  }

  /// A touch at [angle]: a dent, a wave and a squint. Not a scene: it changes neither the pose nor
  /// the steps to come.
  void poke(double angle) {
    kick(angle, -330, .6);
    hop(-60);
    _squintEnd = _time + .16;
  }

  /// Pushes the outline out at [angle] (0 is up, clockwise); the area stays.
  void kick(double angle, double power, [double width = .7]) {
    final push = [for (final a in _angle) _bell(_turn(a - angle), width)];
    final mean = push.reduce((a, b) => a + b) / inkPoints;
    for (var i = 0; i < inkPoints; i++) {
      _v[i] += power * (push[i] - mean);
    }
  }

  /// [n] drops leave the edge between two angles, then fly back and merge.
  void burst(
    int n,
    double power, {
    double from = -1.5,
    double to = 1.5,
    double r = 6,
  }) {
    for (var i = 0; i < n; i++) {
      final a = n > 1 ? _lerp(from, to, i / (n - 1)) : from;
      final d = edge(a) - 4, v = power * (i.isEven ? .8 : 1.2);
      drops.add(
        InkDrop(
          sin(a) * d,
          -cos(a) * d,
          sin(a) * v,
          -cos(a) * v,
          r * (.75 + .25 * (i * 7 % 3)),
        ),
      );
      kick(a, 60, .3);
    }
  }

  /// Distance from the center to the outline at angle [a].
  double edge(double a) =>
      scale * ring[(a % _tau / _tau * inkPoints).round() % inkPoints];

  /// Whether anything but the slow sway of a resting blot is going on.
  bool get busy {
    if (_queue.isNotEmpty || _time < _squintEnd || x.abs() + y.abs() > .3) {
      return true;
    }
    if ((scale - 1).abs() > .003 || jump.abs() > .2 || jumpV.abs() > 2) {
      return true;
    }
    for (final d in drops) {
      if (d.home == null || d.vx.abs() + d.vy.abs() > 8) return true;
    }
    for (var k = 0; k < _goal.length; k++) {
      if (_faceV[k].abs() > 1 || (_goal[k] - _face[k]).abs() > .02) return true;
    }
    var sum = 0.0;
    for (final v in _v) {
      sum += v.abs();
    }
    return sum / inkPoints > 2.2;
  }

  /// Moves everything by [inkStep] seconds.
  void step() {
    const dt = inkStep;
    _time += dt;
    for (int i; (i = _queue.indexWhere((s) => s.$1 <= _time)) >= 0;) {
      _queue.removeAt(i).$2();
    }
    final ax = -Springs.move.k * x - Springs.move.c * vx;
    final ay = -Springs.move.k * y - Springs.move.c * vy;
    vx += ax * dt;
    vy += ay * dt;
    x += vx * dt;
    y += vy * dt;
    // The outline lags behind the flight.
    final lagX = ax.clamp(-6000, 6000) * .35,
        lagY = ay.clamp(-6000, 6000) * .35;
    _scaleV += (Springs.size.k * (1 - scale) - Springs.size.c * _scaleV) * dt;
    scale += _scaleV * dt;
    jumpV += (-Springs.jump.k * jump - Springs.jump.c * jumpV) * dt;
    jump += jumpV * dt;
    for (var k = 0; k < _face.length; k++) {
      final isSquint = k == _lid && _time < _squintEnd;
      final goal = isSquint ? min(_goal[k], .45) : _goal[k];
      final pull = Springs.face.k * (goal - _face[k]);
      _faceV[k] += (pull - Springs.face.c * _faceV[k]) * dt;
      _face[k] += _faceV[k] * dt;
    }
    final p = now;
    for (var i = 0; i < inkPoints; i++) {
      final a = _angle[i];
      final sway =
          sin(2 * a + 1.3 * _time + _phase) + .7 * sin(3 * a - 1.7 * _time);
      _target[i] = _outline(i, p) + Motion.idleSway * sway;
      _off[i] = ring[i] - _target[i];
    }
    for (var i = 0; i < inkPoints; i++) {
      final near =
          _off[(i + inkPoints - 1) % inkPoints] +
          _off[(i + 1) % inkPoints] -
          2 * _off[i];
      final pull = Springs.ring.near * near - Springs.ring.k * _off[i];
      final lag = lagX * inkSin[i] - lagY * inkCos[i];
      _v[i] += (pull - Springs.ring.c * _v[i] - lag) * dt;
    }
    for (var i = 0; i < inkPoints; i++) {
      ring[i] = (_target[i] + _off[i] + _v[i] * dt).clamp(18.0, 84.0);
    }
    drops.removeWhere(_stepDrop);
  }

  /// Returns true when the drop has merged with the blot.
  bool _stepDrop(InkDrop d) {
    const dt = inkStep;
    d._age += dt;
    final home = d.home;
    if (home != null) {
      final k = Springs.move.k * .7, c = Springs.move.c * .8;
      final sway = sin(_time * 1.6 + home.$1) * 1.5;
      d
        ..vx += (k * (home.$1 - d.x) - c * d.vx) * dt
        ..vy += (k * (home.$2 + sway - d.y) - c * d.vy) * dt
        ..x += d.vx * dt
        ..y += d.vy * dt
        // Back to its own size after the place has changed its width.
        ..r += (home.$3 - d.r) * 8 * dt;
      return false;
    }
    final back = d._age > d._back;
    final k = back ? 150.0 : 0.0, c = back ? 3.0 : 4.0;
    d
      ..vx += (-k * d.x - c * d.vx) * dt
      ..vy += (-k * d.y - c * d.vy) * dt
      ..x += d.vx * dt
      ..y += d.vy * dt;
    final a = atan2(d.x, -d.y);
    final merged = back && sqrt(d.x * d.x + d.y * d.y) < edge(a) + d.r * .1;
    if (merged) kick(a, d.r * 14, .45);
    return merged;
  }

  double _outline(int i, InkPose p) {
    final a = _angle[i], m = p.melt;
    var r =
        _radius +
        _lerp(3, 8, p.egg) * _bell(a, .5) +
        3 * p.egg * inkSin[i] * inkSin[i] +
        p.arms * cos(8 * a) +
        1.4 * sin(2 * a + _phase);
    if (m > .001) {
      final w = 1 + .22 * m, h = 1 - .32 * m;
      final x = inkSin[i] / w, y = inkCos[i] / h;
      r =
          r / sqrt(x * x + y * y) +
          11 * m * (_bell(a - 1.95, .42) + _bell(a + 1.95, .42));
      if (inkCos[i] < -.2) {
        r = _lerp(r, min(r, _radius * h / -inkCos[i]), min(1, m * 2));
      }
    }
    return r;
  }
}
