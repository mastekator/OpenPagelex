// Records the voices of the demo with the code of the app, which needs Flutter:
//
//     GEMINI_TEST_KEY=... flutter test tool/demo_voices.dart
//
// Spends three requests: the words of the lesson, those of the draft, and the dialogue. They are
// spent in GitHub Actions (.github/workflows/demo-voices.yml), which has the key. The answers stay
// in demo-voices: put them there on a Mac and run it again without a key, and it cuts them without
// a new request, then puts the recordings into site/demo.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:openpagelex/ai/ai_client.dart';
import 'package:openpagelex/data/languages.dart';
import 'package:openpagelex/data/models.dart';
import 'package:openpagelex/speech/cut_recording.dart';
import 'package:openpagelex/speech/find_replies.dart';
import 'package:openpagelex/speech/voice_request.dart';

const _folder = 'demo-voices';

/// The free tier is said to allow three requests a minute.
const _waitBetweenRequests = Duration(seconds: 25);

/// Kept before a reply, so that its quiet consonants stay whole.
const _margin = Duration(milliseconds: 120);

typedef _Json = Map<String, Object?>;

List<_Json> _list(Object? json) => (json! as List<Object?>).cast();

void main() {
  test(
    'the voices of the demo are recorded',
    _record,
    timeout: const Timeout(Duration(minutes: 10)),
  );
}

Future<void> _record() async {
  final data =
      jsonDecode(File('site/demo/lesson.json').readAsStringSync()) as _Json;
  final language = Languages.parse(
    File('assets/languages.json').readAsStringSync(),
  )[data['learning'] as String].englishName;
  // Kept answers need no key, but the code of the app wants one. Google refuses this one.
  final key = (Platform.environment['GEMINI_TEST_KEY'] ?? 'none').trim();
  final model = voiceModels.first;

  List<String> termsOf(String part) => [
    for (final word in _list((data[part]! as _Json)['words']))
      word['term']! as String,
  ];
  final parts = [termsOf('lesson'), termsOf('draft')];
  final replies = <TextLine>[
    for (final line in _list((data['dialogue']! as _Json)['lines']))
      (
        speaker: Speaker.values.byName(line['who']! as String),
        text: line['text']! as String,
      ),
  ];
  for (final terms in parts) {
    // More batches would be more requests.
    expect(voiceBatches(terms.asMap()).length, 1);
  }

  // All the answers first: what does not cut can be looked at, but not asked for again.
  final client = _KeptAnswers();
  final lists = <Uint8List>[];
  final Uint8List dialogue;
  try {
    for (final terms in parts) {
      lists.add(
        await requestVoices(
          client,
          key: key,
          model: model,
          words: terms,
          language: language,
        ),
      );
    }
    dialogue = await requestText(
      client,
      key: key,
      model: model,
      lines: replies,
      language: language,
    );
  } on AiException catch (error) {
    fail('$error, HTTP ${error.status}, after ${client.sent} requests');
  }

  final recordings = <String, ({String name, Uint8List wav})>{};
  for (final (i, terms) in parts.indexed) {
    final pieces = await cutRecording(lists[i], terms);
    expect(pieces, isNotNull, reason: 'list ${i + 1} does not cut');
    for (final (j, term) in terms.indexed) {
      recordings[term] = (name: term.replaceAll(' ', '-'), wav: pieces![j]);
    }
  }
  final texts = [for (final (speaker: _, :text) in replies) text];
  final starts = await findReplies(dialogue, texts);
  expect(starts, isNotNull, reason: 'the dialogue does not cut');
  for (final (i, wav) in (await _cutReplies(dialogue, starts!)).indexed) {
    recordings[texts[i]] = (name: 'line-${i + 1}', wav: wav);
  }
  // Two texts with one name would share a file.
  expect(
    {for (final it in recordings.values) it.name}.length,
    recordings.length,
  );

  for (final (:name, :wav) in recordings.values) {
    File('$_folder/$name.wav').writeAsBytesSync(wav);
  }
  // Only a Mac has afconvert.
  if (Platform.isMacOS) _publish(recordings);
}

/// The [wav] of a dialogue as a file for each reply, with the pause after it: one after another they
/// sound as the whole dialogue.
Future<List<Uint8List>> _cutReplies(
  Uint8List wav,
  List<Duration> starts,
) async {
  // Each goes on to the very end.
  final tails = [
    for (final start in starts)
      (await cutStart(wav, start > _margin ? start - _margin : Duration.zero))!,
  ];
  return [
    for (final (i, tail) in tails.indexed)
      i == tails.length - 1
          ? tail
          : _head(tail, tail.length - tails[i + 1].length),
  ];
}

/// The first [size] bytes of the sound of a [wav] made by [cutStart], whose header is 44 bytes long.
Uint8List _head(Uint8List wav, int size) {
  final head = Uint8List.fromList(wav.sublist(0, 44 + size));
  ByteData.sublistView(head)
    ..setUint32(4, 36 + size, Endian.little)
    ..setUint32(40, size, Endian.little);
  return head;
}

void _publish(Map<String, ({String name, Uint8List wav})> recordings) {
  final folder = Directory('site/demo/voice')
    ..deleteSync(recursive: true)
    ..createSync();
  for (final (:name, wav: _) in recordings.values) {
    final done = Process.runSync('afconvert', [
      ...['-f', 'm4af', '-d', 'aac', '-b', '32000'],
      '$_folder/$name.wav',
      '${folder.path}/$name.m4a',
    ]);
    expect(done.exitCode, 0, reason: '${done.stderr}');
  }
  final files = {
    for (final MapEntry(key: text, value: (:name, wav: _))
        in recordings.entries)
      text: 'voice/$name.m4a',
  };
  File(
    'site/demo/voice.json',
  ).writeAsStringSync('${const JsonEncoder.withIndent('  ').convert(files)}\n');
}

/// Sends a request only if its answer is not in [_folder] yet, and keeps the answer there.
class _KeptAnswers extends http.BaseClient {
  final _http = http.Client();
  var _count = 0;

  /// How many requests have been spent.
  var sent = 0;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final file = File('$_folder/answer-${++_count}.json');
    if (!file.existsSync()) {
      if (sent > 0) await Future<void>.delayed(_waitBetweenRequests);
      sent++;
      final answer = await http.Response.fromStream(await _http.send(request));
      // A refusal may name the project of the key, so it is not kept.
      if (answer.statusCode != 200) {
        return http.StreamedResponse(
          Stream.value(answer.bodyBytes),
          answer.statusCode,
        );
      }
      file
        ..createSync(recursive: true)
        ..writeAsBytesSync(answer.bodyBytes);
    }
    return http.StreamedResponse(file.openRead(), 200);
  }
}
