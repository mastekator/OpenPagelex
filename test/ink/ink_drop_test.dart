import 'dart:math';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:openpagelex/ink/ink_drop.dart';

const _frame = Duration(microseconds: 8333);

/// Tabs of 150 × 44 pt side by side.
Drop _drop(int place) => Drop(place)..fit(_tab(0), _tab(1));
Rect _tab(int place) => Rect.fromLTWH(place * 150, 0, 150, 44);

/// The drawn outline, and whether it is the shape of a drop at rest.
(Path, bool) _drawn(Drop drop) {
  final canvas = _Canvas();
  drop.paint(canvas, const Color(0xFF000000), 22);
  return (canvas.path, canvas.isRound);
}

class _Canvas extends Fake implements Canvas {
  late Path path;
  bool isRound = false;

  @override
  void drawPath(Path path, Paint paint) => this.path = path;

  @override
  void drawRRect(RRect rrect, Paint paint) {
    path = Path()..addRRect(rrect);
    isRound = true;
  }
}

/// How high the outline is at [x].
double _height(Path path, double x) {
  var points = 0;
  for (var y = -10.0; y < 54; y += .1) {
    if (path.contains(Offset(x, y))) points++;
  }
  return points * .1;
}

void main() {
  test('the front edge runs ahead, then the drop has its old shape', () {
    for (final (from, to) in [(0, 1), (1, 0)]) {
      final drop = _drop(from)..go(to);
      var longest = 0.0, thinnest = 1.0, frames = 0;
      while (drop.busy) {
        drop.advance(_frame);
        frames++;
        final Rect(:left, :right, :width) = drop.rect;
        longest = max(longest, width);
        final (path, _) = _drawn(drop);
        final atLeft = _height(path, left + width * .2);
        final atRight = _height(path, right - width * .2);
        thinnest = min(thinnest, to == 1 ? atLeft / atRight : atRight / atLeft);
      }
      // The tail is thinner than the front.
      expect(thinnest, inExclusiveRange(.5, .95));
      expect(longest, inExclusiveRange(180, 300));
      expect(frames / 120, inExclusiveRange(.3, .9));
      expect(drop.rect, _tab(to));
      final (path, isRound) = _drawn(drop);
      expect(isRound, isTrue);
      expect(path.getBounds(), _tab(to));
    }
  });

  test('goes through the place between', () {
    final drop = _drop(0)..go(2);
    final covered = <String>{};
    while (drop.busy) {
      drop.advance(_frame);
      covered.add(
        [for (var i = 0; i < 3; i++) drop.covers(i) ? i : '-'].join(),
      );
    }
    expect(covered.first, '0--');
    expect(covered.last, '--2');
    expect(covered.any((places) => places[1] == '1'), isTrue);
    expect(drop.rect, _tab(2));
  });

  test('turns back from where it is, without a jump of its shape', () {
    // At every moment of the way there.
    for (var moment = 1; moment < 60; moment++) {
      final drop = _drop(0)..go(1);
      for (var i = 0; i < moment; i++) {
        drop.advance(_frame);
      }
      List<double> look() {
        final Rect(:left, :right, :width) = drop.rect;
        final (path, _) = _drawn(drop);
        return [
          left,
          right,
          for (final at in [.15, .5, .85]) _height(path, left + width * at),
        ];
      }

      final before = look();
      drop.go(0);
      expect(look(), before, reason: 'at $moment');
      var last = before;
      for (var i = 0; i < 20; i++) {
        drop.advance(_frame);
        final now = look();
        for (var k = 2; k < 5; k++) {
          expect(now[k], closeTo(last[k], 4), reason: 'at $moment + $i');
        }
        last = now;
      }
      while (drop.busy) {
        drop.advance(_frame);
      }
      expect(drop.rect, _tab(0));
    }
  });

  test('there and back between two frames is no movement', () {
    final drop = _drop(0)
      ..go(1)
      ..go(0);
    expect(drop.busy, isFalse);
    expect(_drawn(drop).$2, isTrue);
  });

  test('comes to rest without a jump in a wide row too', () {
    Rect place(int i) => Rect.fromLTWH(i * 500, 0, 49, 29);
    final drop = Drop(0)
      ..fit(place(0), place(1))
      ..go(1);
    var last = drop.rect;
    while (drop.busy) {
      last = drop.rect;
      drop.advance(_frame);
    }
    expect((last.left - drop.rect.left).abs(), lessThan(.2));
    expect((last.right - drop.rect.right).abs(), lessThan(.2));
  });

  test('keeps its place when the row changes on the way', () {
    final drop = _drop(0)..go(1);
    for (var i = 0; i < 15; i++) {
      drop.advance(_frame);
    }
    final share = drop.share;
    expect(share, inExclusiveRange(.1, 1));
    const narrow = Rect.fromLTWH(0, 0, 90, 60);
    drop.fit(narrow, narrow.translate(90, 0));
    expect(drop.share, closeTo(share, 1e-9));
    while (drop.busy) {
      drop.advance(_frame);
    }
    expect(drop.rect, narrow.translate(90, 0));
  });
}
