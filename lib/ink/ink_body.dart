import 'dart:math';
import 'dart:ui' show Offset;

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

  /// The same without the drops around: they come later.
  InkPose get alone => InkPose._of(_values);

  /// Gathers from drops: round, with a small mouth and the eyes shut.
  InkPose get _asleep => InkPose._of(
    _values
      ..setAll(0, [0, 0, 0])
      ..[_lid] = 0
      ..setAll(_lid + 2, [4, 0, 0]),
  );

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

  /// Flies to the blot from afar after [delay] seconds.
  InkDrop._flying(
    this.x,
    this.y,
    this.vx,
    this.vy,
    this.r, {
    required double delay,
    required void Function() this._onJoin,
    this._flight = .36,
  }) : _age = -delay;

  /// Runs down to [_floor], growing to [_fullR], and soaks away there.
  InkDrop._falling(
    this.x,
    this.y,
    this.vy, {
    required double this._floor,
    required this._fullR,
  }) : vx = 0,
       r = 1;

  double x, y, vx, vy, r;
  (double, double, double)? home;
  double _age = 0, _back = .2;
  void Function()? _onJoin;
  double? _floor;
  double _fullR = 0;

  /// How long it flies to the blot, in seconds.
  double _flight = .36;

  /// How much of a fallen drop has not soaked away yet, 1..0.
  double wet = 1;

  /// It lies on the ground and spreads.
  bool get isDown => wet < 1;

  /// Not on its way yet.
  bool get isWaiting => _age < 0;

  bool get _isOfScene => _onJoin != null || _floor != null;
}

const _homes = [
  (-74.0, -40.0, 6.0),
  (-42.0, -74.0, 4.5),
  (14.0, -85.0, 6.5),
  (63.0, -62.0, 5.0),
  (80.0, -10.0, 4.0),
  (-82.0, 8.0, 3.5),
];

/// How much of the full way of a blot is free on each side, 0..1.
typedef InkRoom = ({double left, double top, double right, double bottom});

/// Where the tilt has moved the body and the pupils, to the right and down, -1..1.
typedef InkLean = ({double x, double y, double eyesX, double eyesY});

const inkUpright = (x: 0.0, y: 0.0, eyesX: 0.0, eyesY: 0.0);

/// One number that goes to its goal and keeps its speed when the goal changes.
class InkSpring {
  double at = 0, v = 0;

  void step(double goal, double k, double c) {
    v += (k * (goal - at) - c * v) * inkStep;
    at += v * inkStep;
  }
}

/// A character: a closed ring of points on springs, a face and loose drops.
/// It outlives screens. A screen changes only the goal, so every movement starts
/// from the current shape and speed. Lengths are in 1/120 of the width.
class InkBody {
  InkBody(Ink who)
    : _phase = switch (who) {
        Ink.blot => 0,
        Ink.pink => 2.1,
        Ink.amber => 4.2,
      },
      tilt = switch (who) {
        Ink.blot => Tilt.blot,
        Ink.pink => Tilt.pink,
        Ink.amber => Tilt.amber,
      } {
    settle(InkPose.calm);
  }

  final double _phase;

  /// The farthest shift in points when the phone is tilted, and the spring.
  final ({double way, double k, double c}) tilt;
  final _leanX = InkSpring(), _leanY = InkSpring();
  final _eyesX = InkSpring(), _eyesY = InkSpring();
  InkPose _pose = InkPose.calm;
  List<double> _goal = InkPose.calm._values;
  final _face = Float64List(11), _faceV = Float64List(11);
  final _v = Float64List(inkPoints), _target = Float64List(inkPoints);
  final _off = Float64List(inkPoints);
  double _time = 0, _scaleV = 0, _squintEnd = 0;

  /// The size it goes to: a scene grows or shrinks it in steps.
  double _size = 1;

  /// Stays where it is instead of moving to its place.
  bool _isPinned = false;
  bool _isTextComing = true;

  /// Steps of a scene that are still to come, with their time.
  final _queue = <(double, void Function())>[];

  /// Distance of every point of the outline from the center.
  final ring = Float64List(inkPoints);
  final drops = <InkDrop>[];

  /// Size of the body: 1 fills its place.
  double scale = 1;

  /// How much of the text in its way is seen, 0..1.
  double text = 1;

  /// Hop: height (negative is up) and speed.
  double jump = 0, jumpV = 0;

  /// Offset from its place while it flies there, and the speed.
  double x = 0, y = 0, vx = 0, vy = 0;

  /// Where the drops of [pour] come from, seen from its place.
  Offset source = Offset.zero;

  /// Where the tilt pulls it, to the right and down, and how far it may go.
  double pullX = 0, pullY = 0;
  InkRoom room = (left: 1, top: 1, right: 1, bottom: 1);

  /// Apart from [x] and [y], so it adds to any scene, and [settle] keeps it.
  InkLean get lean =>
      (x: _leanX.at, y: _leanY.at, eyesX: _eyesX.at, eyesY: _eyesY.at);

  set lean(InkLean lean) {
    for (final (spring, at) in [
      (_leanX, lean.x),
      (_leanY, lean.y),
      (_eyesX, lean.eyesX),
      (_eyesY, lean.eyesY),
    ]) {
      spring
        ..at = at
        ..v = 0;
    }
  }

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

  /// Drops the steps that are still to come, and their drops. Nothing hides the text any more.
  void cancel() {
    _queue.clear();
    drops.removeWhere((d) => d._isOfScene);
    _size = 1;
    _isPinned = false;
    showText();
  }

  /// At once and not little by little, as a scene does.
  void showText() {
    _isTextComing = true;
    text = 1;
  }

  void _hideText() {
    _isTextComing = false;
    text = 0;
  }

  /// Jumps to the end of any movement.
  void settle(InkPose pose) {
    cancel();
    drops.clear();
    this.pose = pose;
    for (final d in drops) {
      d
        ..x = d.home!.$1 + _leanX.at * Tilt.drops
        ..y = d.home!.$2 + _leanY.at * Tilt.drops;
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

  /// Seven drops from all sides become the blot, one after another. [rx] and [ry] tell how far they
  /// start. The drops around a joyful blot come last. [onFirst] runs when the first one joins.
  void gather(InkPose pose, double rx, double ry, [void Function()? onFirst]) {
    const n = 7;
    settle(pose._asleep);
    scale = _size = .3;
    _hideText();
    var joined = 0;
    void join() {
      _size = sqrt(.1 + .9 * ++joined / n);
      _scaleV += .6;
      if (joined == 1) onFirst?.call();
      if (joined < n) return;
      this.pose = pose.alone;
      hop(90);
      _isTextComing = true;
    }

    for (var i = 0; i < n; i++) {
      final a = i * 2.4 + .6, d = 1 + .12 * (i % 3);
      drops.add(
        InkDrop._flying(
          sin(a) * d * rx,
          -cos(a) * d * ry,
          cos(a) * 60,
          sin(a) * 60,
          _radius * sqrt(.9 / n) * (.8 + .2 * (i % 3)),
          delay: i * .055,
          onJoin: join,
        ),
      );
    }
    if (pose.joyful) later(.95, () => this.pose = pose);
  }

  /// Is not there, and in [delay] seconds grows in its place.
  void sprout(InkPose pose, double delay) {
    settle(pose.alone);
    scale = _size = 0;
    later(delay, () {
      this.pose = pose;
      _size = 1;
      _scaleV = 3;
    });
  }

  /// Keeps its look, and in [delay] seconds changes and moves to its place.
  void wait(InkPose pose, double delay) {
    _size = scale;
    _isPinned = true;
    later(delay, () {
      this.pose = pose;
      _isPinned = false;
    });
  }

  /// [n] drops run down from its sides to [floor] and soak away. Each takes a part of the blot, the
  /// last one leaves it in its own size and lets the text come.
  void drain(int n, double floor) {
    final from = scale;
    _size = from;
    _hideText();
    for (var i = 0; i < n; i++) {
      later(.1 + i * .13, () {
        final a = pi + const [-.95, 1.05, -1.1, .9, -1.0][i], d = edge(a) - 9;
        drops.add(
          InkDrop._falling(
            sin(a) * d,
            -cos(a) * d,
            26,
            floor: floor,
            fullR: 9.0 - i,
          ),
        );
        kick(a, 90, .35);
        _size = sqrt(_lerp(from * from, 1, (i + 1) / n));
        if (i == n - 1) _isTextComing = true;
      });
    }
  }

  /// The opposite of [drain]: [n] drops leave [source] and join, each brings a part of what is
  /// missing. The first one brings [pose], the last one the text. At first the blot is not larger
  /// than [from]. [onFirst] runs when the first one joins.
  void pour(InkPose pose, int n, double from, [void Function()? onFirst]) {
    scale = _size = min(scale, from);
    this.pose = _pose.alone;
    _hideText();
    var joined = 0;
    void join() {
      _size = sqrt(_lerp(from * from, 1, ++joined / n));
      _scaleV += .5;
      if (joined == 1) {
        this.pose = pose;
        onFirst?.call();
      }
      if (joined < n) return;
      hop(90);
      _isTextComing = true;
    }

    for (var i = 0; i < n; i++) {
      final side = i - (n - 1) / 2;
      drops.add(
        InkDrop._flying(
          source.dx + side * 17,
          source.dy,
          side * 24,
          -60,
          i.isEven ? 12 : 10,
          delay: .06 + const [2, 0, 3, 1, 4][i] * .08,
          onJoin: join,
          flight: .42,
        ),
      );
    }
  }

  /// It takes its own size again.
  void fill() => _size = 1;

  /// A touch at [angle]: a dent, a wave and a squint. Not a scene: it changes neither the pose nor
  /// the steps to come.
  void poke(double angle) {
    kick(angle, -330, .6);
    hop(-60);
    _squintEnd = _time + .16;
  }

  /// A drop of the size [r] has come from outside at [angle]: a dent and a swell for a moment. Not a
  /// scene, like [poke].
  void gulp(double angle, double r) {
    kick(angle, r * 16, .45);
    _scaleV += .9;
    hop(26);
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
    if (text < 1) return true;
    if ((scale - _size).abs() > .003 || jump.abs() > .2 || jumpV.abs() > 2) {
      return true;
    }
    for (final d in drops) {
      if (d.home == null || d.vx.abs() + d.vy.abs() > 8) return true;
    }
    for (var k = 0; k < _goal.length; k++) {
      if (_faceV[k].abs() > 1 || (_goal[k] - _face[k]).abs() > .02) return true;
    }
    if ((pullX - _eyesX.at).abs() + (pullY - _eyesY.at).abs() > .03 ||
        _leanX.v.abs() + _leanY.v.abs() > .05) {
      return true;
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
    if (_isTextComing && text < 1) {
      text = min(1, text + dt * 1e3 / Motion.number.inMilliseconds);
    }
    final pull = _isPinned ? 0.0 : Springs.move.k;
    final ax = -pull * x - Springs.move.c * vx;
    final ay = -pull * y - Springs.move.c * vy;
    vx += ax * dt;
    vy += ay * dt;
    x += vx * dt;
    y += vy * dt;
    _leanX.step(pullX.clamp(-room.left, room.right), tilt.k, tilt.c);
    _leanY.step(pullY.clamp(-room.top, room.bottom), tilt.k, tilt.c);
    _eyesX.step(pullX, Tilt.eyes.k, Tilt.eyes.c);
    _eyesY.step(pullY, Tilt.eyes.k, Tilt.eyes.c);
    // The outline lags behind the flight.
    final lagX = ax.clamp(-6000, 6000) * .35,
        lagY = ay.clamp(-6000, 6000) * .35;
    _scaleV +=
        (Springs.size.k * (_size - scale) - Springs.size.c * _scaleV) * dt;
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
    if (d.isWaiting) return false;
    if (d._floor case final floor?) {
      if (d.r < d._fullR) d.r += 60 * dt;
      d
        ..vy += (d._age > .12 ? 1500 : 200) * dt
        ..y += d.vy * dt;
      if (d.y > floor) {
        d
          ..y = floor
          ..vy = 0
          ..wet -= dt / .28;
      }
      return d.wet <= 0;
    }
    final home = d.home;
    if (home != null) {
      final k = Springs.move.k * .7, c = Springs.move.c * .8;
      final sway = sin(_time * 1.6 + home.$1) * 1.5;
      d
        ..vx += (k * (home.$1 + _leanX.at * Tilt.drops - d.x) - c * d.vx) * dt
        ..vy +=
            (k * (home.$2 + _leanY.at * Tilt.drops + sway - d.y) - c * d.vy) *
            dt
        ..x += d.vx * dt
        ..y += d.vy * dt
        // Back to its own size after the place has changed its width.
        ..r += (home.$3 - d.r) * 8 * dt;
      return false;
    }
    final onJoin = d._onJoin;
    final back = onJoin != null || d._age > d._back;
    final (k, c) = switch (back) {
      // A quarter of a swing.
      _ when onJoin != null => (pow(pi / 2 / d._flight, 2), 0.0),
      true => (150.0, 3.0),
      false => (0.0, 4.0),
    };
    d
      ..vx += (-k * d.x - c * d.vx) * dt
      ..vy += (-k * d.y - c * d.vy) * dt
      ..x += d.vx * dt
      ..y += d.vy * dt;
    final a = atan2(d.x, -d.y);
    final merged = back && sqrt(d.x * d.x + d.y * d.y) < edge(a) + d.r * .1;
    if (merged) {
      kick(a, d.r * 14, .45);
      onJoin?.call();
    }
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
    // It stretches to where it leans and gets thinner across.
    final x = _leanX.at, y = _leanY.at, q = x * inkSin[i] - y * inkCos[i];
    return r + Tilt.sag * (q + 2 * q * q - x * x - y * y);
  }
}
