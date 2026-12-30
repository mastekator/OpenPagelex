import 'dart:io';
import 'dart:isolate';
import 'dart:ui' show Rect;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:share_plus/share_plus.dart';
import 'package:sqlite3/sqlite3.dart';

import 'models.dart';
import 'schema.dart';
import 'store.dart';

/// A bigger file is not read at all.
const maxBackupSize = 200 * 1024 * 1024;

/// A backup that can replace the data of the app.
typedef CheckedBackup = ({
  File file,
  DateTime createdAt,
  int lessons,
  int words,
});

/// Takes backups out of the app and brings them in. A backup is a copy of the database, so it
/// opens on any phone and in any later version.
class Backup {
  Backup(
    this._folder,
    this._store, {
    this._files = const SystemFiles(),
    this._now = DateTime.now,
  });

  /// Next to the database: a checked backup is moved to its place by renaming.
  final Directory _folder;
  final Store _store;
  final SystemFiles _files;
  final DateTime Function() _now;

  /// Separate folders: the user may save a copy when another one is already chosen.
  Directory get _exports => Directory('${_folder.path}/export');
  Directory get _imports => Directory('${_folder.path}/import');

  /// Deletes what interrupted work has left.
  void clear() => _delete(_folder);

  /// Both return false if the user changed their mind or the result is not known.
  Future<bool> save() => _export(_files.save);
  Future<bool> share(Rect origin) =>
      _export((file) => _files.share(file, origin));

  Future<bool> _export(Future<bool> Function(File file) send) async {
    _delete(_exports);
    _exports.createSync(recursive: true);
    try {
      // Never the same twice: iOS loses the older file even if the user chooses "Keep Both".
      final time = _now()
          .toIso8601String()
          .substring(0, 19)
          .replaceFirst('T', '-')
          .replaceAll(':', '');
      final file = File('${_exports.path}/OpenPagelex-$time.openpagelex');
      final exportedAt = _store.exportTo(file);
      if (!await send(file)) return false;
      _store.setSetting(Setting.exportedAt, exportedAt);
      return true;
    } finally {
      _delete(_exports);
    }
  }

  /// Lets the user choose a file and checks it. Null if nothing was chosen.
  ///
  /// Throws an [UnsupportedDatabaseException] if the file is not a good backup.
  Future<CheckedBackup?> choose() async {
    discard();
    try {
      final chosen = await _files.open();
      if (chosen == null) return null;
      _imports.createSync(recursive: true);
      final path = '${_imports.path}/backup';
      await _copy(chosen, path);
      // It takes a while for a big file.
      return await Isolate.run(() => checkBackup(path));
    } catch (_) {
      discard();
      rethrow;
    } finally {
      await _files.clear();
    }
  }

  static Future<void> _copy(Stream<List<int>> from, String path) async {
    final to = await File(path).open(mode: FileMode.write);
    try {
      var size = 0;
      await for (final part in from) {
        size += part.length;
        if (size > maxBackupSize) {
          throw const UnsupportedDatabaseException('the file is too big');
        }
        await to.writeFrom(part);
      }
    } finally {
      await to.close();
    }
  }

  /// Replaces all data. After an error the old data is still there.
  void restore(CheckedBackup backup) {
    try {
      _store.replaceWith(backup.file);
    } finally {
      discard();
    }
  }

  /// Deletes the chosen file.
  void discard() => _delete(_imports);

  static void _delete(Directory folder) {
    if (folder.existsSync()) folder.deleteSync(recursive: true);
  }
}

/// Checks the file at [path], which may come from anywhere, and brings it up to date.
CheckedBackup checkBackup(String path) {
  try {
    final db = sqlite3.open(path);
    try {
      _check(db);
      final store = Store(db, now: DateTime.now);
      final exportedAt = int.tryParse(store.setting(Setting.exportedAt) ?? '');
      if (exportedAt == null ||
          store.learningLanguage == null ||
          store.hintLanguages.isEmpty) {
        throw const UnsupportedDatabaseException('the data is not complete');
      }
      final lessons = store.lessons();
      return (
        file: File(path),
        createdAt: DateTime.fromMillisecondsSinceEpoch(exportedAt, isUtc: true),
        lessons: lessons.length,
        words: lessons.fold(0, (sum, lesson) => sum + lesson.itemCount),
      );
    } finally {
      db.close();
      // The old data is deleted right after this file takes its place.
      File(path).openSync(mode: FileMode.append)
        ..flushSync()
        ..closeSync();
    }
  } on SqliteException catch (error) {
    // The phone is to blame, not the file.
    const phone = {
      SqlError.SQLITE_FULL,
      SqlError.SQLITE_IOERR,
      // No space for the journal of a copy that has to be brought up to date.
      SqlError.SQLITE_CANTOPEN,
    };
    if (phone.contains(error.resultCode)) rethrow;
    throw UnsupportedDatabaseException('damaged: $error');
  } on ArgumentError catch (error) {
    // A time that no calendar has.
    throw UnsupportedDatabaseException('damaged: $error');
  }
}

/// Nothing in the file may run before the schema is known to be ours: a trigger could change the
/// data during a migration.
void _check(Database db) {
  db.execute('PRAGMA trusted_schema = OFF');
  final appId = db.select('PRAGMA application_id').single.values.single;
  if (appId != applicationId) {
    throw const UnsupportedDatabaseException('not an OpenPagelex database');
  }
  final version = db.userVersion;
  if (version > schemaMigrations.length) {
    throw NewerDatabaseException(
      'schema version $version is newer than the app',
    );
  }
  if (version < 1 || !listEquals(_schema(db), _expectedSchema(version))) {
    throw const UnsupportedDatabaseException('another schema');
  }
  final damage = db.select('PRAGMA integrity_check(1)').single.values.single;
  if (damage != 'ok') throw UnsupportedDatabaseException('damaged: $damage');
  if (db.select('PRAGMA foreign_key_check').isNotEmpty) {
    throw const UnsupportedDatabaseException('damaged: broken links');
  }
  // Another mode would keep a part of the data in a second file.
  db.execute('PRAGMA journal_mode = DELETE');
}

List<String> _expectedSchema(int version) {
  final db = sqlite3.openInMemory();
  try {
    migrate(db, migrations: schemaMigrations.sublist(0, version));
    return _schema(db);
  } finally {
    db.close();
  }
}

List<String> _schema(Database db) => [
  for (final row in db.select(
    'SELECT type, name, tbl_name, sql FROM sqlite_schema ORDER BY type, name',
  ))
    row.values.join('\n'),
];

/// The system windows that a file leaves the app and comes in through.
class SystemFiles {
  const SystemFiles();

  /// Whether the user has chosen a place and the file is there.
  Future<bool> save(File file) async {
    final saved = await FilePicker.saveFile(
      fileName: file.uri.pathSegments.last,
      bytes: await file.readAsBytes(),
    );
    return saved != null;
  }

  /// Whether the user has chosen an app and the system has given it the file. [origin] is where
  /// an iPad draws the window from.
  Future<bool> share(File file, Rect origin) async {
    final result = await SharePlus.instance.share(
      ShareParams(files: [XFile(file.path)], sharePositionOrigin: origin),
    );
    return result.status == ShareResultStatus.success;
  }

  /// Any file: other apps do not know our type. Null if the user chose nothing.
  Future<Stream<List<int>>?> open() async =>
      (await FilePicker.pickFile())?.readAsByteStream();

  /// Deletes the copy that [open] makes.
  Future<void> clear() => FilePicker.clearTemporaryFiles();
}
