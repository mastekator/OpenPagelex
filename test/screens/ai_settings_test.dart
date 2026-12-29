import 'dart:async';
import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart';
import 'package:http/testing.dart';
import 'package:openpagelex/ai/ai_keys.dart';
import 'package:openpagelex/ai/providers.dart';
import 'package:openpagelex/data/models.dart';
import 'package:openpagelex/data/store.dart';
import 'package:openpagelex/widgets/app_button.dart';
import 'package:openpagelex/widgets/app_field.dart';
import 'package:openpagelex/widgets/row_group.dart';
import 'package:openpagelex/widgets/wait_ring.dart';

import '../helpers.dart';

// All keys are made up.
const _key = 'made-up-key-4f7Q', _other = 'another-key-9kTe';
const _mask = '•••• 4f7Q', _otherMask = '•••• 9kTe';

/// A phone that can read keys but not write or delete them.
class _BrokenKeys extends AiKeys {
  const _BrokenKeys();

  @override
  Future<void> write(KeySlot slot, String key) => delete(slot);

  @override
  Future<void> delete(KeySlot slot) async => throw PlatformException(code: '');
}

void main() {
  final input = find.byType(CupertinoTextField);
  final notice = find.textContaining('Google may use the photos');
  Finder row(String title) => find.widgetWithText(AppRow, title);
  Finder button(String label) => find.widgetWithText(AppButton, label);

  String shown(WidgetTester t) =>
      t.widget<CupertinoTextField>(input).controller!.text;
  String? error(WidgetTester t) =>
      t.widget<AppField>(find.byType(AppField)).error;
  String? warning(WidgetTester t) =>
      t.widget<AppField>(find.byType(AppField)).warning;
  Future<String?> saved(KeySlot slot) => const AiKeys().read(slot);

  MockClientHandler answer(int status, [String body = '{}']) =>
      (_) async => Response(body, status);

  Future<Store> open(
    WidgetTester t, {
    Map<String, String> stored = const {},
    AiKeys keys = const AiKeys(),
    MockClientHandler? respond,
    double textScale = 1,
    Brightness brightness = Brightness.light,
  }) async {
    FlutterSecureStorage.setMockInitialValues({...stored});
    final store = readyStore();
    await pumpApp(
      t,
      store: store,
      keys: keys,
      respond: respond,
      textScale: textScale,
      brightness: brightness,
    );
    await tapOn(t, find.text('Settings').last);
    await tapOn(t, row('Photos and texts'));
    return store;
  }

  Future<void> enter(WidgetTester t, String key) async {
    await scrollTo(t, input);
    await t.enterText(input, key);
    await t.pumpAndSettle();
  }

  group('provider and model', () {
    testWidgets('Google is the first and the default one', (t) async {
      final store = await open(t);
      expect(chosenAi(store).provider, AiProvider.google);
      expect(notice, findsOneWidget);
      expect(row('Where to get a free key'), findsOneWidget);
      expect(find.text('Google API key'), findsOneWidget);

      await tapOn(t, row('Provider'));
      expect(t.widgetList<AppRow>(find.byType(AppRow)).map((r) => r.title), [
        'Google Gemini',
        'Anthropic',
        'OpenAI',
      ]);
      await tapOn(t, row('OpenAI'));
      expect(row('OpenAI'), findsOneWidget, reason: 'the list is closed');
      expect(chosenAi(store).provider, AiProvider.openai);
      expect(notice, findsNothing);
      expect(row('Where to get a free key'), findsNothing);
      expect(find.text('API key'), findsOneWidget);
    });

    testWidgets('the model is one of the provider', (t) async {
      final store = await open(t);
      final models = AiProvider.google.models;
      await tapOn(t, row('Model'));
      await tapOn(t, row(models.last));
      expect(chosenAi(store).model, models.last);
      expect(row(models.last), findsOneWidget);

      store.setSetting(Setting.provider, 'anthropic');
      expect(chosenAi(store).model, AiProvider.anthropic.models.first);
      store
        ..setSetting(Setting.provider, 'unknown')
        ..setSetting(Setting.model, 'unknown');
      expect(chosenAi(store).provider, AiProvider.google);
      expect(chosenAi(store).model, models.first);
      await t.pumpAndSettle();
    });

    testWidgets('each provider keeps its own key', (t) async {
      final store = await open(
        t,
        stored: {'google': _key},
        respond: answer(200),
      );
      expect(shown(t), _mask);
      store.setSetting(Setting.provider, 'openai');
      await t.pumpAndSettle();
      expect(shown(t), '');
      await enter(t, _other);
      await tapOn(t, button('Check and save'));
      expect(shown(t), _otherMask);

      store.setSetting(Setting.provider, 'google');
      await t.pumpAndSettle();
      expect(shown(t), _mask);
      await tapOn(t, button('Delete key'));
      await tapOn(t, button('Delete'));
      expect(await saved(KeySlot.google), isNull);
      expect(await saved(KeySlot.openai), _other);
    });
  });

  group('field', () {
    testWidgets('a tap clears it, leaving it empty brings the key back', (
      t,
    ) async {
      await open(t, stored: {'google': _key});
      expect(shown(t), _mask);
      await t.showKeyboard(input);
      await t.pumpAndSettle();
      expect(shown(t), '');
      FocusManager.instance.primaryFocus!.unfocus();
      await t.pumpAndSettle();
      expect(shown(t), _mask);
      expect(await saved(KeySlot.google), _key);
    });

    testWidgets('a short key shows no characters', (t) async {
      await open(t, stored: {'google': '1234567'});
      expect(shown(t), '••••');
    });

    testWidgets('the keyboard neither changes nor remembers the key', (
      t,
    ) async {
      await open(t);
      final field = t.widget<CupertinoTextField>(input);
      expect(field.autocorrect, isFalse);
      expect(field.enableSuggestions, isFalse);
      expect(field.enableIMEPersonalizedLearning, isFalse);
      expect(field.smartDashesType, SmartDashesType.disabled);
      expect(field.smartQuotesType, SmartQuotesType.disabled);
    });

    testWidgets('a line break inside a pasted key leaves no space', (t) async {
      await open(t, respond: answer(200));
      await enter(t, _key.replaceFirst('key', 'k\ney'));
      expect(shown(t), _key);
      expect(t.widget<CupertinoTextField>(input).maxLines, 1);
      await tapOn(t, button('Check and save'));
      expect(await saved(KeySlot.google), _key);
    });

    testWidgets('spaces are not a key', (t) async {
      await open(t);
      await enter(t, '  ');
      expect(t.widget<AppButton>(button('Check and save')).onTap, isNull);
    });
  });

  group('check', () {
    testWidgets('shows progress, then saves a working key', (t) async {
      final semantics = t.ensureSemantics();
      final requests = <Request>[];
      final response = Completer<Response>();
      final store = await open(
        t,
        respond: (request) {
          requests.add(request);
          return response.future;
        },
      );
      await enter(t, ' $_key ');
      await t.tap(button('Check and save'));
      await t.tap(button('Check and save'));
      await t.pump();
      await t.pump();
      expect(find.byType(WaitRing), findsOneWidget);
      expect(
        t.getSemantics(button('Check and save')),
        isSemantics(
          label: 'Please wait\nCheck and save',
          isLiveRegion: true,
          isEnabled: false,
        ),
      );
      expect(shown(t), _mask);
      expect(await saved(KeySlot.google), isNull);

      response.complete(Response('{}', 200));
      await t.pumpAndSettle();
      expect(requests.single.headers['authorization'], 'Bearer $_key');
      expect(await saved(KeySlot.google), _key);
      expect(
        t.getSemantics(find.text('The key works')),
        isSemantics(label: 'The key works', isLiveRegion: true),
      );
      for (final setting in Setting.values) {
        expect(store.setting(setting), isNot(contains(_key)));
      }
      semantics.dispose();
    });

    testWidgets('a saved key is checked, not its mask', (t) async {
      late Request sent;
      await open(
        t,
        stored: {'google': _key},
        respond: (request) async {
          sent = request;
          return Response('{}', 200);
        },
      );
      await tapOn(t, button('Check key'));
      expect(sent.headers['authorization'], 'Bearer $_key');
      expect(find.text('The key works'), findsOneWidget);

      // Also when the field has been cleared but nothing is entered.
      await t.showKeyboard(input);
      await t.pumpAndSettle();
      expect(find.text('The key works'), findsNothing);
      await tapOn(t, button('Check key'));
      expect(sent.headers['authorization'], 'Bearer $_key');
      expect(shown(t), _mask);
    });

    testWidgets('a rejected key is not saved and the old one stays', (t) async {
      final semantics = t.ensureSemantics();
      await open(t, stored: {'google': _key}, respond: answer(401));
      await enter(t, _other);
      await tapOn(t, button('Check and save'));
      const text = 'Google Gemini rejected this key. Paste it again.';
      expect(error(t), text);
      expect(
        t.getSemantics(find.byType(AppField)),
        isSemantics(isLiveRegion: true),
      );
      expect(shown(t), _otherMask);
      expect(await saved(KeySlot.google), _key);

      await t.showKeyboard(input);
      await t.pumpAndSettle();
      expect(error(t), isNull);
      FocusManager.instance.primaryFocus!.unfocus();
      await t.pumpAndSettle();
      expect(shown(t), _mask);

      // Even the saved key itself is never deleted by a check.
      await tapOn(t, button('Check key'));
      expect(error(t), text);
      expect(await saved(KeySlot.google), _key);
      semantics.dispose();
    });

    for (final (name, respond, text) in <(String, MockClientHandler, String)>[
      (
        'no internet',
        (_) async => throw const SocketException('Failed host lookup'),
        'Key saved but not checked: no internet. Check it later.',
      ),
      (
        'a lost connection',
        (_) async => throw ClientException('closed'),
        'Key saved but not checked: Google Gemini did not answer. '
            'Check it later.',
      ),
      (
        'the limit',
        answer(429),
        'Key saved but not checked: the Google Gemini limit is used up. '
            'Check it later.',
      ),
      (
        'no answer',
        answer(500),
        'Key saved but not checked: Google Gemini did not answer. '
            'Check it later.',
      ),
    ]) {
      testWidgets('$name: the key is saved but not checked', (t) async {
        final semantics = t.ensureSemantics();
        await open(t, respond: respond);
        await enter(t, _key);
        await tapOn(t, button('Check and save'));
        expect(warning(t), text);
        expect(error(t), isNull);
        expect(
          t.getSemantics(find.byType(AppField)),
          isSemantics(isLiveRegion: true),
        );
        expect(find.text('The key works'), findsNothing);
        expect(await saved(KeySlot.google), _key);
        await scrollTo(t, button('Check key'));
        expect(button('Check key'), findsOneWidget);

        await scrollTo(t, input);
        await t.showKeyboard(input);
        await t.pumpAndSettle();
        expect(warning(t), isNull);
        semantics.dispose();
      });
    }

    testWidgets('closing the screen stops it, a late answer saves nothing', (
      t,
    ) async {
      final response = Completer<Response>();
      await open(t, respond: (_) => response.future);
      await enter(t, _key);
      await t.tap(button('Check and save'));
      await t.pump();
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(input, findsNothing);
      response.complete(Response('{}', 200));
      await t.pumpAndSettle();
      expect(await saved(KeySlot.google), isNull);
    });

    testWidgets('another provider stops it', (t) async {
      final response = Completer<Response>();
      final store = await open(t, respond: (_) => response.future);
      await enter(t, _key);
      await t.tap(button('Check and save'));
      await t.pump();
      store.setSetting(Setting.provider, 'openai');
      await t.pumpAndSettle();
      response.complete(Response('{}', 200));
      await t.pumpAndSettle();
      expect(shown(t), '');
      expect(await saved(KeySlot.google), isNull);
      expect(await saved(KeySlot.openai), isNull);
    });

    testWidgets('a key the phone did not save is not a success', (t) async {
      await open(t, keys: const _BrokenKeys(), respond: answer(200));
      await enter(t, _key);
      await tapOn(t, button('Check and save'));
      expect(error(t), 'The phone could not save the key. Try again.');
      expect(find.text('The key works'), findsNothing);
      expect(button('Delete key'), findsNothing);
    });
  });

  group('delete', () {
    testWidgets('only after a question', (t) async {
      await open(t, stored: {'google': _key, 'voice': _other});
      await tapOn(t, button('Delete key'));
      await tapOn(t, button('Cancel'));
      expect(shown(t), _mask);
      expect(await saved(KeySlot.google), _key);

      await tapOn(t, button('Delete key'));
      await tapOn(t, button('Delete'));
      expect(shown(t), '');
      expect(button('Check and save'), findsOneWidget);
      expect(await saved(KeySlot.google), isNull);
      expect(await saved(KeySlot.voice), _other);
    });

    testWidgets('a key the phone did not delete stays on the screen', (
      t,
    ) async {
      await open(t, stored: {'google': _key}, keys: const _BrokenKeys());
      await tapOn(t, button('Delete key'));
      await tapOn(t, button('Delete'));
      expect(error(t), 'The phone could not delete the key. Try again.');
      expect(shown(t), _mask);
    });
  });

  group('free key', () {
    for (final opens in [true, false]) {
      testWidgets('the page ${opens ? 'opens' : 'does not open'}', (t) async {
        final calls = <MethodCall>[];
        const channel = MethodChannel('openpagelex/open_url');
        t.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
          call,
        ) async {
          calls.add(call);
          return opens;
        });
        addTearDown(
          () => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            channel,
            null,
          ),
        );
        await open(t);
        await tapOn(t, row('Where to get a free key'));
        expect(notice, findsOneWidget);
        await tapOn(t, button('Open Google AI Studio'));
        expect(calls.single.arguments, 'https://aistudio.google.com/apikey');
        expect(
          find.text('Open aistudio.google.com/apikey in your browser.'),
          opens ? findsNothing : findsOneWidget,
        );
      });
    }
  });

  testWidgets(
    'says where the key is kept',
    (t) async {
      await open(t);
      final text = find.textContaining(
        defaultTargetPlatform == TargetPlatform.iOS
            ? 'this iPhone’s Keychain'
            : 'this phone’s secure storage',
      );
      await scrollTo(t, text);
      expect(text, findsOneWidget);
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.android,
      TargetPlatform.iOS,
    }),
  );

  for (final brightness in Brightness.values) {
    for (final scale in [1.0, 1.5, 3.0]) {
      testWidgets('no overflow, x$scale, ${brightness.name}', (t) async {
        final semantics = t.ensureSemantics();
        Future<void> check() async {
          await expectLater(t, meetsGuideline(iOSTapTargetGuideline));
          await expectLater(t, meetsGuideline(labeledTapTargetGuideline));
        }

        Future<void> back() async {
          await t.binding.handlePopRoute();
          await t.pumpAndSettle();
        }

        var status = 429;
        await open(
          t,
          respond: (_) async => Response('{}', status),
          textScale: scale,
          brightness: brightness,
        );
        await check();
        for (final screen in ['Provider', 'Model', 'Where to get a free key']) {
          await tapOn(t, row(screen));
          await check();
          await back();
        }
        await enter(t, longWord * 10);
        await check();
        await tapOn(t, button('Check and save'));
        await scrollTo(t, find.textContaining('but not checked'));
        expect(warning(t), isNotNull);
        await check();
        status = 200;
        await tapOn(t, button('Check key'));
        await scrollTo(t, find.text('The key works'));
        expect(find.text('The key works'), findsOneWidget);
        await check();
        await tapOn(t, button('Delete key'));
        await check();
        semantics.dispose();
      });
    }
  }
}
