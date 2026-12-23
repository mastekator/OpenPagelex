// Spike for OPL-4: the liquid character as a closed ring of points on springs plus loose drops.
// Lengths are in units of a 120 x 120 box, time in seconds. State lives here, not in a widget.
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui';

const inkStep = 1 / 240;
const _n = 48;
const _tau = pi * 2;
const _base = 49.0;

double _bell(double d, double w) => exp(-(d / w) * (d / w));
double _turn(double a) => a > pi
    ? a - _tau
    : a < -pi
    ? a + _tau
    : a;

final _ang = Float64List.fromList([
  for (var i = 0; i < _n; i++) _turn(i / _n * _tau),
]);
final _sin = Float64List.fromList([for (final a in _ang) sin(a)]);
final _cos = Float64List.fromList([for (final a in _ang) cos(a)]);

/// Plain numbers, so any pose can flow into any other.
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
  });

  final double egg, arms, melt, gap, eyeY, eyeR, lid, mouthY, mouthW;
  final double open, blush;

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
  );
  static const flat = InkPose(
    egg: 0,
    melt: 1,
    eyeY: 0,
    eyeR: 9,
    lid: .8,
    mouthY: 12,
    mouthW: 5,
  );

  Float64List toList() => Float64List.fromList([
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
  ]);
}

class _Drop {
  _Drop(this.x, this.y, this.vx, this.vy, this.r);
  double x, y, vx, vy, r;
  double age = 0;
}

/// Pull of gravity relative to the way the phone is held, -1..1 on each axis.
class InkTilt {
  List<double>? _held;
  late List<double> _grav, _zero, _anchor;
  double _calm = 0;
  double x = 0, y = 0;

  /// Gravity in screen axes: right, down, towards the viewer.
  void hold(double right, double down, double viewer) {
    final g = [right, down, viewer];
    if (_held == null) {
      _grav = [...g];
      _zero = [...g];
      _anchor = [...g];
      _calm = 0;
    }
    _held = g;
  }

  void release() {
    _held = null;
    x = y = 0;
  }

  void step(double dt) {
    final held = _held;
    if (held == null) return;
    _calm += dt;
    var moved = 0.0;
    for (var i = 0; i < 3; i++) {
      moved += pow(_grav[i] - _anchor[i], 2);
    }
    if (sqrt(moved) > .05) {
      _anchor = [..._grav];
      _calm = 0;
    }
    final slow = _calm > 5 ? 3.0 : 30.0;
    for (var i = 0; i < 3; i++) {
      _grav[i] += (held[i] - _grav[i]) * (1 - exp(-dt / .12));
      _zero[i] += (_grav[i] - _zero[i]) * (1 - exp(-dt / slow));
    }
    final dx = _grav[0] - _zero[0];
    final dy = _zero[1] * _grav[2] - _zero[2] * _grav[1];
    final m = sqrt(dx * dx + dy * dy);
    final e = exp(2 * (m - .015) / .25);
    final k = m > .015 ? (e - 1) / (e + 1) / m : 0;
    x = dx * k;
    y = dy * k;
  }
}

class InkBody {
  InkBody({this.phase = 0, this.way = 5, this.tiltK = 60, this.tiltC = 13}) {
    for (var i = 0; i < _n; i++) {
      _r[i] = _radius(i);
    }
  }

  final double phase, way, tiltK, tiltC;
  final _p = InkPose.calm.toList();
  final _pv = Float64List(11);
  Float64List _goal = InkPose.calm.toList();
  final _r = Float64List(_n), _v = Float64List(_n), _t = Float64List(_n);
  final _e = Float64List(_n), _x = Float64List(_n), _y = Float64List(_n);
  final _drops = <_Drop>[];
  double _time = 0, _s = 1, _sv = 0, _j = 0, _jv = 0;
  double _lx = 0, _ly = 0, _lvx = 0, _lvy = 0;
  double size = 1;

  void pose(InkPose p) => _goal = p.toList();
  void hop(double power) => _jv -= power;

  void kick(double angle, double power, [double width = .7]) {
    var sum = 0.0;
    for (var i = 0; i < _n; i++) {
      sum += _bell(_turn(_ang[i] - angle), width);
    }
    for (var i = 0; i < _n; i++) {
      _v[i] += power * (_bell(_turn(_ang[i] - angle), width) - sum / _n);
    }
  }

  void burst(int n, double power) {
    for (var i = 0; i < n; i++) {
      final a = -1.5 + 3 * i / max(1, n - 1);
      final d = _edge(a) - 4;
      final v = power * (.8 + .4 * (i % 2));
      _drops.add(
        _Drop(sin(a) * d, -cos(a) * d, sin(a) * v, -cos(a) * v, 5 + i % 3),
      );
      kick(a, 60, .3);
    }
  }

  double _edge(double a) =>
      _s * _r[(((a + 2 * _tau) % _tau) / _tau * _n).round() % _n];

  double _radius(int i) {
    final egg = _p[0], arms = _p[1], m = _p[2], a = _ang[i];
    var r =
        _base +
        (3 + 5 * egg) * _bell(a, .5) +
        3 * egg * _sin[i] * _sin[i] +
        arms * cos(8 * a) +
        1.4 * sin(2 * a + phase);
    if (m > .001) {
      final w = 1 + .22 * m, h = 1 - .32 * m;
      r =
          r / sqrt(pow(_sin[i] / w, 2) + pow(_cos[i] / h, 2)) +
          11 * m * (_bell(a - 1.95, .42) + _bell(a + 1.95, .42));
      if (_cos[i] < -.2) {
        r = lerpDouble(r, min(r, _base * h / -_cos[i]), min(1, m * 2))!;
      }
    }
    return r;
  }

  bool get busy {
    if (_drops.isNotEmpty || (_s - size).abs() > .003) return true;
    if (_j.abs() > .2 || _jv.abs() > 2) return true;
    if (_lvx.abs() + _lvy.abs() > .05) return true;
    var sum = 0.0;
    for (var i = 0; i < _n; i++) {
      sum += _v[i].abs();
    }
    return sum / _n > 2.2 || _pv.any((v) => v.abs() > 1);
  }

  void step(double dt, InkTilt tilt) {
    _time += dt;
    _sv += (120 * (size - _s) - 14 * _sv) * dt;
    _s += _sv * dt;
    _jv += (-180 * _j - 10 * _jv) * dt;
    _j += _jv * dt;
    _lvx += (tiltK * (tilt.x - _lx) - tiltC * _lvx) * dt;
    _lx += _lvx * dt;
    _lvy += (tiltK * (tilt.y - _ly) - tiltC * _lvy) * dt;
    _ly += _lvy * dt;
    for (var k = 0; k < _p.length; k++) {
      _pv[k] += (260 * (_goal[k] - _p[k]) - 27 * _pv[k]) * dt;
      _p[k] += _pv[k] * dt;
    }
    final l2 = _lx * _lx + _ly * _ly;
    for (var i = 0; i < _n; i++) {
      final a = _ang[i], q = _lx * _sin[i] - _ly * _cos[i];
      _t[i] =
          _radius(i) +
          1.8 * (q + 2 * q * q - l2) +
          .75 *
              (sin(2 * a + 1.3 * _time + phase) +
                  .7 * sin(3 * a - 1.7 * _time));
      _e[i] = _r[i] - _t[i];
    }
    for (var i = 0; i < _n; i++) {
      final near = _e[(i + _n - 1) % _n] + _e[(i + 1) % _n] - 2 * _e[i];
      _v[i] += (-170 * _e[i] - 9 * _v[i] + 500 * near) * dt;
    }
    for (var i = 0; i < _n; i++) {
      _r[i] = (_t[i] + _e[i] + _v[i] * dt).clamp(18.0, 84.0);
    }
    for (final d in _drops) {
      d.age += dt;
      final back = d.age > .2;
      d.vx += ((back ? -150 * d.x : 0) - (back ? 3 : 4) * d.vx) * dt;
      d.vy += ((back ? -150 * d.y : 0) - (back ? 3 : 4) * d.vy) * dt;
      d.x += d.vx * dt;
      d.y += d.vy * dt;
    }
    _drops.removeWhere((d) {
      final a = atan2(d.x, -d.y);
      final home =
          d.age > .2 && sqrt(d.x * d.x + d.y * d.y) < _edge(a) + d.r * .1;
      if (home) kick(a, d.r * 14, .45);
      return home;
    });
  }

  /// Paints around the origin; the canvas is already scaled to the 120-unit box.
  void paint(Canvas c, Color fill, Color belly, Color cheek, double unit) {
    final squash = (max(0.0, _j) / 60).clamp(0.0, .3);
    final stretch = (_jv.abs() / 2600).clamp(0.0, .3);
    final sx = (1 - stretch / 2) * (1 + squash * .8);
    final sy = (1 + stretch) * (1 - squash);
    final oy = 3 + min(0.0, _j) + squash * _base * _s + _p[2] * 15 * _s;
    c.save();
    c.translate(_lx * way / unit, _ly * way / unit + oy);
    final paint = Paint()..color = fill;
    for (final d in _drops) {
      _paintDrop(c, d, paint);
    }
    for (var i = 0; i < _n; i++) {
      _x[i] = _r[i] * _sin[i] * _s * sx;
      _y[i] = -_r[i] * _cos[i] * _s * sy;
    }
    final ring = Path()..moveTo((_x[47] + _x[0]) / 2, (_y[47] + _y[0]) / 2);
    for (var i = 0; i < _n; i++) {
      final j = (i + 1) % _n;
      ring.quadraticBezierTo(
        _x[i],
        _y[i],
        (_x[i] + _x[j]) / 2,
        (_y[i] + _y[j]) / 2,
      );
    }
    c.drawPath(ring, paint);
    final low = Path()..moveTo(_x[12], _y[12]);
    for (var i = 13; i < 36; i++) {
      low.quadraticBezierTo(
        _x[i],
        _y[i],
        (_x[i] + _x[i + 1]) / 2,
        (_y[i] + _y[i + 1]) / 2,
      );
    }
    low
      ..lineTo(_x[36], _y[36])
      ..quadraticBezierTo(
        0,
        max(_y[12], _y[36]) + 62 * _s * (1 - .35 * _p[2]),
        _x[12],
        _y[12],
      );
    c.drawPath(low, Paint()..color = belly);
    c.scale(sx * _s, sy * _s);
    _paintFace(c, cheek);
    c.restore();
  }

  void _paintDrop(Canvas c, _Drop d, Paint paint) {
    c.drawCircle(Offset(d.x, d.y), d.r, paint);
    final dist = sqrt(d.x * d.x + d.y * d.y), a = atan2(d.x, -d.y);
    final edge = _edge(a), gap = dist - edge - d.r, reach = d.r * 2.4 + 5;
    if (gap > reach || dist < edge * .8) return;
    final q = (1 - max(0, gap) / reach).clamp(0.0, 1.0);
    final nx = d.x / dist, ny = d.y / dist;
    final foot = min(.75, d.r * (.5 + .7 * q) / edge);
    final mid = d.r * q * q * .7, top = 1.25 * sqrt(q);
    Offset at(double n, double m) => Offset(nx * n - ny * m, ny * n + nx * m);
    final n0 = (edge - 1.5) * cos(foot), m0 = (edge - 1.5) * sin(foot);
    final n1 = dist - d.r * cos(top), m1 = d.r * sin(top);
    final nm = (n0 + n1) / 2;
    final a0 = at(n0, m0), a1 = at(nm, mid), a2 = at(n1, m1);
    final b0 = at(n0, -m0), b1 = at(nm, -mid), b2 = at(n1, -m1);
    c.drawPath(
      Path()
        ..moveTo(a0.dx, a0.dy)
        ..cubicTo(a1.dx, a1.dy, a1.dx, a1.dy, a2.dx, a2.dy)
        ..lineTo(d.x, d.y)
        ..lineTo(b2.dx, b2.dy)
        ..cubicTo(b1.dx, b1.dy, b1.dx, b1.dy, b0.dx, b0.dy)
        ..lineTo(0, 0)
        ..close(),
      paint,
    );
  }

  void _paintFace(Canvas c, Color cheek) {
    const ink = Color(0xFF14204F), shine = Color(0xFFFFFFFF);
    final gap = _p[3], ey = _p[4], er = _p[5], lid = _p[6].clamp(0.0, 1.15);
    final my = _p[7], mw = _p[8], open = max(0.0, _p[9]);
    final fill = Paint();
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    if (_p[10] > .02) {
      fill.color = cheek.withValues(alpha: _p[10].clamp(0, 1));
      for (final m in const [-1, 1]) {
        final o = Offset(m * (gap + er + 4), max(ey + er * .9, my));
        c.drawOval(Rect.fromCenter(center: o, width: 12, height: 8), fill);
      }
    }
    for (final m in const [-1, 1]) {
      final x = m * gap;
      if (lid > .22) {
        c.drawOval(
          Rect.fromCenter(
            center: Offset(x, ey),
            width: er * 2,
            height: er * 2 * lid,
          ),
          fill..color = shine,
        );
        final o = Offset(x + er * (.2 + .24 * _lx), ey + er * .24 * _ly);
        c.drawOval(
          Rect.fromCenter(
            center: o,
            width: er * 1.1,
            height: er * 1.1 * min(1, lid),
          ),
          fill..color = ink,
        );
      } else {
        final up = er * 1.5 * (1 - lid / .22);
        c.drawPath(
          Path()
            ..moveTo(x - er, ey + up * .3)
            ..quadraticBezierTo(x, ey - up, x + er, ey + up * .3),
          line
            ..color = ink
            ..strokeWidth = er * .46,
        );
      }
    }
    if (open > .6) {
      c.drawPath(
        Path()
          ..moveTo(-mw, my)
          ..quadraticBezierTo(0, my + 4, mw, my)
          ..quadraticBezierTo(mw * .85, my + 5 + open, 0, my + 5 + open)
          ..quadraticBezierTo(-mw * .85, my + 5 + open, -mw, my),
        fill..color = ink,
      );
    }
    c.drawPath(
      Path()
        ..moveTo(-mw, my)
        ..quadraticBezierTo(0, my + 8, mw, my),
      line
        ..color = ink
        ..strokeWidth = 2.8,
    );
  }
}
