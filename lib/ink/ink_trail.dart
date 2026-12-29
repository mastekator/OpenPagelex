import 'dart:math';

import 'package:flutter/widgets.dart';

import '../app_scope.dart';
import '../study/word_level.dart';
import '../theme/theme.dart';
import 'ink_body.dart';
import 'ink_motion.dart';
import 'ink_stage.dart';
import 'ink_sway.dart';
import 'ink_tubes.dart';

/// A lesson as ink in a glass tube: the length is the share of the covered words, from the left are
/// the learned ones, the empty glass is what is left. Screen readers do not see it: the words under
/// it say the same.
class LessonTrail extends StatefulWidget {
  const LessonTrail(this.counts, {super.key, this.height = Sizes.trail});

  /// How many words are on every level.
  final Map<WordLevel, int> counts;
  final double height;

  @override
  State<LessonTrail> createState() => _LessonTrailState();
}

class _LessonTrailState extends State<LessonTrail> {
  late final _ink = Trail(widget.counts);
  late final _bars = InkStage.of(context).bars;

  void _move() {
    if (AppScope.of(context).reduceMotion) _ink.settle();
    _bars.check();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _move();
  }

  @override
  void didUpdateWidget(LessonTrail old) {
    super.didUpdateWidget(old);
    _ink.go(widget.counts);
    _move();
  }

  @override
  Widget build(BuildContext context) => SwayBar(
    _bars,
    _ink,
    child: CustomPaint(
      size: Size(double.infinity, widget.height),
      painter: _TrailPainter(_ink, _bars, AppTheme.of(context)),
    ),
  );
}

/// The ink in a tube of some size. [covered] is null when all of it is [learned].
typedef TrailInk = ({
  double length,
  Path? covered,
  Path? learned,

  /// The thin line where the two inks meet.
  Path? border,
  Gloss? gloss,

  /// Bubbles of air, the big one first.
  List<({Offset at, double radius})> bubbles,
});

/// The ink in the tube. It keeps shares and no points, so any width is drawn at once.
class Trail extends InkMotion {
  Trail(Map<WordLevel, int> counts) {
    go(counts);
    settle();
  }

  /// The shares of the covered and of the learned words, then what is 1 when it is true. What comes
  /// and goes does it with these, so the ink never jumps.
  final _covered = InkSpring(), _learned = InkSpring();
  final _hasCovered = InkSpring(), _hasLearned = InkSpring();
  final _allCovered = InkSpring();

  /// All covered words are learned.
  final _onlyLearned = InkSpring();

  /// The ink of the learned words is the longer one of the two.
  final _mostLearned = InkSpring();

  late final _springs = [
    _covered,
    _learned,
    _hasCovered,
    _hasLearned,
    _allCovered,
    _onlyLearned,
    _mostLearned,
  ];
  List<double> _goals = const [];

  @override
  bool get busy => _springs.indexed.any(
    (one) =>
        (one.$2.at - _goals[one.$1]).abs() > .0002 || one.$2.v.abs() > .001,
  );

  /// 1 when the ink fills the whole tube.
  double get full => _part(_allCovered);

  void go(Map<WordLevel, int> counts) {
    final all = counts.values.fold(0, (a, b) => a + b);
    final learned = counts[WordLevel.learned] ?? 0;
    final covered = all - (counts[WordLevel.fresh] ?? 0);
    double when(bool isTrue) => isTrue ? 1 : 0;
    _goals = [
      covered / max(1, all),
      learned / max(1, all),
      when(covered > 0),
      when(learned > 0),
      when(covered > 0 && covered == all),
      when(learned > 0 && learned == covered),
      when(learned * 2 > all),
    ];
  }

  /// To the end of the movement at once.
  void settle() {
    for (final (i, spring) in _springs.indexed) {
      spring
        ..at = _goals[i]
        ..v = 0;
    }
  }

  @override
  void step() {
    const force = Springs.trail;
    for (final (i, spring) in _springs.indexed) {
      spring.step(_goals[i], force.k, force.c);
    }
    if (!busy) settle();
  }

  /// The share of the words is the same at any [sway].
  TrailInk draw(Size size, [Sway? sway]) {
    final Size(:width, :height) = size;
    final hasLearned = _part(_hasLearned), only = _part(_onlyLearned);
    final least = height * Trails.least, rest = height * Trails.leastRest;
    final length = _mix(
      min(
        width - height * Trails.gap,
        max(least * _part(_hasCovered), _part(_covered) * width),
      ),
      width,
      full,
    );
    if (length <= 0) {
      return (
        length: 0,
        covered: null,
        learned: null,
        border: null,
        gloss: null,
        bubbles: const [],
      );
    }
    final learned = _mix(
      max(
        0,
        min(length - rest, max(least * hasLearned, _part(_learned) * width)),
      ),
      length,
      only,
    );
    final isTwo = learned > 0 && learned < length;
    final shape = _Shape(size, length, full, sway);
    // The edge between the inks leans less, and it becomes the edge of all the ink.
    final inner = _mix(Trails.inner, 1, only);

    final bubbles = <({Offset at, double radius})>[];
    if (full > 0) {
      // In the middle of the longer ink, so never on the border while the phone is level.
      final home = _mix(
        (learned + width) / 2,
        learned / 2,
        _part(_mostLearned),
      );
      final apart = height * Trails.apart;
      for (final (i, one) in Trails.bubbles.indexed) {
        final way = sway?.bubbles[i].at.clamp(-1.0, 1.0) ?? 0;
        final place = home + i * apart;
        final last =
            (way < 0 ? height / 2 : width - height / 2 - apart) + i * apart;
        bubbles.add((
          at: Offset(
            // The big one pushes the small one ahead.
            max(
              _mix(place, last, way.abs()),
              i == 0 ? 0 : bubbles.last.at.dx + apart,
            ),
            height * one.y,
          ),
          radius: height * one.radius * full,
        ));
      }
    }

    final from = height * Trails.glossFrom;
    // The light gives way to a bubble and is not on the shortest ink.
    final clear = bubbles.isEmpty
        ? 1.0
        : ((bubbles.first.at.dx - from - Trails.glossLength) / height).clamp(
            0.0,
            1.0,
          );
    final light =
        ((length / height - Trails.glossFor) / .3).clamp(0.0, 1.0) *
        _mix(1, clear, full);
    final to =
        from + min(Trails.glossLength, _mix(length, learned, hasLearned) * .3);
    Offset under(double x) => Offset(
      x,
      height * (1 - min(.94, shape.depthAt(x)) + Trails.glossDepth),
    );
    return (
      length: length,
      covered: learned < length ? shape.body(length) : null,
      learned: learned > 0 ? shape.body(learned, inner) : null,
      border: isTwo
          // Thinner while one of the inks comes or goes.
          ? shape.border(
              learned,
              inner,
              min(1, min(learned / (least - rest), (length - learned) / rest)),
            )
          : null,
      gloss: light == 0
          ? null
          : (
              from: under(from),
              to: under(to),
              width: height * Trails.glossWidth,
              opacity: light,
            ),
      bubbles: bubbles,
    );
  }

  static double _part(InkSpring spring) => spring.at.clamp(0, 1);
}

/// Exactly [a] at 0 and [b] at 1.
double _mix(double a, double b, double k) => a * (1 - k) + b * k;

/// The ink of some length in a tube of some [size] with its surface and its edges.
class _Shape {
  _Shape(this.size, this._length, this._full, [Sway? sway]) {
    if (sway == null) return;
    _lean = sway.lean.at.clamp(-Trails.leanMost, Trails.leanMost);
    _wave = sway.wave.at;
    _short = min(1, _length / (size.height * Trails.leanFor));
    if (_length >= size.width || _isLevel) return;
    // The middle of the edge stays at the share of the words, so what the lean adds or takes goes
    // into the depth.
    final goal = _area(_Shape(size, _length, _full)._outline(_length, 1));
    for (var i = 0; i < 8; i++) {
      final off = goal - _area(_outline(_length, 1));
      if (off.abs() < goal * .001) break;
      _lift += off / (_length * size.height);
    }
  }

  final Size size;

  /// Of all the ink, and how full the tube is.
  final double _length, _full;
  double _lean = 0, _wave = 0;

  /// The surface of short ink leans less.
  double _short = 1;

  /// How much deeper all the ink is, a share of the height.
  double _lift = 0;

  bool get _isLevel => _lean == 0 && _wave == 0;

  static double _area(List<Offset> points) {
    var sum = 0.0, last = points.last;
    for (final p in points) {
      sum += last.dx * p.dy - p.dx * last.dy;
      last = p;
    }
    return sum.abs() / 2;
  }

  /// How deep the ink is at [x], a share of the height. There is no air over it when all is covered.
  double depthAt(double x) {
    final depth = _mix(Trails.deep, 1, _full);
    if (_isLevel) return depth;
    final along = x / _length;
    final sway =
        Trails.rise * _lean * (2 * along - 1) + _wave * cos(2 * pi * along);
    return (depth + (1 - _full) * _short * sway + _lift).clamp(
      Trails.bed,
      _mix(Trails.brim, 1, _full),
    );
  }

  /// The point inside the round ends of the tube.
  Offset _inside(double x, double y) {
    final inTube = x.clamp(0.0, size.width);
    final cap = roundEnd(min(inTube, size.width - inTube), size.height / 2);
    return Offset(inTube, y.clamp(cap, size.height - cap));
  }

  static const _parts = 32;

  /// The round edge of the ink of this [length], from the top down. It leans that [share] of the
  /// lean of the ink. It never touches the end of the tube: some words are still left.
  List<Offset> _edge(double length, double share) {
    final Size(:width, :height) = size;
    final bulge = min(height * Trails.bulge, length * .5);
    final reach =
        min(
          height * (_lean > 0 ? Trails.ahead : Trails.back),
          min(length * .7, max(0, width - length) * .8),
        ) *
        share *
        _lean;
    double at(double down) =>
        length + reach * (down - .5) + bulge * (.2 - pow(2 * down - 1, 4));
    final last = width - height * Trails.edgeGap * (1 - _full);
    final depth = depthAt(at(0));
    return [
      for (var i = 0; i <= _parts; i++)
        _inside(
          min(last, at(i / _parts)),
          height * (1 - depth * (1 - i / _parts)),
        ),
    ];
  }

  List<Offset> _outline(double length, double share) {
    final height = size.height, r = height / 2;
    final edge = _edge(length, share);
    final columns = [for (var x = 0.0; x < min(r, edge.first.dx); x += .5) x];
    return [
      for (final x in columns) _inside(x, height * (1 - depthAt(x))),
      // The same points for both inks, so they have one surface.
      if (!_isLevel)
        for (var x = r; x < edge.first.dx; x += _length / _parts)
          _inside(x, height * (1 - depthAt(x))),
      ...edge,
      for (final x in columns.reversed) _inside(x, height),
    ];
  }

  Path body(double length, [double share = 1]) => length >= size.width
      ? (Path()..addRRect(
          RRect.fromRectAndRadius(
            Offset.zero & size,
            Radius.circular(size.height / 2),
          ),
        ))
      : (Path()..addPolygon(_outline(length, share), true));

  /// The thickest in the middle, nothing at both ends.
  Path border(double length, double share, double thick) {
    final edge = _edge(length, share);
    Offset beside(int i, int side) {
      final half =
          size.height *
          Trails.border /
          2 *
          thick *
          sqrt(sin(pi * i / _parts).abs());
      return _inside(edge[i].dx + side * half, edge[i].dy);
    }

    return Path()..addPolygon([
      for (var i = 0; i <= _parts; i++) beside(i, 1),
      for (var i = _parts; i >= 0; i--) beside(i, -1),
    ], true);
  }
}

class _TrailPainter extends CustomPainter {
  _TrailPainter(this.trail, this.bars, this.c) : super(repaint: bars);

  final Trail trail;
  final SwayClock bars;
  final AppColors c;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final ink = trail.draw(size, bars.sway);
    final glass = RRect.fromRectAndRadius(
      (Offset.zero & size).deflate(1),
      Radius.circular(size.height / 2 - 1),
    );
    canvas.drawRRect(glass, Paint()..color = c.hollow);
    for (final (path, color) in [
      (ink.covered, c.inkCovered),
      (ink.learned, c.inkLearned),
      (ink.border, c.hollow),
    ]) {
      if (path != null) canvas.drawPath(path, Paint()..color = color);
    }
    if (ink.gloss case final gloss?) {
      canvas.drawLine(
        gloss.from,
        gloss.to,
        Paint()
          ..color = c.gloss.withValues(alpha: c.gloss.a * gloss.opacity)
          ..strokeWidth = gloss.width
          ..strokeCap = StrokeCap.round,
      );
    }
    for (final (i, (:at, :radius)) in ink.bubbles.indexed) {
      final rim = min(size.height * Trails.rim, radius * .4);
      canvas
        ..drawCircle(at, radius, Paint()..color = c.gloss)
        ..drawCircle(
          at,
          radius - rim / 2,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = rim
            ..color = c.air,
        );
      if (i > 0) continue;
      canvas.drawCircle(
        at - Offset(radius, radius) * .3,
        radius * .24,
        Paint()..color = c.glint,
      );
    }
    // Around a full tube it would look like a gap.
    if (trail.full == 1) return;
    canvas.drawRRect(
      glass,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = c.line.withValues(alpha: 1 - trail.full),
    );
  }

  /// Also when the ink has gone to its place without the clock.
  @override
  bool shouldRepaint(_TrailPainter old) => true;
}
