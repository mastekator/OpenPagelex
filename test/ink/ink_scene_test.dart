import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openpagelex/ink/ink_body.dart';
import 'package:openpagelex/ink/ink_scene.dart';
import 'package:openpagelex/ink/ink_stage.dart';

import '../helpers.dart';

/// Every scene with the pose it ends in and the time it may take.
final scenes = <String, (InkScene Function(), InkPose, double)>{
  'good': (InkScene.good, InkPose.good, 2),
  'good asker': (InkScene.goodAsker, InkPose.good, 2),
  'bad': (InkScene.bad, InkPose.bad, 1.6),
  'typo': (InkScene.typo, InkPose.calm, 1.6),
  'nod': (InkScene.nod, InkPose.calm, 1.2),
  'ask': (InkScene.ask, InkPose.calm, 1.2),
  for (final left in [1.0, .5, .125, 0.0]) ...{
    'launch, $left': (() => InkScene.launch(day(left), 200), day(left), 2.4),
    'after a review, $left': (
      () => InkScene.drain(day(left), .35),
      day(left),
      left == 0 ? 2.8 : 2,
    ),
  },
  'more cards': (
    () => InkScene.fill(day(1), .44, const Offset(200, 500)),
    day(1),
    2.8,
  ),
  for (final (name, pose) in [('calm', InkPose.calm), ('good', InkPose.good)])
    for (final i in [0, 1]) ...{
      'launch, small $i, $name': (
        () => InkScene.launchSmall(pose, i),
        pose,
        2.4,
      ),
      'after a review, small $i, $name': (
        () => InkScene.drainSmall(pose, i),
        pose,
        2.4,
      ),
      'more cards, small $i, $name': (
        () => InkScene.fillSmall(pose, i),
        pose,
        2.4,
      ),
    },
};

InkPose day(double left) => InkPose.day(left, numberOutside: left < .75);

void run(InkBody body, double seconds) {
  for (var i = 0; i < seconds / inkStep; i++) {
    body.step();
    final all = [
      ...body.ring,
      body.x,
      body.y,
      body.scale,
      body.jump,
      for (final d in body.drops) ...[d.x, d.y, d.r],
    ];
    expect(all.every((v) => v.isFinite), isTrue);
  }
}

const frame = Duration(microseconds: 8333);

Future<void> play(WidgetTester t, int ms, [Duration step = frame]) async {
  for (var past = Duration.zero; past.inMilliseconds < ms; past += step) {
    await t.pump(step);
  }
}

InkBody bodyOf(WidgetTester t, [Ink who = Ink.blot]) =>
    t.state<InkStageState>(find.byType(InkStage)).body(who);

/// Where the blot is drawn on the phone screen.
Offset drawn(WidgetTester t) {
  final blot = find.byType(Blot).last, body = bodyOf(t);
  return t.getCenter(blot) +
      Offset(body.x, body.y) * (t.getSize(blot).width / 120);
}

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

/// Every [key] is another place.
Widget at(
  double top, {
  required String key,
  double width = 100,
  InkPose pose = InkPose.calm,
  InkScene? scene,
}) => Stack(
  children: [
    Positioned(
      key: ValueKey(key),
      top: top,
      left: 100,
      child: Blot(Ink.blot, pose: pose, width: width, scene: scene),
    ),
  ],
);

void main() {
  for (final MapEntry(key: name, value: (create, pose, time))
      in scenes.entries) {
    group('$name:', () {
      test('ends in its pose in time', () {
        final body = InkBody(Ink.blot)
          ..pose = pose
          ..play(create().play);
        expect(body.busy, isTrue);
        run(body, time);
        expect(body.busy, isFalse);
        expect(body.pose, pose);
        expect(body.text, 1);
        expect(body.scale, closeTo(1, .01));
        expect(body.drops.length, pose.joyful ? 6 : 0);
      });

      test('another scene, or the end, drops the steps to come', () {
        for (final end in <void Function(InkBody)>[
          (b) => b.settle(InkPose.calm),
          (b) => b
            ..play((_) {})
            ..pose = InkPose.calm,
        ]) {
          final body = InkBody(Ink.blot)..play(create().play);
          run(body, .01);
          end(body);
          for (var i = 0; i < 240; i++) {
            run(body, inkStep);
            expect(body.pose, InkPose.calm);
            expect(body.drops.where((d) => d.home == null), isEmpty);
            expect(body.text, 1);
          }
          expect(body.busy, isFalse);
        }
      });

      testWidgets('reduced motion in the middle ends it', (t) async {
        addTearDown(t.platformDispatcher.clearAllTestValues);
        await show(t, at(0, key: 'a', pose: pose, scene: create()));
        await play(t, 30);
        final body = bodyOf(t);
        expect(body.busy, isTrue);
        reduceMotion(t, true);
        expect(await t.pumpAndSettle(), lessThanOrEqualTo(2));
        expect(body.busy, isFalse);
        expect(body.pose, pose);
        // It is not resumed.
        reduceMotion(t, false);
        await t.pump();
        await t.pump(frame);
        expect(body.busy, isFalse);
      });

      testWidgets('not drawn for a while: the final look', (t) async {
        await show(t, at(0, key: 'a', pose: pose, scene: create()));
        await play(t, 30);
        final body = bodyOf(t);
        expect(body.busy, isTrue);
        await t.pump(const Duration(milliseconds: 300));
        expect(body.busy, isFalse);
        expect(body.pose, pose);
      });

      testWidgets('the same at 60 and 120 frames', (t) async {
        final content = await show(t, const SizedBox());
        final looks = <List<double>>[];
        for (final step in [frame * 2, frame]) {
          content.value = const SizedBox();
          await t.pump(const Duration(seconds: 1));
          content.value = at(0, key: '$step', pose: pose, scene: create());
          await t.pump();
          await play(t, 500, step);
          final body = bodyOf(t);
          looks.add([body.jump, body.y, body.scale * 50, body.now.melt * 50]);
        }
        for (var i = 0; i < looks.first.length; i++) {
          // The remainder of a frame may be one step more or less.
          expect(looks.first[i], closeTo(looks.last[i], 2));
        }
      });
    });
  }

  testWidgets('a scene is played once', (t) async {
    final scene = InkScene.good();
    Widget place() => at(0, key: 'a', pose: InkPose.good, scene: scene);
    final content = await show(t, place());
    await play(t, 3000);
    final body = bodyOf(t);
    expect(body.busy, isFalse);
    content.value = place();
    await play(t, 60);
    expect(body.busy, isFalse);
  });

  testWidgets('a new place on the same page: flies from the old one', (
    t,
  ) async {
    final content = await show(t, at(300, key: 'a'));
    await play(t, 500);
    final from = drawn(t);
    content.value = at(
      50,
      key: 'b',
      width: 50,
      pose: InkPose.good,
      scene: InkScene.good(),
    );
    await t.pump();
    expect((drawn(t) - from).distance, lessThan(1));
    expect(bodyOf(t).scale, closeTo(2, .05), reason: 'as wide as before');
    await play(t, 2500);
    expect((drawn(t) - t.getCenter(find.byType(Blot))).distance, lessThan(1));
    expect(bodyOf(t).scale, closeTo(1, .01));
  });

  testWidgets('the page scrolls to the new place: the start stays', (t) async {
    final scroll = ScrollController();
    addTearDown(scroll.dispose);
    Widget page(double top, String key) => ListView(
      controller: scroll,
      children: [SizedBox(height: 2000, child: at(top, key: key))],
    );
    final content = await show(t, page(300, 'a'));
    await play(t, 500);
    final from = drawn(t);
    content.value = page(500, 'b');
    WidgetsBinding.instance.addPostFrameCallback((_) => scroll.jumpTo(150));
    await t.pump();
    await t.pump(frame);
    expect((drawn(t) - from).distance, lessThan(5));
    // Later scrolling moves the blot with the page.
    final offset = bodyOf(t).y;
    scroll.jumpTo(100);
    await t.pump(frame);
    expect(bodyOf(t).y, closeTo(offset, 12));
  });

  testWidgets('another page: no flight', (t) async {
    await show(t, at(400, key: 'a'));
    await play(t, 100);
    final navigator = t.state<NavigatorState>(find.byType(Navigator).first);
    navigator.push(
      PageRouteBuilder<void>(pageBuilder: (_, _, _) => at(0, key: 'b')),
    );
    for (var i = 0; i < 30; i++) {
      await t.pump(frame);
      expect(bodyOf(t).y, 0);
    }
  });

  testWidgets('it was not on the page: grows from below', (t) async {
    final content = await show(t, const SizedBox());
    content.value = at(50, key: 'b', scene: InkScene.nod());
    await t.pump();
    expect(bodyOf(t).scale, .35);
    expect(bodyOf(t).y, 75);
    await play(t, 2000);
    expect(bodyOf(t).busy, isFalse);
  });

  group('a touch', () {
    testWidgets('makes a dent and a squint, then all is as before', (t) async {
      await show(t, at(0, key: 'a'));
      await play(t, 100);
      final body = bodyOf(t), place = t.getRect(find.byType(Blot));
      final before = body.edge(1.57);
      await t.tapAt(place.centerRight - const Offset(12, 0));
      await play(t, 60);
      expect(body.edge(1.57), lessThan(before - 3));
      expect(body.pose, InkPose.calm);
      await play(t, 100);
      expect(body.now.lid, lessThan(.7));
      await play(t, 1200);
      expect(body.busy, isFalse);
      expect(body.now.lid, closeTo(1, .03));
    });

    testWidgets('in the puddle does not stop it from gathering', (t) async {
      await show(t, at(0, key: 'a', pose: InkPose.bad, scene: InkScene.bad()));
      await play(t, 200);
      expect(bodyOf(t).pose, InkPose.puddle);
      await t.tap(find.byType(Blot));
      await play(t, 500);
      expect(bodyOf(t).pose, InkPose.bad);
    });

    testWidgets('right before an answer does not spoil its pose', (t) async {
      final content = await show(t, at(200, key: 'a'));
      await t.tap(find.byType(Blot));
      await play(t, 30);
      content.value = at(
        0,
        key: 'b',
        pose: InkPose.good,
        scene: InkScene.good(),
      );
      await play(t, 2500);
      expect(bodyOf(t).pose, InkPose.good);
      expect(bodyOf(t).now.lid, closeTo(0, .03));
    });

    testWidgets('does not stop scrolling', (t) async {
      final scroll = ScrollController();
      addTearDown(scroll.dispose);
      await show(
        t,
        ListView(
          controller: scroll,
          children: [SizedBox(height: 2000, child: at(0, key: 'a'))],
        ),
      );
      await t.drag(find.byType(Blot), const Offset(0, -80));
      expect(scroll.offset, greaterThan(0));
      await t.pump(const Duration(seconds: 1));
    });
  });
}
