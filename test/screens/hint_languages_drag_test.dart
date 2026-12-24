import 'dart:ui' show GestureSettings;

import 'package:flutter/widgets.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openpagelex/widgets/app_icon.dart';
import 'package:openpagelex/widgets/language_list.dart';
import 'package:openpagelex/widgets/row_group.dart';

import '../helpers.dart';

/// Hint languages are dragged inside a page that scrolls.
void main() {
  const hints = ['yy', 'zz-Aaaa', 'word'];

  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  Future<void> openFirstRun(WidgetTester t) async {
    t.platformDispatcher.localeTestValue = const Locale('yy');
    await pumpApp(t, store: newStore());
    await tapOn(t, findLanguage('xx'));
    await tapOn(t, find.text('Next'));
    for (final code in hints.skip(1)) {
      await tapOn(t, find.text('Add a language'));
      await tapOn(t, findLanguage(code));
    }
  }

  Future<void> openSettings(WidgetTester t) async {
    await pumpApp(t, store: readyStore(hints: hints));
    await tapOn(t, find.text('Settings').last);
    await tapOn(t, find.widgetWithText(AppRow, 'Translations'));
  }

  final list = find.byType(HintLanguageRows).hitTestable();
  List<String> codes(WidgetTester t) => t.widget<HintLanguageRows>(list).codes;

  /// An icon of the row that has a neighbor above.
  Finder icon(String name) => find.descendant(
    of: find.descendant(
      of: list,
      matching: find.byKey(const ValueKey('zz-Aaaa')),
    ),
    matching: find.byWidgetPredicate((w) => w is AppIcon && w.name == name),
  );

  /// The middle of the page, so that it can scroll both ways.
  Future<ScrollPosition> center(WidgetTester t) async {
    final page = Scrollable.of(t.element(list)).position;
    expect(page.maxScrollExtent, greaterThan(40));
    page.jumpTo(page.maxScrollExtent / 2);
    await t.pumpAndSettle();
    return page;
  }

  /// Drags like a phone with a 3x screen: every event is in whole pixels.
  /// The rounding of [TestGesture.moveBy] is different and hides the bug.
  Future<TestGesture> drag(
    WidgetTester t,
    Offset from,
    double distance, {
    required double step,
  }) async {
    int pixels(double y) => (y * 3).round();
    Offset point(int y) => Offset(from.dx, y / 3);
    var y = pixels(from.dy);
    final pointer = t.nextPointer;
    final gesture = await t.startGesture(point(y), pointer: pointer);
    for (var i = 1; i <= distance.abs() / step; i++) {
      final next = pixels(from.dy + i * step * distance.sign);
      await gesture.updateWithCustomEvent(
        PointerMoveEvent(
          pointer: pointer,
          position: point(next),
          delta: Offset(0, (next - y) / 3),
        ),
      );
      y = next;
      await t.pump(const Duration(milliseconds: 16));
    }
    return gesture;
  }

  for (final (screen, open) in [
    ('first run', openFirstRun),
    ('settings', openSettings),
  ]) {
    group(screen, () {
      // An iPhone reports no threshold, so Flutter takes 18.
      for (final (slop, reported) in [(18.0, false), (8.0, true)]) {
        // Ten small steps reach the threshold of the page exactly;
        // one big step passes both thresholds at once.
        for (final step in [slop / 10, 50.0]) {
          testWidgets('the handle moves the row, not the page, '
              'threshold $slop, step $step', (t) async {
            await open(t);
            if (reported) {
              t.view.gestureSettings = GestureSettings(physicalTouchSlop: slop);
            }
            final page = await center(t);
            final top = page.pixels;
            // Whether the page is first depends on rounding, so on the start.
            for (var start = -5; start <= 5; start++) {
              for (final (distance, order) in [
                (-100.0, ['zz-Aaaa', 'yy', 'word']),
                (100.0, hints),
              ]) {
                final gesture = await drag(
                  t,
                  t.getCenter(icon('drag')) + Offset(0, start.toDouble()),
                  distance,
                  step: step,
                );
                expect(find.byType(LiftedRow), findsOneWidget);
                expect(page.pixels, top);
                await gesture.up();
                await t.pumpAndSettle();
                expect(codes(t), order);
                expect(page.pixels, top);
              }
            }
          });
        }
      }

      testWidgets('a tap on the handle changes nothing', (t) async {
        await open(t);
        final page = await center(t);
        final top = page.pixels;
        await t.tap(icon('drag'));
        await t.pumpAndSettle();
        expect(find.byType(LiftedRow), findsNothing);
        expect(codes(t), hints);
        expect(page.pixels, top);
      });

      testWidgets('a drag from the button next to the handle scrolls', (
        t,
      ) async {
        await open(t);
        final page = await center(t);
        final top = page.pixels;
        final gesture = await drag(t, t.getCenter(icon('bin')), -100, step: 5);
        expect(find.byType(LiftedRow), findsNothing);
        expect(page.pixels, greaterThan(top));
        await gesture.up();
        await t.pumpAndSettle();
        expect(codes(t), hints);
      });
    });
  }
}
