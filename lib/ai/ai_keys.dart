import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Where a key belongs. A key is never used in place of another one, even when both are for
/// Google. The names are stored on the phone: do not rename them.
enum KeySlot { google, anthropic, openai, voice }

/// The key of the voice and whether the user has agreed to send texts too, not only words.
typedef VoiceKey = ({String key, bool coversTexts});

/// The user's keys in the Keychain on iPhone and behind the Keystore on Android.
class AiKeys {
  const AiKeys();

  static const _storage = FlutterSecureStorage(
    iOptions: IOSOptions(
      accessibility: KeychainAccessibility.first_unlock_this_device,
    ),
  );

  /// Null if there is no key or the phone cannot read it any more.
  Future<String?> read(KeySlot slot) async {
    try {
      return await _storage.read(key: slot.name);
    } on Exception {
      return null;
    }
  }

  Future<void> write(KeySlot slot, String key) =>
      _storage.write(key: slot.name, value: key.trim());

  /// The key of the voice if the user has agreed to send words to [provider]. The key and the
  /// consent are one record: they appear and disappear together.
  Future<String?> readVoice(String provider) async =>
      (await readVoiceKey(provider))?.key;

  /// The same with the consent to send texts, which is in that record too.
  Future<VoiceKey?> readVoiceKey(String provider) async {
    final record = await read(KeySlot.voice);
    if (record == null) return null;
    for (final coversTexts in [false, true]) {
      final consent = _consent(provider, coversTexts);
      if (record.startsWith(consent)) {
        return (
          key: record.substring(consent.length),
          coversTexts: coversTexts,
        );
      }
    }
    return null;
  }

  /// To be called only after the user has agreed to send words. A consent to send texts stays with
  /// a new key.
  Future<void> writeVoice(String provider, String key) async {
    final old = await readVoiceKey(provider);
    await _writeVoice(provider, key, old?.coversTexts ?? false);
  }

  /// To be called only after the user has agreed to send texts. Does nothing without a key.
  Future<void> agreeToTexts(String provider) async {
    final key = await readVoice(provider);
    if (key != null) await _writeVoice(provider, key, true);
  }

  Future<void> _writeVoice(String provider, String key, bool coversTexts) =>
      write(KeySlot.voice, '${_consent(provider, coversTexts)}${key.trim()}');

  /// What stands before the key. Stored on the phone: do not change it.
  static String _consent(String provider, bool coversTexts) =>
      '$provider${coversTexts ? '+texts' : ''} ';

  Future<void> delete(KeySlot slot) => _storage.delete(key: slot.name);
}
