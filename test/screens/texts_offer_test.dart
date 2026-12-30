import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:openpagelex/ai/ai_keys.dart';
import 'package:openpagelex/data/models.dart';
import 'package:openpagelex/data/store.dart';
import 'package:openpagelex/screens/lesson_text.dart';
import 'package:openpagelex/screens/new_text.dart';
import 'package:openpagelex/screens/texts_offer.dart';
import 'package:openpagelex/screens/voice_download_card.dart';
import 'package:openpagelex/widgets/app_button.dart';
import 'package:openpagelex/widgets/segments.dart';
import 'package:sqlite3/sqlite3.dart';

import '../helpers.dart';
import 'lesson_text_test.dart' show answer, saved, seriesAnswer, words;

/// Every reading waits until the test ends it.
class _SlowKeys extends AiKeys {
  final readings = <(KeySlot, Completer<String?>)>[];

  @override
  Future<String?> read(KeySlot slot) {
    if (slot == KeySlot.voice) return Future.value();
    final reading = Completer<String?>();
    readings.add((slot, reading));
    return reading.future;
  }
}

void main() {
  final block = find.byType(TextsOffer);
  final newText = find.text('New text');
  late List<http.Request> sent;

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({'google': 'key-1'});
    sent = [];
  });

  Future<Store> open(
    WidgetTester t, {
    Store? into,
    List<ItemInput> items = words,
    bool hasOldText = false,
    AiKeys keys = const AiKeys(),
    http.Response Function()? respond,
    double height = 640,
  }) async {
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('openpagelex/screen'),
      (call) async => null,
    );
    final store = into ?? readyStore();
    final id = store.createLesson('Lesson 1', items);
    if (hasOldText) store.addText(id, saved);
    await pumpApp(
      t,
      store: store,
      keys: keys,
      height: height,
      respond: (request) async {
        sent.add(request);
        return respond!();
      },
    );
    expect(block, findsNothing, reason: 'not on "Today"');
    await tapOn(t, find.text('Lessons').last);
    await tapOn(t, find.text('Lesson 1'));
    return store;
  }

  Future<void> toTab(WidgetTester t, String name) =>
      tapOn(t, find.text(name).last);

  Future<void> back(WidgetTester t) async {
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
  }

  Future<void> send(WidgetTester t) async {
    await tapOn(t, find.text('Next'));
    await tapOn(t, find.text('Send'));
    expect(find.byType(LessonTextScreen), findsOne);
  }

  Future<int> tab(WidgetTester t) async {
    await scrollTo(t, find.byType(Segments));
    return t.widget<Segments>(find.byType(Segments)).selected;
  }

  testWidgets('is over both tabs of a new lesson, sends nothing by itself', (
    t,
  ) async {
    await open(t);
    expect(block, findsOne);
    expect(find.textContaining('To get them, the AI writes'), findsOne);
    await tapOn(t, find.text('Texts · 0'));
    expect(block, findsOne);
    expect(find.textContaining('No texts yet'), findsNothing);
    await scrollTo(t, newText);
    expect(newText, findsOne);
    expect(
      t.getBottomLeft(block).dy,
      lessThan(t.getTopLeft(find.byType(Segments)).dy),
    );
    await tapOn(t, find.text('Create texts'));
    expect(find.byType(NewTextScreen), findsOne);
    expect(sent, isEmpty);
  });

  testWidgets('its button looks like the one of the words to fix', (t) async {
    await open(t);
    final [create, decline] = [
      for (final label in ['Create texts', 'Not now'])
        t.widget<AppButton>(find.widgetWithText(AppButton, label)),
    ];
    expect((create.kind, create.isSmall), (AppButtonKind.secondary, true));
    expect(decline.kind, AppButtonKind.quiet);
  });

  testWidgets('"Not now" removes it from this lesson only', (t) async {
    final store = await open(t);
    final other = store.createLesson('Lesson 2', words);
    await tapOn(t, find.text('Not now'));
    expect(block, findsNothing);
    await tapOn(t, find.text('Texts · 0'));
    expect(find.textContaining('No texts yet'), findsOne);
    expect(newText, findsOne);
    expect(store.offersTexts(other), isTrue);
    await back(t);
    await tapOn(t, find.text('Lesson 1'));
    expect(block, findsNothing);
    await back(t);
    await tapOn(t, find.text('Lesson 2'));
    expect(block, findsOne);
  });

  testWidgets('stays when a full phone cannot keep "Not now"', (t) async {
    final db = sqlite3.openInMemory();
    final full = Store(db, now: testNow)
      ..setUpLanguages(learning: 'xx', hints: ['yy']);
    addTearDown(full.dispose);
    await open(t, into: full);
    fillDatabase(db);
    await tapOn(t, find.text('Not now'));
    expect(find.text('Not enough space on the phone'), findsOne);
    await tapOn(t, find.text('OK'));
    expect(block, findsOne);
  });

  testWidgets('older texts: says that a new one is needed', (t) async {
    await open(t, hasOldText: true);
    expect(find.textContaining('you need a new one'), findsOne);
    expect(find.textContaining('To get them, the AI writes'), findsNothing);
  });

  testWidgets('a lesson without words has none', (t) async {
    await open(t, items: const []);
    expect(block, findsNothing);
  });

  testWidgets('a text that is not saved changes nothing, a saved one does', (
    t,
  ) async {
    final store = await open(t, respond: () => answer('Aba.', words: [1]));
    await tapOn(t, find.text('Create texts'));
    await send(t);
    await back(t);
    await tapOn(t, find.text('Don’t save'));
    expect(await tab(t), 0);
    expect(block, findsOne);

    await tapOn(t, find.text('Create texts'));
    await send(t);
    await tapOn(t, find.text('Save to lesson'));
    await back(t);
    expect(await tab(t), 1);
    expect(block, findsNothing);
    final lesson = store.lessons().single.id;
    store.addItems(lesson, const [ItemInput('obo')]);
    await t.pumpAndSettle();
    expect(block, findsNothing);

    // The user may look at the words again.
    await tapOn(t, find.textContaining('Words · '));
    expect(await tab(t), 0);
    store.deleteText(store.texts(lesson).single.id!);
    await t.pumpAndSettle();
    expect(await tab(t), 0);
    await scrollTo(t, block);
    expect(block, findsOne);
  });

  testWidgets('a saved series opens the texts too', (t) async {
    final part = (title: 'One', text: 'Aba0.', translation: 'It rains.');
    await open(
      t,
      items: [
        for (var i = 0; i < 31; i++)
          ItemInput('aba$i', translations: {'yy': 'one$i'}),
      ],
      respond: () => seriesAnswer([part, part], words: [1]),
    );
    await tapOn(t, find.text('Create texts'));
    await send(t);
    await tapOn(t, find.text('Save all parts'));
    expect(await tab(t), 1);
    expect(find.text('Texts · 2'), findsOne);
    expect(block, findsNothing);
  });

  testWidgets('comes and goes with the key of the chosen provider', (t) async {
    FlutterSecureStorage.setMockInitialValues({'voice': 'google key-1'});
    final store = await open(t);
    expect(block, findsNothing);
    Future<void> change(void Function() what) async {
      await toTab(t, 'Settings');
      what();
      await toTab(t, 'Lessons');
    }

    await change(
      () => FlutterSecureStorage.setMockInitialValues({'google': 'key-1'}),
    );
    expect(block, findsOne);
    await change(() => store.setSetting(Setting.provider, 'openai'));
    expect(block, findsNothing);
    await change(
      () => FlutterSecureStorage.setMockInitialValues({'openai': 'key-2'}),
    );
    expect(block, findsOne);
    await change(() => FlutterSecureStorage.setMockInitialValues({}));
    expect(block, findsNothing);
  });

  group('a late answer about the key is dropped', () {
    testWidgets('after another provider is chosen', (t) async {
      final keys = _SlowKeys();
      final store = await open(t, keys: keys);
      await toTab(t, 'Settings');
      store.setSetting(Setting.provider, 'openai');
      await toTab(t, 'Lessons');
      final [first, second] = keys.readings;
      expect((first.$1, second.$1), (KeySlot.google, KeySlot.openai));
      first.$2.complete('key-1');
      await t.pumpAndSettle();
      expect(block, findsNothing);
      second.$2.complete('key-2');
      await t.pumpAndSettle();
      expect(block, findsOne);
    });

    testWidgets('after the key is read again', (t) async {
      final keys = _SlowKeys();
      await open(t, keys: keys);
      await toTab(t, 'Settings');
      await toTab(t, 'Lessons');
      keys.readings[1].$2.complete('key-1');
      await t.pumpAndSettle();
      keys.readings[0].$2.complete(null);
      await t.pumpAndSettle();
      expect(block, findsOne);
    });
  });

  testWidgets('is read in the order of the screen', (t) async {
    final semantics = t.ensureSemantics();
    await open(t, height: 1000);
    final labels = readingOrder(t);
    final places = [
      for (final start in [
        'Exercises',
        'Words in sentences',
        'Review can show',
        'Create texts',
        'Not now',
        'Words · 3',
        'Texts · 0',
      ])
        labels.indexWhere((label) => label.contains(start)),
    ];
    expect(places, isNot(contains(-1)), reason: '$labels');
    expect(places, [...places]..sort());
    semantics.dispose();
  });

  for (final width in [320.0, 393.0]) {
    for (final scale in [1.0, 1.5, 3.1]) {
      for (final locale in ['en', 'ru']) {
        testWidgets(
          'no overflow with the voice card: $locale, $width, x$scale',
          (t) async {
            FlutterSecureStorage.setMockInitialValues({
              'google': 'key-1',
              'voice': 'google key-1',
            });
            t.platformDispatcher.localesTestValue = [Locale(locale)];
            final isRu = locale == 'ru';
            for (final brightness in Brightness.values) {
              for (final isOld in [false, true]) {
                final store = readyStore();
                final id = store.createLesson('Lesson 1', [
                  ItemInput(longWord),
                  ItemInput(longPhrase),
                ]);
                if (isOld) store.addText(id, saved);
                final speech = testSpeech(store);
                await speech.setCloudOn(true);
                await t.pumpWidget(const SizedBox());
                await pumpApp(
                  t,
                  store: store,
                  speech: speech,
                  width: width,
                  textScale: scale,
                  brightness: brightness,
                );
                await toTab(t, isRu ? 'Параграфы' : 'Lessons');
                await tapOn(t, find.text('Lesson 1'));
                final card = find.byType(VoiceDownloadCard);
                for (final label
                    in isRu
                        ? ['Создать тексты', 'Не сейчас']
                        : ['Create texts', 'Not now']) {
                  await scrollTo(t, find.text(label));
                  expect(find.text(label).hitTestable(), findsOne);
                }
                await scrollTo(t, card);
                expect(t.getTopLeft(card).dy - t.getBottomLeft(block).dy, 8);
                // How long the phone may look for its voice.
                await t.pump(const Duration(seconds: 10));
              }
            }
          },
        );
      }
    }
  }

  testWidgets('without the voice card the tabs keep their distance', (t) async {
    await open(t);
    await scrollTo(t, find.byType(Segments));
    expect(
      t.getTopLeft(find.byType(Segments)).dy - t.getBottomLeft(block).dy,
      20,
    );
  });
}
