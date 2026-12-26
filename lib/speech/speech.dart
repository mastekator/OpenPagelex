import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;

import '../ai/ai_client.dart' show AiException, AiFailure;
import '../ai/ai_keys.dart';
import '../data/languages.dart';
import '../data/store.dart';
import 'choose_voice.dart';
import 'recordings.dart';
import 'voice_request.dart';

enum SpeechResult {
  spoken,

  /// By another word, by leaving the screen, by a phone call.
  interrupted,
  noVoice,
  failed,

  // There is no voice on the phone, and the cloud voice has not answered.
  noNetwork,
  limit,
  wrongKey,
  noAnswer,
}

/// Why the cloud voice has not read a word, and when it was.
typedef CloudFailure = ({SpeechResult reason, DateTime at});

/// Reads words of the learning language aloud. One word at a time: a new one interrupts the
/// previous one.
///
/// Any text can be read with a voice of the phone. If the user has turned the cloud voice on, it
/// reads the words of lessons: each is requested once and then played from the phone. The voice
/// of the phone helps out when that fails.
class Speech extends ChangeNotifier {
  Speech(
    this._store,
    this._languages, {
    required this._keys,
    required this._client,
    required Directory folder,
    this._now = DateTime.now,
  }) : _recordings = Recordings(folder, _store) {
    _channel.setMethodCallHandler(_onEvent);
    // The user may install a voice while the app is in the background.
    _lifecycle = AppLifecycleListener(
      onHide: stop,
      onShow: () {
        _refresh();
        readCloudKey();
      },
    );
    _store.addListener(_onStore);
    _onStore();
    readCloudKey();
  }

  static const _channel = MethodChannel('openpagelex/speech');

  /// How long the provider is left alone after it has said the limit is used up.
  static const limitPause = Duration(minutes: 15);

  final Store _store;
  final Languages _languages;
  final AiKeys _keys;
  final http.Client _client;
  final DateTime Function() _now;
  final Recordings _recordings;

  late final AppLifecycleListener _lifecycle;
  String? _language;
  String? _voice;
  int _lastRequest = 0;
  int _lastId = 0;
  _Phrase? _phrase;

  /// Whether words of lessons can be read aloud. Null means it is not known yet: do not count
  /// the cards of the day until it is.
  bool? get hasVoice => switch ((_hasSystemVoice, _hasCloudVoice)) {
    (true, _) || (_, true) => true,
    (null, _) || (_, null) => null,
    _ => false,
  };

  /// The same for any other text, such as a word that is not saved yet.
  bool? get hasSystemVoice => _hasSystemVoice;
  bool? _hasSystemVoice;

  /// Whether the cloud voice is turned on, with a key and a consent. Null until the key is read.
  bool? get hasCloudVoice => _hasCloudVoice;
  bool? _hasCloudVoice;
  int _lastCloudRead = 0;

  /// The last key of the cloud voice. Stays when the voice is turned off.
  String? _cloudKey;

  /// Of the last word the cloud voice was asked for, null if it has read it or is off.
  CloudFailure? get cloudFailure =>
      _hasCloudVoice ?? false ? _cloudFailure : null;
  CloudFailure? _cloudFailure;

  /// Requests on their way by the path of the recording.
  final _requests = <String, Future<SpeechResult?>>{};

  /// The limit is used up or the key is wrong. The key is here so that a new one works at once.
  ({String key, CloudFailure failure})? _refusal;

  /// Whether the user has chosen the cloud voice. Not read from the phone every time: it has to
  /// stay off even if the phone cannot save that.
  late bool _isCloudOn = _recordings.isOn;

  /// Turning the voice off keeps the recordings. Throws if the phone cannot save the choice.
  Future<void> setCloudOn(bool value) {
    if (value) _recordings.isOn = true;
    _isCloudOn = value;
    final done = readCloudKey();
    // The last step: nothing is sent any more even if it fails.
    if (!value) _recordings.isOn = false;
    return done;
  }

  /// To be called after the key has changed.
  Future<void> readCloudKey() async {
    final read = ++_lastCloudRead;
    final key = _isCloudOn ? await _keys.readVoice(voiceProvider) : null;
    if (read == _lastCloudRead) _setCloudKey(key);
  }

  void _setCloudKey(String? key) => _update(() {
    _hasCloudVoice = key != null;
    if (key == null || key == _cloudKey) return;
    _cloudKey = key;
    _cloudFailure = null;
  });

  /// Completes if the provider accepts [key], throws an [AiException] otherwise.
  Future<void> checkCloudKey(String key, {Future<void>? cancel}) async {
    key = key.trim();
    await checkVoiceKey(_client, key, cancel: cancel);
    // The pause after the limit stays: this request does not touch the limit.
    if (_refusal case (key: final refused, :final failure)
        when refused == key && failure.reason == SpeechResult.wrongKey) {
      _refusal = null;
      if (key == _cloudKey) _update(() => _cloudFailure = null);
    }
  }

  /// Whether the cloud voice has read any word that is still in a lesson.
  bool get hasRecordings => _recordings.isNotEmpty;

  /// Whether a word of a lesson can be played without asking the cloud voice.
  bool hasRecording(int itemId, String term) =>
      _recordings.fileOf(itemId, term)?.existsSync() ?? false;

  /// Why the last review put off cards that are only heard. Null if it did not.
  SpeechResult? get postponedBecause => _postponedBecause;
  SpeechResult? _postponedBecause;
  set postponedBecause(SpeechResult? reason) =>
      _update(() => _postponedBecause = reason);

  /// Reads [text] and tells how it ended. [owner] is the route of the screen, see [stop].
  ///
  /// Only a word of a lesson has an [itemId], and only such a word may be sent to the cloud
  /// voice.
  ///
  /// [onWait] is told that the cloud voice keeps the user waiting, and then that the word sounds.
  /// If it never does, only the result comes.
  Future<SpeechResult> speak(
    String text, {
    Object? owner,
    int? itemId,
    ValueChanged<bool>? onWait,
  }) async {
    final recording = itemId == null || _hasCloudVoice != true
        ? null
        : _recordings.fileOf(itemId, text);
    if (recording == null && _voice == null) return SpeechResult.noVoice;
    _end(SpeechResult.interrupted);
    final phrase = _phrase = _Phrase(text, owner, onWait);
    if (recording == null) {
      _speak(phrase);
    } else {
      unawaited(_play(phrase, recording));
    }
    return phrase.result.future;
  }

  /// Reads with the voice of the phone. Without it the phrase ends as [otherwise].
  void _speak(_Phrase phrase, {SpeechResult otherwise = SpeechResult.failed}) {
    final voice = _voice;
    if (voice == null) return _end(otherwise);
    phrase.recording = null;
    _start(phrase, 'speak', {'text': phrase.text, 'voice': voice});
  }

  Future<void> _play(_Phrase phrase, File recording) async {
    if (!recording.existsSync()) {
      // The previous word would go on sounding while this one is requested.
      _channel.invokeMethod<void>('stop').ignore();
      final key = _cloudKey;
      // Nothing is requested after a refusal, so there is nothing to wait for.
      if (key != null && _refusalOf(key) == null) phrase.startWaiting();
      final failure = await _requestOnce(recording, phrase.text).timeout(
        const Duration(seconds: 4),
        onTimeout: () {
          _setCloudFailure(key, (reason: SpeechResult.noAnswer, at: _now()));
          return SpeechResult.noAnswer;
        },
      );
      if (phrase != _phrase) return;
      // Without a failure too: the word was edited meanwhile, or the disk is full.
      if (!recording.existsSync()) {
        return _speak(phrase, otherwise: failure ?? SpeechResult.failed);
      }
    }
    phrase.recording = recording;
    return _start(phrase, 'play', {'path': recording.path});
  }

  Future<void> _start(
    _Phrase phrase,
    String method,
    Map<String, Object> arguments,
  ) async {
    final id = phrase.id = ++_lastId;
    phrase.silence?.cancel();
    phrase.silence = Timer(const Duration(seconds: 4), () {
      _channel.invokeMethod<void>('stop').ignore();
      _fail(phrase);
    });
    try {
      await _channel.invokeMethod<void>(method, {'id': id, ...arguments});
    } on Exception {
      if (phrase == _phrase && id == phrase.id) _fail(phrase);
    }
  }

  /// The voice of the phone gets a chance after a recording.
  void _fail(_Phrase phrase) =>
      phrase.recording == null ? _end(SpeechResult.failed) : _speak(phrase);

  /// One request for a word, no matter how many times it is asked for meanwhile.
  Future<SpeechResult?> _requestOnce(File recording, String word) =>
      _requests[recording.path] ??= _request(recording, word).whenComplete(() {
        _requests.remove(recording.path);
      });

  /// Returns null if the word is saved.
  Future<SpeechResult?> _request(File recording, String word) async {
    final language = _languages[_language!];
    final key = await _keys.readVoice(voiceProvider);
    // Turned off meanwhile.
    if (_hasCloudVoice != true) return SpeechResult.noVoice;
    _setCloudKey(key);
    // Deleted.
    if (key == null) return SpeechResult.noVoice;

    if (_refusalOf(key) case final failure?) {
      _setCloudFailure(key, failure);
      return failure.reason;
    }
    final reason = await _send(recording, word, language, key);
    final failure = reason == null ? null : (reason: reason, at: _now());
    if (failure != null &&
        key == _cloudKey &&
        (reason == SpeechResult.limit || reason == SpeechResult.wrongKey)) {
      _refusal = (key: key, failure: failure);
    }
    _setCloudFailure(key, failure);
    return reason;
  }

  /// Why [key] is not to be used now.
  CloudFailure? _refusalOf(String key) => switch (_refusal) {
    (key: final refused, :final failure)
        when refused == key &&
            (failure.reason == SpeechResult.wrongKey ||
                // The clock of the phone may have gone back.
                _now().difference(failure.at).abs() < limitPause) =>
      failure,
    _ => null,
  };

  Future<SpeechResult?> _send(
    File recording,
    String word,
    Language language,
    String key,
  ) async {
    try {
      final wav = await requestVoice(
        _client,
        key: key,
        word: word,
        language: language.englishName,
      );
      _recordings.save(recording, wav);
      return null;
    } on AiException catch (error) {
      return switch (error.failure) {
        AiFailure.noNetwork => SpeechResult.noNetwork,
        AiFailure.limit => SpeechResult.limit,
        AiFailure.wrongKey => SpeechResult.wrongKey,
        AiFailure.noAnswer ||
        AiFailure.timedOut ||
        AiFailure.noKey ||
        AiFailure.cancelled => SpeechResult.noAnswer,
      };
    }
  }

  /// An answer to an old [key] says nothing about the new one.
  void _setCloudFailure(String? key, CloudFailure? failure) {
    if (key == _cloudKey) _update(() => _cloudFailure = failure);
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
    _lastCloudRead++;
    _end(SpeechResult.interrupted);
    _lifecycle.dispose();
    _store.removeListener(_onStore);
    _recordings.dispose();
    _channel.setMethodCallHandler(null);
    super.dispose();
  }

  void _onStore() {
    if (_store.learningLanguage == _language) return;
    _language = _store.learningLanguage;
    stop();
    postponedBecause = null;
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
      if (request == _lastRequest && _hasSystemVoice == null) _setVoice(null);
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

  void _setVoice(String? voice, {bool known = true}) => _update(() {
    _voice = voice;
    _hasSystemVoice = known ? voice != null : null;
  });

  /// Notifies only if [change] matters to screens.
  void _update(VoidCallback change) {
    (bool?, bool?, bool?, CloudFailure?, SpeechResult?) state() => (
      hasVoice,
      hasSystemVoice,
      hasCloudVoice,
      cloudFailure,
      postponedBecause,
    );
    final before = state();
    change();
    if (state() != before) notifyListeners();
  }

  Future<void> _onEvent(MethodCall call) async {
    final [Object? id, ...rest] = call.arguments as List;
    final phrase = _phrase;
    // A late event of the previous word says nothing about the current one.
    if (phrase == null || id != phrase.id) return;
    if (call.method == 'started') {
      phrase.silence?.cancel();
      phrase.stopWaiting();
      return;
    }
    switch (rest.single! as String) {
      case 'damaged':
        if (phrase.recording case final file?) _recordings.delete(file);
        _fail(phrase);
      case 'failed':
        _fail(phrase);
      case final result:
        _end(SpeechResult.values.byName(result));
    }
  }

  void _end(SpeechResult result) {
    final phrase = _phrase;
    if (phrase == null) return;
    _phrase = null;
    phrase.silence?.cancel();
    phrase.wait?.cancel();
    phrase.result.complete(result);
    // Also connects to the speech engine of Android again.
    if (result == SpeechResult.failed) _refresh();
  }
}

class _Phrase {
  _Phrase(this.text, this.owner, this.onWait);

  final String text;
  final Object? owner;
  final ValueChanged<bool>? onWait;

  /// Of the last attempt to read it. Null while the cloud voice is asked.
  int? id;

  /// What is being played, null if the voice of the phone reads.
  File? recording;
  final result = Completer<SpeechResult>();
  Timer? silence, wait;

  /// A shorter wait is not worth showing.
  void startWaiting() =>
      wait = Timer(const Duration(milliseconds: 300), () => onWait?.call(true));

  void stopWaiting() {
    wait?.cancel();
    onWait?.call(false);
  }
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
