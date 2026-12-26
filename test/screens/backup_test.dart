import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openpagelex/data/backup.dart';
import 'package:openpagelex/data/draft_photos.dart';
import 'package:openpagelex/data/models.dart';
import 'package:openpagelex/data/schema.dart';
import 'package:openpagelex/data/store.dart';
import 'package:openpagelex/screens/lesson.dart';
import 'package:openpagelex/theme/theme.dart';
import 'package:openpagelex/widgets/app_button.dart';
import 'package:openpagelex/widgets/dialogs.dart';
import 'package:openpagelex/widgets/row_group.dart';
import 'package:sqlite3/sqlite3.dart';

import '../helpers.dart';

void main() {
  late Directory folder;
  late Store store;
  late DraftPhotos photos;
  late FakePicker picker;
  late FakeSystemFiles files;

  setUp(() {
    folder = newFolder();
    store = Store(sqlite3.open('${folder.path}/test.db'), now: testNow)
      ..setUpLanguages(learning: 'xx', hints: ['yy']);
    addTearDown(() => store.dispose());
    picker = FakePicker();
    photos = testPhotos(
      store,
      folder: Directory('${folder.path}/drafts'),
      picker: picker,
    );
    files = FakeSystemFiles();
  });

  /// A backup with [lessons] of one word each, made on December 20, 2029.
  List<int> made({int lessons = 1, String? sql}) {
    final other = readyStore(now: () => DateTime(2029, 12, 20));
    for (var i = 0; i < lessons; i++) {
      other.createLesson('Restored $i', const [ItemInput('nova')]);
    }
    final file = File('${newFolder().path}/a');
    other.exportTo(file);
    if (sql != null) {
      sqlite3.open(file.path)
        ..execute(sql)
        ..close();
    }
    return file.readAsBytesSync();
  }

  /// Files are checked in real time, which stands still in a widget test.
  Future<void> settle(WidgetTester t) async {
    for (var i = 0; i < 400; i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)),
      );
      await t.pump(const Duration(milliseconds: 50));
      if (i > 5 && find.byType(CupertinoActivityIndicator).evaluate().isEmpty) {
        break;
      }
    }
    await t.pumpAndSettle();
  }

  Future<void> tap(WidgetTester t, String text) async {
    await scrollTo(t, find.text(text));
    final finder = find.text(text).last;
    await t.ensureVisible(finder);
    await t.pumpAndSettle();
    await t.tap(finder);
    await settle(t);
  }

  Future<void> open(
    WidgetTester t, {
    double textScale = 1,
    Brightness brightness = Brightness.light,
  }) async {
    await pumpApp(
      t,
      store: store,
      photos: photos,
      backup: Backup(
        Directory('${folder.path}/backup'),
        store,
        files: files,
        now: testNow,
      ),
      textScale: textScale,
      brightness: brightness,
    );
    await t.tap(find.text('Settings').last);
    await t.pumpAndSettle();
  }

  /// Nothing has to be scrolled to see it.
  void expectAboveMenu(WidgetTester t, Finder finder) {
    expect(finder.hitTestable(), findsOneWidget);
    final screen = t.view.physicalSize.height / t.view.devicePixelRatio;
    expect(t.getRect(finder).top, greaterThanOrEqualTo(0));
    expect(
      t.getRect(finder).bottom,
      lessThanOrEqualTo(screen - Sizes.menu - t.view.viewPadding.bottom),
    );
  }

  for (final brightness in Brightness.values) {
    testWidgets('the spinner is seen, ${brightness.name}', (t) async {
      files.toOpen = made();
      await open(t, brightness: brightness);
      await scrollTo(t, find.text('Restore from a file'));
      await t.tap(find.text('Restore from a file'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 300));
      final c = AppTheme.of(t.element(find.byType(CupertinoActivityIndicator)));
      expectSpinnerIsSeen(t, c.surf, radius: Sizes.spinner);
      expect(
        find.ancestor(
          of: find.byType(CupertinoActivityIndicator),
          matching: find.byWidgetPredicate(
            (w) => switch (w) {
              DecoratedBox(:final BoxDecoration decoration) =>
                decoration.color == c.surf,
              _ => false,
            },
          ),
        ),
        findsOneWidget,
      );
      await settle(t);
    });
  }

  group('saving', () {
    for (final button in ['Save to files', 'Share']) {
      testWidgets('"$button" shows the new date', (t) async {
        files.result = true;
        await open(t);
        await scrollTo(t, find.textContaining('No copy yet.'));
        expect(find.textContaining('No copy yet.'), findsOneWidget);
        await tap(t, 'Save a copy');
        expect(find.text('Photos and voice recordings'), findsOneWidget);
        expect(files.sent, isNull);
        await tap(t, button);
        expect(files.sent, isNotNull);
        expect(find.text('Copy saved'), findsOneWidget);
        expect(find.textContaining('Last copy: today, 12:00'), findsOneWidget);
      });
    }

    testWidgets('a closed window changes nothing', (t) async {
      store.setSetting(
        Setting.exportedAt,
        '${DateTime(2029, 12, 20).millisecondsSinceEpoch}',
      );
      await open(t);
      await tap(t, 'Save a copy');
      await tap(t, 'Share');
      expect(files.sent, isNotNull);
      expect(find.text('Copy saved'), findsNothing);
      expect(find.text('Last copy: December 20, 2029.'), findsOneWidget);
    });

    testWidgets('an error is explained and can be repeated', (t) async {
      files.error = const FileSystemException('made up');
      await open(t);
      await tap(t, 'Save a copy');
      await tap(t, 'Save to files');
      expect(t.takeException(), files.error);
      expect(find.text('Can’t save the copy'), findsOneWidget);
      files
        ..error = null
        ..result = true;
      await tap(t, 'Try again');
      await tap(t, 'Save to files');
      expect(find.text('Copy saved'), findsOneWidget);
    });
  });

  for (final scale in [1.0, 3.0]) {
    testWidgets('the result is above the menu, text x$scale', (t) async {
      files
        ..toOpen = made()
        ..result = true;
      await open(t, textScale: scale);
      await tap(t, 'Save a copy');
      await tap(t, 'Save to files');
      expectAboveMenu(t, find.text('Copy saved'));
      expectAboveMenu(t, find.textContaining('Last copy: today'));

      await tap(t, 'Restore from a file');
      await tap(t, 'Replace');
      expectAboveMenu(t, find.text('Data restored'));
      expectAboveMenu(t, find.text('Last copy: December 20, 2029.'));
      expect(find.text('Copy saved'), findsNothing);
    });
  }

  group('restoring', () {
    testWidgets('replaces everything after a question and closes the screens '
        'of old data', (t) async {
      store.createLesson('Old lesson', const [ItemInput('blumo')]);
      files.toOpen = made(lessons: 2);
      await open(t);
      await t.tap(find.text('Lessons').last);
      await t.pumpAndSettle();
      await tapOn(t, find.text('Old lesson'));
      expect(find.byType(LessonScreen), findsOneWidget);
      await t.tap(find.text('Settings').last);
      await t.pumpAndSettle();

      await tap(t, 'Restore from a file');
      expect(find.text('December 20, 2029'), findsOneWidget);
      for (final title in ['Lessons', 'Words']) {
        expect(t.widget<AppRow>(find.widgetWithText(AppRow, title)).value, '2');
      }
      expect(find.textContaining('draft'), findsNothing);
      expect(store.lessons().single.title, 'Old lesson');

      await tap(t, 'Replace');
      expect(store.lessons().map((l) => l.title), ['Restored 0', 'Restored 1']);
      await scrollTo(t, find.text('Last copy: December 20, 2029.'));
      expect(find.text('Last copy: December 20, 2029.'), findsOneWidget);
      await t.tap(find.text('Lessons').last);
      await t.pumpAndSettle();
      expect(find.byType(LessonScreen, skipOffstage: false), findsNothing);
      expect(find.text('Restored 0').hitTestable(), findsOneWidget);
    });

    testWidgets('nothing changes without "Replace", also after saving a copy '
        'first', (t) async {
      files
        ..toOpen = made()
        ..result = true;
      await open(t);
      await tap(t, 'Restore from a file');
      final question = find.byType(AppSheet);
      final saved = find.descendant(
        of: question,
        matching: find.text('Copy saved'),
      );

      files.result = false;
      await tap(t, 'Save a copy first');
      await tap(t, 'Save to files');
      expect(find.text('Replace everything with this copy?'), findsOneWidget);
      expect(saved, findsNothing);

      files.result = true;
      await tap(t, 'Save a copy first');
      await tap(t, 'Save to files');
      expect(files.sent, isNotNull);
      expect(find.text('Replace everything with this copy?'), findsOneWidget);
      expect(saved, findsOneWidget);
      expect(find.text('Save a copy first'), findsNothing);
      for (final line in find.byType(Hairline).hitTestable().evaluate()) {
        expect(line.size!.width, greaterThan(200));
      }
      await tap(t, 'Cancel');
      expect(store.lessons(), isEmpty);
      expect(Directory('${folder.path}/backup/import').existsSync(), isFalse);
    });

    testWidgets('deletes the draft with its photos and says so', (t) async {
      picker.pictures.addAll([testPicture(), testPicture()]);
      final draft = (await t.runAsync(() => photos.pick(.gallery)))!;
      files.toOpen = made();
      await open(t);
      await tap(t, 'Restore from a file');
      expect(
        find.textContaining('including the draft with 2 photos'),
        findsOneWidget,
      );
      expect(photos.of(draft), hasLength(2));
      await tap(t, 'Replace');
      expect(store.drafts(), isEmpty);
      expect(photos.of(draft), isEmpty);
    });

    testWidgets('warns about a draft entered by hand, not about photos', (
      t,
    ) async {
      store.saveManualDraft(null, 'Lesson 1', const []);
      files.toOpen = made();
      await open(t);
      await tap(t, 'Restore from a file');
      expect(find.textContaining('including the draft.'), findsOneWidget);
      expect(find.textContaining('photo'), findsNothing);
    });

    testWidgets('a bad file is explained, another one can be chosen', (
      t,
    ) async {
      files.toOpen = [1, 2, 3];
      await open(t);
      await tap(t, 'Restore from a file');
      expect(t.takeException(), isA<UnsupportedDatabaseException>());
      expect(find.text('Can’t open this file'), findsOneWidget);
      expect(find.textContaining('It is damaged'), findsOneWidget);
      files.toOpen = made();
      await tap(t, 'Choose another file');
      expect(find.text('Replace everything with this copy?'), findsOneWidget);
    });

    for (final (error, text) in const [
      (FileSystemException('made up'), 'If it is in the cloud'),
      (FileSystemException('', '', OSError('', 28)), 'Free up some space'),
    ]) {
      testWidgets('a file that cannot be read: "$text"', (t) async {
        files.readError = error;
        await open(t);
        await tap(t, 'Restore from a file');
        expect(t.takeException(), error);
        expect(find.textContaining(text), findsOneWidget);
      });
    }

    testWidgets('a newer copy asks for an update', (t) async {
      files.toOpen = made(
        sql: 'PRAGMA user_version = ${schemaMigrations.length + 1}',
      );
      await open(t);
      await tap(t, 'Restore from a file');
      expect(t.takeException(), isA<NewerDatabaseException>());
      expect(find.text('This copy needs a newer app'), findsOneWidget);
      await tap(t, 'OK');
      expect(find.text('This copy needs a newer app'), findsNothing);
    });

    testWidgets('no chosen file means no question', (t) async {
      await open(t);
      await tap(t, 'Restore from a file');
      expect(find.byType(AppButton), findsNothing);
    });
  });

  for (final locale in ['en', 'ru']) {
    for (final scale in [1.0, 3.0]) {
      testWidgets('texts fit, $locale, text x$scale', (t) async {
        t.platformDispatcher.localesTestValue = [Locale(locale)];
        final (save, restore, settings) = locale == 'en'
            ? ('Save a copy', 'Restore from a file', 'Settings')
            : ('Сохранить копию', 'Восстановить из файла', 'Настройки');
        store.createDraft();
        files.toOpen = made();
        await pumpApp(
          t,
          store: store,
          photos: photos,
          backup: Backup(
            Directory('${folder.path}/backup'),
            store,
            files: files,
          ),
          textScale: scale,
        );
        await t.tap(find.text(settings).last);
        await t.pumpAndSettle();
        await tap(t, save);
        await tap(t, locale == 'en' ? 'Cancel' : 'Отмена');
        await tap(t, restore);
        if (locale == 'ru') expect(find.text('20 декабря 2029'), findsOne);
        await tap(t, locale == 'en' ? 'Cancel' : 'Отмена');
        files.toOpen = [1];
        await tap(t, restore);
        expect(t.takeException(), isA<UnsupportedDatabaseException>());
      });
    }
  }
}
