import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:openpagelex/ink/ink_spill.dart';

const wide = Size(328, 60), square = Size(160, 100);

/// Seconds until the option is covered.
double play(InkSpill spill, {int fps = 120}) {
  var frames = 0;
  for (; spill.busy; frames++) {
    spill.advance(Duration(microseconds: 1000000 ~/ fps));
    expect(frames, lessThan(fps * 2));
  }
  return frames / fps;
}

bool covers(Path path, Size size) {
  for (var x = 0.0; x <= size.width; x += 4) {
    for (var y = 0.0; y <= size.height; y += 4) {
      if (!path.contains(Offset(x, y))) return false;
    }
  }
  return path.contains(size.bottomRight(Offset.zero));
}

void main() {
  for (final (from, size) in [
    (null, wide),
    (null, square),
    (const Offset(3, 3), wide),
    (const Offset(157, 98), square),
    (const Offset(80, 50), square),
  ]) {
    test('from ${from ?? 'the middle'} it covers $size', () {
      final spill = InkSpill(from)..fit(size);
      final start = from ?? size.center(Offset.zero);
      expect(spill.path.getBounds().center.dx, moreOrLessEquals(start.dx));
      expect(spill.path.getBounds().center.dy, moreOrLessEquals(start.dy));
      expect(spill.path.getBounds().width, lessThan(13));
      expect(play(spill), inInclusiveRange(.35, .55));
      expect(covers(spill.path, size), isTrue);
    });
  }

  test('takes the same time at 60 and 120 frames a second', () {
    final slow = InkSpill()..fit(square), fast = InkSpill()..fit(square);
    expect(play(slow, fps: 60), moreOrLessEquals(play(fast), epsilon: 1 / 60));
  });

  test('covers an option that has got higher on the way', () {
    final spill = InkSpill(const Offset(20, 20))..fit(square);
    for (var i = 0; i < 20; i++) {
      spill.advance(const Duration(milliseconds: 8));
    }
    const higher = Size(160, 180);
    spill.fit(higher);
    play(spill);
    expect(covers(spill.path, higher), isTrue);
  });

  test('is over at once when nobody draws it', () {
    expect(InkSpill().busy, isFalse);
  });
}
