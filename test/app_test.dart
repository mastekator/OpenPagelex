import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openpagelex/data/models.dart';
import 'package:openpagelex/screens/lesson.dart';
import 'package:openpagelex/screens/lessons.dart';
import 'package:openpagelex/screens/settings.dart';
import 'package:openpagelex/screens/today.dart';
import 'package:openpagelex/theme/theme.dart';
import 'package:openpagelex/widgets/app_button.dart';
import 'package:openpagelex/widgets/app_page.dart';
import 'package:openpagelex/widgets/tab_shell.dart';

import 'helpers.dart';

Finder heading(String text) =>
    find.descendant(of: findPage, matching: find.text(text));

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

  testWidgets('an answer in a review does not build what is under it', (
    t,
  ) async {
    final store = readyStore()
      ..createLesson('Lesson 1', [
        for (var i = 0; i < 4; i++)
          ItemInput('w$i', translations: {'yy': 'to w$i'}),
      ]);
    Finder page(Type screen) => find.descendant(
      of: find.byType(screen, skipOffstage: false),
      matching: find.byType(AppPage, skipOffstage: false),
      skipOffstage: false,
    );
    // A screen that is built again has a new page.
    List<Widget> built() => [
      for (final finder in [
        find.byType(CupertinoApp),
        find.byType(TabShell, skipOffstage: false),
        page(TodayScreen),
        page(LessonsScreen),
        page(LessonScreen),
        page(SettingsScreen),
      ])
        t.widget(finder),
    ];
    Finder review(int count) => find.widgetWithText(AppButton, 'Review $count');
    int left() => store.today(canSpeak: true).cards.length;

    await pumpApp(t, store: store, height: 1400);
    await t.tap(find.text('Lessons').last);
    await t.pumpAndSettle();
    await t.tap(find.text('Lesson 1'));
    await t.pumpAndSettle();
    final before = left();
    await t.tap(review(before));
    await t.pumpAndSettle();
    final pages = built();
    await t.tap(find.widgetWithText(AppButton, 'I don’t know'));
    await t.pumpAndSettle();
    for (final card in store.today(canSpeak: true).cards.take(5)) {
      store.answer(card, correct: true, canSpeak: true);
      await t.pump();
    }
    final now = built();
    for (final (i, page) in pages.indexed) {
      expect(now[i], same(page));
    }

    // Everything is fresh as soon as it is seen again.
    expect(left(), lessThan(before));
    t.state<NavigatorState>(find.byType(Navigator).first).pop();
    await t.pump();
    expect(review(left()), findsOneWidget);
    await t.pumpAndSettle();
    await t.tap(find.text('Today').last);
    await t.pump();
    expect(find.text('${left()}'), findsOneWidget);
    await t.pumpAndSettle();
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

  testWidgets('the menu is read after the page', (t) async {
    final semantics = t.ensureSemantics();
    await pumpApp(t);
    final order = readingOrder(t);
    expect(order.first, 'Today');
    expect(order.length, greaterThan(4));
    expect(order.sublist(order.length - 3), ['Today', 'Lessons', 'Settings']);
    semantics.dispose();
  });

  group('system back', () {
    Future<void> open(WidgetTester t, String title) async {
      final context = t.element(findPage);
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

  group('status bar tap', () {
    Widget page(String title, {int rows = 60}) => AppPage(
      title: title,
      children: [for (var i = 0; i < rows; i++) Text('$title $i')],
    );
    Widget tabs() => TabShell(
      label: 'Menu',
      tabs: [
        AppTab('sun', 'One', page('First')),
        AppTab('book', 'Two', page('Second')),
      ],
    );
    ScrollPosition position(WidgetTester t, String title) => t
        .state<ScrollableState>(
          find.descendant(
            of: find.byWidgetPredicate(
              (w) => w is AppPage && w.title == title,
              skipOffstage: false,
            ),
            matching: find.byType(Scrollable, skipOffstage: false),
            skipOffstage: false,
          ),
        )
        .position;
    Future<void> scroll(WidgetTester t, String title) async {
      position(t, title).jumpTo(300);
      await t.pumpAndSettle();
    }

    testWidgets('smoothly scrolls the page to the top', (t) async {
      await pumpApp(t, home: page('First'));
      await scroll(t, 'First');

      t.simulateStatusBarTap();
      await t.pump();
      await t.pump(const Duration(milliseconds: 50));
      expect(position(t, 'First').pixels, allOf(greaterThan(0), lessThan(300)));
      await t.pumpAndSettle();
      expect(position(t, 'First').pixels, 0);
    });

    testWidgets('jumps to the top with reduced motion', (t) async {
      t.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(reduceMotion: true);
      await pumpApp(t, home: page('First'));
      await scroll(t, 'First');

      t.simulateStatusBarTap();
      await t.pump();
      expect(position(t, 'First').pixels, 0);
    });

    testWidgets('leaves a hidden tab where it was', (t) async {
      await pumpApp(t, home: tabs());
      await scroll(t, 'First');
      await t.tap(find.text('Two'));
      await t.pumpAndSettle();
      await scroll(t, 'Second');

      t.simulateStatusBarTap();
      await t.pumpAndSettle();
      expect(position(t, 'Second').pixels, 0);

      await t.tap(find.text('One'));
      await t.pumpAndSettle();
      expect(position(t, 'First').pixels, 300);
    });

    testWidgets('leaves the screen below where it was', (t) async {
      await pumpApp(t, home: tabs());
      await scroll(t, 'First');
      final navigator = Navigator.of(t.element(findPage));
      navigator.push(CupertinoPageRoute<void>(builder: (_) => page('Opened')));
      await t.pumpAndSettle();
      await scroll(t, 'Opened');

      t.simulateStatusBarTap();
      await t.pumpAndSettle();
      expect(position(t, 'Opened').pixels, 0);

      navigator.pop();
      await t.pumpAndSettle();
      expect(position(t, 'First').pixels, 300);
    });
  });
}
