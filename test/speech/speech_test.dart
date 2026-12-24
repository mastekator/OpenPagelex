import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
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
}
