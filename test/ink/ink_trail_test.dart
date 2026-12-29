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

Rect _all(TrailInk ink) =>
    (ink.covered ?? ink.learned)?.getBounds() ?? Rect.zero;

Rect _learned(TrailInk ink) => ink.learned?.getBounds() ?? Rect.zero;

void main() {
  const sizes = [
    Size(320, Sizes.trail),
    Size(320, Sizes.trailLarge),
    Size(240, Sizes.trail),
    // Beside the blot of a learned lesson on a narrow phone.
    Size(150, Sizes.trailLarge),
  ];

  test('no words and only new words are empty glass', () {
    for (final counts in [
      _words(0, 0, 0, 0),
      _words(0, 0, 0, 120),
      const <WordLevel, int>{},
    ]) {
      final trail = Trail(counts);
      expect(trail.busy, isFalse);
      expect(trail.full, 0);
      final ink = trail.draw(sizes.first);
      expect(
        (ink.covered, ink.learned, ink.border, ink.gloss),
        (null, null, null, null),
      );
      expect(ink.bubbles, isEmpty);
    }
  });

  test('the length is the share of the covered words', () {
    for (final size in sizes.take(3)) {
      final some = Trail(_words(0, 9, 37, 74)).draw(size);
      expect(some.length, closeTo(size.width * 46 / 120, .01));
      expect(some.learned, isNull);
      expect(some.border, isNull);
      // The middle of the learned part is at its share, the round edge goes a little further.
      final both = Trail(_words(20, 31, 34, 35)).draw(size);
      expect(both.length, closeTo(size.width * 85 / 120, .01));
      expect(
        _learned(both).right,
        closeTo(size.width / 6 + size.height * .12, .1),
      );
      expect(both.border, isNotNull);
    }
  });

  test('while a word is left there is empty glass at the right and above', () {
    for (final size in sizes) {
      for (final counts in [
        _words(0, 9, 37, 74),
        _words(20, 31, 34, 35),
        _words(90, 20, 9, 1),
        _words(119, 0, 0, 1),
        _words(400, 400, 449, 1),
        _words(0, 0, 1249, 1),
      ]) {
        final trail = Trail(counts), ink = trail.draw(size);
        final all = _all(ink);
        expect(trail.full, 0);
        expect(ink.bubbles, isEmpty);
        expect(size.width - all.right, greaterThan(size.height * .37));
        expect(all.top, closeTo(size.height * .26, .01));
        expect(all.left, 0);
        expect(all.bottom, lessThanOrEqualTo(size.height));
      }
    }
  });

  test('all covered words fill the tube up to the brim, with two bubbles', () {
    for (final size in sizes) {
      for (final counts in [
        _words(0, 64, 56, 0),
        _words(1, 60, 59, 0),
        _words(52, 40, 28, 0),
        _words(60, 60, 0, 0),
        _words(61, 59, 0, 0),
        _words(119, 1, 0, 0),
        _words(120, 0, 0, 0),
        _words(1, 0, 0, 0),
      ]) {
        final trail = Trail(counts), ink = trail.draw(size);
        final Size(:width, :height) = size;
        expect(trail.full, 1);
        final body = (ink.covered ?? ink.learned)!;
        expect(body.getBounds(), Offset.zero & size);
        for (final (x, y) in [
          (.2, height / 2),
          (width - .2, height / 2),
          (width / 2, .2),
          (width / 2, height - .2),
        ]) {
          expect(body.contains(Offset(x, y)), isTrue);
        }
        final [big, small] = ink.bubbles;
        expect(big.radius, closeTo(height * .22, .01));
        expect(small.radius, closeTo(height * .12, .01));
        expect(
          (small.at - big.at).distance,
          greaterThan(big.radius + small.radius),
        );
        final border = ink.border?.getBounds();
        for (final (:at, :radius) in ink.bubbles) {
          final bubble = Rect.fromCircle(center: at, radius: radius);
          expect(bubble.top, greaterThan(0));
          expect(bubble.left, greaterThan(height / 2));
          expect(bubble.right, lessThan(width - height / 2));
          if (border != null) expect(bubble.overlaps(border), isFalse);
          if (ink.gloss case final gloss?) {
            expect(gloss.to.dx + gloss.width / 2, lessThan(bubble.left));
          }
        }
      }
    }
  });

  test('one word is seen, covered or learned or the only one left', () {
    for (final size in sizes) {
      final least = size.height * .9;
      final covered = Trail(_words(0, 0, 1, 119)).draw(size);
      expect(covered.length, closeTo(least, .01));
      expect(covered.learned, isNull);
      expect(covered.gloss, isNull);
      final learned = Trail(_words(1, 0, 0, 119)).draw(size);
      expect(_learned(learned).right, greaterThan(least));
      expect(learned.covered, isNull);
      final first = Trail(_words(1, 60, 59, 0)).draw(size);
      expect(_learned(first).right, greaterThan(least));
      final last = Trail(_words(119, 1, 0, 0)).draw(size);
      expect(last.covered, isNotNull);
      expect(size.width - _learned(last).right, greaterThan(size.height * .45));
    }
  });

  test('a thin line is between the inks and thins out to its ends', () {
    for (final size in sizes) {
      for (final counts in [
        _words(20, 31, 34, 35),
        _words(52, 40, 28, 0),
        _words(119, 1, 0, 0),
        _words(1, 0, 1, 1),
        _words(1, 1, 0, 1248),
      ]) {
        final ink = Trail(counts).draw(size), border = ink.border!;
        final bounds = border.getBounds();
        expect(bounds.right, lessThan(_all(ink).right));
        double thick(double share) {
          final y = bounds.top + bounds.height * share;
          var points = 0;
          for (var x = bounds.left; x < bounds.right; x += .02) {
            if (border.contains(Offset(x, y))) points++;
          }
          return points * .02;
        }

        expect(thick(.5), closeTo(size.height * .055, .1));
        expect(thick(.01), lessThan(size.height * .03));
      }
    }
  });

  test('the ink never jumps, whatever changes', () {
    final all = [
      _words(0, 0, 0, 0),
      _words(0, 0, 0, 120),
      _words(0, 0, 1, 119),
      _words(1, 0, 0, 119),
      _words(20, 31, 34, 35),
      _words(85, 0, 0, 35),
      _words(90, 20, 9, 1),
      _words(0, 64, 56, 0),
      _words(52, 40, 28, 0),
      _words(70, 30, 20, 0),
      _words(119, 1, 0, 0),
      _words(120, 0, 0, 0),
    ];
    for (final size in [sizes[1], sizes[3]]) {
      for (final from in all) {
        for (final to in all) {
          final trail = Trail(from);
          var was = trail.draw(size), full = trail.full;
          trail.go(to);
          expect(_all(trail.draw(size)), _all(was));
          while (trail.busy) {
            trail.advance(_frame);
            final now = trail.draw(size);
            final reason = '$from $to';
            void near(double a, double b, double most) =>
                expect((a - b).abs(), lessThan(most), reason: reason);

            near(_all(now).right, _all(was).right, size.width * .05);
            // The first drop at the round end of the tube grows quicker.
            final isDrop = _all(was).right < size.height;
            near(_all(now).height, _all(was).height, isDrop ? 10 : 2);
            near(_learned(now).right, _learned(was).right, size.width * .05);
            near(trail.full, full, .04);
            // The light comes with the length.
            final grown = (now.length - was.length).abs() / size.height;
            near(
              now.gloss?.opacity ?? 0,
              was.gloss?.opacity ?? 0,
              grown / .3 + .3,
            );
            if ((now.gloss, was.gloss) case (final a?, final b?)) {
              near(a.to.dx, b.to.dx, 4);
              near(a.to.dy, b.to.dy, 1);
            }
            if (now.bubbles.length != was.bubbles.length) {
              final some = [...now.bubbles, ...was.bubbles];
              expect(some.first.radius, lessThan(.4), reason: reason);
            } else {
              for (final (i, one) in now.bubbles.indexed) {
                near(one.at.dx, was.bubbles[i].at.dx, size.width * .03);
                near(one.radius, was.bubbles[i].radius, .4);
              }
            }
            was = now;
            full = trail.full;
          }
          expect(_all(was), _all(Trail(to).draw(size)));
          expect(was.bubbles, Trail(to).draw(size).bubbles);
        }
      }
    }
  });

  test('new counts in the middle of the way go on from there', () {
    const size = Size(320, Sizes.trail);
    double length(Trail trail, [Size at = size]) => trail.draw(at).length;
    final trail = Trail(_words(0, 0, 20, 100))..go(_words(0, 0, 100, 20));
    for (var i = 0; i < 20; i++) {
      trail.advance(_frame);
    }
    final middle = length(trail);
    expect(middle, inExclusiveRange(60, 260));
    trail.go(_words(0, 0, 10, 110));
    expect(length(trail), middle);
    trail.advance(_frame);
    expect(length(trail), inExclusiveRange(middle, middle + 12));
    // Another width is only drawn anew.
    expect(
      length(trail, const Size(160, Sizes.trail)),
      closeTo(length(trail) / 2, .01),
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
          expect(
            tube,
            paints
              ..rrect(color: c.hollow)
              ..rrect(color: c.line, strokeWidth: 1.5),
          );
          counts.value = _words(20, 31, 34, 35);
          await t.pump();
          expect(t.binding.hasScheduledFrame, isFalse);
          expect(tube, isNot(paints..circle()));
          expect(
            tube,
            paints
              ..rrect(color: c.hollow)
              ..path(color: c.inkCovered)
              ..path(color: c.inkLearned)
              ..path(color: c.hollow)
              ..line(color: c.gloss)
              ..rrect(color: c.line),
          );
          // A full tube has bubbles and no outline.
          counts.value = _words(120, 0, 0, 0);
          await t.pump();
          expect(t.binding.hasScheduledFrame, isFalse);
          expect(
            tube,
            paints
              ..path(color: c.inkLearned)
              ..line(color: c.gloss)
              ..circle(color: c.gloss, radius: height * .22)
              ..circle(color: c.air)
              ..circle(color: c.glint)
              ..circle(color: c.gloss, radius: height * .12)
              ..circle(color: c.air),
          );
          expect(tube, isNot(paints..rrect(color: c.line)));
          expect(tube, isNot(paints..path(color: c.inkCovered)));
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

      expect(length(), inExclusiveRange(1, size.width / 2 - 8));
      await t.pumpAndSettle();
      // With the round edge.
      expect(length(), closeTo(size.width / 2 + size.height * .12, .1));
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
