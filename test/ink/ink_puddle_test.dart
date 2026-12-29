import 'dart:math';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openpagelex/ink/ink_painter.dart';
import 'package:openpagelex/ink/ink_puddle.dart';
import 'package:openpagelex/theme/theme.dart';

const _width = 300.0;

InkPuddle _puddle(List<Rect> lines, {bool isRightToLeft = false}) =>
    InkPuddle(lines, _width, isRightToLeft: isRightToLeft);

/// Lines of the given widths.
List<Rect> _lines(List<double> widths) => [
  for (final (i, width) in widths.indexed) Rect.fromLTWH(0, i * 24, width, 24),
];

void main() {
  test('it covers the middle of every line, at rest and shaken', () {
    for (final widths in [
      [8.0],
      [120.0],
      [_width],
      [_width, 40.0],
      [280.0, 290.0, 150.0, 200.0],
    ]) {
      final lines = _lines(widths), puddle = _puddle(lines);
      for (var shake = 0.0; shake <= 1; shake += .05) {
        final ink = inkRing(puddle.outline(shake));
        for (final line in lines) {
          for (var x = line.left + 14; x < line.right - 14; x += 5) {
            expect(ink.contains(Offset(x, line.center.dy)), isTrue);
          }
        }
        // The card has 16 around the text.
        if (shake == 0) {
          expect(ink.getBounds().left, greaterThan(-13));
          expect(ink.getBounds().right, lessThan(_width + 13));
        }
      }
    }
  });

  test('a touch shakes it a little, and it comes back to the same shape', () {
    final puddle = _puddle(_lines([200, 100])), rest = puddle.outline();
    double far(double shake) => [
      for (final (i, at) in puddle.outline(shake).indexed)
        (at - rest[i]).distance,
    ].reduce(max);
    expect(far(0), 0);
    expect(far(1), 0);
    expect(far(.15), inInclusiveRange(5, 30));
    expect(far(.95), lessThan(2));
  });

  test('a few letters have a puddle too, not wider than the card', () {
    expect(_puddle(_lines([8])).box.width, closeTo(90, .1));
    expect(_puddle(_lines([_width])).box.right, _width - 2);
  });

  test('right to left it is the same picture turned over', () {
    final lines = _lines([250, 120]);
    final turned = [
      for (final line in lines)
        Rect.fromLTRB(
          _width - line.right,
          line.top,
          _width - line.left,
          line.bottom,
        ),
    ];
    expect(
      _puddle(turned, isRightToLeft: true).outline(),
      _puddle(lines).outline(),
    );
  });

  group('the drops', () {
    test('from 2 to 6, each goes in its turn, all are there in 0.7 s', () {
      for (final (width, count) in [
        (8.0, 2),
        (150.0, 3),
        (210.0, 4),
        (240.0, 5),
        (_width, 6),
      ]) {
        final lumps = _puddle(_lines([width])).lumps;
        expect(lumps, hasLength(count), reason: '$width');
        final starts = [for (final lump in lumps) lump.start]..sort();
        for (final (i, start) in starts.indexed) {
          expect(start, closeTo(i * .04, 1e-9));
        }
        expect(lumps.map((lump) => lump.end).reduce(max), lessThan(.701));
      }
    });

    test('they start as the puddle and come to the goal', () {
      final puddle = _puddle(_lines([_width, 200]));
      const goal = Offset(250, 400);
      final rest = inkRing(puddle.outline()).getBounds();
      final parts = [
        for (final lump in puddle.lumps)
          inkRing(lump.outline(lump.start, goal)).getBounds(),
      ];
      final all = parts.reduce((a, b) => a.expandToInclude(b));
      expect((all.topLeft - rest.topLeft).distance, lessThan(4));
      expect((all.bottomRight - rest.bottomRight).distance, lessThan(4));
      for (final lump in puddle.lumps) {
        final drop = inkRing(lump.outline(lump.end, goal)).getBounds();
        expect((drop.center - goal).distance, lessThan(3));
        expect(drop.longestSide, lessThan(2 * lump.r));
      }
    });
  });

  test('the colors differ from the ink of a missing word', () {
    for (final c in [lightColors, darkColors]) {
      expect(c.spill, isNot(c.spark));
    }
  });
}
