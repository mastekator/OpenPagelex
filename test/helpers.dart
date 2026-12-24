import 'package:flutter/cupertino.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:openpagelex/ai/ai_client.dart' hide Language;
import 'package:openpagelex/ai/ai_keys.dart';
import 'package:openpagelex/app.dart';
import 'package:openpagelex/app_scope.dart';
import 'package:openpagelex/data/languages.dart';
import 'package:openpagelex/data/store.dart';
import 'package:sqlite3/sqlite3.dart';

/// 80 characters with spaces and 40 characters without them.
final longPhrase = 'made up words ' * 5 + 'and an end';
final longWord = 'abcdefghij' * 4;

/// Made-up languages prove that no code depends on a real one.
final testLanguages = Languages([
  const Language(
    code: 'xx',
    name: 'Xaxa',
    names: {'en': 'Xaxish', 'ru': 'ксакский'},
  ),
  const Language(
    code: 'yy',
    name: 'Yoyo',
    names: {'en': 'Yoyish', 'ru': 'йойский'},
  ),
  const Language(
    code: 'zz-Aaaa',
    name: 'Zuzu',
    isRtl: true,
    names: {'en': 'Zuzish', 'ru': 'зузский'},
  ),
  Language(code: 'phrase', name: longPhrase, names: {'en': longPhrase}),
  Language(code: 'word', name: longWord, names: {'en': longWord}),
]);

/// An empty store, before the first run.
Store newStore() {
  final store = Store(sqlite3.openInMemory(), now: () => DateTime(2030));
  addTearDown(store.dispose);
  return store;
}

/// A store after the first run.
Store readyStore({List<String> hints = const ['yy']}) =>
    newStore()..setUpLanguages(learning: 'xx', hints: hints);

/// Finds the self-name of a language, which is shown with direction marks.
Finder findLanguage(String code) => find.text(testLanguages[code].label);

/// Answers with [respond] instead of a provider; without it no request is expected.
AiClient testAi([MockClientHandler? respond]) => AiClient(
  MockClient(respond ?? (request) => throw StateError('${request.url}')),
  const AiKeys(),
);

/// Shows [app], or [home] in the real app, or the real app itself on a narrow phone with system bars.
Future<void> pumpApp(
  WidgetTester tester, {
  Widget? app,
  Widget? home,
  Store? store,
  AiKeys keys = const AiKeys(),
  MockClientHandler? respond,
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
    app ??
        AppScope(
          store: store ?? readyStore(),
          languages: testLanguages,
          keys: keys,
          ai: testAi(respond),
          child: home == null
              ? const OpenPagelexApp()
              : OpenPagelexApp(home: home),
        ),
  );
  await tester.pumpAndSettle();
}

/// Scrolls the open page to [finder], clear of the floating panels.
Future<void> scrollTo(WidgetTester t, Finder finder) async {
  final list = find.byType(ListView).hitTestable();
  if (finder.hitTestable().evaluate().isEmpty && list.evaluate().isNotEmpty) {
    final position = t
        .state<ScrollableState>(
          find
              .descendant(of: list.last, matching: find.byType(Scrollable))
              .first,
        )
        .position;
    position.jumpTo(0);
    await t.pumpAndSettle();
    while (finder.hitTestable().evaluate().isEmpty &&
        position.extentAfter > 0) {
      position.jumpTo(position.pixels + 100);
      await t.pumpAndSettle();
    }
  }
}

/// Taps [finder] after scrolling the open page to it.
Future<void> tapOn(WidgetTester t, Finder finder) async {
  await scrollTo(t, finder);
  await t.tap(finder.hitTestable());
  await t.pumpAndSettle();
}
