import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:openpagelex/data/schema.dart';
import 'package:sqlite3/sqlite3.dart';

const _first = 'CREATE TABLE fruit (name TEXT NOT NULL) STRICT;';
const _second =
    "ALTER TABLE fruit ADD COLUMN color TEXT NOT NULL DEFAULT 'red';";

int _appId(Database db) =>
    db.select('PRAGMA application_id').single.values.single! as int;

List<String> _tables(Database db) => [
  for (final row in db.select(
    "SELECT name FROM sqlite_schema WHERE type = 'table' ORDER BY name",
  ))
    row['name'] as String,
];

void main() {
  late Directory dir;
  late String path;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('openpagelex');
    path = '${dir.path}/test.db';
  });
  tearDown(() => dir.deleteSync(recursive: true));

  /// Opens the test file, closes it after [body].
  T withFile<T>(T Function(Database db) body) {
    final db = sqlite3.open(path);
    try {
      return body(db);
    } finally {
      db.close();
    }
  }

  test('creates all tables in a new file and opens it again', () {
    withFile((db) {
      migrate(db);
      expect(_appId(db), applicationId);
      expect(db.userVersion, schemaMigrations.length);
      expect(_tables(db), [
        'answer',
        'card',
        'day',
        'draft',
        'hint_language',
        'item',
        'lesson',
        'lesson_text',
        'setting',
        'translation',
      ]);
      db.execute("INSERT INTO setting VALUES ('model', 'test')");
    });
    withFile((db) {
      migrate(db);
      expect(db.select('SELECT * FROM setting'), hasLength(1));
      expect(
        db.select('PRAGMA foreign_keys').single.values.single,
        1,
        reason: 'foreign keys are off by default on every connection',
      );
    });
  });

  test('a migration keeps the data', () {
    withFile((db) {
      migrate(db, migrations: [_first]);
      db.execute("INSERT INTO fruit VALUES ('blumo')");
    });
    withFile((db) {
      migrate(db, migrations: [_first, _second]);
      expect(db.userVersion, 2);
      expect(db.select('SELECT * FROM fruit').single, {
        'name': 'blumo',
        'color': 'red',
      });
    });
  });

  test('a migration that rebuilds a table keeps the rows that refer to it', () {
    const tables =
        'CREATE TABLE tree (id INTEGER PRIMARY KEY) STRICT;'
        'CREATE TABLE leaf (tree_id INTEGER REFERENCES tree (id) ON DELETE CASCADE) STRICT;';
    const rebuild =
        'CREATE TABLE tree_new (id INTEGER PRIMARY KEY, name TEXT) STRICT;'
        'INSERT INTO tree_new (id) SELECT id FROM tree;'
        'DROP TABLE tree;'
        'ALTER TABLE tree_new RENAME TO tree;';
    withFile((db) {
      migrate(db, migrations: [tables]);
      db.execute('INSERT INTO tree VALUES (1); INSERT INTO leaf VALUES (1);');
    });
    withFile((db) {
      migrate(db, migrations: [tables, rebuild]);
      expect(db.select('SELECT * FROM leaf'), hasLength(1));
    });
  });

  test('a failed migration leaves the previous version', () {
    withFile((db) {
      migrate(db, migrations: [_first]);
      expect(
        () => migrate(
          db,
          migrations: [_first, '$_second SELECT * FROM nothing;'],
        ),
        throwsA(isA<SqliteException>()),
      );
      expect(db.userVersion, 1);
      expect(
        db.select("SELECT name FROM pragma_table_info('fruit')"),
        hasLength(1),
      );
    });
  });

  group('refuses and does not change', () {
    void expectRefused() {
      final before = File(path).readAsBytesSync();
      withFile(
        (db) => expect(
          () => migrate(db),
          throwsA(isA<UnsupportedDatabaseException>()),
        ),
      );
      expect(File(path).readAsBytesSync(), before);
    }

    test('a file of another app', () {
      withFile((db) => db.execute('PRAGMA application_id = 42'));
      expectRefused();
    });

    test('a file with tables but without our mark', () {
      withFile((db) => db.execute(_first));
      expectRefused();
    });

    test('a file with a version but without our mark', () {
      withFile((db) => db.userVersion = 1);
      expectRefused();
    });

    test('a file of a newer version', () {
      withFile((db) {
        migrate(db);
        db.userVersion = schemaMigrations.length + 1;
      });
      expectRefused();
    });
  });
}
