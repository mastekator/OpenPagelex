import 'dart:io';

import 'sqlite.dart';

/// Marks the file as ours: "OPLX" in ASCII.
const applicationId = 0x4F504C58;

/// The migration at index N takes the schema from version N to N + 1. Never change a released one.
///
/// Ids of `lesson`, `item`, `answer`, `exercise_answer`, `lesson_text` and `draft` are random and
/// created by `Store`.
/// Times (`*_at`, `at`) are UTC milliseconds, days (`*_on`, `day`) are local calendar day numbers.
const schemaMigrations = [
  '''
CREATE TABLE setting (
  key TEXT NOT NULL PRIMARY KEY,
  value TEXT NOT NULL
) STRICT;

CREATE TABLE hint_language (
  code TEXT NOT NULL PRIMARY KEY,
  position INTEGER NOT NULL
) STRICT;

CREATE TABLE lesson (
  id INTEGER PRIMARY KEY,
  title TEXT NOT NULL CHECK (title <> ''),
  created_at INTEGER NOT NULL
) STRICT;

CREATE TABLE item (
  id INTEGER PRIMARY KEY,
  lesson_id INTEGER NOT NULL REFERENCES lesson (id) ON DELETE CASCADE,
  term TEXT NOT NULL CHECK (term <> ''),
  note TEXT NOT NULL,
  position INTEGER NOT NULL
) STRICT;
CREATE INDEX item_lesson ON item (lesson_id);

CREATE TABLE translation (
  item_id INTEGER NOT NULL REFERENCES item (id) ON DELETE CASCADE,
  lang TEXT NOT NULL REFERENCES hint_language (code) ON DELETE CASCADE,
  text TEXT NOT NULL CHECK (text <> ''),
  PRIMARY KEY (item_id, lang)
) STRICT;
CREATE INDEX translation_lang ON translation (lang);

CREATE TABLE card (
  item_id INTEGER NOT NULL REFERENCES item (id) ON DELETE CASCADE,
  direction TEXT NOT NULL CHECK (direction IN ('recognize', 'recall', 'listen')),
  step INTEGER NOT NULL DEFAULT 0,
  streak INTEGER NOT NULL DEFAULT 0,
  lapsed INTEGER NOT NULL DEFAULT 0 CHECK (lapsed IN (0, 1)),
  due_on INTEGER,
  introduced_on INTEGER,
  last_on INTEGER,
  PRIMARY KEY (item_id, direction)
) STRICT;

CREATE TABLE answer (
  id INTEGER PRIMARY KEY,
  item_id INTEGER NOT NULL REFERENCES item (id) ON DELETE CASCADE,
  direction TEXT NOT NULL CHECK (direction IN ('recognize', 'recall', 'listen')),
  day INTEGER NOT NULL,
  at INTEGER NOT NULL,
  correct INTEGER NOT NULL CHECK (correct IN (0, 1)),
  typed TEXT
) STRICT;
CREATE INDEX answer_item ON answer (item_id);

CREATE TABLE day (
  day INTEGER NOT NULL PRIMARY KEY,
  min_left REAL NOT NULL
) STRICT;

CREATE TABLE lesson_text (
  id INTEGER PRIMARY KEY,
  lesson_id INTEGER NOT NULL REFERENCES lesson (id) ON DELETE CASCADE,
  body TEXT NOT NULL,
  translation TEXT NOT NULL,
  length TEXT NOT NULL,
  used INTEGER NOT NULL,
  total INTEGER NOT NULL,
  created_at INTEGER NOT NULL
) STRICT;
CREATE INDEX lesson_text_lesson ON lesson_text (lesson_id);

CREATE TABLE draft (
  id INTEGER PRIMARY KEY,
  lesson_id INTEGER REFERENCES lesson (id) ON DELETE CASCADE,
  title TEXT NOT NULL DEFAULT '',
  items TEXT NOT NULL DEFAULT '[]',
  created_at INTEGER NOT NULL
) STRICT;
CREATE INDEX draft_lesson ON draft (lesson_id);
''',
  '''
ALTER TABLE lesson_text ADD COLUMN title TEXT NOT NULL DEFAULT '';
ALTER TABLE lesson_text ADD COLUMN translation_lang TEXT NOT NULL DEFAULT '';
UPDATE lesson_text SET translation_lang =
  coalesce((SELECT code FROM hint_language ORDER BY position LIMIT 1), '');
''',
  // Texts by sentences. Older texts have no rows in `sentence`.
  '''
ALTER TABLE lesson_text ADD COLUMN woman TEXT;
ALTER TABLE lesson_text ADD COLUMN man TEXT;
ALTER TABLE lesson_text ADD COLUMN series INTEGER;
ALTER TABLE lesson_text ADD COLUMN part INTEGER;
ALTER TABLE lesson_text ADD COLUMN parts INTEGER;
ALTER TABLE lesson ADD COLUMN texts_declined INTEGER NOT NULL DEFAULT 0
  CHECK (texts_declined IN (0, 1));

CREATE TABLE sentence (
  text_id INTEGER NOT NULL REFERENCES lesson_text (id) ON DELETE CASCADE,
  position INTEGER NOT NULL,
  line INTEGER NOT NULL,
  speaker TEXT CHECK (speaker IN ('woman', 'man')),
  body TEXT NOT NULL CHECK (body <> ''),
  translation TEXT NOT NULL CHECK (translation <> ''),
  PRIMARY KEY (text_id, position)
) STRICT;

CREATE TABLE sentence_word (
  item_id INTEGER NOT NULL REFERENCES item (id) ON DELETE CASCADE,
  text_id INTEGER NOT NULL,
  position INTEGER NOT NULL,
  PRIMARY KEY (item_id, text_id, position),
  FOREIGN KEY (text_id, position) REFERENCES sentence (text_id, position) ON DELETE CASCADE
) STRICT;
CREATE INDEX sentence_word_sentence ON sentence_word (text_id, position);
''',
  // New cards after a finished day start a new set. `done_before` cards were done before it.
  '''
ALTER TABLE day ADD COLUMN done_before INTEGER NOT NULL DEFAULT 0;
''',
  // More new cards on a finished day: `new_before` cards were started before they were taken and do
  // not count towards the limit.
  '''
ALTER TABLE day ADD COLUMN new_before INTEGER NOT NULL DEFAULT 0;
''',
  // The day of the last mistake, for the levels of words. Older mistakes are in the history.
  '''
ALTER TABLE card ADD COLUMN wrong_on INTEGER;
UPDATE card SET wrong_on = (
  SELECT max(day) FROM answer
  WHERE item_id = card.item_id AND direction = card.direction AND correct = 0
);
''',
  // Answers in exercises, apart from the review history.
  '''
CREATE TABLE exercise_answer (
  id INTEGER PRIMARY KEY,
  item_id INTEGER NOT NULL REFERENCES item (id) ON DELETE CASCADE,
  exercise TEXT NOT NULL CHECK (exercise IN ('spelling', 'dictation')),
  day INTEGER NOT NULL,
  at INTEGER NOT NULL,
  correct INTEGER NOT NULL CHECK (correct IN (0, 1))
) STRICT;
CREATE INDEX exercise_answer_item ON exercise_answer (item_id);
''',
];

/// The file cannot be used by this version of the app. It was not changed.
class UnsupportedDatabaseException implements Exception {
  const UnsupportedDatabaseException(this.message);

  final String message;

  @override
  String toString() => 'UnsupportedDatabaseException: $message';
}

/// The file was made by a newer version of the app: an update opens it.
class NewerDatabaseException extends UnsupportedDatabaseException {
  const NewerDatabaseException(super.message);
}

/// Where the database is while `Store.replaceWith` puts another one in its place. As long as this
/// file exists, the replacement is not finished.
File oldDatabase(String path) => File('$path.old');

/// Opens the database at [path], first undoing a replacement that was not finished.
///
/// If that fails, nothing is opened: SQLite would create an empty database there.
CommonDatabase openDatabase(String path) {
  final old = oldDatabase(path);
  if (old.existsSync()) {
    // Before the renaming: SQLite would apply the journal of the new file to the old one.
    final journal = File('$path-journal');
    if (journal.existsSync()) journal.deleteSync();
    old.renameSync(path);
  }
  return sqlite3.open(path);
}

/// Creates the schema in an empty database or brings an older one up to date.
void migrate(CommonDatabase db, {List<String> migrations = schemaMigrations}) {
  final appId = db.select('PRAGMA application_id').single.values.single;
  final version = db.userVersion;
  final isNew =
      appId == 0 &&
      version == 0 &&
      db.select('SELECT 1 FROM sqlite_schema LIMIT 1').isEmpty;
  if (appId != applicationId && !isNew) {
    throw const UnsupportedDatabaseException('not an OpenPagelex database');
  }
  if (version > migrations.length) {
    throw NewerDatabaseException(
      'schema version $version is newer than the app',
    );
  }
  // Before the first write: a damaged file opens fine and fails on a later read.
  final check = db.select('PRAGMA quick_check(1)').single.values.single;
  if (check != 'ok') throw UnsupportedDatabaseException('damaged: $check');
  for (var v = version; v < migrations.length; v++) {
    inTransaction(db, () {
      db.execute(migrations[v]);
      db.execute('PRAGMA application_id = $applicationId');
      db.userVersion = v + 1;
    });
  }
  // Only now: a migration that rebuilds a table drops the old one, which would cascade.
  db.execute('PRAGMA foreign_keys = ON');
}

/// Runs [body] as one transaction: an error undoes everything it wrote.
T inTransaction<T>(CommonDatabase db, T Function() body) {
  db.execute('BEGIN IMMEDIATE');
  try {
    final result = body();
    db.execute('COMMIT');
    return result;
  } catch (_) {
    // SQLite has already rolled back by itself after some errors, such as a full disk.
    if (!db.autocommit) db.execute('ROLLBACK');
    rethrow;
  }
}
