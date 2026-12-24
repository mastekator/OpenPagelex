import 'package:flutter/cupertino.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openpagelex/data/store.dart';
import 'package:openpagelex/widgets/app_button.dart';

import '../helpers.dart';

void main() {
  final learningTitle = find.text('What language are you learning?');
  final hintsTitle = find.text('Translate into');

  Future<Store> start(WidgetTester t, {String system = 'qq'}) async {
    t.platformDispatcher.localeTestValue = Locale(system);
    final store = newStore();
    await pumpApp(t, store: store);
    return store;
  }

  bool nextEnabled(WidgetTester t) =>
      t.widget<AppButton>(find.widgetWithText(AppButton, 'Next')).onTap != null;

  Future<void> add(WidgetTester t, String code) async {
    await tapOn(t, find.text('Add a language'));
    await tapOn(t, findLanguage(code));
  }

  testWidgets('leads to an empty Today and is not shown again', (t) async {
    final store = await start(t, system: 'yy');
    expect(learningTitle, findsWidgets);
    expect(nextEnabled(t), isFalse);

    await tapOn(t, findLanguage('xx'));
    await tapOn(t, find.text('Next'));
    expect(hintsTitle, findsWidgets);
    expect(findLanguage('yy'), findsOneWidget, reason: 'the system language');
    expect(find.bySemanticsLabel(RegExp('Remove')), findsNothing);
    expect(store.learningLanguage, isNull, reason: 'nothing is saved yet');

    await tapOn(t, find.text('Next'));
    expect(find.text('Today'), findsWidgets);
    expect(store.learningLanguage, 'xx');
    expect(store.hintLanguages, ['yy']);

    await t.pumpWidget(const SizedBox());
    await pumpApp(t, store: store);
    expect(find.text('Today'), findsWidgets);
    expect(learningTitle, findsNothing);
  });

  testWidgets('needs a hint language when the system one is unknown', (
    t,
  ) async {
    final store = await start(t);
    await tapOn(t, findLanguage('xx'));
    await tapOn(t, find.text('Next'));
    expect(nextEnabled(t), isFalse);

    await tapOn(t, find.text('Add a language'));
    expect(findLanguage('xx'), findsNothing, reason: 'it is being learned');
    await tapOn(t, findLanguage('yy'));
    await add(t, 'zz-Aaaa');
    await tapOn(t, find.bySemanticsLabel('Remove Yoyish'));
    expect(find.text('Cancel'), findsNothing, reason: 'nothing to lose yet');
    await tapOn(t, find.text('Next'));
    expect(store.hintLanguages, ['zz-Aaaa']);
  });

  testWidgets('going back offers every language and frees the chosen one', (
    t,
  ) async {
    final store = await start(t, system: 'yy');
    await tapOn(t, findLanguage('xx'));
    await tapOn(t, find.text('Next'));
    await add(t, 'zz-Aaaa');

    // The system "back" closes only this step.
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(learningTitle, findsWidgets);
    expect(hintsTitle, findsNothing);

    await tapOn(t, findLanguage('yy'));
    await tapOn(t, find.text('Next'));
    expect(findLanguage('yy'), findsNothing);
    expect(findLanguage('zz-Aaaa'), findsOneWidget);
    await tapOn(t, find.text('Next'));
    expect(store.learningLanguage, 'yy');
    expect(store.hintLanguages, ['zz-Aaaa']);
  });

  testWidgets('search', (t) async {
    await start(t);
    await t.enterText(find.byType(CupertinoTextField), 'YOY');
    await t.pumpAndSettle();
    expect(findLanguage('yy'), findsOneWidget);
    expect(findLanguage('xx'), findsNothing);
    await t.enterText(find.byType(CupertinoTextField), 'none');
    await t.pumpAndSettle();
    expect(find.text('Nothing found'), findsOneWidget);
  });

  for (final brightness in Brightness.values) {
    for (final scale in [1.0, 1.5, 3.0]) {
      testWidgets('no overflow, x$scale, ${brightness.name}', (t) async {
        final semantics = t.ensureSemantics();
        Future<void> check() async {
          await expectLater(t, meetsGuideline(iOSTapTargetGuideline));
          await expectLater(t, meetsGuideline(labeledTapTargetGuideline));
        }

        await pumpApp(
          t,
          store: newStore(),
          textScale: scale,
          brightness: brightness,
        );
        await check();
        await tapOn(t, findLanguage('xx'));
        await tapOn(t, find.text('Next'));
        await check();
        await add(t, 'phrase');
        await add(t, 'word');
        await check();
        await tapOn(t, find.text('Add a language'));
        await t.enterText(find.byType(CupertinoTextField), longPhrase * 2);
        await t.pumpAndSettle();
        expect(find.text('Nothing found'), findsOneWidget);
        await check();
        semantics.dispose();
      });
    }
  }
}
