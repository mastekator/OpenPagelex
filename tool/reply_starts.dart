// Finds the replies in the recordings of tool/reading_check.py with the code of the app, which
// needs Flutter:
//
//     flutter test tool/reply_starts.dart
//
// Reads the replies from N.txt, one a line, and the sound from N.wav. Writes N.starts.json.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:openpagelex/speech/find_replies.dart';

void main() {
  test('replies are matched', () {
    final folder = Platform.environment['RECORDINGS'] ?? 'reading-check';
    for (final text in Directory(folder).listSync().whereType<File>().where(
      (file) => file.path.endsWith('.txt'),
    )) {
      final path = text.path.replaceFirst(RegExp(r'\.txt$'), '');
      final watch = Stopwatch()..start();
      final found = matchReplies(
        File('$path.wav').readAsBytesSync(),
        text.readAsLinesSync(),
      );
      File('$path.starts.json').writeAsStringSync(
        jsonEncode({
          'isSure': isSure(found),
          if (found != null) ...{
            'starts': [
              for (final start in found.starts) start.inMilliseconds / 1000,
            ],
            // Not a number that JSON knows if there is nothing to compare with.
            'margin': '${found.margin}',
            'skipped': '${found.skipped}',
          },
          'milliseconds': watch.elapsedMilliseconds,
        }),
      );
    }
  });
}
