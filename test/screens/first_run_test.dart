import 'dart:async';
import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart';
import 'package:http/testing.dart';
import 'package:openpagelex/ai/ai_keys.dart';
import 'package:openpagelex/data/models.dart';
import 'package:openpagelex/data/store.dart';
import 'package:openpagelex/widgets/app_button.dart';

import '../helpers.dart';

/// A phone that can read keys but not delete them.
class _StuckKeys extends AiKeys {
  const _StuckKeys();

  @override
  Future<void> delete(KeySlot slot) async => throw PlatformException(code: '');
}

void main() {
  final learningTitle = find.text('What language are you learning?');
  final hintsTitle = find.text('Translate into');
  final keyTitle = find.text('Your AI key');

  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  Future<Store> start(
    WidgetTester t, {
    String system = 'qq',
    MockClientHandler? respond,
    AiKeys keys = const AiKeys(),
    double height = 640,
  }) async {
    t.platformDispatcher.localeTestValue = Locale(system);
    final store = newStore();
    await pumpApp(
      t,
      store: store,
      respond: respond,
      keys: keys,
      height: height,
    );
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
        (_) async => throw const SocketException('Failed host lookup'),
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

  /// Where a screen reader finds the text.
  Rect readAt(WidgetTester t, Finder finder) {
    final node = t.getSemantics(finder);
    var rect = node.rect;
    for (SemanticsNode? n = node; n != null; n = n.parent) {
      if (n.transform case final move?) {
        rect = MatrixUtils.transformRect(move, rect);
      }
    }
    return rect;
  }

  for (final (language, provider, intro, free, paid) in [
    (
      'en',
      'Provider',
      'AI reads words from textbook photos and writes short texts. ',
      'It needs your own key, and a free one is enough.',
      'It needs your own key.',
    ),
    (
      'ru',
      'Провайдер',
      'ИИ находит слова на фото учебника и пишет короткие тексты. ',
      'Для этого нужен свой ключ, хватит бесплатного.',
      'Для этого нужен свой ключ.',
    ),
  ]) {
    testWidgets('promises a free key only for Google, $language', (t) async {
      final store = await start(t, system: 'yy', height: 1400);
      await tapOn(t, findLanguage('xx'));
      await tapOn(t, find.text('Next'));
      await tapOn(t, find.text('Next'));
      store.setSetting(Setting.interfaceLanguage, language);
      await t.pumpAndSettle();
      expect(find.text('$intro$free'), findsOneWidget);

      // The step stays open under the list of providers.
      for (final (title, text) in [
        ('Anthropic', paid),
        ('OpenAI', paid),
        ('Google Gemini', free),
      ]) {
        await tapOn(t, find.text(provider));
        await tapOn(t, find.text(title));
        expect(find.text('$intro$text'), findsOneWidget);
        expect(find.text('$intro${text == paid ? free : paid}'), findsNothing);
      }
    });
  }

  // An iPhone keeps the key when the app is deleted.
  group('a key saved before', () {
    const key = 'made-up-key-4f7Q', other = 'another-key-9kTe';
    final input = find.byType(CupertinoTextField);
    final intro = find.textContaining('It needs your own key');
    final alreadySaved = find.textContaining('The key is already saved on');
    final byHand = find.textContaining('add words by hand');
    final notice = find.textContaining('Google may use the photos');
    Finder button(String label) => find.widgetWithText(AppButton, label);

    Future<Store> open(
      WidgetTester t, {
      MockClientHandler? respond,
      AiKeys keys = const AiKeys(),
    }) async {
      FlutterSecureStorage.setMockInitialValues({'google': key});
      final store = await start(
        t,
        system: 'yy',
        respond: respond,
        keys: keys,
        // The whole page is in view, so what is not found is not there.
        height: 1400,
      );
      await tapOn(t, findLanguage('xx'));
      await tapOn(t, find.text('Next'));
      await tapOn(t, find.text('Next'));
      return store;
    }

    Future<void> enter(WidgetTester t, String key) async {
      await scrollTo(t, input);
      await t.enterText(input, key);
      await t.pumpAndSettle();
    }

    Future<String?> saved() => const AiKeys().read(KeySlot.google);

    testWidgets(
      'is mentioned and leads on',
      (t) async {
        final store = await open(t);
        expect(
          find.text(
            defaultTargetPlatform == TargetPlatform.iOS
                ? 'The key is already saved on this iPhone.'
                : 'The key is already saved on this phone.',
          ),
          findsOneWidget,
        );
        expect(intro, findsNothing);
        expect(byHand, findsNothing);
        expect(notice, findsOneWidget);
        expect(button('Skip for now'), findsNothing);
        await tapOn(t, button('Next'));
        expect(find.text('Today'), findsWidgets);
        expect(store.learningLanguage, 'xx');
        expect(await saved(), key);
      },
      variant: const TargetPlatformVariant({
        TargetPlatform.android,
        TargetPlatform.iOS,
      }),
    );

    testWidgets('can be deleted, only after a question', (t) async {
      final semantics = t.ensureSemantics();
      await open(t);
      await tapOn(t, button('Delete key'));
      await tapOn(t, button('Cancel'));
      expect(alreadySaved, findsOneWidget);
      expect(await saved(), key);

      await tapOn(t, button('Delete key'));
      await tapOn(t, button('Delete'));
      expect(await saved(), isNull);
      expect(alreadySaved, findsNothing);
      expect(intro, findsOneWidget);
      expect(byHand, findsOneWidget);
      expect(notice, findsOneWidget);
      expect(button('Delete key'), findsNothing);
      // The buttons have moved up to make room for "Skip for now".
      for (final label in ['Check and save', 'Skip for now']) {
        expect(readAt(t, find.text(label)), t.getRect(button(label)));
      }
      semantics.dispose();
      await tapOn(t, button('Skip for now'));
      expect(find.text('Today'), findsWidgets);
    });

    testWidgets('that the phone did not delete is still mentioned', (t) async {
      await open(t, keys: const _StuckKeys());
      await tapOn(t, button('Delete key'));
      await tapOn(t, button('Delete'));
      expect(find.textContaining('could not delete the key'), findsOneWidget);
      expect(alreadySaved, findsOneWidget);
      expect(button('Next'), findsOneWidget);
    });

    testWidgets('can be replaced', (t) async {
      final response = Completer<Response>();
      await open(t, respond: (_) => response.future);
      await enter(t, other);
      await t.tap(button('Check and save'));
      await t.pump();
      expect(t.widget<AppButton>(button('Delete key')).onTap, isNull);
      response.complete(Response('{}', 200));
      await t.pumpAndSettle();
      expect(find.text('Today'), findsWidgets);
      expect(await saved(), other);
    });

    testWidgets('stays when the new one is rejected', (t) async {
      await open(t, respond: (_) async => Response('{}', 401));
      await enter(t, other);
      await tapOn(t, button('Check and save'));
      expect(find.textContaining('rejected this key'), findsOneWidget);
      expect(alreadySaved, findsOneWidget);
      await tapOn(t, button('Skip for now'));
      expect(find.text('Today'), findsWidgets);
      expect(await saved(), key);
    });

    testWidgets('is not mentioned for another provider', (t) async {
      final store = await open(t);
      store.setSetting(Setting.provider, 'openai');
      await t.pumpAndSettle();
      expect(alreadySaved, findsNothing);
      expect(
        find.text(
          'AI reads words from textbook photos and writes short texts. '
          'It needs your own key.',
        ),
        findsOneWidget,
      );
      expect(button('Delete key'), findsNothing);
      expect(button('Skip for now'), findsOneWidget);

      store.setSetting(Setting.provider, 'google');
      await t.pumpAndSettle();
      expect(alreadySaved, findsOneWidget);
      expect(button('Next'), findsOneWidget);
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

        // The same step with a key that is already there.
        await const AiKeys().write(KeySlot.google, 'made-up-key-4f7Q');
        await t.binding.handlePopRoute();
        await t.pumpAndSettle();
        await tapOn(t, find.text('Next'));
        final delete = find.widgetWithText(AppButton, 'Delete key');
        await check();
        await scrollTo(t, delete);
        await check();
        await tapOn(t, delete);
        await check();
        semantics.dispose();
      });
    }
  }
}
