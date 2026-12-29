import 'dart:math';

import 'package:flutter/widgets.dart';

import '../app_scope.dart';
import '../study/word_level.dart';
import '../theme/theme.dart';
import 'ink_body.dart';
import 'ink_motion.dart';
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

class _LessonTrailState extends State<LessonTrail>
    with SingleTickerProviderStateMixin {
  late final _ink = Trail(widget.counts);
  late final _clock = InkClock(this, (passed) {
    _ink.advance(passed);
    return _ink.busy;
  });

  void _move() {
    if (AppScope.of(context).reduceMotion) {
      _clock.stop();
      _ink.settle();
    } else if (_ink.busy) {
      _clock.start();
    }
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
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomPaint(
      size: Size(double.infinity, widget.height),
      painter: _TrailPainter(_ink, AppTheme.of(context), repaint: _clock),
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

  TrailInk draw(Size size) {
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

    final bubbles = <({Offset at, double radius})>[];
    if (full > 0) {
      // In the middle of the longer ink, so never on the border.
      final home = _mix(
        (learned + width) / 2,
        learned / 2,
        _part(_mostLearned),
      );
      for (final (i, one) in Trails.bubbles.indexed) {
        bubbles.add((
          at: Offset(home + i * height * Trails.apart, height * one.y),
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
    final y = height * (1 - min(.94, _depth) + Trails.glossDepth);
    return (
      length: length,
      covered: learned < length ? _body(length, size) : null,
      learned: learned > 0 ? _body(learned, size) : null,
      border: isTwo
          // Thinner while one of the inks comes or goes.
          ? _border(
              learned,
              size,
              min(1, min(learned / (least - rest), (length - learned) / rest)),
            )
          : null,
      gloss: light == 0
          ? null
          : (
              from: Offset(from, y),
              to: Offset(
                from +
                    min(
                      Trails.glossLength,
                      _mix(length, learned, hasLearned) * .3,
                    ),
                y,
              ),
              width: height * Trails.glossWidth,
              opacity: light,
            ),
      bubbles: bubbles,
    );
  }

  static double _part(InkSpring spring) => spring.at.clamp(0, 1);

  /// Exactly [a] at 0 and [b] at 1.
  static double _mix(double a, double b, double k) => a * (1 - k) + b * k;

  /// How deep the ink is, a share of the height. There is no air over it when all is covered.
  double get _depth => _mix(Trails.deep, 1, full);

  /// The point inside the round ends of the tube.
  static Offset _inside(double x, double y, Size size) {
    final inTube = x.clamp(0.0, size.width);
    final cap = roundEnd(min(inTube, size.width - inTube), size.height / 2);
    return Offset(inTube, y.clamp(cap, size.height - cap));
  }

  static const _parts = 32;

  /// The round edge of the ink of this [length], from the top down.
  List<Offset> _edge(double length, Size size) {
    final height = size.height;
    final bulge = min(height * Trails.bulge, length * .5);
    final last = size.width - height * Trails.edgeGap * (1 - full);
    return [
      for (var i = 0; i <= _parts; i++)
        _inside(
          min(last, length + bulge * (.2 - pow(2 * i / _parts - 1, 4))),
          height * (1 - _depth * (1 - i / _parts)),
          size,
        ),
    ];
  }

  Path _body(double length, Size size) {
    final Size(:width, :height) = size;
    final r = height / 2;
    if (length >= width) {
      return Path()..addRRect(
        RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(r)),
      );
    }
    final edge = _edge(length, size);
    final columns = [for (var x = 0.0; x < min(r, edge.first.dx); x += .5) x];
    return Path()..addPolygon([
      for (final x in columns) _inside(x, height * (1 - _depth), size),
      ...edge,
      for (final x in columns.reversed) _inside(x, height, size),
    ], true);
  }

  /// The thickest in the middle, nothing at both ends.
  Path _border(double length, Size size, double thick) {
    final edge = _edge(length, size);
    Offset beside(int i, int side) {
      final half =
          size.height *
          Trails.border /
          2 *
          thick *
          sqrt(sin(pi * i / _parts).abs());
      return _inside(edge[i].dx + side * half, edge[i].dy, size);
    }

    return Path()..addPolygon([
      for (var i = 0; i <= _parts; i++) beside(i, 1),
      for (var i = _parts; i >= 0; i--) beside(i, -1),
    ], true);
  }
}

class _TrailPainter extends CustomPainter {
  _TrailPainter(this.trail, this.c, {super.repaint});

  final Trail trail;
  final AppColors c;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final ink = trail.draw(size);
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
