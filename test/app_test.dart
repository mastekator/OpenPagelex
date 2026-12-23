import 'package:flutter_test/flutter_test.dart';
import 'package:openpagelex/ink/ink_body.dart';

void main() {
  test('a burst settles and the drops come home', () {
    final body = InkBody(), tilt = InkTilt();
    body
      ..pose(InkPose.good)
      ..hop(330)
      ..burst(4, 330);
    expect(body.busy, isTrue);
    final clock = Stopwatch()..start();
    for (var i = 0; i < 240 * 5; i++) {
      body.step(inkStep, tilt);
    }
    printOnFailure('${clock.elapsedMilliseconds} ms for 5 s');
    expect(body.busy, isFalse);
  });

  test('tilt starts from the way the phone is held', () {
    final tilt = InkTilt()..hold(0, 1, 0);
    for (var i = 0; i < 60; i++) {
      tilt.step(inkStep);
    }
    expect(tilt.x, 0);
    tilt.hold(.3, .95, 0);
    for (var i = 0; i < 120; i++) {
      tilt.step(inkStep);
    }
    expect(tilt.x, inExclusiveRange(.5, 1));
  });
}
