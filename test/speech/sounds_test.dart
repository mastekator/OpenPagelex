import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openpagelex/data/models.dart';
import 'package:openpagelex/data/store.dart';
import 'package:openpagelex/speech/sounds.dart';

import '../helpers.dart';

void main() {
  late Store store;
  setUp(() => store = readyStore());

  /// What is asked from now on, with the time from the next frame.
  Future<List<(String, int)>> listen(
    WidgetTester t,
    FakePhoneVoice phone,
  ) async {
    final before = phone.sounds.length;
    final heard = <(String, int)>[];
    await t.pump();
    for (var ms = 0; ms <= 1000; ms += 10) {
      await t.pump(Duration(milliseconds: ms == 0 ? 0 : 10));
      heard.addAll([
        for (final sound in phone.sounds.skip(before + heard.length))
          (sound, ms),
      ]);
    }
    return heard;
  }

  for (final (moment, moving, still) in [
    (Moment.correct, [('drops/correct-1', 20)], null),
    (Moment.typo, [('drops/typo', 20)], null),
    (Moment.mistake, [('drops/mistake', 20)], null),
    (Moment.skip, [('drops/skip', 20)], null),
    (Moment.session, [('drops/drops', 460)], [('drops/drops', 0)]),
    (
      Moment.day,
      [('drops/drops', 390), ('drops/finish', 800)],
      [('drops/finish', 0)],
    ),
    (Moment.perfect, [('drops/finish', 20)], null),
    (Moment.result, [('drops/drops', 0)], null),
  ]) {
    testWidgets('${moment.name}: the file and the time', (t) async {
      final phone = FakePhoneVoice();
      final sounds = testSounds(store)..play(moment, reduceMotion: false);
      expect(await listen(t, phone), moving);

      sounds.play(moment, reduceMotion: true);
      expect([
        for (final (sound, ms) in await listen(t, phone))
          (sound.replaceFirst('correct-2', 'correct-1'), ms),
      ], still ?? moving);
    });
  }

  testWidgets('right answers take turns', (t) async {
    final phone = FakePhoneVoice();
    final sounds = testSounds(store);
    for (var i = 0; i < 4; i++) {
      sounds.play(Moment.correct, reduceMotion: false);
      await listen(t, phone);
    }
    expect(phone.sounds, [
      for (final i in [1, 2, 3, 1]) 'drops/correct-$i',
    ]);
  });

  testWidgets('every file of both sets is in the app', (t) async {
    for (final set in SoundSet.values) {
      for (final file in Sounds.files) {
        final data = await rootBundle.load(Sounds.asset(set, file));
        expect(data.lengthInBytes, greaterThan(1000), reason: '$set $file');
      }
    }
  });

  testWidgets('a new sound cancels what has not started', (t) async {
    final phone = FakePhoneVoice();
    final sounds = testSounds(store)..play(Moment.day, reduceMotion: false);
    await t.pump();
    await t.pump(const Duration(milliseconds: 500));
    expect(phone.sounds, ['drops/drops']);
    sounds.play(Moment.skip, reduceMotion: false);
    expect(await listen(t, phone), [('drops/skip', 20)]);
  });

  testWidgets('cancelled before the first frame and after it', (t) async {
    final phone = FakePhoneVoice();
    final sounds = testSounds(store)
      ..play(Moment.correct, reduceMotion: false)
      ..cancel();
    expect(await listen(t, phone), isEmpty);
    sounds.play(Moment.correct, reduceMotion: false);
    await t.pump();
    sounds.cancel();
    expect(await listen(t, phone), isEmpty);
  });

  testWidgets('the background cancels', (t) async {
    final phone = FakePhoneVoice();
    testSounds(store).play(Moment.session, reduceMotion: false);
    await t.pump();
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      t.binding.handleAppLifecycleStateChanged(state);
    }
    expect(await listen(t, phone), isEmpty);
  });

  group('the files are loaded', () {
    List<Object?> prepared(FakePhoneVoice phone) => [
      for (final call in phone.calls)
        if (call.method == 'prepareSounds') call.arguments,
    ];
    List<String> all(SoundSet set) => [
      for (final file in Sounds.files) Sounds.asset(set, file),
    ];

    testWidgets('only when the choice changes', (t) async {
      final phone = FakePhoneVoice();
      testSounds(store);
      expect(prepared(phone), [all(SoundSet.drops)]);
      store
        ..createLesson('Lesson 1', const [
          ItemInput('aba', translations: {'yy': 'one'}),
          ItemInput('ebe', translations: {'yy': 'two'}),
        ])
        ..setSetting(Setting.newPerDay, '5')
        ..setSetting(Setting.soundSet, 'drops');
      store.answer(
        store.today(canSpeak: true).cards.first,
        correct: true,
        canSpeak: true,
      );
      expect(prepared(phone), hasLength(1));

      store.setSetting(Setting.soundSet, 'notes');
      store.setSetting(Setting.sounds, '0');
      store.setSetting(Setting.soundSet, null);
      store.setSetting(Setting.sounds, null);
      expect(prepared(phone), [
        all(SoundSet.drops),
        all(SoundSet.notes),
        isEmpty,
        all(SoundSet.drops),
      ]);
    });

    testWidgets('and a sound waits for them, unless it is cancelled', (
      t,
    ) async {
      final phone = FakePhoneVoice();
      final sounds = testSounds(store);
      for (final isCancelled in [false, true]) {
        final loading = Completer<void>();
        phone.loading = loading.future;
        store.setSetting(Setting.soundSet, isCancelled ? null : 'notes');
        sounds.play(Moment.skip, reduceMotion: false);
        await t.pump();
        await t.pump(const Duration(milliseconds: 100));
        expect(phone.sounds, isCancelled ? hasLength(1) : isEmpty);
        if (isCancelled) sounds.cancel();
        loading.complete();
        await t.pump();
        expect(phone.sounds, ['notes/skip']);
      }
    });
  });

  testWidgets('off: silent at once, also what was about to start', (t) async {
    final phone = FakePhoneVoice();
    final sounds = testSounds(store)..play(Moment.day, reduceMotion: false);
    await t.pump();
    store.setSetting(Setting.sounds, '0');
    expect(await listen(t, phone), isEmpty);
    sounds.play(Moment.correct, reduceMotion: false);
    expect(await listen(t, phone), isEmpty);
  });

  testWidgets('an unknown set is the default one', (t) async {
    final phone = FakePhoneVoice();
    store.setSetting(Setting.soundSet, 'from a newer version');
    testSounds(store).play(Moment.skip, reduceMotion: false);
    expect(await listen(t, phone), [('drops/skip', 20)]);
  });

  for (final isMissing in [true, false]) {
    testWidgets('the phone fails, ${isMissing ? 'no plugin' : 'an error'}: '
        'only silence', (t) async {
      final messenger = t.binding.defaultBinaryMessenger;
      if (!isMissing) {
        messenger.setMockMethodCallHandler(
          FakePhoneVoice.channel,
          (_) async => throw PlatformException(code: 'no_sounds'),
        );
        addTearDown(
          () =>
              messenger.setMockMethodCallHandler(FakePhoneVoice.channel, null),
        );
      }
      testSounds(store).play(Moment.day, reduceMotion: false);
      await t.pump();
      await t.pump(const Duration(seconds: 1));
      expect(t.takeException(), isNull);
    });
  }
}
