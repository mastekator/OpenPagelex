import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openpagelex/data/models.dart';
import 'package:openpagelex/data/store.dart';
import 'package:openpagelex/speech/haptics.dart';
import 'package:openpagelex/speech/sounds.dart';
import 'package:openpagelex/theme/theme.dart';

import '../helpers.dart';

void main() {
  late Store store;
  setUp(() => store = readyStore());

  /// What is asked from now on, with the time from the next frame, to the next 10 ms.
  /// Lists and not records: a matcher does not look into those.
  Future<List<List<Object>>> feel(WidgetTester t, FakeMotor motor) async {
    var seen = motor.touches.length;
    final felt = <List<Object>>[];
    await t.pump();
    for (var ms = 0; ms <= 1200; ms += 10) {
      await t.pump(Duration(milliseconds: ms == 0 ? 0 : 10));
      felt.addAll([
        for (final touch in motor.touches.skip(seen)) [ms, touch],
      ]);
      seen = motor.touches.length;
    }
    return felt;
  }

  Map<Object?, Object?> soft(double strength) => {
    'length': 40,
    'strength': strength,
    'isSoft': true,
  };
  Map<Object?, Object?> crisp(double strength) => {
    'length': 20,
    'strength': strength,
    'isSoft': false,
  };
  Map<Object?, Object?> only(int length) => {'length': length};

  final joy = [crisp(.6), crisp(.75), crisp(1)];
  // The usual touches, the one with reduced motion, and the start and the length on a weak phone.
  final expected = {
    Moment.launch: (
      [
        [0, soft(.25)],
        [80, soft(.25)],
        [150, soft(.3)],
        [220, soft(.3)],
        [290, soft(.65)],
      ],
      null,
      (290, 30),
    ),
    Moment.moreCards: (
      [
        [0, soft(.25)],
        [80, soft(.32)],
        [150, soft(.4)],
        [220, soft(.48)],
        [290, soft(.6)],
      ],
      soft(.6),
      (290, 30),
    ),
    Moment.correct: (
      [
        [20, crisp(.6)],
      ],
      crisp(.6),
      (20, 30),
    ),
    Moment.typo: (
      [
        [20, crisp(.3)],
      ],
      crisp(.3),
      (20, 20),
    ),
    Moment.mark: (
      [
        [20, crisp(.3)],
      ],
      crisp(.3),
      (20, 20),
    ),
    Moment.mistake: (
      [
        [20, soft(.8)],
      ],
      soft(.8),
      (20, 60),
    ),
    Moment.session: (
      [
        [470, soft(.5)],
        [600, soft(.4)],
        [730, soft(.32)],
        [860, soft(.25)],
      ],
      soft(.5),
      (470, 25),
    ),
    Moment.day: (
      [
        [800, joy[0]],
        [920, joy[1]],
        [1050, joy[2]],
      ],
      crisp(1),
      (800, 100),
    ),
    Moment.perfect: (
      [
        [20, joy[0]],
        [140, joy[1]],
        [270, joy[2]],
      ],
      crisp(1),
      (20, 100),
    ),
    Moment.waited: (
      [
        [0, crisp(.8)],
      ],
      crisp(.8),
      (0, 40),
    ),
  };

  for (final moment in Moment.values) {
    final touches = expected[moment];
    testWidgets('${moment.name}: the touches and their time', (t) async {
      final motor = FakeMotor();
      final haptics = testHaptics(store);
      await t.pump();
      haptics.play(moment, reduceMotion: false);
      expect(await feel(t, motor), touches?.$1 ?? isEmpty);
      haptics.play(moment, reduceMotion: true);
      expect(await feel(t, motor), [
        if (touches?.$2 case final still?) [0, still],
      ]);
    });

    testWidgets('${moment.name}: one signal of a weak motor', (t) async {
      final motor = FakeMotor(HapticAbility.onOff);
      final haptics = testHaptics(store);
      await t.pump();
      final signal = touches?.$3;
      haptics.play(moment, reduceMotion: false);
      expect(
        await feel(t, motor),
        signal == null
            ? isEmpty
            : [
                [signal.$1, only(signal.$2)],
              ],
      );
      haptics.play(moment, reduceMotion: true);
      expect(await feel(t, motor), [
        // What has no touch at all with reduced motion has none here.
        if (touches?.$2 != null) [0, only(signal!.$2)],
      ]);
    });
  }

  for (final moment in [Moment.correct, Moment.typo]) {
    for (final ability in [HapticAbility.strength, HapticAbility.onOff]) {
      testWidgets('${moment.name}, the word has grown, ${ability.name}: one '
          'more touch when the drop is at the mark', (t) async {
        final motor = FakeMotor(ability);
        final haptics = testHaptics(store);
        await t.pump();
        final (usual, still, (_, length)) = expected[moment]!;
        final isWeak = ability == HapticAbility.onOff;
        haptics.play(moment, reduceMotion: false, hasGrown: true);
        expect(await feel(t, motor), [
          if (isWeak) [20, only(length)] else ...usual,
          [
            (Motion.hopWait + Motion.hop).inMilliseconds,
            if (isWeak) only(20) else crisp(.4),
          ],
        ]);
        haptics.play(moment, reduceMotion: true, hasGrown: true);
        expect(await feel(t, motor), [
          [0, isWeak ? only(length) : still],
        ]);
      });
    }
  }

  testWidgets('silent on a phone that cannot vibrate', (t) async {
    final motor = FakeMotor(HapticAbility.none);
    final haptics = testHaptics(store);
    await t.pump();
    haptics.play(Moment.correct, reduceMotion: false, hasGrown: true);
    expect(await feel(t, motor), isEmpty);
  });

  testWidgets('nobody waits for the answer of the phone', (t) async {
    final motor = FakeMotor();
    final answer = Completer<void>();
    motor.answer = answer.future;
    final haptics = testHaptics(store);
    var changes = 0;
    haptics.ability.addListener(() => changes++);
    expect(haptics.ability.value, HapticAbility.none);
    haptics.play(Moment.correct, reduceMotion: false);
    expect(await feel(t, motor), isEmpty);
    answer.complete();
    await t.pump();
    expect((haptics.ability.value, changes), (HapticAbility.strength, 1));
    haptics.play(Moment.correct, reduceMotion: false);
    expect(await feel(t, motor), hasLength(1));
  });

  testWidgets('off: silent at once, also what was about to start', (t) async {
    final motor = FakeMotor();
    final haptics = testHaptics(store);
    await t.pump();
    haptics.play(Moment.session, reduceMotion: false);
    await t.pump();
    await t.pump(const Duration(milliseconds: 500));
    expect(motor.touches, hasLength(1));
    store.setSetting(Setting.vibration, '0');
    expect(await feel(t, motor), isEmpty);
    haptics.play(Moment.correct, reduceMotion: false);
    expect(await feel(t, motor), isEmpty);
  });

  testWidgets('a new scene cancels what has not started', (t) async {
    final motor = FakeMotor();
    final haptics = testHaptics(store);
    await t.pump();
    haptics.play(Moment.session, reduceMotion: false);
    await t.pump();
    await t.pump(const Duration(milliseconds: 500));
    haptics.play(Moment.correct, reduceMotion: false);
    expect(await feel(t, motor), [
      [20, crisp(.6)],
    ]);
    // One without touches too.
    haptics
      ..play(Moment.session, reduceMotion: false)
      ..play(Moment.skip, reduceMotion: false);
    expect(await feel(t, motor), isEmpty);
  });

  testWidgets('cancelled before the first frame and after it', (t) async {
    final motor = FakeMotor();
    final haptics = testHaptics(store);
    await t.pump();
    haptics
      ..play(Moment.correct, reduceMotion: false)
      ..cancel();
    expect(await feel(t, motor), isEmpty);
    haptics.play(Moment.correct, reduceMotion: false);
    await t.pump();
    haptics.cancel();
    expect(await feel(t, motor), isEmpty);
  });

  group('a finger on a blot', () {
    for (final (ability, touches) in [
      (HapticAbility.strength, [soft(.3)]),
      (HapticAbility.onOff, [only(20)]),
      (HapticAbility.none, const <Object>[]),
    ]) {
      testWidgets('is felt at once: ${ability.name}', (t) async {
        final motor = FakeMotor(ability);
        final haptics = testHaptics(store);
        await t.pump();
        haptics.poke();
        expect(motor.touches, touches);
        store.setSetting(Setting.vibration, '0');
        haptics.poke();
        expect(motor.touches, touches);
      });
    }

    testWidgets('is silent while a scene has touches left', (t) async {
      final motor = FakeMotor();
      final haptics = testHaptics(store);
      await t.pump();
      haptics
        ..play(Moment.session, reduceMotion: false)
        ..poke();
      await t.pump();
      haptics.poke();
      await t.pump(const Duration(milliseconds: 700));
      haptics.poke();
      expect(motor.strengths, [.5, .4]);
      await t.pump(const Duration(milliseconds: 200));
      expect(motor.strengths, [.5, .4, .32, .25], reason: 'none is cancelled');
      haptics.poke();
      expect(motor.strengths.last, .3);
    });

    testWidgets('is felt after a scene that was cancelled or has no touches', (
      t,
    ) async {
      final motor = FakeMotor();
      final haptics = testHaptics(store);
      await t.pump();
      haptics
        ..play(Moment.session, reduceMotion: false)
        ..cancel()
        ..poke();
      expect(motor.strengths, [.3]);
      haptics.play(Moment.skip, reduceMotion: false);
      await t.pump();
      haptics.poke();
      expect(motor.strengths, [.3, .3]);
    });
  });

  for (final isBefore in [true, false]) {
    testWidgets('nothing comes after the background, '
        'asked ${isBefore ? 'before' : 'in'} it', (t) async {
      final motor = FakeMotor();
      final haptics = testHaptics(store);
      await t.pump();
      void play() => haptics.play(Moment.session, reduceMotion: false);
      if (isBefore) {
        play();
        await t.pump();
      }
      t.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      if (!isBefore) play();
      t.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      expect(await feel(t, motor), isEmpty);
    });
  }

  testWidgets('an error of the phone is only silent', (t) async {
    final messenger = t.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(FakeMotor.channel, (call) async {
      if (call.method == 'ability') return 'strength';
      throw PlatformException(code: 'no_motor');
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(FakeMotor.channel, null),
    );
    final haptics = testHaptics(store);
    await t.pump();
    haptics.play(Moment.day, reduceMotion: false);
    await t.pump();
    await t.pump(const Duration(seconds: 2));
    expect(t.takeException(), isNull);
  });
}
