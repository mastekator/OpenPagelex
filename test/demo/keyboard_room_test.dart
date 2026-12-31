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
}
