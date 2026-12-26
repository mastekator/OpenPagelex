import 'dart:math';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:openpagelex/ink/ink_body.dart';
import 'package:openpagelex/ink/ink_tilt.dart';
import 'package:openpagelex/theme/theme.dart';

/// A reading for a phone that lies on its back ([up] is 0), stands (90) or is between them, with its
/// right side [right] degrees lower.
void hold(InkTilt tilt, double up, [double right = 0]) {
  final u = up * pi / 180, r = right * pi / 180;
  tilt.hold(-9.81 * sin(r), 9.81 * cos(r) * sin(u), 9.81 * cos(r) * cos(u));
}

/// Lets time pass with 60 readings a second.
void pass(
  InkTilt tilt,
  double seconds,
  void Function(double time) read, [
  void Function()? onStep,
]) {
  for (var i = 0; i < seconds * 240; i++) {
    if (i % 4 == 0) read(i / 240);
    tilt.step();
    onStep?.call();
  }
}

void main() {
  test('the first reading is the zero', () {
    for (final (up, right) in [(0.0, 0.0), (90.0, 0.0), (40.0, 35.0)]) {
      final tilt = InkTilt();
      pass(tilt, 2, (_) => hold(tilt, up, right));
      expect((tilt.x, tilt.y), (0, 0));
    }
  });

  test('ink runs down the slope, however the phone is held', () {
    for (final up in [0.0, 45.0, 90.0]) {
      final tilt = InkTilt();
      (double, double) lean(double upBy, double right) {
        tilt.letGo();
        hold(tilt, up);
        pass(tilt, .6, (_) => hold(tilt, up + upBy, right));
        return (tilt.x, tilt.y);
      }

      final right = lean(0, 20), left = lean(0, -20);
      expect(right.$1, greaterThan(.6), reason: 'at $up');
      expect(left.$1, closeTo(-right.$1, .001));
      expect(right.$2.abs(), lessThan(.1));
      final down = lean(20, 0), back = lean(-20, 0);
      expect(down.$2, greaterThan(.6), reason: 'at $up');
      expect(back.$2, closeTo(-down.$2, .05));
      expect(down.$1, 0);
    }
  });

  test('a strong tilt pulls less than the whole way', () {
    for (final (up, right) in [(90.0, 85.0), (0.0, 60.0), (-60.0, 60.0)]) {
      final tilt = InkTilt();
      hold(tilt, 45);
      pass(tilt, 1, (_) => hold(tilt, up, right), () {
        expect(sqrt(tilt.x * tilt.x + tilt.y * tilt.y), lessThan(1));
      });
    }
  });

  test('the tremor of hands does nothing', () {
    final tilt = InkTilt();
    pass(
      tilt,
      10,
      (time) => hold(tilt, 45, 1.5 * sin(time * 9 * 2 * pi)),
      () => expect((tilt.x, tilt.y), (0, 0)),
    );
  });

  test('a new way to hold the phone becomes the zero', () {
    final tilt = InkTilt();
    hold(tilt, 45);
    pass(tilt, 4.5, (_) => hold(tilt, 45, 20));
    expect(tilt.x, greaterThan(.6), reason: 'not yet');
    pass(tilt, 12, (_) => hold(tilt, 45, 20));
    expect(tilt.x, closeTo(0, .05));
    // Levelled again, the ink runs to the other side and comes back.
    pass(tilt, .6, (_) => hold(tilt, 45));
    expect(tilt.x, lessThan(-.6));
    pass(tilt, 17, (_) => hold(tilt, 45));
    expect(tilt.x, closeTo(0, .05));
  });

  test('let go, it starts from a new zero', () {
    final tilt = InkTilt();
    hold(tilt, 45);
    pass(tilt, 1, (_) => hold(tilt, 45, 30));
    tilt.letGo();
    pass(tilt, 1, (_) {});
    expect((tilt.x, tilt.y), (0, 0));
    pass(tilt, 1, (_) => hold(tilt, 45, 30));
    expect((tilt.x, tilt.y), (0, 0));
  });

  group('room', () {
    const blot = Rect.fromLTRB(100, 100, 200, 200);
    InkRoom room(List<Rect> obstacles) =>
        inkRoom(blot, const Size(400, 400), obstacles, full: 10);
    const all = (left: 1.0, top: 1.0, right: 1.0, bottom: 1.0);

    test('an obstacle limits only the side it is on', () {
      expect(room([]), all);
      expect(room([const Rect.fromLTRB(0, 207, 400, 230)]), (
        left: 1.0,
        top: 1.0,
        right: 1.0,
        bottom: .5,
      ));
      expect(room([const Rect.fromLTRB(0, 50, 400, 97)]), (
        left: 1.0,
        top: .1,
        right: 1.0,
        bottom: 1.0,
      ));
      expect(
        room([
          const Rect.fromLTRB(20, 0, 93, 400),
          const Rect.fromLTRB(201, 0, 300, 400),
        ]),
        (left: .5, top: 1.0, right: 0.0, bottom: 1.0),
      );
      // Beyond a corner: the wider gap is enough to stay clear.
      expect(room([const Rect.fromLTRB(203, 207, 300, 230)]), (
        left: 1.0,
        top: 1.0,
        right: 1.0,
        bottom: .5,
      ));
    });

    test('a text it covers already stops it only on that side', () {
      expect(room([const Rect.fromLTRB(20, 100, 130, 180)]), (
        left: 0.0,
        top: 1.0,
        right: 1.0,
        bottom: 1.0,
      ));
    });

    test('the edge of the screen', () {
      expect(inkRoom(blot, const Size(207, 190), [], full: 10), (
        left: 1.0,
        top: 1.0,
        right: .5,
        bottom: 0.0,
      ));
    });
  });

  group('body', () {
    void run(InkBody body, double seconds, [void Function()? onStep]) {
      for (var i = 0; i < seconds * 240; i++) {
        body.step();
        onStep?.call();
      }
    }

    test('goes as far as there is room, the pupils always look', () {
      for (final who in Ink.values) {
        final body = InkBody(who)
          ..pullX = 1
          ..pullY = -1
          ..room = (left: 1, top: 0, right: .5, bottom: 1);
        run(body, 3, () {
          // Less than the margin over its limit even with the swing of the spring.
          expect(
            body.lean.x * body.tilt.way,
            lessThan(.5 * body.tilt.way + Tilt.margin / 4),
          );
          expect(body.lean.y, 0);
        });
        expect(body.lean.x, closeTo(.5, .01));
        expect(body.lean.eyesX, closeTo(1, .01));
        expect(body.lean.eyesY, closeTo(-1, .01));
        expect(body.busy, isFalse);
        body.pullX = body.pullY = 0;
        expect(body.busy, isTrue);
        run(body, 3);
        expect(body.lean.x, closeTo(0, .01));
      }
    });

    test('stretches to where it leans', () {
      double at(InkBody body, double angle) => body.edge(angle);
      final level = InkBody(Ink.blot), leaning = InkBody(Ink.blot)..pullX = 1;
      run(level, 3);
      run(leaning, 3);
      expect(at(leaning, pi / 2) - at(level, pi / 2), greaterThan(2.5));
      expect(at(leaning, 0) - at(level, 0), lessThan(-.5));
    });

    test('a scene neither stops the tilt nor makes it jump', () {
      final body = InkBody(Ink.pink)
        ..pullX = .8
        ..pose = InkPose.good;
      run(body, 3);
      final lean = body.lean, edge = body.edge(pi / 2), drop = body.drops[0].x;
      body.settle(InkPose.good);
      expect(body.lean, lean);
      expect(body.edge(pi / 2), closeTo(edge, 1.5));
      expect(body.drops[0].x, closeTo(drop, .5));
      body.play((b) => b.burst(4, 460));
      var last = body.lean.x;
      run(body, 1, () {
        expect((body.lean.x - last).abs(), lessThan(.01));
        last = body.lean.x;
      });
    });
  });
}
