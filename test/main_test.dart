import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openpagelex/data/schema.dart';
import 'package:openpagelex/main.dart';
import 'package:sqlite3/sqlite3.dart';

import 'helpers.dart';

const _newer = {
  'en': (
    'A newer app version is needed',
    'Update OpenPagelex and open it again. Your data has not changed.',
  ),
  'ru': (
    'Нужна новая версия приложения',
    'Обновите OpenPagelex и откройте снова. Ваши данные не изменились.',
  ),
};
const _error = {
  'en': (
    'Can’t open your data',
    'Close the app and open it again. '
        'Don’t delete it: your data would be deleted with it.',
  ),
  'ru': (
    'Не получилось открыть ваши данные',
    'Закройте приложение и откройте его снова. '
        'Не удаляйте его: вместе с ним удалятся ваши данные.',
  ),
};

Future<Database> _newerDatabase() async {
  final db = sqlite3.openInMemory();
  migrate(db);
  db.userVersion = schemaMigrations.length + 1;
  return db;
}

Future<Database> _foreignDatabase() async =>
    sqlite3.openInMemory()..execute('CREATE TABLE fruit (name)');

Future<Database> _damagedDatabase() async {
  final dir = Directory.systemTemp.createTempSync('openpagelex');
  addTearDown(() => dir.deleteSync(recursive: true));
  final file = File('${dir.path}/test.db')
    ..writeAsStringSync('made up words ' * 1000);
  return sqlite3.open(file.path);
}

Future<Database> _fullDisk() async =>
    sqlite3.openInMemory()..execute('PRAGMA max_page_count = 2');

Future<Database> _noFolder() async =>
    throw const FileSystemException('No space left on device');

void main() {
  testWidgets('a good database opens the app', (t) async {
    final app = await startApp(
      testLanguages,
      () async => sqlite3.openInMemory(),
      () async => newFolder(),
      () async => newFolder(),
    );
    await pumpApp(t, app: app);
    expect(find.text('What language are you learning?'), findsOneWidget);
  });

  testWidgets('photos and recordings stay when the data cannot be opened', (
    t,
  ) async {
    final folder = newFolder();
    final photo = File('${folder.path}/drafts/5/1')
      ..createSync(recursive: true);
    final recording = File('${folder.path}/voice/5-260ab711.wav')
      ..createSync(recursive: true);
    await startApp(
      testLanguages,
      _damagedDatabase,
      () async => folder,
      () async => newFolder(),
    );
    expect(t.takeException(), isNotNull);
    expect((photo.existsSync(), recording.existsSync()), (true, true));

    // They have no draft and no word in a good database.
    await startApp(
      testLanguages,
      () async => sqlite3.openInMemory(),
      () async => folder,
      () async => newFolder(),
    );
    expect((photo.existsSync(), recording.existsSync()), (false, false));
  });

  testWidgets('unfinished backups and copies are deleted at the start', (
    t,
  ) async {
    final folder = newFolder(), cache = newFolder();
    final copy = File('${cache.path}/pdf/copy1.pdf')
      ..createSync(recursive: true);
    final file = File('${folder.path}/backup/import/backup')
      ..createSync(recursive: true);
    await startApp(
      testLanguages,
      () async => sqlite3.openInMemory(),
      () async => folder,
      () async => cache,
    );
    expect((file.existsSync(), copy.existsSync()), (false, false));
  });

  for (final (name, openDatabase, texts) in [
    ('a newer database', _newerDatabase, _newer),
    ('a database of another app', _foreignDatabase, _error),
    ('a damaged file', _damagedDatabase, _error),
    ('no space for the schema', _fullDisk, _error),
    ('no space for the folder', _noFolder, _error),
  ]) {
    testWidgets('$name is explained and logged', (t) async {
      final app = await startApp(
        testLanguages,
        openDatabase,
        () async => newFolder(),
        () async => newFolder(),
      );
      expect(t.takeException(), isNotNull);
      await pumpApp(t, app: app);
      expect(find.text(texts['en']!.$1), findsOneWidget);
      expect(find.text(texts['en']!.$2), findsOneWidget);
    });
  }

  for (final locale in ['en', 'ru']) {
    for (final brightness in Brightness.values) {
      for (final scale in [1.0, 3.0]) {
        testWidgets('texts fit, $locale, ${brightness.name}, text x$scale', (
          t,
        ) async {
          t.platformDispatcher.localesTestValue = [Locale(locale)];
          for (final (openDatabase, texts) in [
            (_newerDatabase, _newer),
            (_foreignDatabase, _error),
          ]) {
            final app = await startApp(
              testLanguages,
              openDatabase,
              () async => newFolder(),
              () async => newFolder(),
            );
            t.takeException();
            await t.pumpWidget(const SizedBox());
            await pumpApp(
              t,
              app: app,
              textScale: scale,
              brightness: brightness,
            );
            expect(find.text(texts[locale]!.$1), findsOneWidget);

            final position = t
                .state<ScrollableState>(find.byType(Scrollable).first)
                .position;
            position.jumpTo(position.maxScrollExtent);
            await t.pumpAndSettle();
            expect(
              t.getBottomLeft(find.text(texts[locale]!.$2)).dy,
              lessThanOrEqualTo(640 - 30),
              reason: 'the last line can be scrolled above the system bar',
            );
          }
        });
      }
    }
  }
}
