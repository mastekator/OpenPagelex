import 'package:flutter/cupertino.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openpagelex/ink/ink_body.dart';
import 'package:openpagelex/ink/ink_stage.dart';
import 'package:openpagelex/widgets/tab_shell.dart';

import '../helpers.dart';

InkStageState stage(WidgetTester t) => t.state(find.byType(InkStage));

/// Changes with every step: even a resting blot sways.
double shape(WidgetTester t, Ink who) =>
    stage(t).body(who).ring.fold(0, (a, b) => a * 1.01 + b);

const frame = Duration(microseconds: 8333);
const second = Duration(seconds: 1);

/// A blot that goes away is drawn once more, and then the clock stops.
const lastDrawing = Duration(milliseconds: 100);

/// Lets [time] pass at 120 frames a second and counts the moves of the blot.
Future<int> moves(
  WidgetTester t, [
  Duration time = second,
  Ink who = Ink.blot,
]) async {
  var count = 0;
  for (var past = Duration.zero; past < time; past += frame) {
    final before = shape(t, who);
    await t.pump(frame);
    if (shape(t, who) != before) count++;
  }
  return count;
}

/// `pumpApp` waits until everything settles, and a visible blot never does, so
/// the blot comes after it.
Future<ValueNotifier<Widget>> show(WidgetTester t, Widget child) async {
  final content = ValueNotifier<Widget>(const SizedBox());
  addTearDown(content.dispose);
  await pumpApp(
    t,
    home: ValueListenableBuilder(
      valueListenable: content,
      builder: (_, child, _) => child,
    ),
  );
  content.value = child;
  await t.pump();
  return content;
}

Widget blot({
  Ink who = Ink.blot,
  InkPose pose = InkPose.calm,
  double width = 200,
}) => Center(
  child: Blot(who, pose: pose, width: width),
);

void main() {
  testWidgets('at rest about 30 moves a second and no Ticker', (t) async {
    await show(t, blot());
    await moves(t);
    expect(await moves(t), inInclusiveRange(28, 31));
    expect(t.binding.transientCallbackCount, 0);

    stage(t).play(Ink.blot, (b) => b.hop(330));
    expect(await moves(t, const Duration(milliseconds: 200)), greaterThan(20));
    await moves(t, const Duration(seconds: 3));
    expect(await moves(t), inInclusiveRange(28, 31));
    expect(t.binding.transientCallbackCount, 0);
  });

  testWidgets('the movement is the same at 60 and 120 frames', (t) async {
    await show(t, blot());
    final body = stage(t).body(Ink.blot);
    final jumps = <double>[];
    for (final (count, step) in [(24, frame * 2), (48, frame)]) {
      await t.pump(const Duration(seconds: 1));
      await moves(t, const Duration(seconds: 3));
      stage(t).play(Ink.blot, (b) => b.hop(330));
      await t.pump();
      for (var i = 0; i < count; i++) {
        await t.pump(step);
      }
      jumps.add(body.jump);
    }
    expect(jumps.first.abs(), greaterThan(.3));
    // The remainder of a frame may be one step of 1/240 s more or less.
    expect(jumps.first, closeTo(jumps.last, 1.5));
  });

  testWidgets('a new pose and width go on from the current shape', (t) async {
    final content = await show(t, blot());
    final body = stage(t).body(Ink.blot);
    stage(t).play(Ink.blot, (b) => b.hop(330));
    await moves(t, const Duration(milliseconds: 80));
    final eye = body.now.eyeY, jump = body.jump;

    content.value = blot(pose: InkPose.good, width: 100);
    await t.pump();
    expect(body.scale, closeTo(2, .01), reason: 'looks as wide as before');
    expect(body.now.eyeY, closeTo(eye, .5));
    expect(body.jump, closeTo(jump, 5));

    await moves(t, const Duration(seconds: 3));
    expect(body.scale, closeTo(1, .01));
    expect(body.now.eyeY, closeTo(InkPose.good.eyeY, .1));
  });

  testWidgets('scrolled away it stands, scrolled back it moves', (t) async {
    final scroll = ScrollController();
    addTearDown(scroll.dispose);
    await show(
      t,
      ListView(
        controller: scroll,
        children: [blot(), const SizedBox(height: 2000)],
      ),
    );
    expect(await moves(t), greaterThan(20));
    // Still built, but beyond the edge; then far enough to be thrown away.
    for (final offset in [240.0, 1200.0]) {
      scroll.jumpTo(offset);
      await moves(t, lastDrawing);
      expect(await moves(t), 0, reason: 'offset $offset');
      expect(t.binding.transientCallbackCount, 0);
      scroll.jumpTo(0);
      await t.pump();
      expect(await moves(t), greaterThan(20));
    }
  });

  testWidgets('stands on a hidden tab, moves after the return', (t) async {
    await show(
      t,
      TabShell(
        label: 'Tabs',
        tabs: [
          AppTab('sun', 'One', blot()),
          const AppTab('book', 'Two', SizedBox()),
        ],
      ),
    );
    expect(await moves(t), greaterThan(20));
    await t.tap(find.text('Two'));
    await moves(t, lastDrawing);
    expect(await moves(t), 0);
    await t.tap(find.text('One'));
    await t.pump();
    expect(await moves(t), greaterThan(20));
  });

  testWidgets('stands under another screen, then takes its pose back', (
    t,
  ) async {
    await show(t, blot());
    final body = stage(t).body(Ink.blot);
    final navigator = t.state<NavigatorState>(find.byType(Navigator).first);
    Future<void> open(Widget screen) async {
      navigator.push(CupertinoPageRoute<void>(builder: (_) => screen));
      await moves(t, second);
    }

    await open(const SizedBox.expand());
    expect(await moves(t), 0);
    navigator.pop();
    await moves(t, second);
    expect(await moves(t), greaterThan(20));

    await open(blot(pose: InkPose.puddle, width: 80));
    expect(body.pose, InkPose.puddle);
    expect(body.now.melt, closeTo(1, .05));
    navigator.pop();
    await moves(t, const Duration(seconds: 2));
    expect(body.pose, InkPose.calm);
    expect(body.now.melt, closeTo(0, .05));
  });

  testWidgets('stands in the background, moves after the return', (t) async {
    await show(t, blot());
    await t.pump(second);
    void go(List<AppLifecycleState> states) =>
        states.forEach(t.binding.handleAppLifecycleStateChanged);
    // The system draws no frames now, only timers could go on.
    go([
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]);
    await t.binding.delayed(const Duration(milliseconds: 100));
    final before = shape(t, Ink.blot);
    await t.binding.delayed(const Duration(seconds: 5));
    expect(shape(t, Ink.blot), before);

    go([
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]);
    await t.pump();
    expect(await moves(t), greaterThan(20));
  });

  testWidgets('a late frame does not stop the clock for good', (t) async {
    await show(t, blot());
    await t.pump(second);
    // Several timer periods pass without a single drawn frame.
    await t.binding.delayed(const Duration(milliseconds: 500));
    await t.pump();
    expect(await moves(t), greaterThan(20));
  });

  testWidgets('one of two visible blots goes away', (t) async {
    final both = Column(
      children: [
        blot(),
        blot(who: Ink.pink, width: 90),
      ],
    );
    final content = await show(t, both);
    expect(await moves(t, second, Ink.pink), greaterThan(20));
    content.value = Column(children: [blot()]);
    await moves(t, lastDrawing);
    expect(await moves(t, second, Ink.pink), 0);
    expect(await moves(t), greaterThan(20));
  });

  testWidgets('a touch is felt once, however long the finger stays', (t) async {
    final motor = FakeMotor();
    await show(t, blot());
    final finger = await t.startGesture(t.getCenter(find.byType(Blot)));
    expect(motor.strengths, [.3]);
    await moves(t);
    await finger.moveBy(const Offset(30, 0));
    await finger.moveBy(const Offset(0, 300));
    await finger.moveBy(const Offset(0, -300));
    await finger.up();
    expect(motor.strengths, [.3]);
    await t.tap(find.byType(Blot));
    expect(motor.strengths, [.3, .3]);
    await t.tapAt(const Offset(5, 100));
    expect(motor.strengths, [.3, .3], reason: 'beside the blot');

    reduceMotion(t, true);
    await t.pump();
    await t.tap(find.byType(Blot), warnIfMissed: false);
    expect(motor.strengths, [.3, .3]);
  });

  testWidgets('reduced motion: the final pose, no clock, no timer', (t) async {
    addTearDown(t.platformDispatcher.clearAllTestValues);
    final content = await show(t, blot());
    final body = stage(t).body(Ink.blot);
    stage(t).play(Ink.blot, (b) => b.burst(4, 460));
    await moves(t, const Duration(milliseconds: 80));
    expect(body.drops, hasLength(4));

    // Turned on in the middle of a splash. A frame would be asked for if
    // anything were still moving, so this also proves there is no clock.
    reduceMotion(t, true);
    expect(await t.pumpAndSettle(), lessThanOrEqualTo(2));
    expect(await moves(t), 0);
    expect(find.byType(FadeTransition).evaluate().length, lessThan(3));
    stage(t).play(Ink.blot, (b) => b.hop(330));
    expect(await moves(t), 0);

    // The same pose does not blink; a new one fades in and leaves nothing.
    final blots = find.descendant(
      of: find.byType(Blot),
      matching: find.byType(CustomPaint),
    );
    content.value = blot();
    await t.pump(const Duration(milliseconds: 50));
    expect(blots, findsOneWidget);
    content.value = blot(pose: InkPose.good);
    await t.pump();
    await t.pump(const Duration(milliseconds: 100));
    expect(blots, findsNWidgets(2));
    await t.pumpAndSettle();
    expect(blots, findsOneWidget);

    reduceMotion(t, false);
    await t.pump();
    expect(body.pose, InkPose.good);
    expect(body.drops, hasLength(6), reason: 'the splash is not resumed');
    expect(await moves(t), greaterThan(20));
  });

  testWidgets('reduced motion: the old pose fades in its own width', (t) async {
    addTearDown(t.platformDispatcher.clearAllTestValues);
    reduceMotion(t, true);
    final content = await show(t, blot());
    final blots = find.descendant(
      of: find.byType(Blot),
      matching: find.byType(CustomPaint),
    );
    List<double> widths() => [for (final e in blots.evaluate()) e.size!.width];

    // Only the width: at once, without a blink.
    content.value = blot(width: 160);
    await t.pump();
    expect(widths(), [160]);

    content.value = blot(pose: InkPose.good, width: 100);
    for (final time in [Duration.zero, const Duration(milliseconds: 100)]) {
      await t.pump(time);
      expect(widths(), [160, 100]);
      expect(t.getSize(find.byType(Blot)).width, 100);
      expect(t.getCenter(blots.first), t.getCenter(blots.last));
      expect(
        t.renderObject(find.byType(Blot)),
        isNot(paints..clipRect()),
        reason: 'the old pose is larger than the place',
      );
    }
    await t.pumpAndSettle();
    expect(widths(), [100]);
  });

  testWidgets('screen readers do not see the blots', (t) async {
    final semantics = t.ensureSemantics();
    await show(
      t,
      Column(
        children: [
          for (final who in Ink.values)
            Semantics(
              label: 'Around',
              child: blot(who: who, width: 90),
            ),
        ],
      ),
    );
    for (final who in Ink.values) {
      final node = t.getSemantics(find.byType(Blot).at(who.index));
      expect(node.childrenCount, 0);
      expect(node.label, 'Around');
    }
    semantics.dispose();
  });

  testWidgets('every pose fits a 320 pt screen', (t) async {
    final content = await show(t, const SizedBox());
    for (final left in [1.0, .5, .125, 0.0]) {
      content.value = blot(
        pose: InkPose.day(left, numberOutside: left < .75),
        width: InkPose.dayWidth(left, 320),
      );
      await t.pump(frame);
      expect(t.takeException(), isNull);
      expect(t.getSize(find.byType(Blot)).width, lessThan(320 * .74));
    }
  });
}
