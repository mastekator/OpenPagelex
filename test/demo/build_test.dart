import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

ProcessResult _python(String code) => Process.runSync(
  'python3',
  ['-c', 'from build_site import *; $code'],
  environment: {'PYTHONPATH': 'tool', 'PYTHONDONTWRITEBYTECODE': '1'},
);

void main() {
  test('the sum of SQLite for browsers is known for the used version', () {
    final result = _python(
      "expected_sum(sqlite_version(open('pubspec.lock').read()))",
    );
    expect((result.exitCode, result.stderr), (0, ''));
  });

  test('another file or another version of SQLite stops the build', () {
    final file = _python("check_sqlite('3.9.4', b'other')");
    expect(file.exitCode, 1);
    expect(file.stderr, contains('wrong SHA-256'));

    final version = _python("expected_sum('0.0.1')");
    expect(version.exitCode, 1);
    expect(version.stderr, contains('Add it to SQLITE_SHA256'));
  });

  test('the page of the site gets the version without the build number', () {
    final result = _python(
      r"print(with_version('Demo of version {{version}}.', "
      r"'name: a\nversion: 1.2.3+4\n'))",
    );
    expect(result.stdout, 'Demo of version 1.2.3.\n');
    expect(
      _python("with_version('', 'version: 1.2.3')").stderr,
      contains('no place for the version'),
    );
  });

  test('the demo is not in the app for phones', () {
    final users = [
      for (final file in Directory('lib').listSync(recursive: true))
        if (file is File &&
            file.path.endsWith('.dart') &&
            !file.path.startsWith('lib/demo/') &&
            file.readAsStringSync().contains(RegExp(r"import '.*\bdemo/")))
          file.path,
    ];
    expect(users, isEmpty);
    expect(File('pubspec.yaml').readAsStringSync(), isNot(contains('site/')));
  });
}
