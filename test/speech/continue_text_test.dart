import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:openpagelex/data/models.dart';
import 'package:openpagelex/data/store.dart';
import 'package:openpagelex/speech/speech.dart';

import '../helpers.dart';
import 'cut_recording_test.dart' show record, wavOf;

// A text that was stopped is read on from that place. All texts and keys are made up.
void main() {
  const dialogue = <TextLine>[
    (speaker: Speaker.woman, text: 'Aba ebe aba ebe.'),
    (speaker: Speaker.man, text: 'Ebe!'),
    (speaker: Speaker.woman, text: 'Aba ebe aba, ebe aba.'),
  ];
  // Where a reply begins is not sure in [unsure].
  const unsureDialogue = <TextLine>[
    (speaker: Speaker.woman, text: 'Aba. Ebe.'),
    (speaker: Speaker.man, text: 'Aba. Ebe.'),
  ];
  final story = <TextLine>[
    for (final line in dialogue) (speaker: null, text: line.text),
  ];
  const starts = [
    Duration.zero,
    Duration(milliseconds: 1600),
    Duration(milliseconds: 2500),
  ];
  final samples = record([0, 100, 60, 30, 60, 75, 30, 55], rate: 100);
  final sure = wavOf(samples, rate: 100);
  final unsureSamples = record([0, 100, 60, 100, 60, 100], rate: 100);
  final unsure = wavOf(unsureSamples, rate: 100);

  /// What is left of a recording after [from] hundredths of a second.
  Uint8List rest(int from, [Int16List? of]) =>
      wavOf(Int16List.sublistView(of ?? samples, from), rate: 100);

  late Store store;
  late Directory folder;
  late int id;
  late List<http.Request> sent;
  late DateTime now;
  late FakePhoneVoice phone;
  late Speech speech;

  /// What the last reading has told: replies, then the place and the result.
  late List<int> replies;
  late List<Object> told;
  TextPlace? place;
  final owner = Object();

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({'voice': 'google+texts key-1'});
    store = readyStore();
    id = store.addText(
      store.createLesson('Lesson 1', const [
        ItemInput('aba'),
        ItemInput('ebe'),
      ]),
      testStory,
    );
    folder = newFolder();
    sent = [];
    now = DateTime(2030);
    place = null;
  });

  File file() => File('${folder.path}/text-$id.wav');

  /// Gemini is on and has already recorded the text, if there is a [recording].
  Future<void> on(
    WidgetTester t, {
    Uint8List? recording,
    bool voice = true,
  }) async {
    phone = FakePhoneVoice(voices: [if (voice) FakePhoneVoice.xaxa]);
    speech = testSpeech(
      store,
      folder: folder,
      now: () => now,
      respond: (request) async {
        sent.add(request);
        return voiceAnswer(sure);
      },
    );
    await speech.setCloudOn(true);
    await speech.setReadsTexts(true);
    if (recording != null) file().writeAsBytesSync(recording);
    await t.pump();
  }

  void onStop(TextPlace stopped) {
    place = stopped;
    told.add(stopped);
  }

  /// From the beginning, or from the [place] with [isOn].
  Future<void> say(
    WidgetTester t, {
    List<TextLine> lines = dialogue,
    bool isOn = false,
  }) async {
    final from = isOn ? place! : null;
    replies = [];
    told = [];
    place = null;
    speech
        .speakText(
          id,
          lines,
          owner: owner,
          onReply: replies.add,
          onFailure: told.add,
          from: from,
          onStop: onStop,
        )
        .then(told.add)
        .ignore();
    await t.pump();
  }

  /// The same with texts that are not saved.
  Future<void> sayParts(
    WidgetTester t,
    List<List<TextLine>> parts, {
    bool isOn = false,
  }) async {
    final from = isOn ? place! : null;
    replies = [];
    told = [];
    place = null;
    speech
        .speakParts(
          parts,
          owner: owner,
          onReply: (part, reply) => replies.add(part * 10 + reply),
          from: from,
          onStop: onStop,
        )
        .then(told.add)
        .ignore();
    await t.pump();
  }

  /// Files and isolates need real time.
  Future<void> until(WidgetTester t, bool Function() isTrue) async {
    for (var i = 0; !isTrue(); i++) {
      expect(i, lessThan(5000), reason: 'it never happens');
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 1)),
      );
      await t.pump(Duration.zero);
    }
  }

  Future<void> settle(WidgetTester t) async {
    var i = 0;
    await until(t, () => ++i > 50);
  }

  Future<void> pass(WidgetTester t, int milliseconds) {
    final time = Duration(milliseconds: milliseconds);
    now = now.add(time);
    return t.pump(time);
  }

  Future<void> stop(WidgetTester t) async {
    speech.stop(owner: owner);
    await t.pump();
  }

  /// Until the rest of a recording plays, for the [count]th time.
  Future<void> untilOn(WidgetTester t, [int count = 1]) =>
      until(t, () => phone.playedFromMemory.length == count);

  /// Reads the [recording] from the beginning and stops after [milliseconds].
  Future<void> stopAfter(
    WidgetTester t,
    int milliseconds, {
    List<TextLine> lines = dialogue,
    bool isFound = true,
  }) async {
    await say(t, lines: lines);
    await phone.started();
    if (isFound) await until(t, () => replies.isNotEmpty);
    await pass(t, milliseconds);
    await stop(t);
  }

  Future<List<SpeechResult>> tapWord(WidgetTester t) async {
    final results = <SpeechResult>[];
    speech
        .speak(
          'aba',
          itemId: store.terms().entries.firstWhere((e) => e.value == 'aba').key,
          isByPhone: true,
        )
        .then(results.add)
        .ignore();
    await t.pump();
    await phone.started();
    return results;
  }

  /// The end of every test: nothing more was asked of Gemini.
  void testOn(String name, Future<void> Function(WidgetTester t) body) =>
      testWidgets(name, (t) async {
        await body(t);
        expect(sent, isEmpty);
        speech.stop();
      });

  group('a recording of a dialogue:', () {
    testOn('from the start of the reply, 0.12 s earlier', (t) async {
      await on(t, recording: sure);
      await stopAfter(t, 2000);
      expect(replies, [0, 1]);
      expect(told, [
        (
          part: 0,
          reply: 1,
          time: const Duration(seconds: 2),
          starts: place!.starts,
        ),
        SpeechResult.interrupted,
      ]);
      expect(place!.starts, starts);

      await say(t, isOn: true);
      await untilOn(t);
      expect(phone.playedFromMemory, [rest(148)]);
      expect(replies, isEmpty, reason: 'nothing sounds yet');
      await phone.started();
      expect(replies, [1], reason: 'at once, and none of those before');
      await pass(t, 1010);
      expect(replies, [1]);
      await pass(t, 10);
      expect(replies, [1, 2]);
      await phone.finished('spoken');
      await t.pump();
      expect(told, [SpeechResult.spoken]);
      expect(phone.words, isEmpty);
    });

    testOn('the first reply has nothing before it', (t) async {
      await on(t, recording: sure);
      await stopAfter(t, 900);
      await say(t, isOn: true);
      await untilOn(t);
      expect(phone.playedFromMemory, [sure]);
      await phone.started();
      expect(replies, [0]);
    });

    testOn('stopped and read on many times', (t) async {
      await on(t, recording: sure);
      await stopAfter(t, 2000);
      for (var i = 1; i < 4; i++) {
        await say(t, isOn: true);
        await untilOn(t, i);
        await phone.started();
        // The reply begins only in 0.12 s.
        await pass(t, 50);
        await stop(t);
        expect(place!.reply, 1);
        expect(place!.time, const Duration(milliseconds: 1530));
      }
      await say(t, isOn: true);
      await untilOn(t, 4);
      await phone.started();
      await pass(t, 1100);
      await stop(t);
      expect(place!.reply, 2);
      expect(place!.time, const Duration(milliseconds: 2580));
      await say(t, isOn: true);
      await untilOn(t, 5);
      expect(phone.playedFromMemory.last, rest(238));
    });

    testOn('not sure where the replies are: 3 s earlier', (t) async {
      await on(t, recording: unsure);
      await stopAfter(t, 4000, lines: unsureDialogue, isFound: false);
      expect(place, (
        part: 0,
        reply: null,
        time: const Duration(seconds: 4),
        starts: null,
      ));
      await say(t, lines: unsureDialogue, isOn: true);
      await untilOn(t);
      expect(phone.playedFromMemory, [rest(100, unsureSamples)]);
      await phone.started();
      await settle(t);
      await pass(t, 3000);
      expect(replies, isEmpty);
    });

    testOn('stopped before the replies are found: they are found now', (
      t,
    ) async {
      await on(t, recording: sure);
      await say(t);
      await phone.started();
      now = now.add(const Duration(milliseconds: 3800));
      await stop(t);
      expect(place!.starts, isNull);
      await say(t, isOn: true);
      await untilOn(t);
      expect(phone.playedFromMemory, [rest(80)]);
      await phone.started();
      now = now.add(const Duration(seconds: 1));
      await until(t, () => replies.isNotEmpty);
      expect(replies, [1], reason: 'the first one is over');
      await pass(t, 690);
      expect(replies, [1]);
      await pass(t, 10);
      expect(replies, [1, 2]);
    });
  });

  testOn('a recording of a story: 3 s earlier, not before the start', (
    t,
  ) async {
    await on(t, recording: sure);
    await stopAfter(t, 3500, lines: story, isFound: false);
    expect(place, (
      part: 0,
      reply: null,
      time: const Duration(milliseconds: 3500),
      starts: null,
    ));
    await say(t, lines: story, isOn: true);
    await untilOn(t);
    expect(phone.playedFromMemory, [rest(50)]);
    await phone.started();
    await pass(t, 1000);
    await stop(t);
    expect(place!.time, const Duration(milliseconds: 1500));
    await say(t, lines: story, isOn: true);
    await untilOn(t, 2);
    expect(phone.playedFromMemory.last, sure);
    expect(replies, isEmpty);
  });

  group('the voice of the phone:', () {
    testOn('from the start of the reply, also if there is a recording now', (
      t,
    ) async {
      await on(t);
      await speech.setReadsTexts(false);
      await say(t);
      await phone.started();
      await phone.line(0);
      await phone.line(1);
      await stop(t);
      expect(place, (part: 0, reply: 1, time: null, starts: null));

      await speech.setReadsTexts(true);
      file().writeAsBytesSync(sure);
      await say(t, isOn: true);
      expect(phone.words.last, 'Ebe!\nAba ebe aba, ebe aba.');
      await phone.started();
      await phone.line(0);
      await phone.line(1);
      expect(replies, [1, 2], reason: 'the numbers are those of the text');
      await stop(t);
      expect(place!.reply, 2);
      expect([phone.played, phone.playedFromMemory], [isEmpty, isEmpty]);
    });

    testOn('has not told of a reply yet: the one it has begun with', (t) async {
      await on(t);
      await sayParts(t, [dialogue]);
      await phone.started();
      await stop(t);
      expect(place!.reply, 0);
      await sayParts(t, [dialogue], isOn: true);
      await phone.started();
      await phone.line(1);
      await stop(t);
      await sayParts(t, [dialogue], isOn: true);
      await phone.started();
      await stop(t);
      expect(place!.reply, 1);
    });

    testOn('dialogues one after another', (t) async {
      const other = <TextLine>[
        (speaker: Speaker.man, text: 'Ebe aba.'),
        (speaker: Speaker.woman, text: 'Aba?'),
      ];
      final parts = [dialogue, other, dialogue];
      await on(t);
      await sayParts(t, parts);
      await phone.started();
      await phone.finished('spoken');
      await t.pump();
      await phone.started();
      await phone.line(1);
      await stop(t);
      expect(place, (part: 1, reply: 1, time: null, starts: null));

      await sayParts(t, parts, isOn: true);
      expect(phone.words.last, 'Aba?');
      await phone.started();
      await phone.line(0);
      await phone.finished('spoken');
      await t.pump();
      expect(phone.words.last, 'Aba ebe aba ebe.\nEbe!\nAba ebe aba, ebe aba.');
      // Between the parts.
      await stop(t);
      expect(place, (part: 2, reply: 0, time: null, starts: null));

      await sayParts(t, parts, isOn: true);
      await phone.started();
      await phone.line(0);
      await phone.finished('spoken');
      await t.pump();
      expect(
        [replies, told],
        [
          [20],
          [SpeechResult.spoken],
        ],
      );
      expect(phone.words, hasLength(5));
    });

    testOn('a story has no place', (t) async {
      await on(t);
      await sayParts(t, [story, story]);
      await phone.started();
      await stop(t);
      expect(told, [SpeechResult.interrupted]);
      await sayParts(t, [story, story]);
      await phone.started();
      await phone.finished('spoken');
      await t.pump();
      await stop(t);
      expect(told, [SpeechResult.interrupted]);
      await speech.setReadsTexts(false);
      await say(t, lines: story);
      await phone.started();
      await stop(t);
      expect(told, [SpeechResult.interrupted]);
    });
  });

  testWidgets('a recording the phone had no space for has no place', (t) async {
    await on(t);
    fillDisk();
    await say(t);
    await untilOn(t);
    await phone.started();
    await until(t, () => replies.isNotEmpty);
    await pass(t, 2000);
    await stop(t);
    expect((told.last, place), (SpeechResult.interrupted, null));
  });

  group('no place:', () {
    testOn('nothing has sounded yet', (t) async {
      await on(t, recording: sure);
      await say(t);
      await stop(t);
      expect(told, [SpeechResult.interrupted]);
      await sayParts(t, [dialogue]);
      await stop(t);
      expect(told, [SpeechResult.interrupted]);
    });

    testOn('read to the end', (t) async {
      await on(t, recording: sure);
      await say(t);
      await phone.started();
      await pass(t, 2000);
      await phone.finished('spoken');
      await t.pump();
      expect(told, [SpeechResult.spoken]);
      await sayParts(t, [dialogue]);
      await phone.started();
      await phone.line(1);
      await phone.finished('spoken');
      await t.pump();
      expect(told, [SpeechResult.spoken]);
    });

    testOn('begun anew and stopped before it sounds', (t) async {
      await on(t, recording: sure);
      await say(t);
      await phone.started();
      await pass(t, 2000);
      final before = told;
      await say(t);
      expect(before.last, SpeechResult.interrupted);
      told.clear();
      place = null;
      await stop(t);
      expect(told, [SpeechResult.interrupted]);
      expect(place, isNull);
    });

    testOn('a failure', (t) async {
      await on(t);
      await sayParts(t, [dialogue]);
      await phone.started();
      await phone.line(1);
      await phone.finished('failed');
      await t.pump();
      expect(told, [SpeechResult.failed]);
    });
  });

  testOn('a call is an interruption too', (t) async {
    await on(t, recording: sure);
    await say(t);
    await phone.started();
    await until(t, () => replies.isNotEmpty);
    await pass(t, 2000);
    await phone.finished('interrupted');
    await t.pump();
    expect((place!.reply, told.last), (1, SpeechResult.interrupted));
  });

  group('a word', () {
    testOn('after the stop does not change the place', (t) async {
      await on(t, recording: sure);
      await stopAfter(t, 2000);
      final before = place;
      final word = await tapWord(t);
      await phone.finished('spoken');
      await t.pump();
      expect(word, [SpeechResult.spoken]);
      expect(place, before);
      await tapWord(t);
      speech.stop();
      await t.pump();
      expect(place, before);
    });

    testOn('stops the text: the place is told', (t) async {
      await on(t, recording: sure);
      await say(t);
      await phone.started();
      await until(t, () => replies.isNotEmpty);
      await pass(t, 2000);
      await tapWord(t);
      expect(place!.reply, 1);
    });

    for (final isPlayed in [false, true]) {
      final when = isPlayed ? 'before the sound' : 'while the start is cut off';

      testOn('$when: the text goes on after it', (t) async {
        await on(t, recording: sure);
        await stopAfter(t, 2000);
        await say(t, isOn: true);
        if (isPlayed) await untilOn(t);
        await tapWord(t);
        await settle(t);
        expect(phone.playedFromMemory, hasLength(isPlayed ? 1 : 0));
        await phone.finished('spoken');
        await untilOn(t, isPlayed ? 2 : 1);
        expect(phone.playedFromMemory.last, rest(148));
        await phone.started();
        expect(
          [replies, told],
          [
            [1],
            isEmpty,
          ],
        );
      });

      testOn('$when, then a stop: the same place', (t) async {
        await on(t, recording: sure);
        await stopAfter(t, 2000);
        final before = place;
        await say(t, isOn: true);
        if (isPlayed) await untilOn(t);
        await tapWord(t);
        await stop(t);
        expect(told, [before, SpeechResult.interrupted]);
        await phone.finished('spoken');
        await settle(t);
        expect(phone.playedFromMemory, hasLength(isPlayed ? 1 : 0));
      });
    }

    testOn('before the phone reads on: the text goes on after it', (t) async {
      await on(t);
      await sayParts(t, [dialogue]);
      await phone.started();
      await phone.line(1);
      await stop(t);
      await sayParts(t, [dialogue], isOn: true);
      await tapWord(t);
      await phone.finished('spoken');
      await t.pump();
      expect(phone.words.last, 'Ebe!\nAba ebe aba, ebe aba.');
      expect(told, isEmpty);
    });
  });

  testOn('stopped before it sounds again: the same place', (t) async {
    await on(t, recording: sure);
    await stopAfter(t, 2000);
    final before = place;
    await say(t, isOn: true);
    await stop(t);
    expect(told, [before, SpeechResult.interrupted]);
    await settle(t);
    expect(phone.playedFromMemory, isEmpty);

    await say(t, isOn: true);
    await untilOn(t);
    await stop(t);
    expect(told, [before, SpeechResult.interrupted]);
  });

  group('the phone reads the same reply', () {
    const left = 'Ebe!\nAba ebe aba, ebe aba.';

    testOn('if the recording is gone', (t) async {
      await on(t, recording: sure);
      await stopAfter(t, 2000);
      file().deleteSync();
      await say(t, isOn: true);
      await until(t, () => phone.words.isNotEmpty);
      expect(phone.words, [left]);
      await phone.started();
      await phone.line(0);
      await stop(t);
      expect(replies, [1]);
      expect(place, (part: 0, reply: 1, time: null, starts: null));
    });

    testOn('if Gemini is turned off', (t) async {
      await on(t, recording: sure);
      await stopAfter(t, 2000);
      await speech.setCloudOn(false);
      await say(t, isOn: true);
      expect((phone.words.single, phone.playedFromMemory.length), (left, 0));
    });

    for (final (how, isShown) in [('failed', false), ('damaged', true)]) {
      testOn('if the rest has $how, and the file stays', (t) async {
        await on(t, recording: sure);
        await stopAfter(t, 2000);
        await say(t, isOn: true);
        await untilOn(t);
        await phone.finished(how);
        await t.pump();
        expect(phone.words, [left]);
        // The same as in reading from the beginning.
        expect(told, [if (isShown) (reason: SpeechResult.noAnswer, at: now)]);
        expect(file().readAsBytesSync(), sure);
        await phone.started();
        await phone.line(0);
        expect(replies, [1]);
      });
    }

    testOn('or from the beginning if the reply is not known', (t) async {
      await on(t, recording: unsure);
      await stopAfter(t, 4000, lines: unsureDialogue, isFound: false);
      await say(t, lines: unsureDialogue, isOn: true);
      await untilOn(t);
      await phone.finished('damaged');
      await t.pump();
      expect(phone.words, ['Aba. Ebe.\nAba. Ebe.']);
      expect(file().existsSync(), isTrue);
    });
  });

  testOn('no recording and no voice on the phone', (t) async {
    await on(t, recording: sure, voice: false);
    await stopAfter(t, 2000);
    file().deleteSync();
    await say(t, isOn: true);
    await until(t, () => told.isNotEmpty);
    expect(told, [SpeechResult.noVoice]);
  });

  testOn('another kind of file plays from the beginning', (t) async {
    final other = Uint8List.fromList(List.filled(500, 7));
    await on(t, recording: other);
    await stopAfter(t, 4000, isFound: false);
    await say(t, isOn: true);
    await until(t, () => phone.played.length == 2);
    expect(phone.playedFromMemory, isEmpty);
    await phone.started();
    await pass(t, 500);
    await stop(t);
    expect(place!.time, const Duration(milliseconds: 500));
    await say(t, isOn: true);
    await until(t, () => phone.played.length == 3);
    await phone.finished('damaged');
    await t.pump();
    expect(phone.words, hasLength(1));
    expect(file().existsSync(), isTrue);
  });
}
