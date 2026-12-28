import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openpagelex/ai/ai_keys.dart';
import 'package:openpagelex/app_scope.dart';
import 'package:openpagelex/data/backup.dart';
import 'package:openpagelex/data/models.dart';
import 'package:openpagelex/data/store.dart';

import 'helpers.dart';

void main() {
  late AppScopeData scope;
  var builds = 0;
  AppScope probe([Store? s]) => AppScope(
    store: s ??= newStore(),
    photos: testPhotos(s),
    backup: Backup(newFolder(), s),
    languages: testLanguages,
    keys: const AiKeys(),
    ai: testAi(),
    speech: testSpeech(s),
    sounds: testSounds(s),
    haptics: testHaptics(s),
    now: () => DateTime(2030),
    child: Builder(
      builder: (context) {
        scope = AppScope.of(context);
        builds++;
        return const SizedBox();
      },
    ),
  );

  testWidgets('reduced motion follows either system flag', (t) async {
    addTearDown(t.platformDispatcher.clearAllTestValues);
    await t.pumpWidget(probe());
    expect(scope.now(), DateTime(2030));
    expect(scope.reduceMotion, isFalse);

    for (final (features, expected) in const [
      (FakeAccessibilityFeatures(reduceMotion: true), true),
      (FakeAccessibilityFeatures(), false),
      (FakeAccessibilityFeatures(disableAnimations: true), true),
    ]) {
      t.platformDispatcher.accessibilityFeaturesTestValue = features;
      await t.pump();
      expect(scope.reduceMotion, expected);
      expect(scope.phoneReducesMotion, expected);
    }
  });

  testWidgets('reduced motion follows the switch in the app', (t) async {
    addTearDown(t.platformDispatcher.clearAllTestValues);
    final store = newStore()..setSetting(Setting.reduceMotion, '1');
    await t.pumpWidget(probe(store));
    expect(scope.reduceMotion, isTrue, reason: 'as it was saved');
    expect(scope.phoneReducesMotion, isFalse);

    store.setSetting(Setting.reduceMotion, null);
    await t.pump();
    expect(scope.reduceMotion, isFalse);

    store.setSetting(Setting.reduceMotion, '1');
    t.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(reduceMotion: true);
    await t.pump();
    store.setSetting(Setting.reduceMotion, null);
    await t.pump();
    expect(scope.reduceMotion, isTrue, reason: 'the phone still asks for it');

    final before = builds;
    store.setSetting(Setting.newPerDay, '5');
    expect(t.binding.hasScheduledFrame, isFalse);
    await t.pump();
    expect(builds, before, reason: 'other writes do not concern it');
  });

  testWidgets('reduced transparency follows the iPhone setting', (t) async {
    late MockStreamHandlerEventSink system;
    t.binding.defaultBinaryMessenger.setMockStreamHandler(
      const EventChannel('openpagelex/reduce_transparency'),
      MockStreamHandler.inline(
        onListen: (_, sink) {
          system = sink;
        },
      ),
    );
    await t.pumpWidget(probe());
    await t.pump();
    expect(scope.reduceTransparency, isFalse);
    for (final value in [true, false]) {
      system.success(value);
      await t.pump();
      await t.pump();
      expect(scope.reduceTransparency, value);
    }
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));
}
