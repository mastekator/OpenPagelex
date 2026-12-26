import 'package:flutter/cupertino.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openpagelex/theme/theme.dart';
import 'package:openpagelex/widgets/ink_bars.dart';

import 'helpers.dart';

const frame = Duration(milliseconds: 16);

void main() {
  Future<void> frames(WidgetTester t, int count) async {
    for (var i = 0; i < count; i++) {
      await t.pump(frame);
    }
  }

  /// The tube and the ink in it as they are drawn, and the colors.
  List<(Rect, Color)> drawn(WidgetTester t, Type bar) {
    final all = <(Rect, Color)>[];
    final paint = find.descendant(
      of: find.byType(bar),
      matching: find.byType(CustomPaint),
    );
    expect(
      t.renderObject(paint),
      paints..everything((method, arguments) {
        if (method == #drawPath) {
          all.add((
            (arguments[0] as Path).getBounds(),
            (arguments[1] as Paint).color,
          ));
        }
        return true;
      }),
    );
    return all;
  }

  group('a bar that fills', () {
    late ValueNotifier<(int, int)> parts;

    Future<void> show(WidgetTester t, int done, int of) async {
      parts = ValueNotifier((done, of));
      addTearDown(parts.dispose);
      await pumpApp(
        t,
        home: Center(
          child: ValueListenableBuilder(
            valueListenable: parts,
            builder: (context, value, _) => FillBar(
              done: value.$1,
              of: value.$2,
              track: AppTheme.of(context).track,
            ),
          ),
        ),
      );
    }

    double length(WidgetTester t) => drawn(t, FillBar)[1].$1.right;
    bool isSwollen(WidgetTester t) => drawn(t, FillBar)[0].$1.top < -1;

    testWidgets('one more part: a portion, then rest without frames', (
      t,
    ) async {
      await show(t, 5, 24);
      expect(t.binding.hasScheduledFrame, isFalse);
      final before = length(t);
      parts.value = (6, 24);
      await frames(t, 8);
      expect(isSwollen(t), isTrue);
      expect(length(t), before);
      await frames(t, 300);
      expect(t.binding.hasScheduledFrame, isFalse);
      expect(isSwollen(t), isFalse);
      expect(length(t), closeTo(before + (320 - 12) / 24, .01));
    });

    testWidgets('fewer parts in all: no portion', (t) async {
      await show(t, 5, 24);
      parts.value = (5, 10);
      for (var i = 0; i < 300; i++) {
        await t.pump(frame);
        expect(isSwollen(t), isFalse);
      }
      expect(length(t), closeTo(12 + (320 - 12) / 2, .01));
      expect(t.binding.hasScheduledFrame, isFalse);
    });

    testWidgets('reduced motion: at once, also on the way', (t) async {
      await show(t, 0, 2);
      parts.value = (1, 2);
      await frames(t, 10);
      reduceMotion(t, true);
      await t.pump();
      expect(length(t), closeTo(12 + (320 - 12) / 2, .01));
      expect(isSwollen(t), isFalse);
      await t.pump();
      expect(t.binding.hasScheduledFrame, isFalse);
      parts.value = (2, 2);
      await t.pump();
      expect(length(t), closeTo(320, .01));
      expect(t.binding.hasScheduledFrame, isFalse);
    });
  });

  group('the waiting bar', () {
    /// It never rests, so it comes when the app is ready.
    Future<void> show(WidgetTester t) async {
      final bar = ValueNotifier<Widget>(const SizedBox());
      addTearDown(bar.dispose);
      await pumpApp(
        t,
        home: Center(
          child: ValueListenableBuilder(
            valueListenable: bar,
            builder: (_, bar, _) => bar,
          ),
        ),
      );
      bar.value = const WaitBar();
      await t.pump();
    }

    /// How high the ink stands on the left and in the middle is seen in its shape.
    Path ink(WidgetTester t) {
      late Path path;
      expect(
        t.renderObject(
          find.descendant(
            of: find.byType(WaitBar),
            matching: find.byType(CustomPaint),
          ),
        ),
        paints..something((method, arguments) {
          if (method != #drawPath) return false;
          path = arguments[0] as Path;
          return true;
        }),
      );
      return path;
    }

    testWidgets('moves while it is seen', (t) async {
      reduceMotion(t, false);
      await show(t);
      await frames(t, 120);
      expect(t.binding.hasScheduledFrame, isTrue);
      expect(t.getSize(find.byType(WaitBar)).height, 20);

      final navigator = Navigator.of(t.element(find.byType(WaitBar)));
      navigator
          .push(CupertinoPageRoute<void>(builder: (_) => const SizedBox()))
          .ignore();
      await frames(t, 60);
      expect(t.binding.hasScheduledFrame, isFalse, reason: 'another screen');
      navigator.pop();
      await frames(t, 60);
      expect(t.binding.hasScheduledFrame, isTrue);

      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
      ]) {
        t.binding.handleAppLifecycleStateChanged(state);
      }
      await t.pump(frame);
      expect(t.binding.hasScheduledFrame, isFalse, reason: 'the background');
      for (final state in [
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        t.binding.handleAppLifecycleStateChanged(state);
      }
      await t.pump(frame);
      expect(t.binding.hasScheduledFrame, isTrue);
    });

    testWidgets('reduced motion on the way: a lump that gets dimmer', (
      t,
    ) async {
      reduceMotion(t, false);
      await show(t);
      await frames(t, 100);
      reduceMotion(t, true);
      await t.pump();
      const y = 6.0;
      void expectLump() {
        expect(ink(t).contains(const Offset(160, y)), isTrue);
        expect(ink(t).contains(const Offset(20, y)), isFalse);
        expect(ink(t).contains(const Offset(300, y)), isFalse);
      }

      expectLump();
      final alphas = <double>[];
      for (var i = 0; i < 110; i++) {
        await t.pump(frame);
        alphas.add(drawn(t, WaitBar).single.$2.a);
      }
      expectLump();
      alphas.sort();
      expect(alphas.first, closeTo(.62, .01));
      expect(alphas.last, closeTo(1, .01));

      reduceMotion(t, false);
      await frames(t, 100);
      expect(drawn(t, WaitBar).single.$2.a, 1);
    });
  });
}
