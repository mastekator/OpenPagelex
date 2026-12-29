import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart';
import 'package:http/testing.dart';
import 'package:openpagelex/ai/providers.dart';
import 'package:openpagelex/data/models.dart';
import 'package:openpagelex/data/store.dart';
import 'package:openpagelex/screens/ai_settings.dart';
import 'package:openpagelex/screens/model.dart';
import 'package:openpagelex/widgets/app_button.dart';
import 'package:openpagelex/widgets/app_field.dart';
import 'package:openpagelex/widgets/app_icon.dart';
import 'package:openpagelex/widgets/note.dart';
import 'package:openpagelex/widgets/row_group.dart';
import 'package:openpagelex/widgets/wait_ring.dart';

import '../helpers.dart';

// All keys and most names of models are made up.
const _keys = {'google': 'key-of-google', 'openai': 'key-of-openai'};
const _default = 'gemini-helium', _second = 'gemini-3.8-flash';
const _own = 'gemini-3.1-flash-lite';

Response _list(Iterable<String> names) => Response(
  jsonEncode({
    'models': [
      for (final name in names) {'name': 'models/$name'},
    ],
  }),
  200,
);

void main() {
  final search = find.byType(CupertinoTextField);
  final spinner = find.byType(WaitRing);
  Finder row(String title) => find.widgetWithText(AppRow, title);
  Finder button(String label) => find.widgetWithText(AppButton, label);

  List<AppRow> rows(WidgetTester t) => [...t.widgetList(find.byType(AppRow))];
  List<String> names(WidgetTester t) => [for (final row in rows(t)) row.title];
  Map<String, String?> values(WidgetTester t) => {
    for (final row in rows(t)) row.title: row.value,
  };

  /// Opens the screen over the settings of the AI. [height] fits all rows of most tests.
  Future<Store> open(
    WidgetTester t, {
    String? model,
    AiProvider provider = AiProvider.google,
    Map<String, String> keys = _keys,
    MockClientHandler? respond,
    double height = 2000,
    double textScale = 1,
    Brightness brightness = Brightness.light,
    String language = 'en',
    bool settles = true,
  }) async {
    FlutterSecureStorage.setMockInitialValues({...keys});
    final store = readyStore()
      ..setSetting(Setting.interfaceLanguage, language)
      ..setSetting(Setting.provider, provider.name)
      ..setSetting(Setting.model, model);
    await pumpApp(
      t,
      home: const AiSettingsScreen(),
      store: store,
      respond: respond,
      height: height,
      textScale: textScale,
      brightness: brightness,
    );
    await scrollTo(t, row(language == 'en' ? 'Model' : 'Модель'));
    await t.tap(row(language == 'en' ? 'Model' : 'Модель'));
    if (settles) {
      await t.pumpAndSettle();
    } else {
      for (var i = 0; i < 20; i++) {
        await t.pump(const Duration(milliseconds: 50));
      }
    }
    return store;
  }

  testWidgets('recommended ones first, then the list of the provider', (
    t,
  ) async {
    final semantics = t.ensureSemantics();
    await open(
      t,
      respond: (_) async =>
          _list([_own, _second, _default, 'gemini-4-neon', 'gemini-tts']),
    );
    expect(names(t), [_default, _second, 'gemini-4-neon', _own]);
    expect(values(t), {
      _default: 'Default',
      _second: null,
      'gemini-4-neon': null,
      _own: null,
    });
    expect(
      [for (final row in rows(t)) row.selected],
      [true, false, false, false],
    );
    expect(find.byType(Note), findsNothing);
    expect(search, findsNothing);
    expect(
      t.getSemantics(find.textContaining('This list comes from')),
      isSemantics(
        label:
            'This list comes from Google Gemini. A model may be paid or may '
            'not work here.',
        isLiveRegion: true,
      ),
    );
    expect(
      t.getSemantics(row(_default)),
      isSemantics(
        label: '$_default\nDefault',
        isButton: true,
        hasSelectedState: true,
        isSelected: true,
      ),
    );
    semantics.dispose();
  });

  testWidgets('a tap saves any model and closes the screen', (t) async {
    final store = await open(t, respond: (_) async => _list([_default, _own]));
    await t.tap(row(_own));
    await t.pump();
    await t.tap(row(_second), warnIfMissed: false);
    await t.pumpAndSettle();
    expect(find.byType(ModelScreen), findsNothing);
    expect(find.byType(AiSettingsScreen), findsOneWidget);
    expect(chosenAi(store).model, _own);
    expect(row(_own), findsOneWidget);
  });

  group('without the list', () {
    /// Everything recommended and the choice are there, and a recommended one can be chosen.
    Future<void> expectChoice(WidgetTester t, Store store) async {
      expect(names(t), [_default, _second, _own]);
      expect(rows(t).last.selected, isTrue);
      expect(find.textContaining('This list comes from'), findsNothing);
      await t.tap(row(_second));
      for (var i = 0; i < 20; i++) {
        await t.pump(const Duration(milliseconds: 50));
      }
      expect(find.byType(ModelScreen), findsNothing);
      expect(chosenAi(store).model, _second);
    }

    testWidgets('loading', (t) async {
      final semantics = t.ensureSemantics();
      final store = await open(
        t,
        model: _own,
        respond: (_) => Completer<Response>().future,
        settles: false,
      );
      expect(spinner, findsOneWidget);
      expect(
        t.getSemantics(find.text('Loading the list')),
        isSemantics(label: 'Loading the list', isLiveRegion: true),
      );
      await expectChoice(t, store);
      semantics.dispose();
    });

    testWidgets('no key: nothing is sent', (t) async {
      // Any request would fail the test.
      final semantics = t.ensureSemantics();
      final store = await open(t, model: _own, keys: {'openai': 'other-key'});
      const text = 'Add a Google Gemini key to see all models.';
      expect(
        t.getSemantics(find.text(text)),
        isSemantics(label: text, isLiveRegion: true),
      );
      semantics.dispose();
      expect(button('Try again'), findsNothing);
      expect(spinner, findsNothing);
      await expectChoice(t, store);
    });

    for (final (name, respond, title, text)
        in <(String, MockClientHandler, String, String)>[
          (
            'no internet',
            (_) async => throw const SocketException('Failed host lookup'),
            'No internet.',
            'You can still choose a model above.',
          ),
          (
            'a lost connection',
            (_) async => throw ClientException('closed'),
            'The list did not arrive.',
            'Try again in a minute. You can still choose a model above.',
          ),
          (
            'a rejected key',
            (_) async => Response('API key not valid', 400),
            'Google Gemini rejected the key.',
            'Check it in settings. You can still choose a model above.',
          ),
          for (final (name, answer) in [
            ('an empty list', _list([])),
            ('a strange answer', Response('<html>', 200)),
            ('the limit', Response('{}', 429)),
            ('an error', Response('{}', 500)),
          ])
            (
              name,
              (_) async => answer,
              'The list did not arrive.',
              'Try again in a minute. You can still choose a model above.',
            ),
        ]) {
      testWidgets(name, (t) async {
        final semantics = t.ensureSemantics();
        final store = await open(t, model: _own, respond: respond);
        final note = t.widget<Note>(find.byType(Note));
        expect((note.lead, note.text), (title, text));
        expect(
          t.getSemantics(find.byType(Note)),
          isSemantics(label: '$title $text', isLiveRegion: true),
        );
        expect(button('Try again'), findsOneWidget);
        expect(spinner, findsNothing);
        await expectChoice(t, store);
        semantics.dispose();
      });
    }
  });

  testWidgets('"Try again" asks once more', (t) async {
    var requests = 0;
    var answer = Completer<Response>()..complete(Response('{}', 500));
    await open(
      t,
      respond: (_) {
        requests++;
        return answer.future;
      },
    );
    expect(requests, 1);
    answer = Completer<Response>();
    await t.tap(button('Try again'));
    await t.pump();
    expect(find.byType(Note), findsNothing);
    expect(spinner, findsOneWidget);
    answer.complete(_list([_default, _second, _own]));
    await t.pumpAndSettle();
    expect(requests, 2);
    expect(names(t), [_default, _second, _own]);
    expect(spinner, findsNothing);
  });

  testWidgets('leaving the screen stops the request', (t) async {
    await open(t, respond: (_) => Completer<Response>().future, settles: false);
    expect(spinner, findsOneWidget);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.byType(ModelScreen), findsNothing);
    // The timer of a request that goes on would fail the test here.
  });

  group('a model that has left the list', () {
    testWidgets('the chosen one', (t) async {
      final semantics = t.ensureSemantics();
      final store = await open(
        t,
        model: _own,
        respond: (_) async => _list([_default, _second, 'gemini-4-neon']),
      );
      expect(names(t), [_default, _second, _own, 'gemini-4-neon']);
      expect(values(t)[_own], 'Removed');
      const text =
          '$_own is no longer offered. Google Gemini has removed it from its '
          'list. Choose another one.';
      expect(
        t.getSemantics(find.byType(Note)),
        isSemantics(label: text, isLiveRegion: true),
      );
      expect(
        t.getSemantics(row(_own)),
        isSemantics(label: '$_own\nRemoved', isSelected: true),
      );
      expect(chosenAi(store).model, _own, reason: 'nothing is changed');
      semantics.dispose();
    });

    testWidgets('a recommended one', (t) async {
      await open(t, respond: (_) async => _list([_default, _own]));
      expect(values(t), {_default: 'Default', _second: 'Removed', _own: null});
      expect(find.byType(Note), findsNothing);
    });

    testWidgets('not one with only a dated version', (t) async {
      await open(
        t,
        respond: (_) async =>
            _list(['$_default-2026-01-01', '$_second-20260101']),
      );
      expect(values(t).values, isNot(contains('Removed')));
    });

    testWidgets('not one that is only hidden from the list', (t) async {
      await open(
        t,
        model: 'gemini-tts',
        respond: (_) async => _list([_default, _second, 'gemini-tts']),
      );
      expect(names(t).last, 'gemini-tts');
      expect(values(t)['gemini-tts'], isNull);
    });
  });

  testWidgets('no other models', (t) async {
    await open(t, respond: (_) async => _list([_default, _second]));
    expect(names(t), [_default, _second]);
    expect(
      find.text('There are no other suitable models in it.'),
      findsOneWidget,
    );
  });

  group('search', () {
    Iterable<String> many(int count) => [
      for (var i = 1; i <= count; i++) 'made-up-$i',
    ];

    testWidgets('not for 20 rows', (t) async {
      await open(
        t,
        respond: (_) async => _list([_default, _second, ...many(20)]),
      );
      expect(names(t), hasLength(22));
      expect(search, findsNothing);
    });

    testWidgets('for 21 rows, the chosen one counts', (t) async {
      final store = await open(
        t,
        model: _own,
        respond: (_) async => _list([_default, _second, _own, ...many(20)]),
      );
      expect(names(t).take(4), [_default, _second, _own, 'made-up-20']);
      expect(t.widget<AppField>(find.byType(AppField)).label, 'Search models');

      await t.enterText(search, ' UP-20 ');
      await t.pumpAndSettle();
      expect(names(t), [_default, _second, 'made-up-20']);
      await t.enterText(search, 'nothing like this');
      await t.pumpAndSettle();
      expect(names(t), [_default, _second]);
      expect(find.text('Nothing found'), findsOneWidget);

      await t.enterText(search, 'made-up-12');
      await t.pumpAndSettle();
      await tapOn(t, row('made-up-12').last);
      expect(chosenAi(store).model, 'made-up-12');
    });
  });

  group('another provider', () {
    Future<Store> change(WidgetTester t, String title, {String? model}) async {
      FlutterSecureStorage.setMockInitialValues({..._keys});
      final store = readyStore()..setSetting(Setting.model, model);
      await pumpApp(t, home: const AiSettingsScreen(), store: store);
      await tapOn(t, row('Provider'));
      await tapOn(t, row(title));
      return store;
    }

    testWidgets('takes its own model', (t) async {
      final store = await change(t, 'OpenAI', model: _own);
      expect(store.setting(Setting.model), isNull);
      expect(chosenAi(store), (
        provider: AiProvider.openai,
        model: AiProvider.openai.models.first,
      ));
    });

    testWidgets('the same one keeps the model', (t) async {
      final store = await change(t, 'Google Gemini', model: _own);
      expect(chosenAi(store), (provider: AiProvider.google, model: _own));
    });
  });

  for (final language in ['en', 'ru']) {
    for (final brightness in Brightness.values) {
      for (final scale in [1.0, 1.5, 3.0]) {
        testWidgets('no overflow, $language, x$scale, ${brightness.name}', (
          t,
        ) async {
          final semantics = t.ensureSemantics();
          final long = longPhrase.replaceAll(' ', '-');
          expect((longWord.length, long.length), (40, 80));
          Future<void> check() async {
            await expectLater(t, meetsGuideline(iOSTapTargetGuideline));
            await expectLater(t, meetsGuideline(labeledTapTargetGuideline));
          }

          var answer = Response('{}', 500);
          await open(
            t,
            model: long,
            height: 640,
            textScale: scale,
            brightness: brightness,
            language: language,
            respond: (_) async => answer,
          );
          await check();
          final again = button(language == 'en' ? 'Try again' : 'Повторить');
          await scrollTo(t, again);
          await check();
          answer = _list([longWord, for (var i = 0; i < 20; i++) 'made-up-$i']);
          await tapOn(t, again);
          await check();
          for (final finder in [row(long), search, row(longWord)]) {
            await scrollTo(t, finder);
            expect(finder.hitTestable(), findsOneWidget);
            await check();
          }
          semantics.dispose();
        });
      }
    }
  }

  testWidgets('the title keeps its word whole with very large text', (t) async {
    // The default test font is much wider than the real one.
    await open(t, textScale: 3, language: 'ru', keys: const {});
    final title = t.renderObject<RenderParagraph>(
      find.descendant(
        of: find.text('Рекомендуем'),
        matching: find.byType(RichText),
      ),
    );
    expect(
      title.getMinIntrinsicWidth(double.infinity),
      lessThanOrEqualTo(title.constraints.maxWidth),
    );
  });

  testWidgets('the icon of a note goes above very large text', (t) async {
    for (final (scale, isAbove) in [(1.6, false), (1.7, true)]) {
      await pumpApp(
        t,
        home: const Center(child: Note.warning('Made up words')),
        textScale: scale,
      );
      final icon = t.getRect(find.byType(AppIcon));
      final text = t.getRect(find.byType(RichText).last);
      expect(icon.bottom <= text.top, isAbove);
      expect(icon.right <= text.left, !isAbove);
    }
  });
}
