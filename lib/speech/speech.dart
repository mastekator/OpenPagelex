import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../data/languages.dart';
import '../data/store.dart';
import 'choose_voice.dart';

enum SpeechResult {
  spoken,

  /// By another word, by leaving the screen, by a phone call.
  interrupted,
  noVoice,
  failed,
}

/// Reads words of the learning language aloud with a voice of the phone. One word at a time:
/// a new one interrupts the previous one.
class Speech extends ChangeNotifier {
  Speech(this._store, this._languages) {
    _channel.setMethodCallHandler(_onEvent);
    // The user may install a voice while the app is in the background.
    _lifecycle = AppLifecycleListener(onHide: stop, onShow: _refresh);
    _store.addListener(_onStore);
    _onStore();
  }

  static const _channel = MethodChannel('openpagelex/speech');

  final Store _store;
  final Languages _languages;

  late final AppLifecycleListener _lifecycle;
  String? _language;
  String? _voice;
  int _lastRequest = 0;
  int _lastId = 0;
  _Phrase? _phrase;

  /// Whether words can be read aloud. Null means it is not known yet: do not count the cards
  /// of the day until it is.
  bool? get hasVoice => _hasVoice;
  bool? _hasVoice;

  /// Whether the last word could not be read. An interrupted one says nothing about the voice.
  bool get hasFailed => _hasFailed;
  bool _hasFailed = false;

  /// Reads [text] and tells how it ended. [owner] is the route of the screen, see [stop].
  Future<SpeechResult> speak(String text, {Object? owner}) async {
    final voice = _voice;
    if (voice == null) return SpeechResult.noVoice;
    _end(SpeechResult.interrupted);
    final phrase = _phrase = _Phrase(++_lastId, owner);
    phrase.silence = Timer(const Duration(seconds: 4), () {
      stop(result: SpeechResult.failed);
    });
    try {
      await _channel.invokeMethod<void>('speak', {
        'id': phrase.id,
        'text': text,
        'voice': voice,
      });
    } on Exception {
      if (phrase == _phrase) _end(SpeechResult.failed);
    }
    return phrase.result.future;
  }

  /// With an [owner] stops only what that screen has started: the next screen may be speaking
  /// already.
  void stop({Object? owner, SpeechResult result = SpeechResult.interrupted}) {
    final phrase = _phrase;
    if (phrase == null || (owner != null && owner != phrase.owner)) return;
    _end(result);
    _channel.invokeMethod<void>('stop').ignore();
  }

  /// Opens the system page with voices. Android only.
  void openSettings() => _channel.invokeMethod<void>('openSettings').ignore();

  @override
  void dispose() {
    _lastRequest++;
    _end(SpeechResult.interrupted);
    _lifecycle.dispose();
    _store.removeListener(_onStore);
    _channel.setMethodCallHandler(null);
    super.dispose();
  }

  void _onStore() {
    if (_store.learningLanguage == _language) return;
    _language = _store.learningLanguage;
    stop();
    _hasFailed = false;
    _setVoice(null, known: false);
    _refresh();
  }

  Future<void> _refresh() async {
    final code = _language;
    if (code == null) return;
    final language = _languages[code];
    final request = ++_lastRequest;
    // Without an answer there is no voice, but a voice found earlier stays.
    void giveUp() {
      if (request == _lastRequest && _hasVoice == null) _setVoice(null);
    }

    try {
      final answer = _channel.invokeMapMethod<String, Object?>(
        'voices',
        language.voice ?? language.code,
      );
      final found = await answer.timeout(
        const Duration(seconds: 10),
        onTimeout: () {
          giveUp();
          return answer;
        },
      );
      if (request != _lastRequest) return;
      _setVoice(
        chooseVoice(
          [
            for (final voice
                in (found!['voices']! as List).cast<Map<Object?, Object?>>())
              (
                id: voice['id']! as String,
                language: voice['language']! as String,
                quality: voice['quality']! as int,
                // Private unless proven otherwise.
                isOffline: voice['offline'] == true,
              ),
          ],
          language,
          preferred: found['preferred'] as String?,
        ),
      );
    } on Exception {
      giveUp();
    }
  }

  void _setVoice(String? voice, {bool known = true}) {
    _voice = voice;
    final hasVoice = known ? voice != null : null;
    if (hasVoice == _hasVoice) return;
    _hasVoice = hasVoice;
    notifyListeners();
  }

  Future<void> _onEvent(MethodCall call) async {
    final [Object? id, ...rest] = call.arguments as List;
    // A late event of the previous word says nothing about the current one.
    if (id != _phrase?.id) return;
    if (call.method == 'started') {
      _phrase!.silence?.cancel();
    } else {
      _end(SpeechResult.values.byName(rest.single! as String));
    }
  }

  void _end(SpeechResult result) {
    final phrase = _phrase;
    if (phrase == null) return;
    _phrase = null;
    phrase.silence?.cancel();
    phrase.result.complete(result);
    // Also connects to the speech engine of Android again.
    if (result == SpeechResult.failed) _refresh();
    if (result == SpeechResult.interrupted) return;
    final hasFailed = result != SpeechResult.spoken;
    if (hasFailed == _hasFailed) return;
    _hasFailed = hasFailed;
    notifyListeners();
  }
}

class _Phrase {
  _Phrase(this.id, this.owner);

  final int id;
  final Object? owner;
  final result = Completer<SpeechResult>();
  Timer? silence;
}

/// Stops the voice when its screen is closed or covered by another one. Every navigator needs
/// its own.
class SpeechObserver extends NavigatorObserver {
  SpeechObserver(this._speech);

  final Speech _speech;

  // The new screen has had no time to speak yet.
  @override
  void didPush(Route<void> route, Route<void>? previousRoute) => _speech.stop();

  @override
  void didPop(Route<void> route, Route<void>? previousRoute) =>
      _speech.stop(owner: route);

  @override
  void didRemove(Route<void> route, Route<void>? previousRoute) =>
      _speech.stop(owner: route);

  @override
  void didReplace({Route<void>? newRoute, Route<void>? oldRoute}) =>
      _speech.stop(owner: oldRoute);
}
