import 'dart:math';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openpagelex/ink/ink_level.dart';
import 'package:openpagelex/study/word_level.dart';
import 'package:openpagelex/theme/theme.dart';

import '../helpers.dart';

const _frame = Duration(microseconds: 8333);
const _ink = Color(0xFF0000FF), _line = Color(0xFF00FF00);

/// What is drawn: the outline of the ink, the opacity of the dashed line and of both faces.
class _Canvas extends Fake implements Canvas {
  _Canvas(Level level) {
    level.paint(this, ink: _ink, line: _line);
  }

  Rect ink = Rect.zero;
  double dashes = 0, eyes = 0, laugh = 0;

  @override
  void drawPath(Path path, Paint paint) {
    final color = paint.color;
    if (color == _ink) {
      ink = path.getBounds();
    } else if (color.withValues(alpha: 1) == _line) {
      expect(paint.style, PaintingStyle.stroke);
      dashes = color.a;
    } else if (paint.style == PaintingStyle.fill) {
      expect(color.withValues(alpha: 1), isSameColorAs(FaceColors.ink));
      laugh = color.a;
    }
  }

  @override
  void drawCircle(Offset center, double radius, Paint paint) {
    if (paint.color.withValues(alpha: 1) == FaceColors.shine) {
      eyes = paint.color.a;
    }
  }

  List<double> get all => [ink.width, ink.height, dashes, eyes, laugh];
}

void main() {
  test('every level has its own shape and face', () {
    final seen = [for (final level in WordLevel.values) _Canvas(Level(level))];
    expect(
      [for (final s in seen) (s.dashes, s.eyes, s.laugh)],
      [(1, 0, 0), (0, 0, 0), (0, 1, 0), (0, 0, 1)],
    );
    final [fresh, started, growing, learned] = [for (final s in seen) s.ink];
    expect(fresh, Rect.zero);
    // A drop is higher than wide, a blot is round, and the rays make it larger.
    expect(started.height / started.width, greaterThan(1.2));
    expect(growing.height / growing.width, closeTo(1, .15));
    expect(learned.width, greaterThan(growing.width + 3));
  });

  test('any level flows into any other without a jump', () {
    for (final from in WordLevel.values) {
      for (final to in WordLevel.values) {
        final level = Level(from);
        var before = _Canvas(level).all, highest = 0.0;
        level.go(to, isCalm: false);
        expect(_Canvas(level).all, before);
        while (level.busy) {
          level.advance(_frame);
          final now = _Canvas(level).all;
          for (var i = 0; i < now.length; i++) {
            // The new ink grows from nothing as a root, so its first frames are quicker.
            final most = i < 2 ? (before[i] < 8 ? 6 : 2.5) : .3;
            expect((now[i] - before[i]).abs(), lessThan(most));
          }
          before = now;
          highest = max(highest, level.at);
        }
        expect(level.at, to.index);
        expect(before, _Canvas(Level(to)).all);
        // It bounces only when it grows, and never leaves its box.
        if (to == WordLevel.learned && from != to) {
          expect(highest, inInclusiveRange(3.1, 3.25));
        } else if (from.index > to.index) {
          expect(highest, lessThanOrEqualTo(from.index));
        }
      }
    }
  });

  test('a calm level does not go past its place', () {
    final level = Level(WordLevel.fresh)..go(WordLevel.started, isCalm: true);
    while (level.busy) {
      level.advance(_frame);
      expect(level.at, lessThanOrEqualTo(1.001));
    }
    expect(level.at, 1);
  });

  test('a new level in the middle of the way goes on from there', () {
    final level = Level(WordLevel.started)
      ..go(WordLevel.learned, isCalm: false);
    for (var i = 0; i < 12; i++) {
      level.advance(_frame);
    }
    final middle = level.at;
    expect(middle, inExclusiveRange(1.2, 2.8));
    level.go(WordLevel.started, isCalm: false);
    expect(level.at, middle);
    level.advance(_frame);
    // The speed stays too: it still goes up for a moment.
    expect(level.at, inExclusiveRange(middle, middle + .15));
    while (level.busy) {
      level.advance(_frame);
    }
    expect(level.at, 1);
  });

  group('the widget', () {
    late ValueNotifier<WordLevel> level;
    final mark = find.descendant(
      of: find.byType(LevelMark),
      matching: find.byType(CustomPaint),
    );

    Future<void> show(
      WidgetTester t, {
      double size = Sizes.level,
      double textScale = 1,
      Brightness brightness = Brightness.light,
      Color? line,
    }) async {
      level = ValueNotifier(WordLevel.fresh);
      addTearDown(level.dispose);
      await pumpApp(
        t,
        textScale: textScale,
        brightness: brightness,
        home: Center(
          child: ValueListenableBuilder(
            valueListenable: level,
            builder: (context, value, _) =>
                LevelMark(value, size: size, line: line),
          ),
        ),
      );
    }

    testWidgets('grows with the text up to one and a half times', (t) async {
      for (final size in [Sizes.levelSmall, Sizes.level, Sizes.levelLarge]) {
        for (final (scale, grow) in [
          (.8, 1),
          (1.0, 1),
          (1.3, 1.3),
          (3.0, 1.5),
        ]) {
          await show(t, size: size, textScale: scale);
          final side = t.getSize(mark);
          expect(side.width, closeTo(size * grow, .001));
          expect(side.height, side.width);
        }
      }
    });

    testWidgets('has the colors of the theme or its own line', (t) async {
      for (final brightness in Brightness.values) {
        await show(t, brightness: brightness);
        final c = AppTheme.of(t.element(mark));
        expect(mark, paints..path(color: c.line, style: PaintingStyle.stroke));
        reduceMotion(t, true);
        for (final next in WordLevel.values.skip(1)) {
          level.value = next;
          await t.pump();
          expect(mark, paints..path(color: c.spark));
        }
        await show(t, brightness: brightness, line: c.ink2);
        expect(mark, paints..path(color: c.ink2));
      }
    });

    testWidgets('moves only on the way, is still with reduced motion', (
      t,
    ) async {
      await show(t);
      expect(t.binding.hasScheduledFrame, isFalse);
      final c = AppTheme.of(t.element(mark));
      level.value = WordLevel.started;
      await t.pump();
      await t.pump(const Duration(milliseconds: 50));
      // The dashes and the ink are seen together.
      expect(
        mark,
        paints
          ..path()
          ..path(color: c.spark),
      );
      expect(t.binding.hasScheduledFrame, isTrue);
      await t.pumpAndSettle();
      expect(mark, paints..path(color: c.spark));

      // In the middle of the way too.
      level.value = WordLevel.growing;
      await t.pump();
      await t.pump(const Duration(milliseconds: 50));
      reduceMotion(t, true);
      // The frame of the last tick is already asked for.
      await t.pump();
      await t.pump();
      expect(t.binding.hasScheduledFrame, isFalse);
      expect(
        mark,
        paints
          ..path(color: c.spark)
          ..circle(color: FaceColors.shine),
      );
      level.value = WordLevel.fresh;
      await t.pump();
      expect(t.binding.hasScheduledFrame, isFalse);
      expect(mark, paints..path(color: c.line));
    });

    testWidgets('screen readers do not see it', (t) async {
      final semantics = t.ensureSemantics();
      await show(t);
      expect(
        find.semantics.byPredicate((node) => node.label != ''),
        findsNothing,
      );
      semantics.dispose();
    });
  });
}
