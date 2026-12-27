import 'dart:math';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:openpagelex/ink/ink_ring.dart';
import 'package:openpagelex/theme/theme.dart';

const _frame = Duration(microseconds: 16667);

void main() {
  test('one turn takes 1.15 s, the way down is quicker', () {
    final ring = Ring();
    var down = 0, up = 0, turns = 0;
    var last = ring.angle;
    for (var i = 0; i < 1.15 * 60 * 20; i++) {
      ring.advance(_frame);
      ring.angle < pi ? down++ : up++;
      if (ring.angle < last) turns++;
      last = ring.angle;
    }
    // The last turn ends at the very end of the time.
    expect(turns + ring.angle / 2 / pi, closeTo(20, .05));
    expect(up / down, inInclusiveRange(1.8, 2.2));
    expect(ring.busy, isTrue);
  });

  for (final (size, line) in [
    (Sizes.ringSmall, Sizes.ringLineSmall),
    (Sizes.ringPage, Sizes.ringLine),
    (Sizes.ringLarge, Sizes.ringLine),
  ]) {
    test('the drop lies on the ring of $size pt', () {
      final ring = Ring();
      final center = Offset(size / 2, size / 2), radius = (size - line) / 2;
      for (var i = 0; i < 70; i++) {
        ring.advance(_frame);
        final drop = ring.draw(size, line);
        Offset at(double behind) =>
            center + Offset.fromDirection(ring.angle - behind - pi / 2, radius);
        expect(drop.contains(at(0)), isTrue, reason: 'the head');
        expect(drop.contains(at(1)), isTrue, reason: 'the body');
        expect(drop.contains(at(-.6)), isFalse, reason: 'before the head');
        expect(drop.contains(center), isFalse);
        final room = (Offset.zero & Size.square(size)).inflate(3);
        expect(room.expandToInclude(drop.getBounds()), room);
      }
    });
  }
}
