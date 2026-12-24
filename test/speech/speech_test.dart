import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:openpagelex/ai/ai_keys.dart';
import 'package:openpagelex/data/models.dart';
import 'package:openpagelex/data/store.dart';
import 'package:openpagelex/speech/speech.dart';

import '../helpers.dart';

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
      'text': 'aba',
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

  testWidgets('an error means no voice, but does not take away a found one', (
    t,
  ) async {
    final phone = FakePhoneVoice()
      ..answer = Future.error(PlatformException(code: 'no_engine'))
      ..answer!.ignore();
    final speech = testSpeech(readyStore());
    await t.pump();
    expect(speech.hasVoice, isFalse);
    phone.answer = null;
    await background(t);
    await foreground(t);
    expect(speech.hasVoice, isTrue);
    phone.answer = Future.error(PlatformException(code: 'no_engine'))..ignore();
    await background(t);
    await foreground(t);
    expect(speech.hasVoice, isTrue);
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

  testWidgets('remembers a failure until a word is read', (t) async {
    final (phone, speech) = await ready(t);
    var notifications = 0;
    speech.addListener(() => notifications++);
    for (final (result, hasFailed) in [
      ('failed', true),
      ('interrupted', true),
      ('spoken', false),
      ('interrupted', false),
    ]) {
      say(speech, ['aba']);
      await t.pump();
      await phone.finished(result);
      expect(speech.hasFailed, hasFailed, reason: result);
    }
    expect(notifications, 2);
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
            'nonsense instead of a sound',
            (_) async => voiceAnswer(List.filled(60, 1)),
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
        expect(speech.cloudFailure, reason);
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
      expect(speech.cloudFailure, SpeechResult.noAnswer);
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

    testWidgets('no request for 15 minutes after 429', (t) async {
      respond = (_) async => http.Response('', 429);
      final (phone, speech) = await on(t);
      Future<void> say(String word) async {
        sayWord(speech, word);
        await t.pump();
        await phone.finished('spoken');
      }

      await say('aba');
      now = now.add(const Duration(minutes: 14, seconds: 59));
      await say('ebe');
      expect((sent.length, speech.cloudFailure), (1, SpeechResult.limit));
      now = now.add(const Duration(seconds: 1));
      respond = (_) async => voiceAnswer();
      await say('ebe');
      expect((sent.length, speech.cloudFailure), (2, null));
    });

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
  });
}
