import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openpagelex/theme/theme.dart';
import 'package:openpagelex/widgets/app_page.dart';

import 'helpers.dart';

Finder heading(String text) =>
    find.descendant(of: find.byType(ListView), matching: find.text(text));

void main() {
  for (final brightness in Brightness.values) {
    for (final scale in [1.0, 1.5, 3.0]) {
      testWidgets('three tabs, ${brightness.name}, text x$scale', (t) async {
        await pumpApp(t, textScale: scale, brightness: brightness);
        expect(heading('Today'), findsOneWidget);

        await t.tap(find.text('Lessons').last);
        await t.pumpAndSettle();
        expect(heading('Lessons'), findsOneWidget);
        expect(heading('Today'), findsNothing);

        await t.tap(find.text('Settings').last);
        await t.pumpAndSettle();
        expect(heading('Settings'), findsOneWidget);
      });
    }

    testWidgets('status bar icons are visible, ${brightness.name}', (t) async {
      await pumpApp(t, brightness: brightness);
      final style = SystemChrome.latestStyle!;
      final icons = brightness == Brightness.dark
          ? Brightness.light
          : Brightness.dark;
      expect(style.statusBarIconBrightness, icons);
      expect(style.systemNavigationBarIconBrightness, icons);
    });
  }

  testWidgets('Russian interface', (t) async {
    t.platformDispatcher.localesTestValue = const [Locale('ru')];
    await pumpApp(t);
    expect(heading('Сегодня'), findsOneWidget);
    expect(find.text('Параграфы'), findsOneWidget);
    expect(find.text('Настройки'), findsOneWidget);
  });

  testWidgets('menu clears the system bar and reads as buttons', (t) async {
    final semantics = t.ensureSemantics();
    await pumpApp(t);
    expect(t.getBottomLeft(find.text('Today').last).dy, lessThan(640 - 30));
    expect(
      t.getSemantics(find.text('Today').last),
      isSemantics(
        label: 'Today',
        isButton: true,
        isSelected: true,
        hasTapAction: true,
      ),
    );
    await expectLater(t, meetsGuideline(iOSTapTargetGuideline));
    semantics.dispose();
  });

  group('system back', () {
    Future<void> open(WidgetTester t, String title) async {
      final context = t.element(find.byType(ListView));
      Navigator.of(context).push(
        CupertinoPageRoute<void>(
          builder: (_) => AppPage(title: title, children: const []),
        ),
      );
      await t.pumpAndSettle();
    }

    testWidgets('closes the screen first, then leaves the app', (t) async {
      final exits = <MethodCall>[];
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'SystemNavigator.pop') exits.add(call);
          return null;
        },
      );
      await pumpApp(t);
      await open(t, 'Opened');
      expect(heading('Opened'), findsOneWidget);
      expect(find.text('Settings'), findsOneWidget, reason: 'menu stays');

      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(heading('Opened'), findsNothing);
      expect(exits, isEmpty);

      await t.binding.handlePopRoute();
      expect(exits, hasLength(1));
    });

    testWidgets('does not touch a screen on a hidden tab', (t) async {
      var exits = 0;
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'SystemNavigator.pop') exits++;
          return null;
        },
      );
      await pumpApp(t);
      await open(t, 'Opened');
      await t.tap(find.text('Settings'));
      await t.pumpAndSettle();

      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(exits, 1);

      await t.tap(find.text('Today').last);
      await t.pumpAndSettle();
      expect(heading('Opened'), findsOneWidget);
    });
  });

  test('dark and light tables differ where the design says so', () {
    expect(lightColors.edge.a, 0);
    expect(darkColors.edge.a, 1);
  });
}
