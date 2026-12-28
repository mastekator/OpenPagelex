import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openpagelex/ink/ink_trail.dart';
import 'package:openpagelex/study/word_level.dart';
import 'package:openpagelex/theme/theme.dart';

import '../helpers.dart';

const _frame = Duration(microseconds: 8333);

/// In the order of the tube.
Map<WordLevel, int> _words(int learned, int growing, int started, int fresh) =>
    {
      WordLevel.learned: learned,
      WordLevel.growing: growing,
      WordLevel.started: started,
      WordLevel.fresh: fresh,
    };

/// How deep the ink is at every point of the tube.
/// Counting the points is slow, so a test of many frames takes larger steps.
List<double> _depths(
  Trail trail,
  Size size, {
  double across = 1,
  double down = .2,
}) {
  final (ink, _) = trail.draw(size);
  return [
    for (var x = .5; x < size.width; x += across)
      ink == null ? 0 : _depth(ink, x, size.height, down),
  ];
}

double _depth(Path ink, double x, double height, double step) {
  var points = 0;
  for (var y = step / 2; y < height; y += step) {
    if (ink.contains(Offset(x, y))) points++;
  }
  return points * step;
}

double _length(Trail trail, Size size) =>
    trail.draw(size).$1?.getBounds().right ?? 0;

void main() {
  const sizes = [
    Size(320, Sizes.trail),
    Size(320, Sizes.trailLarge),
    Size(240, Sizes.trail),
  ];

  test('no words and only new words are empty glass', () {
    for (final counts in [
      _words(0, 0, 0, 0),
      _words(0, 0, 0, 120),
      const <WordLevel, int>{},
    ]) {
      final trail = Trail(counts);
      expect(trail.busy, isFalse);
      expect(trail.draw(sizes.first), (null, null));
    }
  });

  test('one word of 120 is seen on every level', () {
    for (final size in sizes) {
      for (final counts in [
        _words(1, 0, 0, 119),
        _words(0, 1, 0, 119),
        _words(0, 0, 1, 119),
      ]) {
        final trail = Trail(counts);
        expect(_length(trail, size), closeTo(size.height * .9, .01));
        final (ink, gloss) = trail.draw(size);
        final Rect(:left, :top, :bottom) = ink!.getBounds();
        expect(left, 0);
        expect(top, greaterThanOrEqualTo(0));
        expect(bottom, lessThanOrEqualTo(size.height));
        expect(gloss, isNull);
      }
    }
  });

  test('all words on one level fill the tube to its depth', () {
    for (final size in sizes) {
      for (final (counts, deep) in [
        (_words(120, 0, 0, 0), 1.0),
        (_words(0, 120, 0, 0), .62),
        (_words(0, 0, 120, 0), .3),
      ]) {
        final trail = Trail(counts);
        expect(_length(trail, size), size.width);
        final depths = _depths(trail, size);
        for (final x in [size.width ~/ 4, size.width ~/ 2, size.width ~/ 1.2]) {
          expect(depths[x], closeTo(size.height * deep, .3));
        }
      }
    }
  });

  test('levels go down from the left, then the glass is empty', () {
    for (final size in sizes) {
      final trail = Trail(_words(30, 30, 30, 30)), h = size.height;
      final depths = _depths(trail, size), part = size.width / 4;
      expect(depths[(part * .5).round()], closeTo(h, .3));
      expect(depths[(part * 1.5).round()], closeTo(h * .62, .3));
      expect(depths[(part * 2.5).round()], closeTo(h * .3, .3));
      expect(depths[(part * 3.1).round()], 0);
      expect(_length(trail, size), closeTo(part * 3, .01));
      // A soft slope and no step.
      for (var x = h.round(); x < part * 3 - h; x++) {
        expect((depths[x + 1] - depths[x]).abs(), lessThan(h * .08));
      }
      expect(trail.draw(size).$2!.opacity, 1);
    }
  });

  test('the ink never jumps, whatever changes', () {
    const size = Size(320, Sizes.trailLarge);
    List<double> depths(Trail trail) =>
        _depths(trail, size, across: 8, down: .5);
    final all = [
      _words(0, 0, 0, 120),
      _words(0, 0, 1, 119),
      _words(1, 0, 0, 119),
      _words(7, 20, 15, 78),
      _words(7, 0, 35, 78),
      _words(0, 64, 56, 0),
      _words(120, 0, 0, 0),
      _words(2, 6, 5, 4),
      _words(0, 0, 0, 0),
    ];
    for (final from in all) {
      for (final to in all) {
        final trail = Trail(from);
        var before = depths(trail), bounds = _bounds(trail, size);
        trail.go(to);
        expect(depths(trail), before);
        for (var frame = 0; trail.busy; frame++) {
          trail.advance(_frame);
          final boundsNow = _bounds(trail, size);
          expect((boundsNow.right - bounds.right).abs(), lessThan(10));
          expect((boundsNow.height - bounds.height).abs(), lessThan(4));
          bounds = boundsNow;
          // Pairs of frames in a row, not all of them.
          if (frame % 6 > 1) continue;
          final now = depths(trail);
          if (frame % 6 == 1) {
            var moved = 0.0;
            for (var x = 0; x < now.length; x++) {
              moved += (now[x] - before[x]).abs() * 8;
            }
            expect(moved, lessThan(320 * 24 * .045));
          }
          before = now;
        }
        expect(depths(trail), depths(Trail(to)));
      }
    }
  });

  test('the light comes and goes with the length of the learned part', () {
    // One word is one point long.
    for (final Size(:height) in sizes) {
      double light(int words) =>
          _light(Trail(_words(words, 0, 0, 320 - words)), Size(320, height));
      for (var words = 1; words < 320; words++) {
        final change = light(words) - light(words - 1);
        expect(change, inInclusiveRange(0, 1 / (height * .3) + .001));
        if (words <= height * 1.3) expect(light(words), 0);
        if (words >= height * 1.6) expect(light(words), 1);
      }
    }
  });

  test('new counts in the middle of the way go on from there', () {
    const size = Size(320, Sizes.trail);
    final trail = Trail(_words(0, 0, 20, 100))..go(_words(0, 0, 100, 20));
    for (var i = 0; i < 20; i++) {
      trail.advance(_frame);
    }
    final middle = _length(trail, size);
    expect(middle, inExclusiveRange(60, 260));
    trail.go(_words(0, 0, 10, 110));
    expect(_length(trail, size), middle);
    trail.advance(_frame);
    expect(_length(trail, size), inExclusiveRange(middle, middle + 12));
    // Another width is only drawn anew.
    expect(
      _length(trail, const Size(160, Sizes.trail)),
      closeTo(_length(trail, size) / 2, .01),
    );
  });

  group('the widget', () {
    late ValueNotifier<Map<WordLevel, int>> counts;
    final tube = find.descendant(
      of: find.byType(LessonTrail),
      matching: find.byType(CustomPaint),
    );

    Future<void> show(
      WidgetTester t,
      double height, {
      Brightness brightness = Brightness.light,
    }) async {
      counts = ValueNotifier(_words(0, 0, 0, 120));
      addTearDown(counts.dispose);
      await pumpApp(
        t,
        brightness: brightness,
        textScale: 3,
        home: Center(
          child: ValueListenableBuilder(
            valueListenable: counts,
            builder: (context, value, _) => LessonTrail(value, height: height),
          ),
        ),
      );
    }

    testWidgets('ink, glass and light in both themes and heights', (t) async {
      reduceMotion(t, true);
      for (final brightness in Brightness.values) {
        for (final height in [Sizes.trail, Sizes.trailLarge]) {
          await show(t, height, brightness: brightness);
          final c = AppTheme.of(t.element(tube));
          expect(t.getSize(tube), Size(320, height));
          expect(tube, isNot(paints..path()));
          expect(tube, paints..rrect(color: c.line, strokeWidth: 1.5));
          counts.value = _words(60, 48, 12, 0);
          await t.pump();
          expect(t.binding.hasScheduledFrame, isFalse);
          expect(
            tube,
            paints
              ..path(color: c.spark)
              ..rrect(color: c.line)
              ..line(color: c.gloss, strokeWidth: height == 14 ? 2 : 3),
          );
        }
      }
    });

    testWidgets('moves only on the way', (t) async {
      await show(t, Sizes.trail);
      expect(t.binding.hasScheduledFrame, isFalse);
      counts.value = _words(0, 0, 60, 60);
      await t.pump();
      await t.pump(const Duration(milliseconds: 100));
      final size = t.getSize(tube);
      double length() {
        var right = 0.0;
        expect(
          tube,
          paints..something((method, arguments) {
            if (method != #drawPath) return false;
            right = (arguments[0] as Path).getBounds().right;
            return true;
          }),
        );
        return right;
      }

      expect(length(), inExclusiveRange(1, size.width / 2 - 10));
      await t.pumpAndSettle();
      expect(length(), closeTo(size.width / 2, .01));
      counts.value = _words(0, 0, 120, 0);
      await t.pump();
      await t.pump(const Duration(milliseconds: 100));
      reduceMotion(t, true);
      // The frame of the last tick is already asked for.
      await t.pump();
      await t.pump();
      expect(t.binding.hasScheduledFrame, isFalse);
      expect(length(), closeTo(size.width, .01));
    });

    testWidgets('screen readers do not see it', (t) async {
      final semantics = t.ensureSemantics();
      await show(t, Sizes.trail);
      expect(
        find.semantics.byPredicate((node) => node.label != ''),
        findsNothing,
      );
      semantics.dispose();
    });
  });
}

Rect _bounds(Trail trail, Size size) =>
    trail.draw(size).$1?.getBounds() ?? Rect.zero;

double _light(Trail trail, Size size) => trail.draw(size).$2?.opacity ?? 0;
