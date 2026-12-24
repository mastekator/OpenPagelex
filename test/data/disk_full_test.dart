import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:openpagelex/data/disk_full.dart';
import 'package:sqlite3/sqlite3.dart';

void main() {
  test('only a lack of space is a full disk', () {
    final db = sqlite3.openInMemory();
    addTearDown(db.close);
    db.execute('CREATE TABLE a (b TEXT)');
    db.execute('PRAGMA max_page_count = 2');
    Object errorOf(String sql) {
      try {
        db.execute(sql);
      } on Exception catch (error) {
        return error;
      }
      return 'no error';
    }

    expect(
      isDiskFull(errorOf('INSERT INTO a VALUES (zeroblob(100000))')),
      isTrue,
    );
    expect(isDiskFull(errorOf('INSERT INTO c VALUES (1)')), isFalse);
    // An open database on a full disk: there is no space for its journal.
    expect(
      isDiskFull(SqliteException(extendedResultCode: 14, message: '')),
      isTrue,
    );
    expect(
      isDiskFull(const FileSystemException('', '', OSError('', 28))),
      isTrue,
    );
    expect(
      isDiskFull(const FileSystemException('', '', OSError('', 2))),
      isFalse,
    );
    expect(isDiskFull(const FormatException()), isFalse);
  });
}
