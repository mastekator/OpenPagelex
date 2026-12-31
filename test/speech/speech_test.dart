import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:openpagelex/ai/ai_client.dart' show AiException;
import 'package:openpagelex/ai/ai_keys.dart';
import 'package:openpagelex/data/models.dart';
import 'package:openpagelex/data/schema.dart';
import 'package:openpagelex/data/store.dart';
import 'package:openpagelex/speech/speech.dart';

import '../helpers.dart';
import 'cut_recording_test.dart' show record, wavOf;

void main() {
  /// The results of [words] said one after another, filled in as they come.
  List<SpeechResult?> say(Speech speech, List<String> words, {Object? owner}) {
    final results = List<SpeechResult?>.filled(words.length, null);
    for (final (i, word) in words.indexed) {
      speech.speak(word, owner: owner).then((r) => results[i] = r);
    }
    return results;
  }

  Future<void> background(WidgetTester t) async {
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]) {
      t.binding.handleAppLifecycleStateChanged(state);
    }
    await t.pump();
  }

  Future<void> foreground(WidgetTester t) async {
    for (final state in [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      t.binding.handleAppLifecycleStateChanged(state);
    }
    await t.pump();
  }

  Future<(FakePhoneVoice, Speech)> ready(WidgetTester t) async {
    final phone = FakePhoneVoice();
    final speech = testSpeech(readyStore());
    await t.pump();
    expect(speech.hasVoice, isTrue);
    return (phone, speech);
  }

  testWidgets('a word is read with the chosen voice', (t) async {
    final (phone, speech) = await ready(t);
    expect(phone.calls.single.arguments, 'xx');
    final results = say(speech, ['aba']);
    await t.pump();
    expect(phone.calls.last.arguments, {
      'id': 1,
      'isQuiet': false,
      'lines': ['aba'],
      'voice': 'xaxa',
    });
    await phone.started();
    // A long phrase is not a failure.
    await t.pump(const Duration(seconds: 30));
    expect(results, [null]);
    await phone.finished('spoken');
    await t.pump();
    expect(results, [SpeechResult.spoken]);
  });

  testWidgets(
    'a new word interrupts the previous one, whose late events change nothing',
    (t) async {
      final (phone, speech) = await ready(t);
      final results = say(speech, ['aba', 'ebe']);
      await t.pump();
      expect(results, [SpeechResult.interrupted, null]);
      await phone.started(1);
      await phone.finished('interrupted', 1);
      await t.pump();
      expect(results.last, isNull);
      await phone.started();
      await phone.finished('spoken');
      await t.pump();
      expect(results.last, SpeechResult.spoken);
    },
  );

  testWidgets('silence for 4 seconds is a failure', (t) async {
    final (phone, speech) = await ready(t);
    final results = say(speech, ['aba']);
    await t.pump(const Duration(milliseconds: 3900));
    expect(results, [null]);
    await t.pump(const Duration(milliseconds: 100));
    await t.pump();
    expect(results, [SpeechResult.failed]);
    expect(phone.count('stop'), 1);
    // The list is read again: on Android this connects to the engine.
    expect(phone.count('voices'), 2);
  });

  testWidgets('a failure and an interruption by the phone are told apart', (
    t,
  ) async {
    final (phone, speech) = await ready(t);
    for (final result in [SpeechResult.failed, SpeechResult.interrupted]) {
      final results = say(speech, ['aba']);
      await t.pump();
      await phone.finished(result.name);
      await t.pump();
      expect(results, [result]);
    }
  });

  testWidgets('only a word that begins by itself is quiet and gives way', (
    t,
  ) async {
    final (phone, speech) = await ready(t);
    final asked = say(speech, ['aba']);
    speech
      ..ask()
      ..stopUnasked();
    await t.pump();
    expect(
      [asked.single, phone.quiet, phone.count('stop')],
      [
        null,
        [false],
        0,
      ],
    );
    SpeechResult? result;
    speech.speak('ebe', isAsked: false).then((r) => result = r).ignore();
    await t.pump();
    expect(phone.quiet, [false, true]);
    speech.stopUnasked();
    await t.pump();
    expect((result, phone.count('stop')), (SpeechResult.interrupted, 1));
  });

  testWidgets('asked for before the phone has begun: heard after all', (
    t,
  ) async {
    final (phone, speech) = await ready(t);
    SpeechResult? result;
    speech.speak('aba', isAsked: false).then((r) => result = r).ignore();
    speech.ask();
    await t.pump();
    expect(
      [phone.words, phone.quiet],
      [
        ['aba', 'aba'],
        [true, false],
      ],
    );
    await phone.finished('interrupted', 1);
    await t.pump();
    expect(result, isNull);
    await phone.finished('spoken');
    await t.pump();
    expect(result, SpeechResult.spoken);
  });

  testWidgets('stops only the word of its owner', (t) async {
    final (phone, speech) = await ready(t);
    final results = say(speech, ['aba'], owner: 'next');
    await t.pump();
    speech.stop(owner: 'closed');
    await t.pump();
    expect((results.single, phone.count('stop')), (null, 0));
    speech.stop(owner: 'next');
    await t.pump();
    expect(
      (results.single, phone.count('stop')),
      (SpeechResult.interrupted, 1),
    );
  });

  testWidgets('not known until the phone answers', (t) async {
    final phone = FakePhoneVoice();
    final gate = Completer<void>();
    phone.answer = gate.future;
    final speech = testSpeech(readyStore());
    await t.pump(const Duration(seconds: 9));
    expect(speech.hasVoice, isNull);
    expect(await speech.speak('aba'), SpeechResult.noVoice);
    await t.pump(const Duration(seconds: 2));
    expect(speech.hasVoice, isFalse, reason: 'nobody waits forever');
    gate.complete();
    await t.pump();
    expect(speech.hasVoice, isTrue, reason: 'a late answer still counts');
  });

  group('coming back to the app', () {
    Future<void> comeBack(
      WidgetTester t,
      FakePhoneVoice phone,
      Future<void>? answer,
    ) async {
      phone.answer = answer?..ignore();
      await background(t);
      await foreground(t);
    }

    Future<void> error(String code) =>
        Future.error(PlatformException(code: code));

    testWidgets('the voice leaves and returns with the speech engine', (
      t,
    ) async {
      final phone = FakePhoneVoice()..answer = (error('no_engine')..ignore());
      final speech = testSpeech(readyStore());
      await t.pump();
      expect(speech.hasVoice, isFalse);
      await comeBack(t, phone, null);
      expect(speech.hasVoice, isTrue);
      await comeBack(t, phone, error('no_engine'));
      expect(speech.hasVoice, isFalse);
      expect(await speech.speak('aba'), SpeechResult.noVoice);
      await comeBack(t, phone, null);
      expect(speech.hasVoice, isTrue);
    });

    testWidgets('another error does not take away the voice', (t) async {
      final (phone, speech) = await ready(t);
      await comeBack(t, phone, error('other'));
      expect(speech.hasVoice, isTrue);
    });

    testWidgets('nor does silence, but a late answer still counts', (t) async {
      final (phone, speech) = await ready(t);
      final gate = Completer<void>();
      await comeBack(t, phone, gate.future);
      await t.pump(const Duration(seconds: 11));
      expect(speech.hasVoice, isTrue);
      gate.completeError(PlatformException(code: 'no_engine'));
      await t.pump();
      expect(speech.hasVoice, isFalse);
    });

    testWidgets('an answer to an earlier question changes nothing', (t) async {
      final (phone, speech) = await ready(t);
      final gate = Completer<void>();
      await comeBack(t, phone, gate.future);
      await comeBack(t, phone, null);
      gate.completeError(PlatformException(code: 'no_engine'));
      await t.pump();
      expect(speech.hasVoice, isTrue);
    });
  });

  testWidgets('a voice without a promise to work offline is not used', (
    t,
  ) async {
    FakePhoneVoice(
      voices: [
        {...FakePhoneVoice.xaxa}..remove('offline'),
      ],
    );
    final speech = testSpeech(readyStore());
    await t.pump();
    expect(speech.hasVoice, isFalse);
  });

  testWidgets(
    'going to the background stops the word, coming back finds new voices',
    (t) async {
      final phone = FakePhoneVoice(voices: []);
      final speech = testSpeech(readyStore());
      await t.pump();
      expect(speech.hasVoice, isFalse);
      phone.voices = [FakePhoneVoice.xaxa];
      await background(t);
      await foreground(t);
      expect(speech.hasVoice, isTrue);
      final results = say(speech, ['aba']);
      await background(t);
      expect(results, [SpeechResult.interrupted]);
      phone.voices = [];
      await foreground(t);
      expect(speech.hasVoice, isFalse);
    },
  );

  testWidgets('follows the learning language', (t) async {
    final phone = FakePhoneVoice();
    final store = newStore();
    final speech = testSpeech(store);
    await t.pump();
    expect((speech.hasVoice, phone.calls.length), (null, 0));
    store.setUpLanguages(learning: 'xx', hints: ['yy']);
    await t.pump();
    expect(speech.hasVoice, isTrue);
    store.setLearningLanguage('word');
    expect(speech.hasVoice, isNull);
    await t.pump();
    expect(speech.hasVoice, isFalse);
  });

  testWidgets('forgets why cards were postponed with the language', (t) async {
    final store = readyStore();
    FakePhoneVoice();
    final speech = testSpeech(store);
    await t.pump();
    var changes = 0;
    speech.addListener(() => changes++);
    speech
      ..postponedBecause = SpeechResult.limit
      ..postponedBecause = SpeechResult.limit;
    expect(changes, 1);
    store.setLearningLanguage('word');
    expect(speech.postponedBecause, isNull);
    await t.pump();
  });

  group('the cloud voice', () {
    late Store store;
    late Directory folder;
    late List<http.Request> sent;
    late MockClientHandler respond;
    late DateTime now;

    setUp(() {
      FlutterSecureStorage.setMockInitialValues({'voice': 'google key-1'});
      store = readyStore()
        ..createLesson('Lesson 1', const [ItemInput('aba'), ItemInput('ebe')]);
      folder = newFolder();
      sent = [];
      respond = (_) async => voiceAnswer();
      now = DateTime(2030);
    });

    int idOf(String term) =>
        store.terms().entries.firstWhere((e) => e.value == term).key;

    Speech create() => testSpeech(
      store,
      folder: folder,
      now: () => now,
      respond: (request) {
        sent.add(request);
        return respond(request);
      },
    );

    /// With or without a [voice] on the phone.
    Future<(FakePhoneVoice, Speech)> on(
      WidgetTester t, {
      bool voice = true,
    }) async {
      final phone = FakePhoneVoice(voices: [if (voice) FakePhoneVoice.xaxa]);
      final speech = create();
      await speech.setCloudOn(true);
      await t.pump();
      expect(speech.hasVoice, isTrue);
      return (phone, speech);
    }

    /// The result of a lesson's [word], filled in when it comes.
    List<SpeechResult?> sayWord(Speech speech, String word) {
      final result = <SpeechResult?>[null];
      speech
          .speak(word, itemId: idOf(word))
          .then((r) => result[0] = r)
          .ignore();
      return result;
    }

    /// Asks for [word] and lets the phone finish it.
    Future<void> hear(
      WidgetTester t,
      FakePhoneVoice phone,
      Speech speech,
      String word,
    ) async {
      sayWord(speech, word);
      await t.pump();
      await phone.finished('spoken');
      await t.pump();
    }

    testWidgets('requests a word once, then plays it without a network', (
      t,
    ) async {
      final (phone, speech) = await on(t);
      final first = sayWord(speech, 'aba');
      await t.pump();
      expect(phone.played.single.readAsBytesSync(), testWav());
      expect(phone.calls.last.arguments, containsPair('id', 1));
      await phone.started();
      await t.pump(const Duration(seconds: 30));
      expect(first, [null]);
      await phone.finished('spoken');
      await t.pump();
      expect(first, [SpeechResult.spoken]);

      respond = (_) => throw http.ClientException('no network');
      // Also after a restart.
      for (final restart in [false, true]) {
        final now = restart ? create() : speech;
        await t.pump();
        final next = sayWord(now, 'aba');
        await t.pump();
        await phone.finished('spoken');
        await t.pump();
        expect(next, [SpeechResult.spoken]);
      }
      expect([sent.length, phone.played.length, phone.words], [1, 3, isEmpty]);
    });

    testWidgets('the previous word is silent while a new one is requested', (
      t,
    ) async {
      final (phone, speech) = await on(t);
      sayWord(speech, 'aba');
      await t.pump();
      await phone.started();
      final answer = Completer<http.Response>();
      respond = (_) => answer.future;
      sayWord(speech, 'ebe');
      await t.pump();
      expect((phone.played.length, phone.calls.last.method), (1, 'stop'));
      answer.complete(voiceAnswer());
      await t.pump();
      expect(phone.played.length, 2);
      await phone.finished('spoken');
    });

    testWidgets('two taps in a row make one request', (t) async {
      final answer = Completer<http.Response>();
      respond = (_) => answer.future;
      final (phone, speech) = await on(t);
      final first = sayWord(speech, 'aba');
      await t.pump(const Duration(seconds: 3));
      final second = sayWord(speech, 'aba');
      await t.pump(const Duration(seconds: 3));
      expect(
        [first, second],
        [
          [SpeechResult.interrupted],
          [null],
        ],
      );
      answer.complete(voiceAnswer());
      await t.pump();
      expect([sent.length, phone.played.length, phone.words], [1, 1, isEmpty]);
      await phone.finished('spoken');
    });

    for (final (name, handler, reason)
        in <(String, MockClientHandler, SpeechResult)>[
          (
            'no network',
            (_) => throw http.ClientException('no network'),
            SpeechResult.noNetwork,
          ),
          ('429', (_) async => http.Response('', 429), SpeechResult.limit),
          (
            'a wrong key',
            (_) async => http.Response('', 403),
            SpeechResult.wrongKey,
          ),
          (
            'no money',
            (_) async => http.Response('Your credit balance is too low', 400),
            SpeechResult.limit,
          ),
          ('404', (_) async => http.Response('', 404), SpeechResult.unfitModel),
          ('504', (_) async => http.Response('', 504), SpeechResult.noAnswer),
          (
            'nonsense instead of a sound',
            (_) async => voiceAnswer(List.filled(60, 1)),
            SpeechResult.unfitModel,
          ),
          (
            'a silent file',
            (_) async => voiceAnswer(wavOf(record([50]))),
            SpeechResult.noAnswer,
          ),
        ]) {
      testWidgets('$name: the phone reads', (t) async {
        respond = handler;
        final (phone, speech) = await on(t);
        final read = sayWord(speech, 'aba');
        await t.pump();
        expect(
          [phone.words, phone.played],
          [
            ['aba'],
            isEmpty,
          ],
        );
        expect(speech.cloudFailure?.reason, reason);
        await phone.finished('spoken');
        await t.pump();
        expect(read, [SpeechResult.spoken]);
      });

      testWidgets('$name and no voice on the phone: the reason is told', (
        t,
      ) async {
        respond = handler;
        final (phone, speech) = await on(t, voice: false);
        final failed = sayWord(speech, 'aba');
        await t.pump();
        expect(failed, [reason]);
        expect([phone.words, phone.played], [isEmpty, isEmpty]);
      });
    }

    testWidgets('a silent file is not kept, the next tap asks again', (
      t,
    ) async {
      respond = (_) async => voiceAnswer(wavOf(record([50])));
      final (phone, speech) = await on(t);
      await hear(t, phone, speech, 'aba');
      expect(speech.hasRecording(idOf('aba'), 'aba'), isFalse);

      respond = (_) async => voiceAnswer();
      await hear(t, phone, speech, 'aba');
      expect(phone.words, ['aba'], reason: 'only the first time');
      expect(phone.played.single.readAsBytesSync(), testWav());
      expect((sent.length, speech.cloudFailure), (2, null));
    });

    testWidgets('nobody waits longer than 4 seconds, a late answer is kept', (
      t,
    ) async {
      final answer = Completer<http.Response>();
      respond = (_) => answer.future;
      final (phone, speech) = await on(t);
      sayWord(speech, 'aba');
      await t.pump(const Duration(milliseconds: 3900));
      expect(phone.words, isEmpty);
      await t.pump(const Duration(milliseconds: 100));
      expect(phone.words, ['aba']);
      expect(speech.cloudFailure?.reason, SpeechResult.noAnswer);
      await t.pump(const Duration(seconds: 3));
      answer.complete(voiceAnswer());
      await t.pump();
      expect(phone.played, isEmpty, reason: 'the word is being read already');
      expect(speech.cloudFailure, isNull);
      sayWord(speech, 'aba');
      await t.pump();
      expect((sent.length, phone.played.length), (1, 1));
      await phone.finished('spoken');
    });

    group('tells about the waiting', () {
      late List<bool> waits;
      setUp(() => waits = []);
      void sayAba(Speech speech) =>
          speech.speak('aba', itemId: idOf('aba'), onWait: waits.add).ignore();

      testWidgets('after 300 ms and until the sound', (t) async {
        final answer = Completer<http.Response>();
        respond = (_) => answer.future;
        final (phone, speech) = await on(t);
        sayAba(speech);
        await t.pump(const Duration(milliseconds: 299));
        expect(waits, isEmpty);
        await t.pump(const Duration(milliseconds: 1));
        expect(waits, [true]);
        answer.complete(voiceAnswer());
        await t.pump();
        await t.pump();
        expect((phone.played.length, waits.length), (1, 1));
        await phone.started();
        expect(waits, [true, false]);
        await phone.finished('spoken');
      });

      testWidgets('also until the phone reads instead', (t) async {
        respond = (_) async => http.Response('', 500);
        final (phone, speech) = await on(t);
        sayAba(speech);
        await t.pump();
        expect(phone.words, ['aba']);
        await t.pump(const Duration(milliseconds: 300));
        expect(waits, [true]);
        await phone.started();
        expect(waits, [true, false]);
        await phone.finished('spoken');
      });

      testWidgets('not without a request, however slow the phone is', (
        t,
      ) async {
        final (phone, speech) = await on(t);
        Future<void> slowly() async {
          sayAba(speech);
          await t.pump();
          await t.pump(const Duration(seconds: 3));
          expect(waits, isNot(contains(true)));
          await phone.started();
          await phone.finished('spoken');
        }

        await hear(t, phone, speech, 'aba');
        await slowly();
        expect(phone.played, hasLength(2), reason: 'a recording');
        phone.played.last.deleteSync();
        respond = (_) async => http.Response('', 429);
        await hear(t, phone, speech, 'aba');
        final requests = sent.length;
        await slowly();
        expect(sent, hasLength(requests), reason: 'a refusal');
        await speech.setCloudOn(false);
        await slowly();
      });

      testWidgets('not after it is stopped', (t) async {
        respond = (_) => Completer<http.Response>().future;
        final (_, speech) = await on(t);
        sayAba(speech);
        await t.pump(const Duration(milliseconds: 200));
        speech.stop();
        // The request ends by itself.
        await t.pump(const Duration(seconds: 30));
        expect(waits, isEmpty);
      });
    });

    testWidgets('knows what is recorded', (t) async {
      final (phone, speech) = await on(t);
      // The mark that the voice is on and a file that is not finished do not count.
      File('${folder.path}/1-0.wav.tmp').createSync();
      expect(speech.hasRecordings, isFalse);
      await hear(t, phone, speech, 'aba');
      expect(speech.hasRecordings, isTrue);
      expect(speech.hasRecording(idOf('aba'), 'aba'), isTrue);
      expect(speech.hasRecording(idOf('ebe'), 'ebe'), isFalse);
    });

    for (final (status, body) in [
      (429, ''),
      (400, 'Your credit balance is too low'),
    ]) {
      testWidgets('no request for 15 minutes after $status', (t) async {
        respond = (_) async => http.Response(body, status);
        final (phone, speech) = await on(t);
        Future<void> say(String word) async {
          sayWord(speech, word);
          await t.pump();
          await phone.finished('spoken');
        }

        await say('aba');
        now = now.add(const Duration(minutes: 14, seconds: 59));
        await say('ebe');
        expect(
          (sent.length, speech.cloudFailure?.reason),
          (1, SpeechResult.limit),
        );
        now = now.add(const Duration(seconds: 1));
        respond = (_) async => voiceAnswer();
        await say('ebe');
        expect((sent.length, speech.cloudFailure?.reason), (2, null));
      });
    }

    testWidgets('a rejected key is not sent again, a new one works at once', (
      t,
    ) async {
      respond = (request) async => request.headers.containsValue('key-2')
          ? voiceAnswer()
          : http.Response('', 401);
      final (phone, speech) = await on(t);
      for (final word in ['aba', 'ebe']) {
        sayWord(speech, word);
        await t.pump();
        await phone.finished('spoken');
      }
      expect(sent.length, 1);
      await const AiKeys().writeVoice('google', 'key-2');
      sayWord(speech, 'aba');
      await t.pump();
      expect((sent.length, phone.played.length), (2, 1));
      await phone.finished('spoken');
    });

    testWidgets('sends nothing until it is on with a key and a consent', (
      t,
    ) async {
      final phone = FakePhoneVoice(voices: []);
      final speech = create();
      Future<void> isSilent() async {
        await t.pump();
        expect(speech.hasVoice, isFalse);
        expect(
          await speech.speak('aba', itemId: idOf('aba')),
          SpeechResult.noVoice,
        );
        expect([sent, phone.played], [isEmpty, isEmpty]);
      }

      await isSilent();
      FlutterSecureStorage.setMockInitialValues({});
      await speech.setCloudOn(true);
      await isSilent();
      FlutterSecureStorage.setMockInitialValues({'voice': 'key-1'});
      await speech.setCloudOn(true);
      await isSilent();
      await const AiKeys().writeVoice('google', 'key-1');
      await speech.setCloudOn(true);
      expect((speech.hasVoice, speech.hasSystemVoice), (true, false));
      await speech.setCloudOn(false);
      await isSilent();
    });

    testWidgets('a key deleted meanwhile is not missed', (t) async {
      final (_, speech) = await on(t, voice: false);
      await const AiKeys().delete(KeySlot.voice);
      final result = sayWord(speech, 'aba');
      await t.pump();
      expect(
        [result, sent],
        [
          [SpeechResult.noVoice],
          isEmpty,
        ],
      );
      expect(speech.hasVoice, isFalse);
    });

    testWidgets('only words of lessons are sent', (t) async {
      final (phone, speech) = await on(t);
      speech.speak('new').ignore();
      await t.pump();
      speech.speak('edited', itemId: idOf('aba')).ignore();
      await t.pump();
      expect(
        [phone.words, sent],
        [
          ['new', 'edited'],
          isEmpty,
        ],
      );
      await phone.finished('spoken');

      phone.voices = [];
      await background(t);
      await foreground(t);
      expect((speech.hasVoice, speech.hasSystemVoice), (true, false));
      expect(await speech.speak('new'), SpeechResult.noVoice);
    });

    testWidgets('an answer for a word edited meanwhile is thrown away', (
      t,
    ) async {
      final answer = Completer<http.Response>();
      respond = (_) => answer.future;
      final (phone, speech) = await on(t);
      sayWord(speech, 'aba');
      await t.pump();
      store.updateItem(idOf('aba'), const ItemInput('abb'));
      answer.complete(voiceAnswer());
      await t.pump();
      expect(
        [phone.words, phone.played],
        [
          ['aba'],
          isEmpty,
        ],
      );
      expect(folder.listSync().map((f) => f.uri.pathSegments.last), ['on']);
      await phone.finished('spoken');
    });

    testWidgets('no space: the phone reads the word', (t) async {
      final (phone, speech) = await on(t);
      fillDisk();
      final result = sayWord(speech, 'aba');
      await t.pump();
      IOOverrides.global = null;
      expect(
        [phone.words, phone.played, phone.playedFromMemory],
        [
          ['aba'],
          isEmpty,
          isEmpty,
        ],
      );
      await phone.finished('spoken');
      await t.pump();
      expect(result, [SpeechResult.spoken]);
    });

    testWidgets('a damaged recording is read by the phone and made again', (
      t,
    ) async {
      final (phone, speech) = await on(t);
      final result = sayWord(speech, 'aba');
      await t.pump();
      await phone.finished('damaged');
      expect(
        [phone.words, phone.played.single.existsSync()],
        [
          ['aba'],
          false,
        ],
      );
      await phone.finished('spoken');
      await t.pump();
      expect(result, [SpeechResult.spoken]);
      sayWord(speech, 'aba');
      await t.pump();
      expect((sent.length, phone.played.length), (2, 2));
      await phone.finished('spoken');
    });

    testWidgets('a recording that did not start stays', (t) async {
      final (phone, speech) = await on(t);
      sayWord(speech, 'aba');
      await t.pump();
      await phone.finished('failed');
      expect(
        [phone.words, phone.played.single.existsSync()],
        [
          ['aba'],
          true,
        ],
      );
      await phone.finished('spoken');

      final stops = phone.count('stop');
      sayWord(speech, 'aba');
      await t.pump(const Duration(seconds: 4));
      expect((phone.words.length, phone.count('stop')), (2, stops + 1));
      expect((sent.length, phone.played.last.existsSync()), (1, true));
      await phone.finished('spoken');
    });

    testWidgets('leaving the screen stops the waiting and the playing', (
      t,
    ) async {
      final answer = Completer<http.Response>();
      respond = (_) => answer.future;
      final (phone, speech) = await on(t);
      final waiting = sayWord(speech, 'aba');
      await t.pump();
      speech.stop();
      answer.complete(voiceAnswer());
      await t.pump();
      expect(waiting, [SpeechResult.interrupted]);
      expect([phone.words, phone.played], [isEmpty, isEmpty]);

      final playing = sayWord(speech, 'aba');
      await t.pump();
      await phone.started();
      speech.stop();
      await t.pump();
      expect(
        [playing, sent.length],
        [
          [SpeechResult.interrupted],
          1,
        ],
      );
    });

    testWidgets('a new key does not wait for the limit of the old one', (
      t,
    ) async {
      respond = (request) async => request.headers.containsValue('key-2')
          ? voiceAnswer()
          : http.Response('', 429);
      final (phone, speech) = await on(t);
      await hear(t, phone, speech, 'aba');
      expect(speech.cloudFailure?.reason, SpeechResult.limit);
      await const AiKeys().writeVoice('google', 'key-2');
      await speech.readCloudKey();
      expect(speech.cloudFailure, isNull);
      await hear(t, phone, speech, 'aba');
      expect((sent.length, phone.played.length), (2, 1));

      // The old one still waits.
      await const AiKeys().writeVoice('google', 'key-1');
      await speech.readCloudKey();
      await hear(t, phone, speech, 'ebe');
      expect(
        (sent.length, speech.cloudFailure?.reason),
        (2, SpeechResult.limit),
      );
    });

    testWidgets('the time of a refusal is the time of the request', (t) async {
      respond = (_) async => http.Response('', 429);
      final (phone, speech) = await on(t);
      final first = now;
      await hear(t, phone, speech, 'aba');
      now = now.add(const Duration(minutes: 5));
      await hear(t, phone, speech, 'ebe');
      expect(sent.length, 1);
      expect(speech.cloudFailure, (reason: SpeechResult.limit, at: first));
      // Turning the voice off and on again is not a way around the limit.
      await speech.setCloudOn(false);
      expect(speech.cloudFailure, isNull);
      await speech.setCloudOn(true);
      expect(speech.cloudFailure, (reason: SpeechResult.limit, at: first));
      await hear(t, phone, speech, 'ebe');
      expect(sent.length, 1);
    });

    testWidgets('a late answer to the old key says nothing about the new one', (
      t,
    ) async {
      for (final status in [429, 401]) {
        final answer = Completer<http.Response>();
        respond = (_) => answer.future;
        await const AiKeys().writeVoice('google', 'old-$status');
        final (phone, speech) = await on(t);
        sayWord(speech, 'aba');
        await t.pump();
        await const AiKeys().writeVoice('google', 'new-$status');
        await speech.readCloudKey();
        // Neither the time that has run out nor the answer itself.
        await t.pump(const Duration(seconds: 4));
        expect(speech.cloudFailure, isNull);
        answer.complete(http.Response('', status));
        await t.pump();
        expect(speech.cloudFailure, isNull);
        await phone.finished('spoken');
        final before = sent.length;
        respond = (_) async => voiceAnswer();
        await hear(t, phone, speech, 'ebe');
        expect(sent.length, before + 1);
        for (final file in folder.listSync()) {
          file.deleteSync();
        }
      }
    });

    testWidgets('a rejected key works again after a good check', (t) async {
      respond = (_) async => http.Response('', 401);
      final (phone, speech) = await on(t);
      await hear(t, phone, speech, 'aba');
      await expectLater(
        speech.checkCloudKey('key-1'),
        throwsA(isA<AiException>()),
      );
      expect(speech.cloudFailure?.reason, SpeechResult.wrongKey);
      respond = (request) async =>
          request.method == 'GET' ? http.Response('{}', 200) : voiceAnswer();
      await speech.checkCloudKey('another');
      expect(speech.cloudFailure?.reason, SpeechResult.wrongKey);
      await speech.checkCloudKey(' key-1 ');
      expect(speech.cloudFailure, isNull);
      await hear(t, phone, speech, 'aba');
      expect(phone.played.length, 1);
    });

    testWidgets('a good check does not end the pause after the limit', (
      t,
    ) async {
      respond = (request) async =>
          http.Response('{}', request.method == 'GET' ? 200 : 429);
      final (phone, speech) = await on(t);
      await hear(t, phone, speech, 'aba');
      await speech.checkCloudKey('key-1');
      expect(speech.cloudFailure?.reason, SpeechResult.limit);
      await hear(t, phone, speech, 'ebe');
      expect(sent.where((request) => request.method == 'POST').length, 1);
    });

    testWidgets('turned off: no requests, the recordings stay', (t) async {
      final (phone, speech) = await on(t);
      await hear(t, phone, speech, 'aba');
      var changes = 0;
      speech.addListener(() => changes++);
      final recording = phone.played.single;
      await speech.setCloudOn(false);
      expect((speech.hasCloudVoice, changes), (false, 1));
      await hear(t, phone, speech, 'aba');
      await hear(t, phone, speech, 'ebe');
      expect(sent.length, 1);
      expect(phone.words, ['aba', 'ebe']);
      expect(recording.existsSync(), isTrue);
      await speech.setCloudOn(true);
      expect((speech.hasCloudVoice, changes), (true, 2));
      await hear(t, phone, speech, 'aba');
      expect((sent.length, phone.played.length), (1, 2));
    });

    testWidgets('turned off for good even if the phone cannot save that', (
      t,
    ) async {
      final (phone, speech) = await on(t);
      IOOverrides.global = _StuckMark();
      addTearDown(() => IOOverrides.global = null);
      expect(
        () => speech.setCloudOn(false),
        throwsA(isA<FileSystemException>()),
      );
      expect(File('${folder.path}/on').existsSync(), isTrue);
      expect(speech.hasCloudVoice, isFalse);
      await background(t);
      await foreground(t);
      await hear(t, phone, speech, 'aba');
      expect(sent, isEmpty);
      expect(phone.words, ['aba']);

      // Another try, when the phone is well again.
      IOOverrides.global = null;
      await speech.setCloudOn(false);
      expect(File('${folder.path}/on').existsSync(), isFalse);
    });

    testWidgets('a key without the choice or a choice without the key: off', (
      t,
    ) async {
      final phone = FakePhoneVoice();
      // After a reinstall: the Keychain has outlived the app.
      var speech = create();
      await t.pump();
      expect(speech.hasCloudVoice, isFalse);
      await hear(t, phone, speech, 'aba');
      // Keys are not in a backup.
      File('${folder.path}/on').createSync();
      FlutterSecureStorage.setMockInitialValues({});
      speech = create();
      await t.pump();
      expect(speech.hasCloudVoice, isFalse);
      await hear(t, phone, speech, 'aba');
      expect(sent, isEmpty);
    });

    testWidgets(
      'it is not known whether there is a voice until the key is read',
      (t) async {
        final (phone, _) = await on(t, voice: false);
        phone.answer = Completer<void>().future;
        final speech = create();
        expect(speech.hasVoice, isNull);
        await t.pump();
        expect((speech.hasVoice, speech.hasSystemVoice), (true, null));
        await t.pump(const Duration(seconds: 10));
        expect((speech.hasVoice, speech.hasSystemVoice), (true, false));
      },
    );

    group('the model', () {
      const first = 'gemini-3.8-flash-lite-tts', other = 'made-up-tts';

      String modelOf(http.Request request) =>
          (jsonDecode(request.body) as Map)['model'] as String;
      List<String> asked() => [for (final request in sent) modelOf(request)];
      void choose(String? model) => store.setSetting(Setting.voiceModel, model);

      testWidgets('the recommended one, then the chosen one', (t) async {
        final (phone, speech) = await on(t);
        await hear(t, phone, speech, 'aba');
        choose(other);
        expect(speech.cloudModel, other);
        // The recording stays.
        await hear(t, phone, speech, 'aba');
        expect(asked(), [first]);
        await hear(t, phone, speech, 'ebe');
        expect(asked(), [first, other]);
        expect(phone.played, hasLength(3));
        // After a restart.
        expect(create().cloudModel, other);
      });

      testWidgets('one that does not fit is not asked again', (t) async {
        respond = (_) async => http.Response('', 404);
        final (phone, speech) = await on(t);
        await hear(t, phone, speech, 'aba');
        now = now.add(const Duration(days: 1));
        await hear(t, phone, speech, 'ebe');
        expect(sent, hasLength(1));
        expect(phone.words, ['aba', 'ebe']);
        expect(speech.cloudFailure?.reason, SpeechResult.unfitModel);

        // The same one chosen by name.
        choose(first);
        await hear(t, phone, speech, 'ebe');
        expect(sent, hasLength(1));
        expect(speech.cloudFailure, isNotNull);

        // Neither a good check of the key.
        respond = (_) async => http.Response('{}', 200);
        await speech.checkCloudKey('key-1');
        expect(speech.cloudFailure, isNotNull);
        sent.clear();

        respond = (_) async => voiceAnswer();
        await const AiKeys().writeVoice('google', 'key-2');
        await speech.readCloudKey();
        expect(speech.cloudFailure, isNull);
        await hear(t, phone, speech, 'ebe');
        expect(sent, hasLength(1));
      });

      for (final status in [404, 429, 500]) {
        testWidgets('a new one is asked at once after $status', (t) async {
          respond = (request) async => modelOf(request) == first
              ? http.Response('', status)
              : voiceAnswer();
          final (phone, speech) = await on(t);
          await hear(t, phone, speech, 'aba');
          expect(speech.cloudFailure, isNotNull);
          choose(other);
          expect(speech.cloudFailure, isNull);
          await hear(t, phone, speech, 'aba');
          expect(asked(), [first, other]);
          expect(phone.played, hasLength(1));
        });
      }

      testWidgets('a new one does not make a wrong key right', (t) async {
        respond = (_) async => http.Response('', 401);
        final (phone, speech) = await on(t);
        await hear(t, phone, speech, 'aba');
        choose(other);
        expect(speech.cloudFailure?.reason, SpeechResult.wrongKey);
        await hear(t, phone, speech, 'aba');
        expect(sent, hasLength(1));
      });

      testWidgets('changed on the way: the recording is kept', (t) async {
        final answer = Completer<http.Response>();
        respond = (_) => answer.future;
        final (phone, speech) = await on(t);
        sayWord(speech, 'aba');
        await t.pump();
        choose(other);
        answer.complete(voiceAnswer());
        await t.pump();
        expect((sent.length, phone.played.length), (1, 1));
        await phone.finished('spoken');
      });

      for (final (status, isLater) in [
        for (final status in [404, 429, 500])
          for (final isLater in [false, true]) (status, isLater),
      ]) {
        testWidgets('changed on the way, then $status, a tap '
            '${isLater ? 'after' : 'before'} it: the new one is asked', (
          t,
        ) async {
          final answer = Completer<http.Response>();
          respond = (_) => answer.future;
          final (phone, speech) = await on(t);
          sayWord(speech, 'aba');
          await t.pump(const Duration(seconds: 1));
          choose(other);
          if (isLater) sayWord(speech, 'aba');
          await t.pump(const Duration(seconds: 1));
          respond = (_) async => voiceAnswer();
          answer.complete(http.Response('', status));
          await t.pump();
          expect(asked(), [first, other]);
          expect(speech.cloudFailure, isNull);
          expect([phone.played.length, phone.words], [1, isEmpty]);
          await phone.finished('spoken');
        });
      }

      testWidgets('changed on the way: a wrong key is still wrong', (t) async {
        final answer = Completer<http.Response>();
        respond = (_) => answer.future;
        final (phone, speech) = await on(t);
        sayWord(speech, 'aba');
        await t.pump();
        choose(other);
        answer.complete(http.Response('', 401));
        await t.pump();
        expect(speech.cloudFailure?.reason, SpeechResult.wrongKey);
        await phone.finished('spoken');
        await hear(t, phone, speech, 'ebe');
        expect(sent, hasLength(1));
      });

      testWidgets('both share the 4 seconds, the old one is not blamed', (
        t,
      ) async {
        final answer = Completer<http.Response>();
        respond = (_) => answer.future;
        final (phone, speech) = await on(t);
        sayWord(speech, 'aba');
        await t.pump(const Duration(seconds: 3));
        choose(other);
        // Waits for the old one, for as long as any word.
        sayWord(speech, 'aba');
        await t.pump(const Duration(milliseconds: 3900));
        expect(phone.words, isEmpty);
        await t.pump(const Duration(milliseconds: 100));
        expect(phone.words, ['aba']);
        expect(speech.cloudFailure, isNull);
        // The phone is reading already: nothing more is asked.
        answer.complete(http.Response('', 500));
        await t.pump();
        expect(sent, hasLength(1));
        expect(speech.cloudFailure, isNull);
        await phone.finished('spoken');
      });

      testWidgets('comes with a backup, which does not turn the voice on', (
        t,
      ) async {
        final files = newFolder();
        final path = File('${files.path}/old.sqlite');
        store = Store(openDatabase(path.path), now: testNow)
          ..setUpLanguages(learning: 'xx', hints: const ['yy'])
          ..createLesson('Lesson 1', const [ItemInput('aba')]);
        addTearDown(store.dispose);
        choose(other);
        final copy = File('${files.path}/copy.sqlite');
        store.exportTo(copy);
        choose(null);

        // The key is here, but the user has not turned the voice on.
        final phone = FakePhoneVoice();
        final speech = create();
        await t.pump();
        store.replaceWith(copy);
        await t.pump();
        expect((speech.cloudModel, speech.hasCloudVoice), (other, false));
        await hear(t, phone, speech, 'aba');
        expect(sent, isEmpty);
        expect(phone.words, ['aba']);

        await speech.setCloudOn(true);
        await hear(t, phone, speech, 'aba');
        expect(asked(), [other]);
      });
    });

    group('record again', () {
      final better = wavOf(record([10, 50, 10], rate: 1000), rate: 1000);

      File file(String word) => folder.listSync().whereType<File>().singleWhere(
        (f) => f.path.contains('/${idOf(word)}-'),
      );

      /// The voice is on, and there is a recording of "aba".
      Future<(FakePhoneVoice, Speech)> recorded(WidgetTester t) async {
        final (phone, speech) = await on(t);
        await hear(t, phone, speech, 'aba');
        sent.clear();
        return (phone, speech);
      }

      testWidgets('the old one plays until the new one is there', (t) async {
        final (phone, speech) = await recorded(t);
        final answer = Completer<http.Response>();
        respond = (_) => answer.future;
        final id = idOf('aba');
        final result = speech.recordAgain(id, 'aba');
        // A second tap and a panel that is opened again.
        expect(speech.recordAgain(id, 'aba'), same(result));
        expect(speech.recordingAgain(id, 'aba'), same(result));
        await t.pump();
        expect(sent, hasLength(1));

        final played = phone.played.length;
        sayWord(speech, 'aba');
        await t.pump();
        expect(phone.played, hasLength(played + 1));
        expect(phone.played.last.readAsBytesSync(), testWav());
        await phone.finished('spoken');

        answer.complete(voiceAnswer(better));
        expect(await result, isNull);
        expect(file('aba').readAsBytesSync(), better);
        expect(speech.recordingAgain(id, 'aba'), isNull);
        expect(sent, hasLength(1));
      });

      for (final (name, handler, reason)
          in <(String, MockClientHandler, SpeechResult)>[
            (
              'no network',
              (_) => throw http.ClientException('no network'),
              SpeechResult.noNetwork,
            ),
            ('429', (_) async => http.Response('', 429), SpeechResult.limit),
            (
              'a wrong key',
              (_) async => http.Response('', 403),
              SpeechResult.wrongKey,
            ),
            ('504', (_) async => http.Response('', 504), SpeechResult.noAnswer),
            (
              '404',
              (_) async => http.Response('', 404),
              SpeechResult.unfitModel,
            ),
            (
              'a file that is cut short',
              (_) async => voiceAnswer(better.sublist(0, better.length - 2)),
              SpeechResult.noAnswer,
            ),
            (
              'a file without a sound',
              (_) async => voiceAnswer(wavOf(record([]))),
              SpeechResult.noAnswer,
            ),
            (
              'a silent file',
              (_) async => voiceAnswer(wavOf(record([50]))),
              SpeechResult.noAnswer,
            ),
          ]) {
        testWidgets('$name: the old one stays', (t) async {
          final (_, speech) = await recorded(t);
          respond = handler;
          expect(await speech.recordAgain(idOf('aba'), 'aba'), reason);
          expect(file('aba').readAsBytesSync(), testWav());
          expect(speech.cloudFailure?.reason, reason);
        });
      }

      testWidgets('no space: the old one stays', (t) async {
        final (_, speech) = await recorded(t);
        respond = (_) async => voiceAnswer(better);
        fillDisk();
        expect(
          await speech.recordAgain(idOf('aba'), 'aba'),
          SpeechResult.noSpace,
        );
        IOOverrides.global = null;
        expect(file('aba').readAsBytesSync(), testWav());
      });

      testWidgets('does not wait after the limit, unlike other words', (
        t,
      ) async {
        final (phone, speech) = await recorded(t);
        final id = idOf('aba');
        respond = (_) async => http.Response('', 429);
        expect(await speech.recordAgain(id, 'aba'), SpeechResult.limit);
        await hear(t, phone, speech, 'ebe');
        expect(sent, hasLength(1));
        respond = (_) async => voiceAnswer(better);
        expect(await speech.recordAgain(id, 'aba'), isNull);
        expect(sent, hasLength(2));
        expect(speech.cloudFailure, isNull);
      });

      for (final (status, reason) in [
        (403, SpeechResult.wrongKey),
        (404, SpeechResult.unfitModel),
      ]) {
        testWidgets('${reason.name}: nothing is sent again', (t) async {
          final (_, speech) = await recorded(t);
          respond = (_) async => http.Response('', status);
          for (var i = 0; i < 2; i++) {
            expect(await speech.recordAgain(idOf('aba'), 'aba'), reason);
          }
          expect(sent, hasLength(1));
        });
      }

      testWidgets('a new model on the way: it is asked instead', (t) async {
        final (_, speech) = await recorded(t);
        final answer = Completer<http.Response>();
        respond = (_) => answer.future;
        final result = speech.recordAgain(idOf('aba'), 'aba');
        await t.pump();
        store.setSetting(Setting.voiceModel, 'made-up-tts');
        respond = (_) async => voiceAnswer(better);
        answer.complete(http.Response('', 429));
        expect(await result, isNull);
        expect(sent, hasLength(2));
        expect(file('aba').readAsBytesSync(), better);
      });

      testWidgets('waits for a request that is on its way', (t) async {
        final (_, speech) = await on(t);
        final answer = Completer<http.Response>();
        respond = (_) => answer.future;
        sayWord(speech, 'aba');
        final result = speech.recordAgain(idOf('aba'), 'aba');
        await t.pump();
        answer.complete(voiceAnswer());
        expect(await result, isNull);
        expect(sent, hasLength(1));
        speech.stop();
      });

      testWidgets('a download does not send the word too', (t) async {
        final (_, speech) = await recorded(t);
        final answer = Completer<http.Response>();
        respond = (_) => answer.future;
        final result = speech.recordAgain(idOf('aba'), 'aba');
        speech.downloadLesson(store.lessons().single.id);
        await t.pump();
        expect(sent, hasLength(1));
        respond = (_) async => voiceAnswer();
        answer.complete(voiceAnswer(better));
        expect(await result, isNull);
        for (var i = 0; i < 5; i++) {
          await t.pump();
        }
        expect(speech.download!.isRunning, isFalse);
        expect(sent, hasLength(2));
        expect(sent.last.body, contains('ebe'));
        expect(sent.last.body, isNot(contains('aba')));
        expect(file('aba').readAsBytesSync(), better);
      });

      testWidgets('a word edited or deleted meanwhile is not saved', (t) async {
        for (final change in <void Function(int id)>[
          (id) => store.updateItem(id, const ItemInput('abb')),
          (id) => store.deleteItem(id),
        ]) {
          final (phone, speech) = await on(t);
          await hear(t, phone, speech, 'ebe');
          final answer = Completer<http.Response>();
          respond = (_) => answer.future;
          final id = idOf('ebe');
          final result = speech.recordAgain(id, 'ebe');
          await t.pump();
          change(id);
          answer.complete(voiceAnswer(better));
          await result;
          expect(folder.listSync().map((f) => f.uri.pathSegments.last), ['on']);
          store.createLesson('Lesson 2', const [ItemInput('ebe')]);
          respond = (_) async => voiceAnswer();
        }
      });
    });
  });
}

/// The choice of the voice cannot be deleted.
base class _StuckMark extends IOOverrides {
  @override
  File createFile(String path) => path.endsWith('/on')
      ? _StuckFile(super.createFile(path))
      : super.createFile(path);
}

class _StuckFile extends Fake implements File {
  _StuckFile(this._file);

  final File _file;

  @override
  String get path => _file.path;

  @override
  bool existsSync() => _file.existsSync();

  @override
  void deleteSync({bool recursive = false}) =>
      throw const FileSystemException('', '', OSError('', 13));
}
