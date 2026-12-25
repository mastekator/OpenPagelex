import 'dart:io';

import 'package:flutter/foundation.dart';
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

/// Tells whether the phone has no space for [what]. Any other [error] is a mistake of the app, so
/// it is reported.
bool isDiskFullFor(String what, Object error, StackTrace stack) {
  if (isDiskFull(error)) return true;
  FlutterError.reportError(
    FlutterErrorDetails(
      exception: error,
      stack: stack,
      library: 'openpagelex',
      context: ErrorDescription('while saving $what'),
    ),
  );
  return false;
}
