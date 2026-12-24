import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Where a key belongs. A key is never used in place of another one, even when both are for
/// Google. The names are stored on the phone: do not rename them.
enum KeySlot { google, anthropic, openai, voice }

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
  Future<String?> readVoice(String provider) async {
    final record = await read(KeySlot.voice);
    return record != null && record.startsWith('$provider ')
        ? record.substring(provider.length + 1)
        : null;
  }

  /// To be called only after the user has agreed.
  Future<void> writeVoice(String provider, String key) =>
      write(KeySlot.voice, '$provider ${key.trim()}');

  Future<void> delete(KeySlot slot) => _storage.delete(key: slot.name);
}
