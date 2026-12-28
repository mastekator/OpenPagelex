import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openpagelex/ai/ai_keys.dart';
import 'package:openpagelex/ai/providers.dart';

void main() {
  const keys = AiKeys();
  late Map<String, String> stored;
  late List<Map<Object?, Object?>> options;
  late bool isBroken;

  setUp(() {
    stored = {};
    options = [];
    isBroken = false;
    TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
          (call) async {
            if (isBroken) throw PlatformException(code: 'BadPaddingException');
            final arguments = call.arguments as Map<Object?, Object?>;
            final key = arguments['key']! as String;
            options.add(arguments['options']! as Map<Object?, Object?>);
            switch (call.method) {
              case 'read':
                return stored[key];
              case 'write':
                stored[key] = arguments['value']! as String;
              case 'delete':
                stored.remove(key);
            }
            return null;
          },
        );
  });

  test('every provider and the voice have their own key', () async {
    expect(
      {for (final provider in AiProvider.values) provider.keySlot},
      {KeySlot.google, KeySlot.anthropic, KeySlot.openai},
    );
    for (final slot in KeySlot.values) {
      stored.clear();
      await keys.write(slot, ' key-1\n');
      for (final other in KeySlot.values) {
        expect(await keys.read(other), other == slot ? 'key-1' : isNull);
      }
    }
  });

  test('deleting a key leaves the others', () async {
    await keys.write(KeySlot.google, 'key-1');
    await keys.write(KeySlot.voice, 'key-1');
    await keys.delete(KeySlot.google);
    expect(await keys.read(KeySlot.google), isNull);
    expect(await keys.read(KeySlot.voice), 'key-1');
  });

  test('the key of the voice is of no use without the consent', () async {
    await keys.write(KeySlot.voice, 'key-1');
    expect(await keys.readVoice('one'), isNull);
    await keys.writeVoice('one', ' key-1\n');
    expect(await keys.readVoice('one'), 'key-1');
    // Another provider needs another consent.
    expect(await keys.readVoice('on'), isNull);
    expect(await keys.readVoice('two'), isNull);
    await keys.delete(KeySlot.voice);
    expect(await keys.readVoice('one'), isNull);
  });

  test('texts need their own consent, which goes with the key', () async {
    // Nobody can agree without a key.
    await keys.agreeToTexts('one');
    expect(stored, isEmpty);
    await keys.writeVoice('one', 'key-1');
    expect(stored['voice'], 'one key-1');
    expect(await keys.readVoiceKey('one'), (key: 'key-1', coversTexts: false));
    await keys.agreeToTexts('one');
    // Written down on purpose: another form would lose the key.
    expect(stored['voice'], 'one+texts key-1');
    expect(await keys.readVoiceKey('one'), (key: 'key-1', coversTexts: true));
    expect(await keys.readVoice('one'), 'key-1');
    expect(await keys.readVoiceKey('two'), isNull);

    await keys.writeVoice('one', 'key-2');
    expect(await keys.readVoiceKey('one'), (key: 'key-2', coversTexts: true));
    // The consent was to another provider.
    await keys.writeVoice('two', 'key-3');
    expect(await keys.readVoiceKey('two'), (key: 'key-3', coversTexts: false));

    await keys.agreeToTexts('two');
    await keys.delete(KeySlot.voice);
    await keys.writeVoice('two', 'key-3');
    expect(await keys.readVoiceKey('two'), (key: 'key-3', coversTexts: false));
  });

  test('a key the phone cannot read counts as missing', () async {
    await keys.write(KeySlot.google, 'key-1');
    isBroken = true;
    expect(await keys.read(KeySlot.google), isNull);
  });

  test('on iPhone a key stays on this phone', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    await keys.write(KeySlot.google, 'key-1');
    expect(options.single, containsPair('synchronizable', 'false'));
    expect(
      options.single,
      containsPair('accessibility', 'first_unlock_this_device'),
    );
  });
}
