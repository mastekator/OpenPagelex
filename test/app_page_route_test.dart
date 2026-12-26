import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openpagelex/data/models.dart';
import 'package:openpagelex/data/store.dart';
import 'package:openpagelex/widgets/app_page_route.dart';
import 'package:openpagelex/widgets/dialogs.dart';

import 'helpers.dart';

void main() {
  late Store store;
  final opened = find.byKey(const ValueKey('opened'));

  void reduce(bool on) =>
      store.setSetting(Setting.reduceMotion, on ? '1' : null);

  Future<NavigatorState> start(WidgetTester t, {required bool reduced}) async {
    store = readyStore();
    reduce(reduced);
    await pumpApp(t, store: store, home: const SizedBox.expand());
    return t.state(find.byType(Navigator));
  }

  void open(NavigatorState navigator) => unawaited(
    navigator.push(
      AppPageRoute<void>(
        builder: (_) => const SizedBox.expand(key: ValueKey('opened')),
      ),
    ),
  );

  /// Lets a transition go on for a while and expects the screen to be on its way.
  Future<void> expectSliding(WidgetTester t) async {
    await t.pump();
    await t.pump(const Duration(milliseconds: 100));
    expect(t.getTopLeft(opened).dx, greaterThan(0));
    await t.pumpAndSettle();
  }

  testWidgets('slides as usual', (t) async {
    final navigator = await start(t, reduced: false);
    open(navigator);
    await expectSliding(t);
    navigator.pop();
    await expectSliding(t);
    expect(opened, findsNothing);
  });

  testWidgets('with reduced motion opens and closes in one frame', (t) async {
    final navigator = await start(t, reduced: true);
    open(navigator);
    await t.pump();
    expect(t.getTopLeft(opened), Offset.zero);
    navigator.pop();
    await t.pump();
    expect(opened, findsNothing);
  });

  testWidgets('closes as the setting says now, not when it opened', (t) async {
    final navigator = await start(t, reduced: false);
    open(navigator);
    await t.pumpAndSettle();
    reduce(true);
    await t.pump();
    navigator.pop();
    await t.pump();
    expect(opened, findsNothing);

    open(navigator);
    await t.pump();
    reduce(false);
    await t.pump();
    navigator.pop();
    await expectSliding(t);
    expect(opened, findsNothing);
  });

  testWidgets('with reduced motion the swipe back follows the finger', (
    t,
  ) async {
    final navigator = await start(t, reduced: true);
    open(navigator);
    await t.pump();
    for (final (distance, closes) in [(60.0, false), (250.0, true)]) {
      final finger = await t.startGesture(const Offset(5, 300));
      await finger.moveBy(const Offset(30, 0));
      await finger.moveBy(Offset(distance, 0));
      await t.pump();
      expect(t.getTopLeft(opened).dx, greaterThan(distance / 2));
      await t.pump(const Duration(seconds: 1));
      await finger.up();
      await t.pumpAndSettle();
      expect(opened, closes ? findsNothing : findsOneWidget);
      expect(navigator.userGestureInProgress, isFalse);
    }
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  group('where Flutter has no swipe back', () {
    late int asked;

    setUp(() => asked = 0);

    /// A screen from below, or one that asks before it closes.
    AppPageRoute<void> screen({
      bool asks = false,
      bool fromBelow = false,
      bool hasEdgeSwipe = true,
    }) => AppPageRoute<void>(
      fullscreenDialog: fromBelow,
      hasEdgeSwipe: hasEdgeSwipe,
      builder: (context) => PopScope(
        canPop: !asks,
        onPopInvokedWithResult: (didPop, _) {
          if (didPop) return;
          asked++;
          unawaited(
            showAppAlert<void>(
              context,
              title: 'Question',
              buttons: (_) => const [],
            ),
          );
        },
        child: const SizedBox.expand(key: ValueKey('opened')),
      ),
    );

    for (final fromBelow in [false, true]) {
      testWidgets('it asks once, from below: $fromBelow', (t) async {
        final navigator = await start(t, reduced: false);
        unawaited(navigator.push(screen(asks: true, fromBelow: fromBelow)));
        await t.pumpAndSettle();
        await swipeBack(t);
        expect(find.text('Question'), findsOneWidget);
        await swipeBack(t);
        expect(asked, 1);
        expect(opened, findsOneWidget);
      });
    }

    testWidgets('it needs half of the screen or a fast move', (t) async {
      final navigator = await start(t, reduced: false);
      for (final (share, isFast, closes) in [
        (0.4, false, false),
        (0.7, false, true),
        (0.3, true, true),
      ]) {
        unawaited(navigator.push(screen(fromBelow: true)));
        await t.pumpAndSettle();
        await swipeBack(t, share: share, isFast: isFast);
        expect(opened, closes ? findsNothing : findsOneWidget);
        if (!closes) {
          navigator.pop();
          await t.pumpAndSettle();
        }
      }
    });

    testWidgets('a finger that came back closes nothing', (t) async {
      final navigator = await start(t, reduced: false);
      unawaited(navigator.push(screen(fromBelow: true)));
      await t.pumpAndSettle();
      final finger = await t.startGesture(const Offset(5, 300));
      await finger.moveBy(const Offset(250, 0));
      await finger.moveBy(const Offset(-200, 0));
      await finger.up();
      await t.pumpAndSettle();
      expect(opened, findsOneWidget);
    });

    testWidgets('a question that came under the finger is the only one', (
      t,
    ) async {
      final navigator = await start(t, reduced: false);
      unawaited(navigator.push(screen(asks: true)));
      await t.pumpAndSettle();
      final finger = await t.startGesture(const Offset(5, 300));
      await finger.moveBy(const Offset(250, 0));
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      await finger.up();
      await t.pumpAndSettle();
      expect(asked, 1);
    });

    testWidgets('it is off while the screen moves', (t) async {
      final navigator = await start(t, reduced: false);
      unawaited(navigator.push(screen(fromBelow: true)));
      await t.pump();
      await t.pump(const Duration(milliseconds: 400));
      await swipeBack(t);
      expect(opened, findsOneWidget);
    });

    testWidgets('a screen can keep the edge for itself', (t) async {
      final navigator = await start(t, reduced: false);
      unawaited(navigator.push(screen(fromBelow: true, hasEdgeSwipe: false)));
      await t.pumpAndSettle();
      await swipeBack(t);
      expect(opened, findsOneWidget);
    });
  });

  testWidgets('an opening panel is in place once motion is reduced', (t) async {
    final navigator = await start(t, reduced: false);
    final panel = find.byKey(const ValueKey('panel'));
    unawaited(
      showAppSheet<void>(
        t.element(find.byType(SizedBox).last),
        title: 'Panel',
        builder: (_) => const SizedBox(key: ValueKey('panel'), height: 200),
      ),
    );
    await t.pump();
    await t.pump(const Duration(milliseconds: 50));
    expect(t.getBottomLeft(panel).dy, greaterThan(640));
    reduce(true);
    await t.pump();
    expect(t.getBottomLeft(panel).dy, 640);
    navigator.pop();
    await t.pumpAndSettle();
    expect(panel, findsNothing);
  });

  testWidgets('a tap above a panel closes it', (t) async {
    await start(t, reduced: false);
    final panel = find.byKey(const ValueKey('panel'));
    unawaited(
      showAppSheet<void>(
        t.element(find.byType(SizedBox).last),
        title: 'Panel',
        builder: (_) => const SizedBox(key: ValueKey('panel'), height: 200),
      ),
    );
    await t.pumpAndSettle();
    await t.tapAt(const Offset(160, 100));
    await t.pumpAndSettle();
    expect(panel, findsNothing);
  });
}
