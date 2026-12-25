import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart';
import 'package:http/testing.dart';
import 'package:openpagelex/ai/ai_keys.dart';
import 'package:openpagelex/data/store.dart';
import 'package:openpagelex/widgets/app_button.dart';

import '../helpers.dart';

void main() {
  final learningTitle = find.text('What language are you learning?');
  final hintsTitle = find.text('Translate into');
  final keyTitle = find.text('Your AI key');

  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  Future<Store> start(
    WidgetTester t, {
    String system = 'qq',
    MockClientHandler? respond,
  }) async {
    t.platformDispatcher.localeTestValue = Locale(system);
    final store = newStore();
    await pumpApp(t, store: store, respond: respond);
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
    expect(keyTitle, findsWidgets);
    expect(store.learningLanguage, isNull, reason: 'nothing is saved yet');

    await tapOn(t, find.text('Skip for now'));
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
    await tapOn(t, find.text('Skip for now'));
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
    await tapOn(t, find.text('Skip for now'));
    expect(store.learningLanguage, 'yy');
    expect(store.hintLanguages, ['zz-Aaaa']);
  });

  group('the key', () {
    const key = 'made-up-key-4f7Q';
    final input = find.byType(CupertinoTextField);

    Future<Store> open(WidgetTester t, MockClientHandler respond) async {
      final store = await start(t, system: 'yy', respond: respond);
      await tapOn(t, findLanguage('xx'));
      await tapOn(t, find.text('Next'));
      await tapOn(t, find.text('Next'));
      await scrollTo(t, input);
      await t.enterText(input, key);
      await t.pumpAndSettle();
      return store;
    }

    Future<String?> saved() => const AiKeys().read(KeySlot.google);

    testWidgets('leads on when it works', (t) async {
      final store = await open(t, (_) async => Response('{}', 200));
      await tapOn(t, find.text('Check and save'));
      expect(find.text('Today'), findsWidgets);
      expect(store.learningLanguage, 'xx');
      expect(await saved(), key);
    });

    testWidgets('can be skipped after it was rejected', (t) async {
      await open(t, (_) async => Response('{}', 401));
      await tapOn(t, find.text('Check and save'));
      expect(find.textContaining('rejected this key'), findsOneWidget);
      expect(find.text('Next').hitTestable(), findsNothing);
      await tapOn(t, find.text('Skip for now'));
      expect(find.text('Today'), findsWidgets);
      expect(await saved(), isNull);
    });

    // iPhone pages spring back when their content gets shorter.
    testWidgets('stays above the buttons for another try', (t) async {
      await open(t, (_) async => Response('{}', 401));
      await tapOn(t, find.text('Check and save'));
      // A tall phone: the page ends with the field still in view.
      t.view.physicalSize = const Size(402, 874);
      await t.pumpAndSettle();
      await t.drag(findPage.last, const Offset(0, -2000));
      await t.pumpAndSettle();
      expect(find.textContaining('rejected this key'), findsOneWidget);

      await t.tap(input);
      for (var height = 0.0; height <= 315; height += 45) {
        await t.pump(const Duration(milliseconds: 16));
        t.view.viewInsets = FakeViewPadding(bottom: height);
      }
      await t.pumpAndSettle();
      expect(find.textContaining('rejected this key'), findsNothing);
      final button = find.widgetWithText(AppButton, 'Check and save');
      expect(t.getRect(input).bottom, lessThan(t.getRect(button).top));
    }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

    testWidgets('that was not checked shows the reason, then Next', (t) async {
      final store = await open(
        t,
        (_) async => throw ClientException('offline'),
      );
      await tapOn(t, find.text('Check and save'));
      expect(find.textContaining('no internet'), findsOneWidget);
      expect(store.learningLanguage, isNull);
      expect(await saved(), key);

      // A saved key is still there after going back.
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      await tapOn(t, find.text('Next'));
      expect(find.text('•••• 4f7Q'), findsOneWidget);
      await tapOn(t, find.text('Next'));
      expect(find.text('Today'), findsWidgets);
    });

    testWidgets('is not saved when skipped during the check', (t) async {
      final response = Completer<Response>();
      await open(t, (_) => response.future);
      await t.tap(find.text('Check and save'));
      await t.pump();
      await t.tap(find.text('Skip for now'));
      await t.pumpAndSettle();
      expect(find.text('Today'), findsWidgets);
      response.complete(Response('{}', 200));
      await t.pumpAndSettle();
      expect(await saved(), isNull);
    });
  });

  testWidgets('search', (t) async {
    await start(t);
    final field = find.byType(CupertinoTextField);
    final height = t.getSize(field).height;
    await t.enterText(field, longPhrase);
    await t.pumpAndSettle();
    expect(t.getSize(field).height, height, reason: 'stays one line');
    await t.enterText(field, 'YOY');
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
        await tapOn(t, find.text('Next'));
        await check();
        await scrollTo(t, find.byType(CupertinoTextField));
        await t.enterText(find.byType(CupertinoTextField), longWord * 10);
        await t.pumpAndSettle();
        await check();
        await t.binding.handlePopRoute();
        await t.pumpAndSettle();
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
