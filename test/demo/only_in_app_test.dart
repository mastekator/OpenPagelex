import 'dart:io';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openpagelex/ai/ai_keys.dart';
import 'package:openpagelex/ai/providers.dart';
import 'package:openpagelex/app.dart';
import 'package:openpagelex/app_scope.dart';
import 'package:openpagelex/data/backup.dart';
import 'package:openpagelex/data/languages.dart';
import 'package:openpagelex/data/models.dart';
import 'package:openpagelex/data/store.dart';
import 'package:openpagelex/demo/escape.dart';
import 'package:openpagelex/demo/lesson.dart';
import 'package:openpagelex/demo/only_in_app.dart';
import 'package:openpagelex/screens/lesson.dart';
import 'package:openpagelex/screens/lesson_text.dart';
import 'package:openpagelex/screens/settings.dart';
import 'package:openpagelex/widgets/dialogs.dart';
import 'package:openpagelex/widgets/key_editor.dart';
import 'package:sqlite3/sqlite3.dart';

import '../helpers.dart';

const _title = 'This part is in the app';
const _back = 'Back to the demo';

void main() {
  late Store store;
  late int installs, leaves;

  setUp(() {
    installs = leaves = 0;
    final random = Random(1);
    store = demoStore(
      sqlite3.openInMemory(),
      File('site/demo/lesson.json').readAsStringSync(),
      recorded: const [],
      now: testNow,
      newId: () => random.nextInt(1 << 32),
    );
    addTearDown(store.dispose);
  });

  /// The app as `lib/demo/main.dart` puts it together.
  Future<void> pumpDemo(
    WidgetTester t, {
    Widget home = const Home(),
    double textScale = 1,
    double height = 2000,
    Brightness brightness = Brightness.light,
  }) async {
    FakePhoneVoice(
      voices: [
        {...FakePhoneVoice.xaxa, 'language': store.learningLanguage},
      ],
    );
    reduceMotion(t, true);
    final languages = Languages.parse(
      File('assets/languages.json').readAsStringSync(),
    );
    await pumpApp(
      t,
      height: height,
      textScale: textScale,
      brightness: brightness,
      app: AppScope(
        now: testNow,
        store: store,
        photos: testPhotos(store),
        backup: Backup(newFolder(), store),
        languages: languages,
        keys: const AiKeys(),
        ai: testAi(),
        speech: testSpeech(store),
        sounds: testSounds(store),
        haptics: testHaptics(store),
        tellOnlyInApp: (context) =>
            showOnlyInApp(context, install: () => installs++),
        child: EscapeToSite(
          onLeave: () => leaves++,
          child: OpenPagelexApp(home: home),
        ),
      ),
    );
  }

  /// By its text, or by its label if it is an icon.
  Finder entryOf(String label) {
    final text = find.text(label).hitTestable();
    return text.evaluate().isEmpty
        ? find.bySemanticsLabel(label).hitTestable()
        : text;
  }

  Future<void> tap(WidgetTester t, String label) async {
    await t.tap(entryOf(label).last);
    await t.pumpAndSettle();
  }

  Future<void> press(WidgetTester t, LogicalKeyboardKey key) async {
    await t.sendKeyEvent(key);
    await t.pumpAndSettle();
  }

  /// Every one of [entries] shows the message and nothing else, and leaves the page as it was.
  Future<void> expectClosed(WidgetTester t, List<String> entries) async {
    for (final entry in entries) {
      await tap(t, entry);
      expect(find.text(_title), findsOneWidget, reason: entry);
      expect(find.byType(KeyEditor), findsNothing, reason: entry);
      expect(t.takeException(), isNull, reason: entry);
      await tap(t, _back);
      expect(find.text(_title), findsNothing, reason: entry);
      expect(entryOf(entry), findsWidgets, reason: entry);
    }
    expect((installs, leaves), (0, 0));
  }

  const files = ['Take a photo', 'Choose from library', 'Choose from a PDF'];

  testWidgets('a new lesson takes no files, only words by hand', (t) async {
    await pumpDemo(t);
    await tap(t, 'Lessons');
    await tap(t, 'New lesson');
    await expectClosed(t, files);
    await tap(t, 'Enter words by hand');
    expect(find.text(_title), findsNothing);
  });

  testWidgets('a lesson gets no files and no new texts', (t) async {
    final id = store.lessons().single.id;
    await pumpDemo(t, home: LessonScreen(id));
    // The app offers texts only with a saved key.
    expect(find.text('Create texts'), findsNothing);
    await tap(t, 'Texts · 1');
    await expectClosed(t, ['New text']);
    await tap(t, 'Lesson actions');
    await tap(t, 'Add words from pages');
    await expectClosed(t, files);
  });

  testWidgets('a text is not written again', (t) async {
    final id = store.lessons().single.id;
    await pumpDemo(
      t,
      home: LessonTextScreen(
        id,
        const [testStory],
        author: (provider: AiProvider.values.first, model: 'made-up'),
      ),
    );
    await expectClosed(t, ['Rewrite']);
  });

  testWidgets('the settings have no AI, voice and backup', (t) async {
    await pumpDemo(t, home: const SettingsScreen());
    await expectClosed(t, [
      'Photos and texts',
      'Voice',
      'Save a copy',
      'Restore from a file',
    ]);
    // Nothing here vibrates, and nothing tells about it.
    expect(find.text('Vibration'), findsNothing);
  });

  testWidgets('"Install the app" closes the message and leads to the site', (
    t,
  ) async {
    await pumpDemo(t, home: const SettingsScreen());
    await tap(t, 'Voice');
    await tap(t, 'Install the app');
    expect(find.text(_title), findsNothing);
    expect((installs, leaves), (1, 0));
  });

  testWidgets('a tap above the message closes only the message', (t) async {
    await pumpDemo(t);
    await tap(t, 'Lessons');
    await tap(t, 'New lesson');
    await tap(t, files.first);
    await t.tapAt(const Offset(160, 60));
    await t.pumpAndSettle();
    expect(find.text(_title), findsNothing);
    expect(find.text(files.first), findsOneWidget);
  });

  group('Esc', () {
    const escape = LogicalKeyboardKey.escape;

    testWidgets('closes panels one by one, then leaves', (t) async {
      await pumpDemo(t);
      await tap(t, 'Lessons');
      await tap(t, 'New lesson');
      await tap(t, files.first);
      await press(t, escape);
      expect(find.text(_title), findsNothing);
      expect(find.text(files.first), findsOneWidget);
      await press(t, escape);
      expect(find.text(files.first), findsNothing);
      expect(leaves, 0);
      await press(t, escape);
      await press(t, escape);
      expect(leaves, 2);
    });

    testWidgets('closes a question too', (t) async {
      await pumpDemo(t, home: const SettingsScreen());
      showAppAlert<void>(
        t.element(find.text('Voice')),
        title: 'Sure?',
        buttons: (_) => const [],
      ).ignore();
      await t.pumpAndSettle();
      expect(find.text('Sure?'), findsOneWidget);
      await press(t, escape);
      expect(find.text('Sure?'), findsNothing);
      expect(leaves, 0);
    });

    testWidgets('leaves a screen of the app open', (t) async {
      await pumpDemo(t);
      await tap(t, 'Lessons');
      await tap(t, store.lessons().single.title);
      expect(find.byType(LessonScreen), findsOneWidget);
      await press(t, escape);
      expect(find.byType(LessonScreen), findsOneWidget);
      expect(leaves, 1);
    });
  });

  for (final language in ['en', 'ru']) {
    for (final scale in [1.0, 2.0, 3.1]) {
      for (final brightness in Brightness.values) {
        testWidgets('the message fits: $language $scale ${brightness.name}', (
          t,
        ) async {
          store.setSetting(Setting.interfaceLanguage, language);
          await pumpDemo(
            t,
            home: const SettingsScreen(),
            textScale: scale,
            height: 568,
            brightness: brightness,
          );
          showOnlyInApp(
            t.element(find.byType(SettingsScreen)),
            install: () => installs++,
          ).ignore();
          await t.pumpAndSettle();
          expect(t.takeException(), isNull);
          final back = find.text(language == 'ru' ? 'Вернуться в демо' : _back);
          await scrollTo(t, back);
          await t.tap(back);
          await t.pumpAndSettle();
          expect(back, findsNothing);
        });
      }
    }
  }
}
