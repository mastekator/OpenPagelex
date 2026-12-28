import 'dart:math';

import 'package:flutter/widgets.dart';

import '../app_scope.dart';
import '../study/word_level.dart';
import '../theme/theme.dart';
import 'ink_body.dart';
import 'ink_motion.dart';
import 'ink_tubes.dart';

/// A lesson as ink in a glass tube: the length is the share of the words, the depth is their level.
/// The new words are the empty glass. Screen readers do not see it: the screen has the words.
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

/// The ink in the tube. It keeps shares and no points, so any width is drawn at once.
class Trail extends InkMotion {
  Trail(Map<WordLevel, int> counts) {
    go(counts);
    settle();
  }

  /// From the left to the right.
  static const _order = [
    WordLevel.learned,
    WordLevel.growing,
    WordLevel.started,
    WordLevel.fresh,
  ];

  /// How deep the ink is, a share of the height.
  static const _learned = 1.0, _growing = .62, _started = .3;

  /// For every level: its share of the words, and 1 when it has any. A level comes and goes with the
  /// second number, so the ink never jumps.
  final _shares = List.generate(4, (_) => InkSpring());
  final _has = List.generate(4, (_) => InkSpring());
  List<double> _shareGoals = const [], _hasGoals = const [];

  Iterable<(InkSpring, double)> get _springs sync* {
    for (var i = 0; i < 4; i++) {
      yield (_shares[i], _shareGoals[i]);
      yield (_has[i], _hasGoals[i]);
    }
  }

  @override
  bool get busy => _springs.any(
    (one) => (one.$1.at - one.$2).abs() > .0002 || one.$1.v.abs() > .001,
  );

  void go(Map<WordLevel, int> counts) {
    final words = [for (final level in _order) counts[level] ?? 0];
    final all = max(1, words.reduce((a, b) => a + b));
    _shareGoals = [for (final count in words) count / all];
    _hasGoals = [for (final count in words) count > 0 ? 1 : 0];
  }

  /// To the end of the movement at once.
  void settle() {
    for (final (spring, goal) in _springs) {
      spring
        ..at = goal
        ..v = 0;
    }
  }

  @override
  void step() {
    const force = Springs.trail;
    for (final (spring, goal) in _springs) {
      spring.step(goal, force.k, force.c);
    }
    if (!busy) settle();
  }

  /// The ink in a tube of this [size], null when no word is started, and the light on the ink of the
  /// learned words.
  (Path?, Gloss?) draw(Size size) {
    final Size(:width, :height) = size;
    double share(int i) => max(0, _shares[i].at);
    double has(int i) => _has[i].at.clamp(0, 1);
    final first = share(0) * width, second = first + share(1) * width;
    // One word of many is seen too.
    final least = height * .9 * min(1, has(0) + has(1) + has(2));
    final last = min(width, max(second + share(2) * width, least));
    if (last <= 0) return (null, null);

    double mix(double a, double b, double k) => a + (b - a) * k;
    // A level without words has the depth of its neighbour, so there is no slope to it.
    final left = mix(mix(_started, _growing, has(1)), _learned, has(0));
    final middle = mix(mix(left, _started, has(2)), _growing, has(1));
    final right = mix(middle, _started, has(2));
    double slope(double x) => 1 / (1 + exp(-x / (height * .3 / 2.2)));
    double deep(double x) =>
        height *
        (left +
            (middle - left) * slope(x - first) +
            (right - middle) * slope(x - second));

    final r = height / 2;
    final top = <Offset>[], bottom = <Offset>[];
    void add(double x) {
      final cap = roundEnd(min(x, width - x), r), depth = deep(x);
      // The end of the ink is round until it meets the end of the tube.
      final end = roundEnd(last - x, min(depth / 2, r)) * has(3);
      final y = (height - depth + end).clamp(cap, height - cap);
      top.add(Offset(x, y));
      bottom.add(Offset(x, max(y, height - max(cap, end))));
    }

    for (var x = 0.0; x < last; x += x < r || x > last - r - 1 ? .5 : 1) {
      add(x);
    }
    add(last);
    final path = Path()..addPolygon([...top, ...bottom.reversed], true);

    final light = has(0) * ((first / height - 1.3) / .3).clamp(0, 1);
    if (light == 0) return (path, null);
    return (
      path,
      (
        from: Offset(r, height * .3),
        to: Offset(max(r + 1, first - r * .9), height * .3),
        width: (height * .13).roundToDouble(),
        opacity: light,
      ),
    );
  }
}

class _TrailPainter extends CustomPainter {
  _TrailPainter(this.trail, this.c, {super.repaint});

  final Trail trail;
  final AppColors c;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final (ink, gloss) = trail.draw(size);
    if (ink != null) canvas.drawPath(ink, Paint()..color = c.spark);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        (Offset.zero & size).deflate(1),
        Radius.circular(size.height / 2 - 1),
      ),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = c.line,
    );
    if (gloss == null) return;
    canvas.drawLine(
      gloss.from,
      gloss.to,
      Paint()
        ..color = c.gloss.withValues(alpha: c.gloss.a * gloss.opacity)
        ..strokeWidth = gloss.width
        ..strokeCap = StrokeCap.round,
    );
  }

  /// Also when the ink has gone to its place without the clock.
  @override
  bool shouldRepaint(_TrailPainter old) => true;
}
