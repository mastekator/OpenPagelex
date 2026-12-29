import 'dart:math';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:openpagelex/ink/ink_motion.dart';
import 'package:openpagelex/ink/ink_tubes.dart';
import 'package:openpagelex/theme/theme.dart';

const frame = Duration(microseconds: 16667);

void play(InkMotion ink, double seconds, [void Function()? eachFrame]) {
  for (var i = 0; i < seconds * 60; i++) {
    ink.advance(frame);
    eachFrame?.call();
  }
}

void main() {
  group('the waiting ink', () {
    for (final width in [240.0, 360.0, 700.0]) {
      test('is not lost in 5 minutes and stays smooth, $width pt', () {
        final ink = Slosh()..fit(width);
        double mass() => ink.columns.reduce((a, b) => a + b);
        final before = mass();
        var most = 0.0, humps = 0;
        play(ink, 300, () {
          final h = ink.columns;
          expect(h.every((x) => x.isFinite && x >= 0), isTrue);
          most = max(most, h.reduce(max));
          final tops = [
            for (var i = 1; i < h.length - 1; i++)
              if (h[i] > h[i - 1] + .2 && h[i] > h[i + 1] + .2) i,
          ];
          humps = max(humps, tops.length);
        });
        expect(mass(), closeTo(before, 1e-6 * before));
        expect(most, inExclusiveRange(Sizes.waitBar * .8, Sizes.waitBar * 1.5));
        expect(humps, lessThanOrEqualTo(1), reason: 'no ripples');
        final (path, _) = ink.draw();
        expect(
          (Offset.zero & Size(width, Sizes.waitBar))
              .inflate(.01)
              .expandToInclude(path.getBounds()),
          (Offset.zero & Size(width, Sizes.waitBar)).inflate(.01),
        );
      });

      test('goes to both walls in 3.4 seconds, $width pt', () {
        final ink = Slosh()..fit(width);
        play(ink, 34);
        final sides = <bool>[];
        play(ink, 34, () {
          final h = ink.columns;
          final third = h.length ~/ 3;
          final left = h.take(third).reduce((a, b) => a + b);
          final right = h.skip(h.length - third).reduce((a, b) => a + b);
          if ((left - right).abs() < h.length * 2) return;
          if (sides.isEmpty || sides.last != left > right) {
            sides.add(left > right);
          }
        });
        expect(sides.length, closeTo(20, 1));
      });
    }

    for (final width in [240.0, 700.0]) {
      /// Where the middle of the ink is, a share of the tube.
      double middle(Slosh ink) {
        final h = ink.columns;
        var all = 0.0, sum = 0.0;
        for (final (i, x) in h.indexed) {
          all += x;
          sum += x * (i + .5) / h.length;
        }
        return sum / all;
      }

      for (final pull in [-1.0, -.5, .5, 1.0]) {
        test('tilted by $pull it goes to the lower end and still runs, '
            '$width pt', () {
          final ink = Slosh()
            ..fit(width)
            ..pull = pull;
          play(ink, 2 * Tubes.period);
          var sum = 0.0, free = 0, frames = 0;
          const periods = 10;
          for (var i = 0; i < periods; i++) {
            final places = <double>[];
            // The thickest place, which looks like the edge of a part that is done.
            final tops = <double>[];
            play(ink, Tubes.period, () {
              final h = ink.columns;
              places.add(middle(ink));
              tops.add(h.indexOf(h.reduce(max)) / h.length);
              frames++;
              if ((pull < 0 ? h.first : h.last) < Sizes.waitBar * .45) free++;
            });
            sum += places.reduce((a, b) => a + b) / places.length;
            expect(places.reduce(max) - places.reduce(min), greaterThan(.2));
            expect(tops.reduce(max) - tops.reduce(min), greaterThan(.3));
          }
          final lower = pull.sign * (sum / periods - .5);
          expect(lower, greaterThan(pull.abs() * .07));
          // Ink that always starts at the end of the tube looks like progress.
          expect(free / frames, greaterThan(1 / 3));
        });
      }

      test('nothing is lost in 5 minutes of strong swings, $width pt', () {
        final ink = Slosh()..fit(width);
        double mass() => ink.columns.reduce((a, b) => a + b);
        final before = mass();
        var time = 0.0;
        play(ink, 300, () {
          time += 1 / 60;
          // Half of the time in swings of any pace, half of it held on one side.
          ink.pull = time % 60 < 30
              ? sin(time * (1 + time / 60))
              : (time % 120 < 60 ? 1 : -1);
          expect(ink.columns.every((x) => x.isFinite && x >= 0), isTrue);
          expect(ink.columns.reduce(max), lessThan(Sizes.waitBar * 1.8));
        });
        expect(mass(), closeTo(before, 1e-6 * before));
      });
    }

    test('fits another width on the way', () {
      final ink = Slosh()..fit(360);
      play(ink, 2);
      ink.fit(240);
      play(ink, 5);
      expect(ink.draw().$1.getBounds().right, closeTo(240, .5));
    });

    test('with reduced motion lies in the middle and goes on from there', () {
      final ink = Slosh()
        ..fit(360)
        ..settle();
      final h = [...ink.columns];
      expect(h.indexOf(h.reduce(max)), closeTo(h.length / 2, 1));
      expect(h.first, closeTo(h.last, 1e-9));
      ink.advance(frame);
      for (final (i, x) in ink.columns.indexed) {
        expect(x, closeTo(h[i], 1));
      }
    });
  });

  group('the ink that fills', () {
    Fill fill(double share, [double width = 200]) => Fill(share)..fit(width);
    double length(Fill ink) => ink.draw().$1.getBounds().right;

    test('an empty tube has a drop, a full one is full', () {
      expect(length(fill(0)), closeTo(Sizes.progress, .01));
      expect(length(fill(1)), closeTo(200, .01));
      expect(fill(0).busy, isFalse);
    });

    test('a portion runs first, then the edge moves on and stops exactly', () {
      final ink = fill(.25)..go(.5, withPortion: true);
      play(ink, .1);
      expect(ink.hasPortion, isTrue);
      expect(ink.edge, .25);
      expect(ink.tube.getBounds().top, lessThan(-2));
      play(ink, 4);
      expect(ink.busy, isFalse);
      expect(ink.edge, .5);
      expect(ink.draw().$1.getBounds(), fill(.5).draw().$1.getBounds());
      expect(ink.tube.getBounds().top, 0);
    });

    test('one part of a long session has its portion too', () {
      final ink = fill(0, 180)..go(1 / 500, withPortion: true);
      expect(ink.hasPortion, isTrue);
      play(ink, 4);
      expect(ink.edge, 1 / 500);
    });

    test('reaches for the parts on their way, then rests as before', () {
      final still = length(fill(.5));
      final ink = fill(.5)..ask(true);
      final lengths = <double>[];
      play(ink, 5, () => lengths.add(length(ink)));
      expect(lengths.reduce(max), closeTo(still + Sizes.progress / 2, 1));
      expect(lengths.reduce(min), closeTo(still, 1));
      expect(ink.pale(.75).getBounds().right, closeTo(12 + 188 * .75, .01));
      // Nothing is on its way: the pale part is not longer than the ink.
      expect(ink.pale(.1).getBounds().right, closeTo(still, .01));
      ink.ask(false);
      play(ink, 4);
      expect(ink.busy, isFalse);
      expect(ink.draw().$1.getBounds(), fill(.5).draw().$1.getBounds());
    });

    test('another way of counting moves the edge without a portion', () {
      for (final goal in [.5, .1]) {
        final ink = fill(.25)..go(goal, withPortion: false);
        play(ink, 4, () => expect(ink.hasPortion, isFalse));
        expect(ink.edge, goal);
      }
    });

    test('a new goal and a new width on the way make no jump', () {
      final ink = fill(.1);
      var last = ink.edge;
      void check() {
        expect((ink.edge - last).abs(), lessThan(.06));
        last = ink.edge;
      }

      for (var i = 2; i <= 8; i++) {
        ink.go(i / 10, withPortion: true);
        play(ink, .15, check);
      }
      ink.fit(190);
      play(ink, 4, check);
      expect(ink.edge, .8);
      expect(ink.busy, isFalse);
    });
  });
}
