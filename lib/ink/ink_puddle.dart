import 'dart:math';

import 'package:flutter/rendering.dart';

import '../theme/theme.dart';
import '../widgets/mark_painter.dart';
import 'ink_painter.dart';

/// One blot over all lines of a text, and its way to a character after the answer: it parts into
/// drops that fly one after another. Everything is a function of time, in points and seconds.
/// Drawn from the start of the text: for the other direction the picture is turned over.
class InkPuddle {
  /// Over all the text.
  factory InkPuddle.over(RenderParagraph text) => InkPuddle(
    textLines(text, TextRange(start: 0, end: text.text.toPlainText().length)),
    text.size.width,
    isRightToLeft: text.textDirection == TextDirection.rtl,
  );

  /// The [lines] of a text laid out in [width].
  factory InkPuddle(
    List<Rect> lines,
    double width, {
    required bool isRightToLeft,
  }) {
    final text = lines.reduce((a, b) => a.expandToInclude(b));
    final (left, right) = isRightToLeft
        ? (width - text.right, width - text.left)
        : (text.left, text.right);
    final end = min(max(right, left + _least), width - 5);
    return InkPuddle._(
      Rect.fromLTRB(left - 3, text.top, end + 3, text.bottom),
      hasRoom: width - end > 20,
      isOneLine: text.height < 1.8 * lines.first.height,
    );
  }

  InkPuddle._(this.box, {required this._hasRoom, required this._isOneLine}) {
    final radius = Radius.circular(box.shortestSide / 2 * .86);
    final edge = Path()
      ..moveTo(box.left, box.center.dy)
      ..lineTo(box.left, box.top + radius.y)
      ..arcToPoint(Offset(box.left + radius.x, box.top), radius: radius)
      ..lineTo(box.right - radius.x, box.top)
      ..arcToPoint(Offset(box.right, box.top + radius.y), radius: radius)
      ..lineTo(box.right, box.bottom - radius.y)
      ..arcToPoint(Offset(box.right - radius.x, box.bottom), radius: radius)
      ..lineTo(box.left + radius.x, box.bottom)
      ..arcToPoint(Offset(box.left, box.bottom - radius.y), radius: radius)
      ..close();
    final way = edge.computeMetrics().single;
    final round = 2 * (box.width + box.height + 4);
    final swells = max(6, (round / 46).round());
    final ends = [0.0];
    for (var i = 0; i < swells; i++) {
      ends.add(ends.last + _long[i % _long.length]);
    }
    final count = (round / 7).round();
    var swell = 0;
    for (var i = 0; i < count; i++) {
      final at = i / count * ends.last;
      while (at >= ends[swell + 1]) {
        swell++;
      }
      final share = (at - ends[swell]) / (ends[swell + 1] - ends[swell]);
      final point = way.getTangentForOffset(way.length * i / count)!;
      _edge.add((
        at: point.position,
        out:
            Offset(point.vector.dy, -point.vector.dx) *
            (_high[swell % _high.length] * sqrt(sin(pi * share))),
      ));
    }
  }

  /// The lines with a little more on the sides.
  final Rect box;
  final bool _hasRoom, _isOneLine;

  /// Points of the edge without the swells, and how far a swell takes each, 0..1.
  final _edge = <({Offset at, Offset out})>[];

  /// The least width, for a text of a few letters.
  static const double _least = 84;

  /// The swells along the edge, always the same: how long and how high.
  static const _long = [
    ...[1.35, .8, 1.1, .7, 1.5, .95],
    ...[.75, 1.25, .85, 1.6, .7, 1.05],
  ];
  static const _high = [
    ...[.75, 1.0, .55, .9, .7, 1.0],
    ...[.5, .85, 1.0, .6, .95, .7],
  ];

  /// From 0 to 1 a touch shakes it, at both ends it is at rest.
  static double _joltOf(double shake) =>
      sin(shake * 3 * pi) * exp(-2.6 * shake) * (shake < 1 ? 1 : 0);

  List<Offset> outline([double shake = 0]) {
    final jolt = _joltOf(shake), middle = box.center.dy;
    final wave = pow(1 + .9 * jolt, 2);
    return [
      for (final (:at, :out) in _edge)
        Offset(
          at.dx + out.dx * 9 * wave + 3 * jolt,
          middle +
              (at.dy + out.dy * (out.dy > 0 ? 9 : 5) * wave - middle) *
                  (1 - .24 * jolt),
        ),
    ];
  }

  /// The loose drops at the end of the text. They dry when the ink starts to leave.
  List<({Offset at, double r})> _loose(double shake, double time) {
    final jolt = _joltOf(shake), size = 1 - _part(time, 0, .15);
    final Rect(:right, :top) = box;
    if (_isOneLine || size == 0) return const [];
    return _hasRoom
        ? [
            (at: Offset(right + 17, top + 5 - 3 * jolt), r: 3.4 * size),
            (at: Offset(right + 25, top + 13 + 2 * jolt), r: 2 * size),
          ]
        : [(at: Offset(right + 7, top - 2 - 3 * jolt), r: 2.4 * size)];
  }

  /// The parts it falls into, from the start of the text.
  late final lumps = _split();

  List<InkLump> _split() {
    final edge = outline();
    final xs = [for (final point in edge) point.dx];
    final left = xs.reduce(min) + .5, right = xs.reduce(max) - .5;
    final count = ((right - left) / 56).round().clamp(2, 6);
    final width = (right - left) / count;
    return [
      for (var i = 0; i < count; i++)
        InkLump._(
          edge,
          max(left, left + width * i - 4),
          min(right, left + width * (i + 1) + 4),
          r: _sizes[i],
          side: _sides[i],
          turn: _turns[count]![i],
        ),
    ];
  }

  static const _sizes = [10.0, 11.5, 9.5, 11.0, 10.0, 11.0];
  static const _sides = [-14.0, 10.0, -6.0, 16.0, -10.0, 6.0];

  /// Which one goes when: they part in several places at once.
  static const _turns = {
    2: [0, 1],
    3: [0, 2, 1],
    4: [0, 2, 1, 3],
    5: [0, 3, 1, 4, 2],
    6: [0, 3, 1, 5, 2, 4],
  };

  /// At rest, or shaken by a touch.
  void paint(Canvas canvas, AppColors c, {double shake = 0}) {
    _fill(canvas, [inkRing(outline(shake))], c.spill, c.spillLo);
    _paintLoose(canvas, c, shake: shake);
  }

  /// [time] after the ink has started to leave for [to], while some of it is on the way.
  void paintLeaving(Canvas canvas, AppColors c, double time, Offset to) {
    final flying = [
      for (final lump in lumps)
        if (time < lump.end) lump,
    ];
    final far = flying.map((lump) => lump._wayAt(time)).reduce(max);
    _fill(
      canvas,
      [
        for (final lump in flying)
          inkRing(lump.outline(time, to, freed: _freed(lump, time))),
      ],
      Color.lerp(c.spill, c.blot, far)!,
      Color.lerp(c.spillLo, c.blotLo, far)!,
    );
    _paintLoose(canvas, c, time: time);
  }

  /// How round the left and the right side of a lump are: a neighbour lets it go when the first of
  /// the two starts.
  (double, double) _freed(InkLump lump, double time) {
    final i = lumps.indexOf(lump);
    double from(int near) {
      if (near < 0 || near == lumps.length) return 0;
      final start = min(lumps[near].start, lump.start);
      return _soft(_part(time, start, start + .1));
    }

    return (from(i - 1), from(i + 1));
  }

  void _fill(Canvas canvas, List<Path> shapes, Color body, Color belly) {
    for (final shape in shapes) {
      canvas.drawPath(shape.shift(const Offset(0, 3)), Paint()..color = belly);
    }
    for (final shape in shapes) {
      canvas.drawPath(shape, Paint()..color = body);
    }
  }

  void _paintLoose(
    Canvas canvas,
    AppColors c, {
    double shake = 0,
    double time = 0,
  }) {
    for (final (:at, :r) in _loose(shake, time)) {
      canvas.drawCircle(at, r, Paint()..color = c.spill);
    }
    final light = 1 - _part(time, 0, .1);
    if (light == 0) return;
    final x = box.left + min(13, box.width * .3), y = box.top + 5;
    final width = min(15.0, box.width * .3);
    canvas.drawPath(
      Path()
        ..moveTo(x, y + 3)
        ..relativeQuadraticBezierTo(width * .45, -3.4, width, -3.6)
        ..moveTo(x + width + 6, y)
        ..relativeLineTo(.1, 0),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round
        ..color = c.onBlot.withValues(alpha: light),
    );
  }
}

/// A part of a puddle that becomes a drop and flies away.
class InkLump {
  InkLump._(
    List<Offset> edge,
    double left,
    double right, {
    required this.r,
    required this._side,
    required int turn,
  }) : start = turn * seconds(Motion.drinkNext) {
    const columns = 12;
    double round(double way) =>
        sqrt(1 - pow(1 - (way / 15).clamp(0.0, 1.0), 2));
    final low = <_LumpPoint>[];
    for (var i = 0; i < columns; i++) {
      final x = left + (right - left) * i / (columns - 1);
      final (top, bottom) = _across(edge, x);
      _LumpPoint point(double y) => (
        at: Offset(x, y),
        middle: (top + bottom) / 2,
        left: round(x - left),
        right: round(right - x),
      );
      _points.add(point(top));
      low.add(point(bottom));
    }
    _points.addAll(low.reversed);
    center = Offset(
      (left + right) / 2,
      _points.map((p) => p.at.dy).reduce((a, b) => a + b) / _points.length,
    );
  }

  /// The size of its drop.
  final double r;

  /// How far its way bends.
  final double _side;

  /// When it leaves and when it is there.
  final double start;
  double get end => start + seconds(Motion.drink);

  /// Where it leaves from.
  late final Offset center;

  /// Its upper edge, then the lower one backwards.
  final _points = <_LumpPoint>[];

  /// The upper and the lower edge of a closed line at [x].
  static (double, double) _across(List<Offset> line, double x) {
    var top = double.infinity, bottom = double.negativeInfinity;
    for (final (i, a) in line.indexed) {
      final b = line[(i + 1) % line.length];
      if ((a.dx <= x) == (b.dx <= x)) continue;
      final y = a.dy + (b.dy - a.dy) * (x - a.dx) / (b.dx - a.dx);
      top = min(top, y);
      bottom = max(bottom, y);
    }
    return (top, bottom);
  }

  double _shareAt(double time) => _part(time, start, end);
  double _wayAt(double time) =>
      pow(_part(_shareAt(time), .1, 1), 1.9).toDouble();

  List<Offset> outline(
    double time,
    Offset to, {
    (double, double) freed = (0, 0),
  }) {
    final way = _wayAt(time), rest = 1 - way;
    final isDrop = _soft(_part(_shareAt(time), 0, .46));
    // The curve it flies along, and the direction back.
    final bend = Offset(
      center.dx + _side + (to.dx - center.dx) * .2,
      center.dy + (to.dy - center.dy) * .55,
    );
    final at = center * rest * rest + bend * 2 * rest * way + to * way * way;
    final back = (center - bend) * rest + (bend - to) * way;
    final behind = back.distance == 0 ? Offset.zero : back / back.distance;
    final tail = 22 * isDrop * sin(pi * min(1, way * 1.1));
    final size = r * (1 - .35 * _part(way, .8, 1));
    final (freeLeft, freeRight) = freed;
    return [
      for (final (i, point) in _points.indexed)
        () {
          final out = Offset.fromDirection(
            pi + (i + .5) / _points.length * 2 * pi,
          );
          final along = max(0.0, out.dx * behind.dx + out.dy * behind.dy);
          final drop = at + out * size + behind * (tail * pow(along, 3));
          final high =
              (point.at.dy - point.middle) *
              (1 + (point.left - 1) * freeLeft) *
              (1 + (point.right - 1) * freeRight);
          final part = Offset(point.at.dx, point.middle + high) + at - center;
          return Offset.lerp(part, drop, isDrop)!;
        }(),
    ];
  }
}

/// A point of a lump, the middle of the puddle there, and how high the lump is there when its side
/// is round, 0..1.
typedef _LumpPoint = ({Offset at, double middle, double left, double right});

/// Turns over what is drawn in [width] from left to right.
void turnOver(Canvas canvas, double width) => canvas
  ..translate(width, 0)
  ..scale(-1, 1);

double seconds(Duration time) => time.inMicroseconds / 1e6;
double _part(double at, double from, double to) =>
    ((at - from) / (to - from)).clamp(0.0, 1.0);
double _soft(double t) => t * t * (3 - 2 * t);
