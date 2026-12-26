import 'dart:math';

import 'package:flutter/cupertino.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openpagelex/data/models.dart';
import 'package:openpagelex/data/store.dart';
import 'package:openpagelex/ink/ink_body.dart';
import 'package:openpagelex/ink/ink_stage.dart';
import 'package:openpagelex/screens/review.dart';
import 'package:openpagelex/widgets/app_button.dart';
import 'package:openpagelex/widgets/tab_shell.dart';

import '../helpers.dart';

// The tilt on the screens, with made-up readings.
void main() {
  const frame = Duration(microseconds: 16667);
  late FakeSensor sensor;
  setUp(() => sensor = FakeSensor());

  InkBody body(WidgetTester t, [Ink who = Ink.blot]) =>
      t.state<InkStageState>(find.byType(InkStage)).body(who);

  Future<void> play(
    WidgetTester t,
    int ms, [
    void Function(double time)? read,
  ]) async {
    for (var past = Duration.zero; past.inMilliseconds < ms; past += frame) {
      read?.call(past.inMicroseconds / 1e6);
      await t.pump(frame);
    }
  }

  Widget blot({double width = 200, double tiltShare = 1}) => Center(
    child: Blot(
      Ink.blot,
      pose: InkPose.calm,
      width: width,
      tiltShare: tiltShare,
    ),
  );

  /// The blot comes after everything has settled: a visible one never does.
  Future<ValueNotifier<Widget>> show(
    WidgetTester t,
    Widget child, {
    Store? store,
  }) async {
    final content = ValueNotifier<Widget>(const SizedBox());
    addTearDown(content.dispose);
    await pumpApp(
      t,
      sensor: sensor,
      store: store,
      home: ValueListenableBuilder(
        valueListenable: content,
        builder: (_, child, _) => child,
      ),
    );
    expect(sensor.isOn, isFalse);
    content.value = child;
    await t.pump();
    return content;
  }

  /// Holds the phone upright and then with the right side down.
  Future<void> tilt(WidgetTester t) async {
    sensor.hold();
    await play(t, 50);
    sensor.hold(right: 30);
    await play(t, 1200);
    expect(body(t).lean.x, greaterThan(.3));
  }

  void go(WidgetTester t, List<AppLifecycleState> states) =>
      states.forEach(t.binding.handleAppLifecycleStateChanged);
  const leave = [
    AppLifecycleState.inactive,
    AppLifecycleState.hidden,
    AppLifecycleState.paused,
  ];
  const comeBack = [
    AppLifecycleState.hidden,
    AppLifecycleState.inactive,
    AppLifecycleState.resumed,
  ];

  testWidgets('a touch goes to the blot that is seen there, tilted too', (
    t,
  ) async {
    await show(
      t,
      Center(
        child: Stack(
          children: [
            const Blot(Ink.blot, pose: InkPose.calm, width: 200),
            const Positioned(
              left: 0,
              bottom: 0,
              child: Blot(Ink.pink, pose: InkPose.calm, width: 120),
            ),
            // Over a part of both.
            const Positioned(
              right: 0,
              bottom: 40,
              child: Blot(Ink.amber, pose: InkPose.calm, width: 140),
            ),
          ],
        ),
      ),
    );
    for (final isTilted in [false, true]) {
      if (isTilted) await tilt(t);
      final seen = await expectTouchesAsSeen(t, find.byType(Blot));
      expect(seen.keys, containsAll(Ink.values));
      // Where one lies over another, the touch is of the upper one.
      expect(
        seen[Ink.amber]!.any(t.getRect(find.byType(Blot).at(1)).contains),
        isTrue,
      );
    }
  });

  testWidgets('read only while a blot is seen', (t) async {
    final content = await show(t, blot());
    expect(sensor.isOn, isTrue);
    expect(sensor.period, 16667);
    await play(t, 2000);
    expect(sensor.isOn, isTrue);

    content.value = const SizedBox();
    await play(t, 500);
    expect(sensor.isOn, isFalse);

    content.value = TabShell(
      label: 'Tabs',
      tabs: [
        AppTab('sun', 'One', blot()),
        const AppTab('book', 'Two', SizedBox()),
      ],
    );
    await play(t, 100);
    expect(sensor.isOn, isTrue);
    await t.tap(find.text('Two'));
    await play(t, 500);
    expect(sensor.isOn, isFalse);
    await t.tap(find.text('One'));
    await play(t, 100);
    expect(sensor.isOn, isTrue);

    final navigator = t.state<NavigatorState>(find.byType(Navigator).first);
    navigator.push(
      CupertinoPageRoute<void>(builder: (_) => const SizedBox.expand()),
    );
    await play(t, 1200);
    expect(sensor.isOn, isFalse);
  });

  for (final isMoving in [false, true]) {
    testWidgets('not read in the background, moving: $isMoving', (t) async {
      await show(t, blot());
      await tilt(t);
      if (isMoving) {
        sensor.hold(right: -30);
        await play(t, 150);
        expect(t.binding.transientCallbackCount, 1);
      }
      // The notification shade does not hide the app.
      go(t, [AppLifecycleState.inactive]);
      await t.binding.delayed(const Duration(milliseconds: 100));
      expect(sensor.isOn, isTrue);
      go(t, leave.sublist(1));
      expect(sensor.isOn, isFalse);
      // A frame that was asked for before the app was hidden may still come.
      await t.pump(frame);
      expect(sensor.isOn, isFalse, reason: 'late frame');
      await t.binding.delayed(const Duration(seconds: 5));
      expect(sensor.isOn, isFalse);

      go(t, comeBack);
      await play(t, 50);
      expect(sensor.isOn, isTrue);
      // The way it is held now is the zero.
      sensor.hold(right: 40);
      await play(t, 1000);
      expect(body(t).lean.x, 0);
      sensor.hold();
      await play(t, 1000);
      expect(body(t).lean.x, lessThan(-.5));
    });
  }

  for (final isOfPhone in [true, false]) {
    testWidgets('not read with reduced motion, of the phone: $isOfPhone', (
      t,
    ) async {
      final store = readyStore();
      await show(t, blot(), store: store);
      Future<void> reduce(bool on) async {
        isOfPhone
            ? reduceMotion(t, on)
            : store.setSetting(Setting.reduceMotion, on ? '1' : null);
        await play(t, 50);
      }

      await tilt(t);
      await reduce(true);
      expect(sensor.isOn, isFalse);
      expect(body(t).lean, inkUpright);
      await t.pump(const Duration(seconds: 1));
      expect(sensor.isOn, isFalse);
      await reduce(false);
      expect(sensor.isOn, isTrue);
      sensor.hold(right: 30);
      await play(t, 1000);
      expect(body(t).lean.x, 0, reason: 'a new zero');
    });
  }

  testWidgets('no sensor: the rest works', (t) async {
    sensor = FakeSensor(isMissing: true);
    await show(t, blot());
    await play(t, 100);
    t
        .state<InkStageState>(find.byType(InkStage))
        .play(Ink.blot, (b) => b.hop(330));
    await play(t, 100);
    expect(body(t).jump, lessThan(-5));
    expect(body(t).lean, inkUpright);
    expect(t.takeException(), isNull);
  });

  testWidgets('a slow frame does not change the zero', (t) async {
    await show(t, blot());
    await tilt(t);
    final lean = body(t).lean.x;
    await t.binding.delayed(const Duration(milliseconds: 200));
    await play(t, 300);
    expect(body(t).lean.x, closeTo(lean, .1));
  });

  testWidgets('a tilted phone in a trembling hand: 30 frames a second', (
    t,
  ) async {
    await show(t, blot());
    sensor.hold();
    await play(t, 50);
    void tremble(double time) =>
        sensor.hold(right: 15 + 1.5 * sin(time * 9 * 2 * pi));
    await play(t, 3000, tremble);
    expect(body(t).lean.x, greaterThan(.3));
    var busy = 0;
    await play(t, 1500, (time) {
      tremble(time);
      if (t.binding.transientCallbackCount > 0) busy++;
    });
    expect(busy, 0);
  });

  testWidgets('another screen and a held blot do not make it jump', (t) async {
    final content = await show(t, blot());
    await tilt(t);
    var last = body(t).lean.x;
    Future<void> watch(int ms) => play(t, ms, (_) {
      expect((body(t).lean.x - last).abs(), lessThan(.12));
      last = body(t).lean.x;
    });

    final navigator = t.state<NavigatorState>(find.byType(Navigator).first);
    navigator.push(
      CupertinoPageRoute<void>(builder: (_) => blot(tiltShare: .4)),
    );
    final full = last;
    await watch(1500);
    expect(last, closeTo(full * .4, .08));
    navigator.pop();
    await watch(1500);
    expect(last, greaterThan(full * .6));

    content.value = const Center(
      child: Blot(Ink.blot, pose: InkPose.calm, width: 200, isHeld: true),
    );
    await play(t, 100);
    content.value = blot();
    await t.pump();
    expect(body(t).lean.x, closeTo(last, .12));
  });

  group('stays clear of', () {
    const words = [
      ItemInput('lumeta', translations: {'yy': 'one'}),
      ItemInput('sirope', translations: {'yy': 'two'}),
      ItemInput('dolanu', translations: {'yy': 'three'}),
      ItemInput('mirako', translations: {'yy': 'four'}),
    ];
    final obstacles = find
        .byWidgetPredicate(
          (w) => w is BlotObstacle || w is BlotText && !w.isInside,
        )
        .hitTestable(at: Alignment.topLeft);

    /// The outline and the drops of a blot on the phone screen.
    List<Offset> outline(WidgetTester t, Element place) {
      final who = (place.widget as Blot).who, b = body(t, who);
      final width = place.size!.width, y = 3 + b.now.melt * 15;
      final box = place.renderObject! as RenderBox;
      final center =
          box.localToGlobal(box.size.center(Offset.zero)) +
          Offset(b.lean.x, b.lean.y) * b.tilt.way;
      return [
        for (var i = 0; i < inkPoints; i++)
          center +
              Offset(b.ring[i] * inkSin[i], y - b.ring[i] * inkCos[i]) *
                  (width / 120),
        for (final d in b.drops)
          for (final side in const [
            Offset(-1, 0),
            Offset(1, 0),
            Offset(0, -1),
            Offset(0, 1),
          ])
            center + (Offset(d.x, d.y + y) + side * d.r) * (width / 120),
      ];
    }

    /// Everything that a blot touches now.
    Set<(Ink, Object)> touched(WidgetTester t) => {
      for (final place in find.byType(Blot).evaluate())
        for (final p in outline(t, place)) ...[
          for (final o in obstacles.evaluate())
            if (t.getRect(find.byElementPredicate((e) => e == o)).contains(p))
              ((place.widget as Blot).who, o.widget),
          if (p.dx < 0 || p.dx > t.view.physicalSize.width)
            ((place.widget as Blot).who, 'edge'),
        ],
    };

    /// Tilts the phone strongly to all sides.
    Future<void> check(
      WidgetTester t,
      String reason, {
      double share = 1,
    }) async {
      expect(find.byType(Blot), findsWidgets, reason: reason);
      sensor.hold(back: 45);
      await play(t, 1500);
      final before = touched(t);
      for (var i = 0; i < 8; i++) {
        final a = i * pi / 4;
        sensor.hold(back: 45 + 50 * cos(a), right: 50 * sin(a));
        await play(t, 900);
        for (final place in t.widgetList<Blot>(find.byType(Blot))) {
          final (x: _, y: _, :eyesX, :eyesY) = body(t, place.who).lean;
          expect(
            eyesX * sin(a) - eyesY * cos(a),
            inInclusiveRange(.7 * share, share),
          );
        }
        expect(touched(t).difference(before), isEmpty, reason: '$reason, $i');
      }
      expect(t.takeException(), isNull);
    }

    for (final (width, scale) in [(393.0, 1.0), (320.0, 1.0), (320.0, 1.5)]) {
      Future<void> start(WidgetTester t, Store store) async {
        await pumpApp(
          t,
          sensor: sensor,
          store: store,
          width: width,
          height: 852,
          textScale: scale,
        );
        reduceMotion(t, false);
        await play(t, 2500);
      }

      testWidgets('empty Today at $width x$scale', (t) async {
        await start(t, readyStore());
        await check(t, 'empty');
      });

      for (final answered in [0, 6, 10, 12]) {
        testWidgets('Today at $width x$scale after $answered', (t) async {
          final store = readyStore()..createLesson('Lesson 1', words);
          for (final card in store.today(canSpeak: true).cards.take(answered)) {
            store.answer(card, correct: true, canSpeak: true);
          }
          await start(t, store);
          await check(t, 'today');
        });
      }

      testWidgets('review at $width x$scale', (t) async {
        final store = readyStore()..createLesson('Lesson 1', words);
        for (final card in store.today(canSpeak: true).cards) {
          if (card.direction == Direction.recognize) continue;
          store.answer(card, correct: true, canSpeak: true);
        }
        await start(t, store);
        await scrollTo(t, find.widgetWithText(AppButton, 'Review'));
        await t.tap(find.widgetWithText(AppButton, 'Review'));
        await play(t, 2000);
        expect(find.byType(ReviewScreen), findsOneWidget);
        await check(t, 'question', share: .4);
        await t.tap(find.widgetWithText(AppButton, 'I don’t know'));
        await play(t, 2000);
        await check(t, 'answer', share: .4);
      });
    }
  });
}
