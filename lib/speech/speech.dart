import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;

import '../ai/ai_client.dart' show AiException, AiFailure;
import '../ai/ai_keys.dart';
import '../data/languages.dart';
import '../data/store.dart';
import '../keep_screen_on.dart';
import 'choose_voice.dart';
import 'cut_recording.dart';
import 'recordings.dart';
import 'sounds.dart';
import 'voice_download.dart';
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

  /// Only stops a download: a recording could not be written to the phone.
  noSpace,
}

/// Why the cloud voice has not read a word, and when it was.
typedef CloudFailure = ({SpeechResult reason, DateTime at});

/// Of one request. No [reason] means the words are saved, or were edited meanwhile. With
/// [isVoid] the reason says nothing about the words or the provider, so they are to be sent again.
typedef _Answer = ({SpeechResult? reason, bool isVoid});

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
      onHide: () {
        _isHidden = true;
        _timesHidden++;
        stop();
      },
      onShow: () {
        _isHidden = false;
        _refresh();
        readCloudKey();
        _wake();
      },
    );
    _store.addListener(_onStore);
    _onStore();
    readCloudKey();
  }

  static const _channel = MethodChannel('openpagelex/speech');

  /// How long the provider is left alone after it has said the limit is used up.
  static const limitPause = Duration(minutes: 15);

  /// How long a download waits before its only second try: the limit may be one per minute.
  static const _limitWait = Duration(minutes: 1);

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
  bool _isHidden = false;
  int _timesHidden = 0;
  bool _isDisposed = false;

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
  final _requests = <String, ({Future<_Answer> answer, bool isBatch})>{};

  /// Those of [recordAgain], also by the path.
  final _again = <String, Future<SpeechResult?>>{};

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
    if (key == null) return closeDownload();
    if (key == _cloudKey) return;
    _cloudKey = key;
    _cloudFailure = null;
    // The limit was of the old key.
    if (_download?.waitsUntil != null) {
      _download!.waitsUntil = null;
      _wake();
    }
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

  /// How many words of a lesson have a recording, and how many there are.
  ({int recorded, int all}) recordingsOf(int lessonId) {
    final items = _store.items(lessonId);
    return (
      recorded: items.where((item) => hasRecording(item.id, item.term)).length,
      all: items.length,
    );
  }

  /// Asks for a new recording of a word that has one. The old one plays until the new one is saved
  /// and stays after any failure, which is the result. Null means there is a new one.
  ///
  /// Only when the user asks for it. While a request for the word is on its way, waits for that.
  Future<SpeechResult?> recordAgain(int itemId, String term) {
    final file = _recordings.fileOf(itemId, term)!;
    return _again[file.path] ??=
        (_requests[file.path]?.answer ?? _request({file: term}, isAgain: true))
            .then((answer) => answer.reason)
            .whenComplete(() {
              _again.remove(file.path);
            });
  }

  /// The result of [recordAgain] that is still on its way, null if there is none.
  Future<SpeechResult?>? recordingAgain(int itemId, String term) =>
      _again[_recordings.fileOf(itemId, term)?.path];

  /// The download that runs or the last one, until it is closed.
  VoiceDownload? get download => _download;
  VoiceDownload? _download;

  /// The replacements of the [Store] when the download began: ids of another copy mean other words.
  int _replacements = 0;

  /// Ends [_sleep] of the download.
  Completer<bool>? _woken;

  /// The words [download] could not get. Not those that were recorded, edited or deleted later.
  List<String> get failedWords => switch (_download) {
    final download? => [
      for (final MapEntry(:key, :value) in _missing(download).entries)
        if (download.failed.contains(key)) value,
    ],
    null => const [],
  };

  /// Requests the words of a lesson that have no recording. Also goes on after a stop. Only after
  /// the user has agreed. Does nothing while another download runs.
  void downloadLesson(int lessonId) {
    if (_hasCloudVoice != true || (_download?.isRunning ?? false)) return;
    final download = _download = VoiceDownload(lessonId, {
      for (final item in _store.items(lessonId))
        if (!hasRecording(item.id, item.term)) item.id: item.term,
    });
    _replacements = _store.replacements;
    keepScreenOn(true);
    notifyListeners();
    unawaited(_run(download));
  }

  /// Cancels the download or forgets how it has ended. An answer on its way is still saved: the
  /// request is already spent.
  void closeDownload() {
    if (_download == null) return;
    _endDownload();
    _download = null;
    notifyListeners();
  }

  void _endDownload([SpeechResult? reason]) {
    final download = _download!;
    if (!download.isRunning) return;
    download
      ..isRunning = false
      ..requested = const {}
      ..waitsUntil = null
      ..stoppedBy = reason;
    keepScreenOn(false);
    _wake();
    notifyListeners();
  }

  bool _isRunning(VoiceDownload download) =>
      download == _download && download.isRunning;

  /// The words of [download] that still have no recording. Without those edited or deleted.
  Map<int, String> _missing(VoiceDownload download) => {
    for (final MapEntry(:key, :value) in download.words.entries)
      if (_recordings.fileOf(key, value)?.existsSync() == false) key: value,
  };

  /// One request after another. What to send is decided anew each time: meanwhile words may be
  /// edited, deleted or recorded by a tap.
  Future<void> _run(VoiceDownload download) async {
    // Of batches that have failed.
    final alone = <int>{};
    var failedBatches = 0, failedInRow = 0;
    // Has already waited for the limit of this key.
    String? limitedKey;

    while (_isRunning(download)) {
      if (download.waitsUntil case final end?) {
        final left = end.difference(_now());
        // The clock of the phone may have gone back.
        final wait = left < _limitWait ? left : _limitWait;
        if (wait > Duration.zero && !await _sleep(wait)) continue;
        download.waitsUntil = null;
        notifyListeners();
        continue;
      }
      if (_isHidden) {
        await _sleep();
        continue;
      }
      final missing = _missing(download)
        ..removeWhere((id, _) => download.failed.contains(id));
      if (_requests.isNotEmpty) {
        // Of a download that was cancelled, or of a tap on a word.
        download.requested = {
          for (final MapEntry(:key, :value) in missing.entries)
            if (_requests.containsKey(_recordings.fileOf(key, value)!.path))
              key,
        };
        notifyListeners();
        await Future.wait([
          for (final request in _requests.values) request.answer,
        ]);
        continue;
      }
      if (missing.isEmpty) return _endDownload();

      final fresh = {...missing}..removeWhere((id, _) => alone.contains(id));
      final words = failedBatches == 2 || fresh.isEmpty
          ? {missing.keys.first: missing.values.first}
          : voiceBatches(fresh).first;
      download.requested = words.keys.toSet();
      notifyListeners();
      final (:reason, :isVoid) = await _request({
        for (final MapEntry(:key, :value) in words.entries)
          _recordings.fileOf(key, value)!: value,
      }, download: download);
      if (!_isRunning(download)) return;
      if (isVoid) continue;

      final isBatch = words.length > 1;
      switch (reason) {
        case null || SpeechResult.noSpace:
          final saved = words.entries
              .where((word) => hasRecording(word.key, word.value))
              .length;
          if (isBatch) {
            download
              ..batches += 1
              ..goodBatches += 1
              ..fromBatches += saved;
            failedBatches = 0;
          } else {
            download.oneByOne += saved;
          }
          failedInRow = 0;
          if (reason != null) return _endDownload(reason);
        case SpeechResult.noAnswer when isBatch:
          download.batches++;
          failedBatches++;
          alone.addAll(words.keys);
        case SpeechResult.noAnswer:
          download.failed.addAll(words.keys);
          if (++failedInRow == 3) return _endDownload(reason);
        case SpeechResult.limit when limitedKey != _cloudKey:
          limitedKey = _cloudKey;
          download.waitsUntil = _now().add(_limitWait);
          notifyListeners();
          continue;
        case _:
          return _endDownload(reason);
      }
      limitedKey = null;
    }
  }

  /// Until [_wake] or for [time]. Returns whether the time is over.
  Future<bool> _sleep([Duration? time]) {
    final woken = _woken = Completer<bool>();
    final timer = time == null ? null : Timer(time, () => _wake(true));
    return woken.future.whenComplete(() => timer?.cancel());
  }

  void _wake([bool isTimeOver = false]) {
    _woken?.complete(isTimeOver);
    _woken = null;
  }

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
      final pending = _requests[recording.path];
      // Nothing is requested after a refusal, so there is nothing to wait for.
      if (pending != null || key != null && _refusalOf(key) == null) {
        phrase.startWaiting();
      }
      final answer = pending?.answer ?? _request({recording: phrase.text});
      final failure = await answer
          .then((answer) => answer.reason)
          .timeout(
            const Duration(seconds: 4),
            onTimeout: () {
              // A batch takes longer, that is no failure.
              if (!(pending?.isBatch ?? false)) {
                _setCloudFailure(key, (
                  reason: SpeechResult.noAnswer,
                  at: _now(),
                ));
              }
              return SpeechResult.noAnswer;
            },
          );
      if (phrase != _phrase) return;
      // Without a failure too: the word was edited meanwhile.
      if (!recording.existsSync()) {
        return _speak(
          phrase,
          otherwise: failure == null || failure == SpeechResult.noSpace
              ? SpeechResult.failed
              : failure,
        );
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

  /// Sends [words], one or a batch, by the files for their recordings. Whoever needs one of them
  /// meanwhile finds the answer in [_requests].
  Future<_Answer> _request(
    Map<File, String> words, {
    VoiceDownload? download,
    bool isAgain = false,
  }) {
    final answer = _ask(words, download, isAgain).whenComplete(() {
      for (final file in words.keys) {
        _requests.remove(file.path);
      }
    });
    for (final file in words.keys) {
      _requests[file.path] = (answer: answer, isBatch: words.length > 1);
    }
    return answer;
  }

  Future<_Answer> _ask(
    Map<File, String> words,
    VoiceDownload? download,
    bool isAgain,
  ) async {
    const off = (reason: SpeechResult.noVoice, isVoid: false);
    final language = _languages[_language!];
    final timesHidden = _timesHidden;
    final key = await _keys.readVoice(voiceProvider);
    // Turned off meanwhile.
    if (_hasCloudVoice != true) return off;
    _setCloudKey(key);
    // Deleted.
    if (key == null) return off;
    if (download != null && (_isHidden || !_isRunning(download))) {
      return (reason: SpeechResult.failed, isVoid: true);
    }

    final refusal = _refusalOf(key);
    // After the limit the user may ask for a download or a new recording anyway.
    if (refusal != null &&
        (download == null && !isAgain ||
            refusal.reason == SpeechResult.wrongKey)) {
      _setCloudFailure(key, refusal);
      return (reason: refusal.reason, isVoid: false);
    }

    SpeechResult? reason;
    var isCutOff = false;
    try {
      final isSaved = await _send(words, language, key, isAgain);
      if (!isSaved) reason = SpeechResult.noSpace;
    } on AiException catch (error) {
      reason = switch (error.failure) {
        AiFailure.noNetwork => SpeechResult.noNetwork,
        AiFailure.limit => SpeechResult.limit,
        AiFailure.wrongKey => SpeechResult.wrongKey,
        AiFailure.noAnswer ||
        AiFailure.unfitModel ||
        AiFailure.timedOut ||
        AiFailure.noKey ||
        AiFailure.cancelled => SpeechResult.noAnswer,
      };
      // The phone closes connections of an app in the background.
      isCutOff =
          download != null &&
          timesHidden != _timesHidden &&
          (error.failure == AiFailure.noNetwork ||
              error.failure == AiFailure.timedOut);
    }

    final isRefused =
        reason == SpeechResult.limit || reason == SpeechResult.wrongKey;
    // The provider has done its part even if there is no space.
    final failure = reason == null || reason == SpeechResult.noSpace
        ? null
        : (reason: reason, at: _now());
    if (failure != null && isRefused && key == _cloudKey) {
      _refusal = (key: key, failure: failure);
    } else if (failure == null &&
        refusal != null &&
        refusal == _refusalOf(key)) {
      // The limit is not used up after all.
      _refusal = null;
    }
    // After a batch without an answer its words are sent one by one, that will tell.
    if (!isCutOff && !(words.length > 1 && reason == SpeechResult.noAnswer)) {
      _setCloudFailure(key, failure);
    }
    return (reason: reason, isVoid: isCutOff || isRefused && key != _cloudKey);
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

  /// Returns false if the phone could not save the answer. Throws an [AiException].
  Future<bool> _send(
    Map<File, String> words,
    Language language,
    String key,
    bool isAgain,
  ) async {
    final List<Uint8List> recordings;
    if (words.length == 1) {
      recordings = [
        await requestVoice(
          _client,
          key: key,
          word: words.values.single,
          language: language.englishName,
        ),
      ];
      // It would take the place of a good one.
      if (isAgain && !hasSound(recordings.single)) {
        throw const AiException(AiFailure.noAnswer);
      }
    } else {
      final terms = [...words.values];
      final wav = await requestVoices(
        _client,
        key: key,
        words: terms,
        language: language.englishName,
      );
      recordings =
          await cutRecording(wav, terms) ??
          (throw const AiException(AiFailure.noAnswer));
    }
    var isSaved = true;
    for (final (i, file) in words.keys.indexed) {
      isSaved = isSaved && _recordings.save(file, recordings[i]);
    }
    notifyListeners();
    return isSaved;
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
    _isDisposed = true;
    closeDownload();
    _lastRequest++;
    _lastCloudRead++;
    _end(SpeechResult.interrupted);
    _lifecycle.dispose();
    _store.removeListener(_onStore);
    _recordings.dispose();
    _channel.setMethodCallHandler(null);
    super.dispose();
  }

  /// An answer may come after [dispose].
  @override
  void notifyListeners() {
    if (!_isDisposed) super.notifyListeners();
  }

  void _onStore() {
    if (_download case final download?
        when _replacements != _store.replacements ||
            !_store.lessons().any((lesson) => lesson.id == download.lessonId)) {
      closeDownload();
    }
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

/// Stops the voice when its screen is closed or covered by another one, and cancels the sounds
/// that have not started. Every navigator needs its own.
class SpeechObserver extends NavigatorObserver {
  SpeechObserver(this._speech, this._sounds);

  final Speech _speech;
  final Sounds _sounds;

  void _stop({Object? owner}) {
    _speech.stop(owner: owner);
    _sounds.cancel();
  }

  // The new screen has had no time to speak yet.
  @override
  void didPush(Route<void> route, Route<void>? previousRoute) => _stop();

  @override
  void didPop(Route<void> route, Route<void>? previousRoute) =>
      _stop(owner: route);

  @override
  void didRemove(Route<void> route, Route<void>? previousRoute) =>
      _stop(owner: route);

  @override
  void didReplace({Route<void>? newRoute, Route<void>? oldRoute}) =>
      _stop(owner: oldRoute);
}
