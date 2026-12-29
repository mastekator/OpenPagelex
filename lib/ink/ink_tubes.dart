import 'dart:math';
import 'dart:typed_data';
import 'dart:ui';

import '../theme/theme.dart';
import 'ink_body.dart';
import 'ink_motion.dart';

/// A soft light on the ink: a line with round ends.
typedef Gloss = ({Offset from, Offset to, double width, double opacity});

double _bell(double distance, double width) =>
    exp(-pow(distance / width, 2)).toDouble();

/// How far the round end with the radius [r] cuts in at [x] points from it.
double roundEnd(double x, double r) =>
    x >= r ? 0 : r - sqrt(max(0, r * r - (r - x) * (r - x)));

/// Thick ink that runs from wall to wall of a tube while the app waits: a row of columns, the ink
/// runs between them and nothing is lost.
class Slosh extends InkMotion {
  static const _height = Sizes.waitBar, _mean = _height * Tubes.fill;

  double _width = 0, _column = 0, _time = 0;

  /// The tilt of the phone to the right, -1..1. It draws the ink to the lower end.
  double pull = 0;

  /// The height of the ink in each column; its speed at the left wall of each column.
  Float64List _ink = Float64List(0), _speed = Float64List(1);
  Float64List _next = Float64List(1);

  /// The height of the ink from the left to the right.
  List<double> get columns => _ink;

  @override
  bool get busy => true;

  /// Starts over from level ink when the tube has got another width.
  void fit(double width) {
    if (width == _width) return;
    _width = width;
    final count = (width / 7).round().clamp(8, 72);
    _column = width / count;
    _ink = Float64List(count)..fillRange(0, count, _mean);
    _speed = Float64List(count + 1);
    _next = Float64List(count + 1);
  }

  /// A still lump in the middle, so that it does not look like a part that is done.
  void settle() {
    final count = _ink.length;
    _speed.fillRange(0, count + 1, 0);
    for (var i = 0; i < count; i++) {
      final hump = _bell((i + .5) / count - .5, .3);
      _ink[i] = _height * (.12 + .8 * hump * hump);
    }
  }

  @override
  void step() {
    const dt = inkStep;
    final h = _ink, u = _speed, q = _next, count = h.length, dx = _column;
    if (count == 0) return;
    _time += dt;
    // The wave has to cross the tube twice in one period, whatever its length is.
    final wave = 2 * _width / Tubes.period, gravity = wave * wave / _mean;
    final tilt =
        Tubes.push * sin(_time / Tubes.period * 2 * pi) + Tubes.lean * pull;
    final push = tilt * gravity * 2 * _mean / _width;
    double pressure(int i) => h[i] + 6 * max(0, h[i] - _height * .97);

    var left = pressure(0);
    for (var i = 1; i < count; i++) {
      final right = pressure(i), low = max(.6, min(h[i - 1], h[i]));
      final v = u[i];
      final slope = gravity * (right - left) / dx;
      final film = Tubes.film * (_mean / low) * (_mean / low);
      final carried = v * (v > 0 ? v - u[i - 1] : u[i + 1] - v) / dx;
      final smooth = Tubes.smooth * (u[i + 1] + u[i - 1] - 2 * v) / dx / dx;
      final drag = Tubes.drag * (1 + film) * v;
      q[i] = v + (push - slope - drag - carried + smooth) * dt;
      left = right;
    }
    // Never more than a column has.
    final limit = dx / dt * .4;
    for (var i = 1; i < count; i++) {
      u[i] = q[i].clamp(-limit, limit);
    }
    for (var i = 1; i < count; i++) {
      q[i] = u[i] * h[u[i] > 0 ? i - 1 : i];
    }
    q[0] = q[count] = 0;
    for (var i = 0; i < count; i++) {
      h[i] -= (q[i + 1] - q[i]) / dx * dt;
    }
  }

  /// The ink holds together: thin places are only a film, thick ones a lump with a round edge.
  double _body(double x) {
    final place = x / _column - .5, i = place.floor();
    final t = place - i, u = 1 - t;
    double at(int i) => _ink[i.clamp(0, _ink.length - 1)];
    final height =
        (u * u * u * at(i - 1) +
            (3 * t * t * t - 6 * t * t + 4) * at(i) +
            (3 * u * u * u - 6 * u * u + 4) * at(i + 1) +
            t * t * t * at(i + 2)) /
        6;
    const from = Tubes.lumpFrom, film = _height * .07;
    final share = (height / _height - from) / (Tubes.lumpFull - from);
    final flat = 1 - share.clamp(0, 1);
    final lump = (_height + 1) * sqrt(1 - flat * flat);
    return log(exp(film) + exp(lump));
  }

  /// The ink and, on the lump, one short light, as on a blot.
  (Path, Gloss?) draw() {
    const r = _height / 2;
    final w = _width;
    final top = <Offset>[], bottom = <Offset>[];
    for (var x = 0.0; x <= w; x += x < r || x > w - r - 1 ? .5 : 1) {
      final cap = roundEnd(min(x, w - x), r);
      top.add(Offset(x, (_height - _body(x)).clamp(cap, _height - cap)));
      bottom.add(Offset(x, _height - cap));
    }
    final path = Path()..addPolygon([...top, ...bottom.reversed], true);

    var mass = 0.0, middle = 0.0, spread = 0.0;
    double lump(int i) => max(0, _ink[i] / _height - Tubes.lumpFrom);
    for (var i = 0; i < _ink.length; i++) {
      mass += lump(i);
      middle += lump(i) * i;
    }
    if (mass == 0) return (path, null);
    middle /= mass;
    for (var i = 0; i < _ink.length; i++) {
      spread += lump(i) * (i - middle) * (i - middle);
    }
    spread = sqrt(spread / mass);
    final long = (spread * _column * .35).clamp(10.0, 30.0);
    final x = min(
      w - r - 30,
      max(r * 1.1, (middle + .5 - spread * 1.05) * _column),
    );
    final edges = [
      for (final k in const [0, .5, 1]) _body(x + long * k),
    ];
    final low = min(edges.first, edges.last) / _height;
    final opacity = ((low - .5) / .3).clamp(0.0, 1.0);
    if (opacity == 0) return (path, null);
    final y = max(0, _height - edges.reduce(max)) + _height * .24;
    return (
      path,
      (
        from: Offset(x, y),
        to: Offset(x + long, y),
        width: _height * .15,
        opacity: opacity,
      ),
    );
  }
}

/// Ink that fills a tube. A portion of it runs along the tube, then the edge moves on.
class Fill extends InkMotion {
  Fill(this._goal) : _to = _goal, _edge = _goal;

  static const _height = Sizes.progress;

  double _width = 0;

  /// Shares of the way from one drop to the full tube: what is asked for, where the edge is going
  /// now, where it is, and its speed.
  double _goal, _to, _edge, _speed = 0;

  /// How far the edge is stretched, in points.
  double _nose = 0, _noseSpeed = 0;

  /// Where the portion is, in points. Null when there is none.
  double? _portion;

  /// The next parts are on their way, and the edge reaches for them. For how long, in seconds.
  bool _asks = false;
  double _asked = 0;

  double get edge => _edge;

  /// The length of the ink in points. An empty tube has a drop.
  double get _length => _lengthOf(_edge);
  double _lengthOf(double share) => _height + _way * share;
  double get _way => max(0, _width - _height);

  bool get hasPortion => _portion != null;

  @override
  bool get busy =>
      _asks ||
      hasPortion ||
      (_edge - _goal).abs() * _way > .1 ||
      _speed.abs() * _way > .5 ||
      _nose.abs() > .1 ||
      _noseSpeed.abs() > .5;

  /// The edge keeps its share of the tube.
  void fit(double width) => _width = width;

  /// [withPortion] is for something that is done, not for another way of counting.
  void go(double goal, {required bool withPortion}) {
    _goal = goal;
    // One that is still on its way brings this too.
    if (withPortion) _portion ??= -Tubes.portionFrom;
  }

  void ask(bool asks) {
    if (asks && !_asks) _asked = 0;
    _asks = asks;
  }

  /// To the end of the movement at once.
  void settle() {
    _edge = _to = _goal;
    _speed = _nose = _noseSpeed = 0;
    _portion = null;
  }

  @override
  void step() {
    const dt = inkStep;
    if (_portion case final portion?) {
      final now = portion + Tubes.pace * dt;
      _portion = now > _length + Tubes.portionPast ? null : now;
    }
    final portion = _portion;
    if (portion == null ||
        portion > _length - Tubes.portionReach ||
        _goal < _to) {
      _to = _goal;
    }
    const front = Springs.tubeFront, nose = Springs.tubeNose;
    _speed += (front.k * (_to - _edge) - front.c * _speed) * dt;
    _edge += _speed * dt;
    final stretch = (_speed * _way * Tubes.reach).clamp(
      -3.0,
      _height * Tubes.stretch,
    );
    if (_asks) _asked += dt;
    final pull = _asks
        ? _height * Tubes.stretch * (1 - cos(_asked / Tubes.pull * 2 * pi)) / 2
        : 0;
    _noseSpeed +=
        (nose.k * (stretch + pull - _nose) - nose.c * _noseSpeed) * dt;
    _nose += _noseSpeed * dt;
    if (!busy) settle();
  }

  /// How much the portion swells the tube at [x].
  double _swell(double x) {
    final portion = _portion;
    if (portion == null) return 0;
    final left = ((_length + 6 - portion) / 20).clamp(0, 1);
    return Tubes.swell * _bell(x - portion, Tubes.swellWidth) * left;
  }

  /// The empty tube.
  Path get tube => _tube(_width);

  /// The place for the parts up to the share [to], never shorter than the ink.
  Path pale(double to) =>
      _tube(max(_lengthOf(to), _length).clamp(_height, max(_height, _width)));

  Path _tube(double width) {
    const r = _height / 2;
    final top = <Offset>[], bottom = <Offset>[];
    void add(double x) {
      final cap = roundEnd(min(x, width - x), r) - _swell(x);
      top.add(Offset(x, cap));
      bottom.add(Offset(x, _height - cap));
    }

    for (var x = 0.0; x < width; x += x < r || x > width - r - 1 ? .5 : 2) {
      add(x);
    }
    add(width);
    return Path()..addPolygon([...top, ...bottom.reversed], true);
  }

  /// The ink in it and the light on the ink.
  (Path, Gloss?) draw() {
    const r = _height / 2;
    final length = min(_length, _width);
    // At the end of the tube there is nowhere to stretch.
    final room = ((_width - length) / r).clamp(0, 1);
    final nose = _nose.clamp(-r * .5, _height * .7) * room;
    final top = max(r, length - r - max(0, nose) * .6);
    final bottom = max(r, length - r + nose * .4);
    final tip = min(_width, length + nose);
    final swell = _swell(length - r);

    List<Offset> side(double to, double Function(double inset) y) => [
      for (var x = 0.0; x < to; x += x < r ? .5 : 2)
        Offset(x, y(roundEnd(x, r) - _swell(x))),
    ];
    // Two quarters of an oval meet at the tip.
    List<Offset> quarter(double from, double edge) => [
      for (var i = 0; i <= 14; i++)
        Offset(
          from + (tip - from) * sin(i / 14 * pi / 2),
          r + (edge - r) * cos(i / 14 * pi / 2),
        ),
    ];
    final path = Path()
      ..addPolygon([
        ...side(top, (inset) => inset),
        ...quarter(top, -swell),
        ...quarter(bottom, _height + swell).reversed,
        ...side(bottom, (inset) => _height - inset).reversed,
      ], true);
    if (top <= r + 6) return (path, null);
    return (
      path,
      (
        from: const Offset(r, _height * .3),
        to: Offset(top - 2, _height * .3),
        width: _height * .13,
        opacity: 1,
      ),
    );
  }
}
