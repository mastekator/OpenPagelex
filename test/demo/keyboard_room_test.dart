import 'package:flutter/cupertino.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openpagelex/demo/keyboard_room.dart';

void main() {
  testWidgets('the keyboard takes its room and does not cover the field', (
    tester,
  ) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(390, 700);
    addTearDown(tester.view.reset);
    var seenHeight = 700.0;
    await tester.pumpWidget(
      KeyboardRoom(
        seenHeight: () => seenHeight,
        child: CupertinoApp(
          home: CupertinoPageScaffold(
            child: ListView(
              children: const [
                SizedBox(height: 550),
                CupertinoTextField(),
                SizedBox(height: 550),
              ],
            ),
          ),
        ),
      ),
    );
    final field = find.byType(EditableText);
    await tester.tap(find.byType(CupertinoTextField));
    await tester.pumpAndSettle();
    expect(tester.getRect(field).top, greaterThan(500));

    seenHeight = 300;
    tester.binding.handleMetricsChanged();
    await tester.pumpAndSettle();
    expect(tester.getRect(find.byType(ListView)).bottom, 300);
    expect(tester.getRect(field).bottom, lessThanOrEqualTo(280));

    seenHeight = 700;
    tester.binding.handleMetricsChanged();
    await tester.pumpAndSettle();
    expect(tester.getRect(find.byType(ListView)).bottom, 700);
  });

  testWidgets('the corners of the drawn phone are as those of a real one', (
    tester,
  ) async {
    const corners = EdgeInsets.only(top: 20, bottom: 12);
    late MediaQueryData media;
    await tester.pumpWidget(
      KeyboardRoom(
        seenHeight: () => 600,
        corners: corners,
        child: Builder(
          builder: (context) {
            media = MediaQuery.of(context);
            return const SizedBox();
          },
        ),
      ),
    );
    expect((media.padding, media.viewPadding), (corners, corners));
  });

  // Or a word of a dialogue is silent, and the page does not follow the voice.
  testWidgets('the labels of the demo are not a screen reader', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(accessibleNavigation: true);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    late bool hasReader;
    await tester.pumpWidget(
      KeyboardRoom(
        seenHeight: () => 600,
        child: CupertinoApp(
          home: Builder(
            builder: (context) {
              hasReader = MediaQuery.accessibleNavigationOf(context);
              return const SizedBox();
            },
          ),
        ),
      ),
    );
    expect(hasReader, isFalse);
  });
}
