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
}
