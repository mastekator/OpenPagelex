import 'dart:io';

import 'package:sqlite3/sqlite3.dart';

/// Whether [error] of the database or of a file means that the phone has no space left.
bool isDiskFull(Object error) => switch (error) {
  // CANTOPEN: the database is open already, but there is no space for its journal.
  SqliteException(:final resultCode) =>
    resultCode == SqlError.SQLITE_FULL ||
        resultCode == SqlError.SQLITE_CANTOPEN,
  // ENOSPC, the same on iOS and Android.
  FileSystemException(:final osError) => osError?.errorCode == 28,
  _ => false,
};
