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
        'exercise_answer',
        'hint_language',
        'item',
        'lesson',
        'lesson_text',
        'sentence',
        'sentence_word',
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

  test('version 2 gives old texts the main language and no title', () {
    withFile((db) {
      migrate(db, migrations: schemaMigrations.sublist(0, 1));
      db.execute(
        "INSERT INTO hint_language VALUES ('zz', 1), ('yy', 0);"
        "INSERT INTO lesson VALUES (1, 'One', 0);"
        "INSERT INTO lesson_text VALUES (2, 1, 'body', 'text', 'short', 1, 2, 3);",
      );
    });
    withFile((db) {
      migrate(db, migrations: schemaMigrations.sublist(0, 2));
      expect(db.select('SELECT * FROM lesson_text').single, {
        'id': 2,
        'lesson_id': 1,
        'body': 'body',
        'translation': 'text',
        'length': 'short',
        'used': 1,
        'total': 2,
        'created_at': 3,
        'title': '',
        'translation_lang': 'yy',
      });
    });
  });

  test('version 3 keeps old texts as they were, without sentences', () {
    withFile((db) {
      migrate(db, migrations: schemaMigrations.sublist(0, 2));
      db.execute(
        "INSERT INTO hint_language VALUES ('yy', 0);"
        "INSERT INTO lesson VALUES (1, 'One', 0);"
        "INSERT INTO lesson_text VALUES (2, 1, 'body', 'text', 'short', 1, 2, 3, 'title', 'yy');",
      );
    });
    withFile((db) {
      migrate(db);
      expect(db.select('SELECT * FROM lesson_text').single, {
        'id': 2,
        'lesson_id': 1,
        'body': 'body',
        'translation': 'text',
        'length': 'short',
        'used': 1,
        'total': 2,
        'created_at': 3,
        'title': 'title',
        'translation_lang': 'yy',
        'woman': null,
        'man': null,
        'series': null,
        'part': null,
        'parts': null,
      });
      expect(db.select('SELECT texts_declined FROM lesson').single.values, [0]);
      expect(db.select('SELECT * FROM sentence'), isEmpty);
    });
  });

  test('version 4 keeps the share of the day', () {
    withFile((db) {
      migrate(db, migrations: schemaMigrations.sublist(0, 3));
      db.execute('INSERT INTO day VALUES (20000, 0.25)');
    });
    withFile((db) {
      migrate(db);
      expect(db.select('SELECT * FROM day').single, {
        'day': 20000,
        'min_left': 0.25,
        'done_before': 0,
        'new_before': 0,
      });
    });
  });

  test('version 5 keeps the share and the set of the day', () {
    withFile((db) {
      migrate(db, migrations: schemaMigrations.sublist(0, 4));
      db.execute('INSERT INTO day VALUES (20000, 0.25, 7)');
    });
    withFile((db) {
      migrate(db);
      expect(db.select('SELECT * FROM day').single, {
        'day': 20000,
        'min_left': 0.25,
        'done_before': 7,
        'new_before': 0,
      });
    });
  });

  test('version 6 finds the last mistake of every card', () {
    withFile((db) {
      migrate(db, migrations: schemaMigrations.sublist(0, 5));
      db.execute(
        "INSERT INTO lesson VALUES (1, 'One', 0, 0);"
        "INSERT INTO item VALUES (2, 1, 'blumo', '', 0), (3, 1, 'arbo', '', 1);"
        'INSERT INTO card VALUES '
        "(2, 'recognize', 4, 2, 0, 130, 100, 116),"
        "(2, 'recall', 2, 2, 0, 104, 100, 101),"
        "(2, 'listen', 0, 0, 0, NULL, NULL, NULL),"
        "(3, 'recognize', 0, 0, 1, 100, 100, 100);"
        'INSERT INTO answer VALUES '
        "(1, 2, 'recognize', 109, 5, 0, NULL),"
        "(2, 2, 'recognize', 100, 1, 0, 'blum'),"
        "(3, 2, 'recognize', 116, 6, 1, NULL),"
        "(4, 2, 'recall', 100, 2, 1, NULL),"
        "(5, 2, 'recall', 101, 4, 1, NULL),"
        "(6, 3, 'recognize', 100, 3, 0, NULL);",
      );
    });
    withFile((db) {
      final before = db.select('SELECT * FROM card ORDER BY rowid').rows;
      migrate(db);
      expect(db.select('SELECT * FROM card ORDER BY rowid').rows, [
        for (final (i, wrongOn) in [109, null, null, 100].indexed)
          [...before[i], wrongOn],
      ]);
      expect(db.select('SELECT * FROM answer'), hasLength(6));
    });
  });

  test('version 7 keeps the review and has no answers in exercises', () {
    const tables = ['item', 'card', 'answer'];
    List<List<List<Object?>>> rows(Database db) => [
      for (final table in tables) db.select('SELECT * FROM $table').rows,
    ];
    final before = withFile((db) {
      migrate(db, migrations: schemaMigrations.sublist(0, 6));
      db.execute(
        "INSERT INTO lesson VALUES (1, 'One', 0, 0);"
        "INSERT INTO item VALUES (2, 1, 'blumo', '', 0);"
        "INSERT INTO card VALUES (2, 'recall', 2, 2, 0, 104, 100, 101, 100);"
        "INSERT INTO answer VALUES (1, 2, 'recall', 100, 1, 0, 'blum');",
      );
      return rows(db);
    });
    withFile((db) {
      migrate(db);
      expect(rows(db), before);
      expect(db.select('SELECT * FROM exercise_answer'), isEmpty);
      expect(
        () => db.execute(
          "INSERT INTO exercise_answer VALUES (1, 2, 'recall', 100, 1, 0)",
        ),
        throwsA(isA<SqliteException>()),
        reason: 'not an exercise',
      );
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
    final newer = isA<NewerDatabaseException>();
    // SQLite itself reports some kinds of damage.
    final unusable = isNot(newer);

    void expectRefused(
      Matcher error, {
      List<String> migrations = schemaMigrations,
    }) {
      final before = File(path).readAsBytesSync();
      withFile(
        (db) =>
            expect(() => migrate(db, migrations: migrations), throwsA(error)),
      );
      expect(File(path).readAsBytesSync(), before);
      expect(dir.listSync(), hasLength(1), reason: 'no files next to it');
    }

    /// Many rows, so that the file has more pages than the ones read on opening.
    void fill(List<String> migrations, String insert) => withFile((db) {
      migrate(db, migrations: migrations);
      db.execute(
        'WITH RECURSIVE n (i) AS '
        '(SELECT 1 UNION ALL SELECT i + 1 FROM n WHERE i < 5000) $insert',
      );
    });

    /// Spoils the second half of the file, the beginning stays readable.
    void spoil() {
      final bytes = File(path).readAsBytesSync();
      bytes.fillRange(bytes.length ~/ 2, bytes.length, 0xA5);
      File(path).writeAsBytesSync(bytes);
    }

    const settings =
        "INSERT INTO setting SELECT 'key' || i, 'made up value' FROM n";

    test('a file of another app', () {
      withFile((db) => db.execute('PRAGMA application_id = 42'));
      expectRefused(allOf(isA<UnsupportedDatabaseException>(), unusable));
    });

    test('a file with tables but without our mark', () {
      withFile((db) => db.execute(_first));
      expectRefused(allOf(isA<UnsupportedDatabaseException>(), unusable));
    });

    test('a file with a version but without our mark', () {
      withFile((db) => db.userVersion = 1);
      expectRefused(allOf(isA<UnsupportedDatabaseException>(), unusable));
    });

    test('a file of a newer version', () {
      withFile((db) {
        migrate(db);
        db.userVersion = schemaMigrations.length + 1;
      });
      expectRefused(newer);
    });

    test('a damaged file of a newer version, still as newer', () {
      fill(schemaMigrations, settings);
      withFile((db) => db.userVersion = schemaMigrations.length + 1);
      spoil();
      expectRefused(newer);
    });

    test('a file that is not a database', () {
      File(path).writeAsStringSync('made up words ' * 1000);
      expectRefused(unusable);
    });

    test('a file cut in half', () {
      fill(schemaMigrations, settings);
      final bytes = File(path).readAsBytesSync();
      File(path).writeAsBytesSync(bytes.sublist(0, bytes.length ~/ 2));
      expectRefused(unusable);
    });

    test('a file with damaged pages', () {
      fill(schemaMigrations, settings);
      spoil();
      expectRefused(unusable);
    });

    test('a damaged file of an older version, before migrating it', () {
      fill([_first], "INSERT INTO fruit SELECT 'blumo' || i FROM n");
      spoil();
      expectRefused(unusable, migrations: [_first, _second]);
    });
  });
}
