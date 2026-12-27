import 'package:flutter_test/flutter_test.dart';
import 'package:openpagelex/ink/ink_brim.dart';

/// The height of the edge after every frame until it is at rest.
List<double> play(InkBrim brim, {int fps = 120}) {
  final heights = <double>[];
  while (brim.busy) {
    brim.advance(Duration(microseconds: 1000000 ~/ fps));
    heights.add(brim.height);
    expect(heights.length, lessThan(fps * 2));
  }
  return heights;
}

void main() {
  for (final panel in [120.0, 300.0, 700.0]) {
    test('of a panel of $panel goes up by 6 points and lies down', () {
      final heights = play(InkBrim(panel));
      expect(heights.first, 0);
      expect(heights, everyElement(inInclusiveRange(0, 6)));
      expect(heights, contains(6));
      expect(heights.last, 0);
      expect(heights.length / 120, inInclusiveRange(.8, 1));
    });
  }

  test('is the same at 60 and 120 frames a second', () {
    final slow = play(InkBrim(300), fps: 60), fast = play(InkBrim(300));
    for (var i = 0; i < slow.length - 2; i++) {
      expect(slow[i], moreOrLessEquals(fast[2 * i + 1], epsilon: .2));
    }
  });

  test('nothing pushes it once the panel goes back', () {
    final brim = InkBrim(300)..advance(const Duration(milliseconds: 50));
    brim.leave();
    expect(play(brim), everyElement(0));
  });

  test('is flat at the round corners', () {
    final brim = InkBrim(300);
    for (var i = 0; i < 25; i++) {
      brim.advance(const Duration(milliseconds: 10));
    }
    expect(brim.height, 6);
    final box = brim.draw(320).getBounds();
    expect((box.left, box.right, box.bottom), (26, 294, 1));
    expect(box.top, moreOrLessEquals(-6, epsilon: .01));
  });
}
