import 'dart:math';

import 'package:flutter/cupertino.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openpagelex/data/models.dart';
import 'package:openpagelex/data/store.dart';
import 'package:openpagelex/ink/ink_body.dart';
import 'package:openpagelex/ink/ink_stage.dart';
import 'package:openpagelex/ink/ink_sway.dart';
import 'package:openpagelex/ink/ink_tilt.dart';
import 'package:openpagelex/ink/ink_trail.dart';
import 'package:openpagelex/study/word_level.dart';
import 'package:openpagelex/theme/theme.dart';
import 'package:openpagelex/widgets/tab_shell.dart';

import '../helpers.dart';

const _frame = Duration(microseconds: 16667);

/// In the order of the tube.
Map<WordLevel, int> _words(int learned, int growing, int started, int fresh) =>
    {
      WordLevel.learned: learned,
      WordLevel.growing: growing,
      WordLevel.started: started,
      WordLevel.fresh: fresh,
    };

const _sizes = [
  Size(320, Sizes.trail),
  Size(320, Sizes.trailLarge),
  Size(150, Sizes.trailLarge),
];

/// Points along the outline.
List<Offset> _points(Path path) => [
  for (final metric in path.computeMetrics())
    for (var at = 0.0; at < metric.length; at += .2)
      metric.getTangentForOffset(at)!.position,
];

double _area(List<Offset> points) {
  var sum = 0.0;
  for (final (i, p) in points.indexed) {
    final next = points[(i + 1) % points.length];
    sum += p.dx * next.dy - next.dx * p.dy;
  }
  return sum.abs() / 2;
}

/// Where the right edge is in the middle between its ends.
double _middle(List<Offset> points, Size size) {
  final right = points.map((p) => p.dx).reduce(max);
  final edge = points.where((p) => p.dx > right - size.height * 2);
  final y = (size.height + edge.map((p) => p.dy).reduce(min)) / 2;
  return edge.where((p) => (p.dy - y).abs() < .2).map((p) => p.dx).reduce(max);
}

InkTilt _upright() => InkTilt()..hold(0, 9.81, 0);

void _hold(InkTilt tilt, double degrees) {
  final a = degrees * pi / 180;
  tilt.hold(-9.81 * sin(a), 9.81 * cos(a), 0);
}

void _move(Sway sway, InkTilt tilt) {
  tilt.advance(_frame);
  sway
    ..feel(tilt.x)
    ..advance(_frame);
}

/// A phone that is tilted at once, held still and swung to the other side and back.
void _swing(void Function(Sway sway, String reason) check) {
  for (final degrees in [-60, -12, -4, 4, 12, 60]) {
    final sway = Sway(), tilt = _upright();
    for (final (turn, side) in [1, -1, 1].indexed) {
      _hold(tilt, side * degrees.toDouble());
      for (var i = 0; i < 48; i++) {
        _move(sway, tilt);
        if (i % 6 == 5) check(sway, '$degrees, turn $turn, frame $i');
      }
    }
  }
}

void main() {
  group('the ink', () {
    for (final size in _sizes) {
      test('$size: the amount and the share stay', () {
        for (final counts in [
          _words(0, 0, 1, 119),
          _words(1, 0, 0, 119),
          _words(0, 0, 20, 100),
          _words(0, 9, 37, 74),
          _words(20, 31, 34, 35),
          _words(90, 20, 9, 1),
          _words(118, 1, 0, 1),
          _words(0, 0, 1249, 1),
        ]) {
          final trail = Trail(counts), level = trail.draw(size);
          final still = _points((level.covered ?? level.learned)!);
          final area = _area(still), middle = _middle(still, size);
          final border = switch (level.border) {
            final border? => _middle(_points(border), size),
            null => null,
          };
          _swing((sway, when) {
            final ink = trail.draw(size, sway), reason = '$counts, $when';
            final all = (ink.covered ?? ink.learned)!, points = _points(all);
            expect(_area(points) / area, closeTo(1, .005), reason: reason);
            expect(
              _middle(points, size),
              closeTo(middle, level.length * .035),
              reason: reason,
            );
            // Some words are left, and there is air.
            final bounds = all.getBounds();
            expect(
              size.width - bounds.right,
              greaterThan(size.height * .25),
              reason: reason,
            );
            expect(bounds.top, greaterThan(0), reason: reason);
            if (border == null) return;
            final learned = _points(ink.learned!);
            expect(
              _middle(_points(ink.border!), size),
              closeTo(border, size.height * .09),
              reason: reason,
            );
            expect(
              _middle(points, size) - _middle(learned, size),
              greaterThan(size.height * .4),
              reason: reason,
            );
            expect(
              learned.map((p) => p.dx).reduce(max),
              lessThan(bounds.right),
              reason: reason,
            );
          });
        }
      });
    }

    test('leans to the lower side', () {
      const size = Size(320, Sizes.trail);
      final trail = Trail(_words(0, 9, 37, 74));
      for (final side in [-1, 1]) {
        final sway = Sway(), tilt = _upright();
        _hold(tilt, side * 40);
        for (var i = 0; i < 120; i++) {
          _move(sway, tilt);
        }
        final points = _points(trail.draw(size, sway).covered!);
        double top(double x) => points
            .where((p) => (p.dx - x).abs() < .3)
            .map((p) => p.dy)
            .reduce(min);
        // The left end against the right one, of 22 points.
        expect((top(20) - top(100)) * side, greaterThan(3));
      }
    });

    test('a full tube stays full, its bubbles float to the higher end', () {
      for (final size in _sizes) {
        final Size(:width, :height) = size;
        for (final counts in [
          _words(0, 64, 56, 0),
          _words(1, 60, 59, 0),
          _words(52, 40, 28, 0),
          _words(119, 1, 0, 0),
          _words(120, 0, 0, 0),
        ]) {
          final trail = Trail(counts);
          _swing((sway, when) {
            final ink = trail.draw(size, sway), reason = '$counts, $when';
            expect(
              (ink.covered ?? ink.learned)!.getBounds(),
              Offset.zero & size,
              reason: reason,
            );
            final [big, small] = ink.bubbles;
            expect(
              small.at.dx - big.at.dx,
              greaterThan(big.radius + small.radius),
              reason: reason,
            );
            // The light has faded before a bubble is over it.
            if (ink.gloss case final gloss?) {
              expect(gloss.to.dx, lessThan(big.at.dx), reason: reason);
              if (gloss.to.dx > big.at.dx - big.radius) {
                expect(gloss.opacity, lessThan(.25), reason: reason);
              }
            }
            for (final (:at, :radius) in ink.bubbles) {
              // Inside the round ends of the tube.
              final x = at.dx.clamp(height / 2, width - height / 2);
              expect(
                (at - Offset(x, height / 2)).distance + radius,
                lessThan(height / 2),
                reason: reason,
              );
            }
          });
          for (final side in [-1, 1]) {
            final sway = Sway(), tilt = _upright();
            _hold(tilt, side * 40);
            for (var i = 0; i < 180; i++) {
              _move(sway, tilt);
            }
            final [big, small] = trail.draw(size, sway).bubbles;
            side > 0
                ? expect(big.at.dx, closeTo(height / 2, 1))
                : expect(small.at.dx, closeTo(width - height / 2, 1));
          }
        }
      }
    });

    test('nothing jumps when the last word is covered or learned', () {
      const size = Size(320, Sizes.trail);
      final sway = Sway(), tilt = _upright();
      _hold(tilt, 40);
      for (var i = 0; i < 120; i++) {
        _move(sway, tilt);
      }
      for (final (from, to) in [
        (_words(0, 60, 59, 1), _words(0, 60, 60, 0)),
        (_words(20, 31, 34, 35), _words(52, 40, 28, 0)),
        (_words(84, 1, 0, 35), _words(85, 0, 0, 35)),
        (_words(119, 1, 0, 0), _words(120, 0, 0, 0)),
      ]) {
        for (final (a, b) in [(from, to), (to, from)]) {
          final trail = Trail(a);
          double middle(Path? path) =>
              path == null ? 0 : path.getBounds().right;
          var was = trail.draw(size, sway);
          trail.go(b);
          while (trail.busy) {
            trail.advance(_frame);
            final now = trail.draw(size, sway);
            for (final (one, before) in [
              (now.covered ?? now.learned, was.covered ?? was.learned),
              (now.learned, was.learned),
            ]) {
              expect(
                middle(one),
                closeTo(middle(before), size.width * .06),
                reason: '$a $b',
              );
            }
            was = now;
          }
        }
      }
    });
  });

  group('rest', () {
    test('a new way to hold the phone becomes level', () {
      final sway = Sway(), tilt = _upright();
      _hold(tilt, 25);
      for (var i = 0; i < 60; i++) {
        _move(sway, tilt);
      }
      expect(sway.lean.at, greaterThan(.5));
      for (var i = 0; i < 60 * 25; i++) {
        _move(sway, tilt);
      }
      expect(sway.busy, isFalse);
      for (final one in [sway.lean, sway.wave, ...sway.bubbles]) {
        expect(one.at, 0);
      }
    });

    test('a trembling hand does not move it, a slow tilt does', () {
      final sway = Sway(), tilt = _upright();
      for (var i = 0; i < 600; i++) {
        _hold(tilt, .8 * sin(i / 60 * 9 * 2 * pi));
        _move(sway, tilt);
        expect(sway.busy, isFalse);
      }
      // By a twentieth of a degree.
      for (var i = 0; i < 300; i++) {
        _hold(tilt, i / 20);
        _move(sway, tilt);
      }
      expect(sway.lean.at, greaterThan(.2));
    });

    test('the tilt goes by the time and not by the number of readings', () {
      double after(int readings) {
        final tilt = _upright();
        _hold(tilt, 20);
        for (var i = 0; i < readings; i++) {
          tilt.advance(Duration(milliseconds: 300 ~/ readings));
        }
        return tilt.x;
      }

      expect(after(3), closeTo(after(30), .001));
    });

    test('at an angle it comes to rest and does not start by itself', () {
      final sway = Sway()..feel(.4);
      while (sway.busy) {
        sway.advance(_frame);
      }
      for (final pull in [.404, .396, .409, .4]) {
        sway.feel(pull);
        expect(sway.busy, isFalse);
      }
      sway.feel(.42);
      expect(sway.busy, isTrue);
    });
  });

  group('on the screen', () {
    late FakeSensor sensor;
    setUp(() => sensor = FakeSensor());

    SwayClock bars(WidgetTester t) =>
        t.state<InkStageState>(find.byType(InkStage)).bars;
    double lean(WidgetTester t) => bars(t).sway.lean.at;

    /// The phone is held like that, and the sensor goes on.
    Future<void> hold(WidgetTester t, double right, int ms) async {
      for (var past = 0; past < ms * 1000; past += _frame.inMicroseconds) {
        sensor.hold(right: right);
        await t.pump(_frame);
      }
    }

    /// The same without a frame that nobody asked for.
    Future<int> frames(WidgetTester t, double right, int ms) async {
      var count = 0;
      for (var past = 0; past < ms * 1000; past += _frame.inMicroseconds) {
        await t.binding.delayed(_frame);
        sensor.hold(right: right);
        if (!t.binding.hasScheduledFrame) continue;
        count++;
        await t.pump();
      }
      return count;
    }

    Widget bar([Map<WordLevel, int>? counts]) =>
        Center(child: LessonTrail(counts ?? _words(20, 31, 34, 35)));

    Widget list([int count = 30]) => ListView(
      children: [
        for (var i = 0; i < count; i++)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 40),
            child: LessonTrail(_words(20, 31, 34, i)),
          ),
      ],
    );

    Future<void> show(WidgetTester t, Widget home, {Store? store}) =>
        pumpApp(t, sensor: sensor, home: home, store: store);

    testWidgets('read only while a bar is seen', (t) async {
      await show(
        t,
        TabShell(
          label: 'Tabs',
          tabs: [
            AppTab(
              'sun',
              'One',
              ListView(
                children: [
                  LessonTrail(_words(20, 31, 34, 35)),
                  const SizedBox(height: 3000),
                ],
              ),
            ),
            const AppTab('book', 'Two', SizedBox()),
          ],
        ),
      );
      expect(sensor.isOn, isTrue);
      expect(sensor.period, 16667);

      await t.tap(find.text('Two'));
      await hold(t, 0, 600);
      expect(sensor.isOn, isFalse);
      await t.tap(find.text('One'));
      await hold(t, 0, 600);
      expect(sensor.isOn, isTrue);

      final page = t.state<ScrollableState>(find.byType(Scrollable).first);
      page.position.jumpTo(1000);
      await hold(t, 0, 600);
      expect(sensor.isOn, isFalse);
      page.position.jumpTo(0);
      await hold(t, 0, 600);
      expect(sensor.isOn, isTrue);

      final navigator = t.state<NavigatorState>(find.byType(Navigator).first);
      navigator.push(
        CupertinoPageRoute<void>(builder: (_) => const SizedBox.expand()),
      );
      await hold(t, 0, 1200);
      expect(sensor.isOn, isFalse);
      navigator.pop();
      await hold(t, 0, 1200);
      expect(sensor.isOn, isTrue);
    });

    testWidgets('not read in the background', (t) async {
      await show(t, bar());
      await hold(t, 0, 50);
      await hold(t, 30, 500);
      expect(lean(t), greaterThan(.3));
      void go(List<AppLifecycleState> states) =>
          states.forEach(t.binding.handleAppLifecycleStateChanged);
      go([
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
      ]);
      expect(sensor.isOn, isFalse);
      // A frame that was asked for before the app was hidden may still come.
      await t.pump(_frame);
      await t.binding.delayed(const Duration(seconds: 1));
      expect(sensor.isOn, isFalse);
      go([
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]);
      await hold(t, 30, 500);
      expect(sensor.isOn, isTrue);
      expect(lean(t), 0, reason: 'a new zero');
    });

    testWidgets('no frames at rest, a new tilt moves it again', (t) async {
      await show(t, bar());
      expect(await frames(t, 0, 2000), 0);
      expect(sensor.isOn, isTrue);
      expect(await frames(t, 25, 500), greaterThan(15));
      expect(lean(t), greaterThan(.4));
      // The way it is held becomes the zero.
      await frames(t, 25, 25000);
      expect(await frames(t, 25, 1000), 0);
      expect(lean(t), 0);
      expect(await frames(t, 0, 500), greaterThan(15));
      expect(lean(t), lessThan(-.4));
    });

    testWidgets('stands while the list scrolls, and only seen bars are drawn', (
      t,
    ) async {
      await show(t, list());
      await hold(t, 0, 50);
      final finger = await t.startGesture(const Offset(160, 300));
      await finger.moveBy(const Offset(0, -30));
      await finger.moveBy(const Offset(0, -30));
      await hold(t, 30, 500);
      expect(bars(t).isRunning, isFalse);
      expect(lean(t), 0);
      await finger.up();
      await hold(t, 30, 700);
      expect(lean(t), greaterThan(.4), reason: 'it catches up');

      final all = find.byType(SwayBar, skipOffstage: false);
      final seen = find.byType(SwayBar).evaluate().toSet();
      expect(all.evaluate().length, greaterThan(seen.length));
      expect(bars(t).isRunning, isTrue);
      final screen = Offset.zero & const Size(320, 640);
      for (final one in all.evaluate()) {
        final box = one.renderObject! as RenderBox;
        final place = box.localToGlobal(Offset.zero) & box.size;
        expect(box.debugNeedsPaint, !place.overlaps(screen));
      }
    });

    testWidgets('a lesson is opened while the list still scrolls', (t) async {
      await show(t, list());
      await hold(t, 0, 50);
      await t.fling(find.byType(ListView), const Offset(0, -300), 6000);
      await hold(t, 0, 50);
      expect(bars(t).isRunning, isFalse);
      final navigator = t.state<NavigatorState>(find.byType(Navigator).first);
      navigator.push(CupertinoPageRoute<void>(builder: (_) => bar()));
      await hold(t, 0, 800);
      await hold(t, 30, 500);
      expect(lean(t), greaterThan(.3));
    });

    testWidgets('reduced motion acts at once', (t) async {
      final store = readyStore();
      await show(t, bar(), store: store);
      await hold(t, 0, 50);
      await hold(t, 30, 500);
      expect(lean(t), greaterThan(.3));
      store.setSetting(Setting.reduceMotion, '1');
      await t.pump();
      expect(sensor.isOn, isFalse);
      expect(lean(t), 0);
      await t.pump(const Duration(seconds: 1));
      expect(t.binding.hasScheduledFrame, isFalse);
      expect(sensor.isOn, isFalse);
      store.setSetting(Setting.reduceMotion, null);
      await hold(t, 0, 100);
      expect(sensor.isOn, isTrue);
      await hold(t, 30, 500);
      expect(lean(t), greaterThan(.3));
    });

    testWidgets('no sensor: the bars stand and fill as usual', (t) async {
      sensor = FakeSensor(isMissing: true);
      final counts = ValueNotifier(_words(0, 0, 10, 110));
      addTearDown(counts.dispose);
      await show(
        t,
        ValueListenableBuilder(
          valueListenable: counts,
          builder: (_, value, _) => bar(value),
        ),
      );
      expect(t.takeException(), isNull);
      expect(t.binding.hasScheduledFrame, isFalse);
      counts.value = _words(0, 0, 60, 60);
      await t.pump();
      expect(bars(t).isRunning, isTrue);
      await t.pumpAndSettle();
      expect(lean(t), 0);
    });

    testWidgets('a blot on the same screen: one tilt, not twice as fast', (
      t,
    ) async {
      const blot = Blot(Ink.blot, pose: InkPose.calm, width: 100);
      final content = ValueNotifier<Widget>(const SizedBox());
      addTearDown(content.dispose);
      await show(
        t,
        ValueListenableBuilder(
          valueListenable: content,
          builder: (_, child, _) => child,
        ),
      );
      Future<List<double>> watch(Widget child) async {
        content.value = child;
        await hold(t, 0, 500);
        final result = <double>[];
        for (var i = 0; i < 60; i++) {
          await hold(t, 20, 16);
          result.add(
            t.state<InkStageState>(find.byType(InkStage)).body(Ink.blot).lean.x,
          );
        }
        content.value = const SizedBox();
        await hold(t, 0, 600);
        expect(sensor.isOn, isFalse);
        return result;
      }

      final alone = await watch(const Center(child: blot));
      final both = await watch(Column(children: [blot, bar()]));
      expect(alone.last, greaterThan(.3));
      expect(both, pairwiseCompare(alone, _isNear, 'near'));
    });
  });
}

/// A resting blot is redrawn every other frame, so the start may be a little later.
bool _isNear(double a, double b) => (a - b).abs() < .06;
