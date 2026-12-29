import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:openpagelex/ink/ink_body.dart';

final poses = {
  'calm': InkPose.calm,
  'good': InkPose.good,
  'bad': InkPose.bad,
  'puddle': InkPose.puddle,
  'shut': InkPose.shut,
  for (final left in [1.0, .5, .125, 0.0])
    'day $left': InkPose.day(left, numberOutside: left < .75),
};

void run(InkBody body, double seconds) {
  for (var i = 0; i < seconds / inkStep; i++) {
    body.step();
  }
}

/// Everything that is drawn, as numbers. Widths are those on the screen.
List<double> look(InkBody b, [double width = 1]) => [
  for (final r in b.ring) r * b.scale * width,
  b.jump,
  b.now.eyeY,
  b.now.eyeR,
  b.now.mouthY,
  b.now.mouthW,
  b.now.open,
  for (final d in b.drops) ...[d.x * width, d.y * width],
];

double farthest(List<double> a, List<double> b) =>
    [for (var i = 0; i < min(a.length, b.length); i++) (a[i] - b[i]).abs()]
        .reduce(max);

void main() {
  test('a new pose starts from the current shape and speed', () {
    final body = InkBody(Ink.blot)
      ..pose = InkPose.puddle
      ..hop(330)
      ..kick(1, 300);
    run(body, .08);
    final before = look(body);
    body.step();
    final step = farthest(before, look(body));
    expect(step, greaterThan(.1), reason: 'the test must catch it on the move');

    final same = look(body);
    body.pose = InkPose.good;
    expect(farthest(same, look(body)), 0);
    body.step();
    // One more step changes the speed only a little.
    expect(farthest(same, look(body)), lessThan(step * 1.3));
  });

  test('a new width changes nothing at once, then the blot fills it', () {
    final body = InkBody(Ink.blot)..burst(4, 460);
    run(body, .1);
    final before = look(body, 286);
    body.resize(286 / 126);
    expect(farthest(before, look(body, 126)), lessThan(1e-9));
    run(body, 3);
    expect(body.scale, closeTo(1, .003));
    expect(body.busy, isFalse);
  });

  for (final MapEntry(:key, value: pose) in poses.entries) {
    test('movement from "$key" dies out and the drops come back', () {
      final body = InkBody(Ink.pink)
        ..settle(pose)
        ..hop(330)
        ..kick(pi, 260)
        ..burst(4, 460, from: -1.2, to: 1.2);
      final hovering = pose.joyful ? 6 : 0;
      expect(body.drops, hasLength(hovering + 4));
      expect(body.busy, isTrue);
      run(body, 2.5);
      expect(body.busy, isFalse);
      expect(body.drops, hasLength(hovering));
      expect(look(body).every((v) => v.isFinite), isTrue);
      expect(body.jump, closeTo(0, .2));
      final rest = InkBody(Ink.pink)..settle(pose);
      // Only the slow sway of a resting blot is left.
      expect(farthest(look(body), look(rest)), lessThan(2.5));
    });
  }

  test('hovering drops merge when the joy is over', () {
    final body = InkBody(Ink.blot)
      ..settle(InkPose.good)
      ..pose = InkPose.calm;
    expect(body.drops, hasLength(6));
    run(body, 2.5);
    expect(body.drops, isEmpty);
  });

  test('the Today blot follows the table of the design', () {
    final shares = {1.0: 1.0, .5: .72, .125: .51, 0.0: .44};
    shares.forEach((left, share) {
      expect(InkPose.dayWidth(left, 430), closeTo(286 * share, 1));
      expect(InkPose.dayWidth(left, 320), closeTo(320 * .73 * share, 1));
    });

    InkPose day(double left) => InkPose.day(left, numberOutside: left < .75);
    final full = day(1), half = day(.5), few = day(.125), done = day(0);
    expect([full.egg, full.arms, full.open, full.blush], [1, 0, 0, 0]);
    expect(half.egg, .5);
    expect(half.arms, 0);
    expect(half.open, greaterThan(.6), reason: 'the mouth is open');
    expect(half.blush, closeTo(.67, .01));
    expect(few.arms, inExclusiveRange(1, 5.5));
    expect(few.mouthW, greaterThan(half.mouthW));
    expect([done.egg, done.arms, done.open, done.lid], [0, 5.5, 15, 0]);
    expect([full, half, few, done].map((p) => p.joyful), [
      false,
      false,
      false,
      true,
    ]);
    expect(day(1.4), full);
    expect(day(-1), done);
  });

  test('the face stays inside the blot at every step of the day', () {
    for (var left = 0.0; left <= 1; left += .05) {
      for (final outside in [true, false]) {
        final p = InkPose.day(left, numberOutside: outside);
        final body = InkBody(Ink.blot)..settle(p);
        expect(p.gap + p.eyeR, lessThan(body.edge(pi / 2)));
        expect(p.mouthY + p.open + 5, lessThan(body.edge(pi)));
        expect(p.eyeR - p.eyeY, lessThan(body.edge(0)));
      }
    }
  });

  test('a gulp changes neither the pose nor the steps to come', () {
    var isDone = false;
    final body = InkBody(Ink.blot)
      ..play((body) {
        body
          ..pose = InkPose.good
          ..later(.3, () => isDone = true);
      });
    run(body, .1);
    final edge = body.ring[0];
    body.gulp(0, 10);
    run(body, .05);
    expect(body.ring[0], greaterThan(edge + 1), reason: 'towards the drop');
    expect(body.scale, greaterThan(1));
    expect(body.jump, lessThan(0));
    expect(body.pose, InkPose.good);
    run(body, 3);
    expect(isDone, isTrue);
    expect(body.scale, closeTo(1, .01));
    expect(body.jump, closeTo(0, .2));
  });
}
