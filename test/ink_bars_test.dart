import 'package:flutter/cupertino.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openpagelex/ink/ink_body.dart';
import 'package:openpagelex/ink/ink_stage.dart';
import 'package:openpagelex/theme/theme.dart';
import 'package:openpagelex/widgets/ink_bars.dart';
import 'package:openpagelex/widgets/wait_ring.dart';

import 'helpers.dart';

const frame = Duration(milliseconds: 16);

void main() {
  Future<void> frames(WidgetTester t, int count) async {
    for (var i = 0; i < count; i++) {
      await t.pump(frame);
    }
  }

  /// The tube and the ink in it as they are drawn, and the colors.
  List<(Rect, Color)> drawn(WidgetTester t, Type bar) {
    final all = <(Rect, Color)>[];
    final paint = find.descendant(
      of: find.byType(bar),
      matching: find.byType(CustomPaint),
    );
    expect(
      t.renderObject(paint),
      paints..everything((method, arguments) {
        if (method == #drawPath) {
          all.add((
            (arguments[0] as Path).getBounds(),
            (arguments[1] as Paint).color,
          ));
        }
        return true;
      }),
    );
    return all;
  }

  group('a bar that fills', () {
    late ValueNotifier<(int, int)> parts;

    Future<void> show(WidgetTester t, int done, int of) async {
      parts = ValueNotifier((done, of));
      addTearDown(parts.dispose);
      await pumpApp(
        t,
        home: Center(
          child: ValueListenableBuilder(
            valueListenable: parts,
            builder: (context, value, _) => FillBar(
              done: value.$1,
              of: value.$2,
              track: AppTheme.of(context).track,
            ),
          ),
        ),
      );
    }

    double length(WidgetTester t) => drawn(t, FillBar)[1].$1.right;
    bool isSwollen(WidgetTester t) => drawn(t, FillBar)[0].$1.top < -1;

    testWidgets('without the first drop it is empty at zero', (t) async {
      for (final (done, paths) in [(0, 1), (1, 2)]) {
        await pumpApp(
          t,
          home: Builder(
            builder: (context) => FillBar(
              done: done,
              of: 120,
              startsWithDrop: false,
              track: AppTheme.of(context).track,
            ),
          ),
        );
        expect(drawn(t, FillBar), hasLength(paths));
        await t.pumpWidget(const SizedBox());
      }
    });

    testWidgets('one more part: a portion, then rest without frames', (
      t,
    ) async {
      await show(t, 5, 24);
      expect(t.binding.hasScheduledFrame, isFalse);
      final before = length(t);
      parts.value = (6, 24);
      await frames(t, 8);
      expect(isSwollen(t), isTrue);
      expect(length(t), before);
      await frames(t, 300);
      expect(t.binding.hasScheduledFrame, isFalse);
      expect(isSwollen(t), isFalse);
      expect(length(t), closeTo(before + (320 - 12) / 24, .01));
    });

    testWidgets(
      'parts on their way: pale, the edge moves until they are here',
      (t) async {
        final way = ValueNotifier((done: 5, requested: 10, asks: true));
        addTearDown(way.dispose);
        reduceMotion(t, true);
        await pumpApp(
          t,
          home: Center(
            child: ValueListenableBuilder(
              valueListenable: way,
              builder: (context, value, _) => FillBar(
                done: value.done,
                of: 20,
                requested: value.requested,
                asks: value.asks,
                track: AppTheme.of(context).trackCard,
              ),
            ),
          ),
        );
        double end(int parts) => 12 + (320 - 12) * parts / 20;
        double pale() => drawn(t, FillBar)[1].$1.right;
        double ink() => drawn(t, FillBar)[2].$1.right;

        expect(t.binding.hasScheduledFrame, isFalse);
        expect(pale(), closeTo(end(15), .01));
        expect(ink(), closeTo(end(5), .01));

        reduceMotion(t, false);
        await frames(t, 60);
        expect(ink(), greaterThan(end(5) + 3));
        way.value = (done: 5, requested: 10, asks: false);
        await frames(t, 300);
        expect(t.binding.hasScheduledFrame, isFalse, reason: 'a pause');
        expect(ink(), closeTo(end(5), .01));

        way.value = (done: 15, requested: 0, asks: false);
        for (var i = 0; i < 300; i++) {
          await t.pump(frame);
          expect(
            pale(),
            greaterThan(end(15) - .01),
            reason: 'not shorter for a moment',
          );
        }
        expect(ink(), closeTo(end(15), .01));
        expect(t.binding.hasScheduledFrame, isFalse);
      },
    );

    testWidgets('fewer parts in all: no portion', (t) async {
      await show(t, 5, 24);
      parts.value = (5, 10);
      for (var i = 0; i < 300; i++) {
        await t.pump(frame);
        expect(isSwollen(t), isFalse);
      }
      expect(length(t), closeTo(12 + (320 - 12) / 2, .01));
      expect(t.binding.hasScheduledFrame, isFalse);
    });

    testWidgets('reduced motion: at once, also on the way', (t) async {
      await show(t, 0, 2);
      parts.value = (1, 2);
      await frames(t, 10);
      reduceMotion(t, true);
      await t.pump();
      expect(length(t), closeTo(12 + (320 - 12) / 2, .01));
      expect(isSwollen(t), isFalse);
      await t.pump();
      expect(t.binding.hasScheduledFrame, isFalse);
      parts.value = (2, 2);
      await t.pump();
      expect(length(t), closeTo(320, .01));
      expect(t.binding.hasScheduledFrame, isFalse);
    });
  });

  group('the waiting ink', () {
    /// It never rests, so it comes when the app is ready.
    late ValueNotifier<Widget> bar;
    Future<void> show(
      WidgetTester t,
      Widget waiting, {
      FakeSensor? sensor,
    }) async {
      bar = ValueNotifier(const SizedBox());
      addTearDown(bar.dispose);
      await pumpApp(
        t,
        sensor: sensor,
        home: Center(
          child: ValueListenableBuilder(
            valueListenable: bar,
            builder: (_, bar, _) => bar,
          ),
        ),
      );
      bar.value = waiting;
      await t.pump();
    }

    /// How high the ink stands on the left and in the middle is seen in its shape.
    Path ink(WidgetTester t) {
      late Path path;
      expect(
        t.renderObject(
          find.descendant(
            of: find.byType(WaitBar),
            matching: find.byType(CustomPaint),
          ),
        ),
        paints..something((method, arguments) {
          if (method != #drawPath) return false;
          path = arguments[0] as Path;
          return true;
        }),
      );
      return path;
    }

    for (final (type, waiting) in [
      (WaitBar, const WaitBar()),
      (WaitRing, const WaitRing.small(color: Color(0xFF000000))),
    ]) {
      testWidgets('$type moves while it is seen', (t) async {
        reduceMotion(t, false);
        await show(t, waiting);
        await frames(t, 120);
        expect(t.binding.hasScheduledFrame, isTrue);
        final size = t.getSize(find.byType(type));
        expect(size.height, 20);

        final navigator = Navigator.of(t.element(find.byType(type)));
        navigator
            .push(CupertinoPageRoute<void>(builder: (_) => const SizedBox()))
            .ignore();
        await frames(t, 60);
        expect(t.binding.hasScheduledFrame, isFalse, reason: 'another screen');
        navigator.pop();
        await frames(t, 60);
        expect(t.binding.hasScheduledFrame, isTrue);

        for (final state in [
          AppLifecycleState.inactive,
          AppLifecycleState.hidden,
          AppLifecycleState.paused,
        ]) {
          t.binding.handleAppLifecycleStateChanged(state);
        }
        await t.pump(frame);
        expect(t.binding.hasScheduledFrame, isFalse, reason: 'the background');
        for (final state in [
          AppLifecycleState.hidden,
          AppLifecycleState.inactive,
          AppLifecycleState.resumed,
        ]) {
          t.binding.handleAppLifecycleStateChanged(state);
        }
        await t.pump(frame);
        expect(t.binding.hasScheduledFrame, isTrue);

        reduceMotion(t, true);
        await frames(t, 10);
        expect(t.getSize(find.byType(type)), size);

        final tabs = TickerMode(enabled: false, child: waiting);
        bar.value = tabs;
        await frames(t, 2);
        expect(t.binding.hasScheduledFrame, isFalse, reason: 'a hidden tab');
        bar.value = waiting;
        await frames(t, 2);
        expect(t.binding.hasScheduledFrame, isTrue);
        bar.value = const SizedBox();
        await frames(t, 2);
        expect(t.binding.hasScheduledFrame, isFalse, reason: 'it is over');
      });
    }

    /// Where the middle of the ink in the bar is on average, a share of the tube.
    Future<double> middle(WidgetTester t) async {
      const count = 212; // One way there and back.
      var sum = 0.0;
      for (var i = 0; i < count; i++) {
        await t.pump(frame);
        final path = ink(t);
        var all = 0, places = 0.0;
        for (var x = 5.0; x < 320; x += 10) {
          for (var y = 1.0; y < 20; y += 2) {
            if (!path.contains(Offset(x, y))) continue;
            all++;
            places += x / 320;
          }
        }
        sum += places / all;
      }
      return sum / count;
    }

    testWidgets('the ink goes to the lower end', (t) async {
      reduceMotion(t, false);
      final sensor = FakeSensor();
      await show(t, const WaitBar(), sensor: sensor);
      sensor.hold();
      await frames(t, 100);
      expect(await middle(t), closeTo(.5, .02));
      for (final right in [30.0, -30.0]) {
        // The new way becomes the zero after a while.
        bar.value = const SizedBox();
        await frames(t, 30);
        bar.value = const WaitBar();
        await t.pump();
        sensor.hold();
        await frames(t, 2);
        sensor.hold(right: right);
        for (var i = 0; i < 60; i++) {
          sensor.hold(right: right);
          await t.pump(frame);
        }
        final lower = (await middle(t) - .5) * right.sign;
        expect(lower, greaterThan(.04), reason: '$right degrees');
      }
    });

    testWidgets('without the sensor it runs as before', (t) async {
      reduceMotion(t, false);
      await show(t, const WaitBar(), sensor: FakeSensor(isMissing: true));
      await frames(t, 100);
      expect(await middle(t), closeTo(.5, .02));
    });

    testWidgets('the sensor is on only while the bar is seen', (t) async {
      reduceMotion(t, false);
      final sensor = FakeSensor();
      await show(t, const WaitBar(), sensor: sensor);
      Future<void> expectOn(bool isOn, String reason) async {
        await frames(t, 60);
        expect(sensor.isOn, isOn, reason: reason);
      }

      await expectOn(true, 'seen');
      final navigator = Navigator.of(t.element(find.byType(WaitBar)));
      navigator
          .push(CupertinoPageRoute<void>(builder: (_) => const SizedBox()))
          .ignore();
      await frames(t, 60);
      await expectOn(false, 'another screen');
      navigator.pop();
      await expectOn(true, 'back');

      const away = [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
      ];
      away.forEach(t.binding.handleAppLifecycleStateChanged);
      await expectOn(false, 'the background');
      for (final state in [
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        t.binding.handleAppLifecycleStateChanged(state);
      }
      await expectOn(true, 'the app is back');

      bar.value = const TickerMode(enabled: false, child: WaitBar());
      await expectOn(false, 'a hidden tab');
      bar.value = const WaitBar();
      await expectOn(true, 'the tab is back');

      reduceMotion(t, true);
      await expectOn(false, 'reduced motion');
      reduceMotion(t, false);
      await expectOn(true, 'motion again');

      bar.value = const WaitRing.small(color: Color(0xFF000000));
      await expectOn(false, 'the ring does not feel the tilt');
    });

    testWidgets('a blot and the bar share the sensor and the tilt', (t) async {
      reduceMotion(t, false);
      const blot = Blot(Ink.blot, pose: InkPose.calm, width: 120);
      final sensor = FakeSensor();
      await show(t, const SizedBox(), sensor: sensor);
      Future<double> tilt(Widget child) async {
        bar.value = const SizedBox();
        await frames(t, 60);
        expect(sensor.isOn, isFalse);
        bar.value = child;
        await t.pump();
        sensor.hold();
        await frames(t, 2);
        for (var i = 0; i < 20; i++) {
          sensor.hold(right: 20);
          await t.pump(frame);
        }
        return t.state<InkStageState>(find.byType(InkStage)).tiltForDrawing(t);
      }

      const both = Column(
        mainAxisSize: MainAxisSize.min,
        children: [blot, WaitBar()],
      );
      final alone = await tilt(blot);
      expect(alone, greaterThan(.1));
      expect(await tilt(both), closeTo(alone, .01));

      for (final one in [const WaitBar(), blot]) {
        bar.value = both;
        await frames(t, 30);
        bar.value = one;
        await frames(t, 60);
        expect(sensor.isOn, isTrue, reason: 'only $one is left');
      }
    });

    testWidgets('reduced motion on the way: a lump that gets dimmer', (
      t,
    ) async {
      reduceMotion(t, false);
      await show(t, const WaitBar());
      await frames(t, 100);
      reduceMotion(t, true);
      await t.pump();
      const y = 6.0;
      void expectLump() {
        expect(ink(t).contains(const Offset(160, y)), isTrue);
        expect(ink(t).contains(const Offset(20, y)), isFalse);
        expect(ink(t).contains(const Offset(300, y)), isFalse);
      }

      expectLump();
      final alphas = <double>[];
      for (var i = 0; i < 110; i++) {
        await t.pump(frame);
        alphas.add(drawn(t, WaitBar).single.$2.a);
      }
      expectLump();
      alphas.sort();
      expect(alphas.first, closeTo(.62, .01));
      expect(alphas.last, closeTo(1, .01));

      reduceMotion(t, false);
      await frames(t, 100);
      expect(drawn(t, WaitBar).single.$2.a, 1);
    });

    testWidgets('reduced motion on the way: the ring stops and gets dimmer', (
      t,
    ) async {
      reduceMotion(t, false);
      await show(t, const WaitRing.small(color: Color(0xFF000000)));
      (Rect, Color) drop() => drawn(t, WaitRing).single;
      await frames(t, 20);
      final before = drop();
      await frames(t, 10);
      expect(drop().$1, isNot(before.$1));

      reduceMotion(t, true);
      await t.pump();
      final still = drop().$1;
      final alphas = <double>[];
      for (var i = 0; i < 110; i++) {
        await t.pump(frame);
        expect(drop().$1, still);
        alphas.add(drop().$2.a);
      }
      alphas.sort();
      expect(alphas.first, closeTo(.35, .01));
      expect(alphas.last, closeTo(1, .01));

      reduceMotion(t, false);
      await frames(t, 10);
      expect(drop().$1, isNot(still));
      expect(drop().$2.a, 1);
    });
  });
}
