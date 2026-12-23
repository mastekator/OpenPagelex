import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openpagelex/app.dart';
import 'package:openpagelex/app_scope.dart';

/// 80 characters with spaces and 40 characters without them.
final longPhrase = 'made up words ' * 5 + 'and an end';
final longWord = 'abcdefghij' * 4;

/// Shows [home] (or the real app) on a narrow phone with system bars.
Future<void> pumpApp(
  WidgetTester tester, {
  Widget? home,
  double width = 320,
  double textScale = 1,
  Brightness brightness = Brightness.light,
}) async {
  tester.view
    ..devicePixelRatio = 1
    ..physicalSize = Size(width, 640)
    ..padding = const FakeViewPadding(top: 40, bottom: 30)
    ..viewPadding = const FakeViewPadding(top: 40, bottom: 30);
  tester.platformDispatcher
    ..textScaleFactorTestValue = textScale
    ..platformBrightnessTestValue = brightness;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
  await tester.pumpWidget(
    AppScope(
      child: home == null ? const OpenPagelexApp() : OpenPagelexApp(home: home),
    ),
  );
  await tester.pumpAndSettle();
}
