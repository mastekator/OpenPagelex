import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;

import '../ai/ai_client.dart' show AiException, AiFailure;
import '../ai/ai_keys.dart';
import '../ai/model_list.dart';
import '../data/languages.dart';
import '../data/models.dart' show Setting, TextLine, lineBreaks;
import '../data/store.dart';
import '../keep_screen_on.dart';
import 'choose_voice.dart';
import 'cut_recording.dart';
import 'find_replies.dart';
import 'recordings.dart';
import 'haptics.dart';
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
  unfitModel,
  noAnswer,

  /// A recording could not be written to the phone. Never how reading ends.
  noSpace,

  /// Nothing was sent and nothing sounds until the user decides about [Speech.sendsBatches]. Only
  /// for a word that is [TappedIn] a text.
  needsAnswer,
}

/// The text where the user has tapped a word. Its [words], by their ids and in order, and then the
/// other words of the lesson may be recorded together with that one.
typedef TappedIn = ({int lessonId, List<int> words});

/// Where a text was stopped, to read on from there. [part] is the number of the text in
/// [Speech.speakParts]. Only a recording has a [time], from its beginning, and the [starts] of its
/// replies if they were found. No [reply] means it is not known which one sounded.
typedef TextPlace = ({
  int part,
  int? reply,
  Duration? time,
  List<Duration>? starts,
});

/// Why the cloud voice has not read a word or a text, and when it was.
typedef CloudFailure = ({SpeechResult reason, DateTime at});

/// Who is asked. A failure says nothing about another key or another model.
typedef _Asked = ({String? key, String model});

/// Of one request. No [reason] means the words or the text are saved, or were edited or deleted
/// meanwhile. With [isVoid] the reason says nothing about them or about who would be asked now, so
/// they are to be sent again. [unsaved] is the recording of a text the phone had no space for.
typedef _Answer = ({SpeechResult? reason, bool isVoid, Uint8List? unsaved});

/// Sends a request and saves the answer, or tells that the phone could not. Throws an
/// [AiException].
typedef _Send = Future<({bool isSaved, Uint8List? unsaved})> Function(
  String key,
  String model,
);

/// Reads words of the learning language aloud. One word at a time: a new one interrupts the
/// previous one.
///
/// Any text can be read with a voice of the phone. If the user has turned the cloud voice on, it
/// reads the words of lessons, and saved texts after one more consent: each is requested once and
/// then played from the phone. The voice of the phone helps out when that fails.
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

  /// How much earlier than a reply its recording goes on, so that the first sound stays whole.
  static const _beforeReply = Duration(milliseconds: 120);

  /// The same when it is not known where the reply begins.
  static const _stepBack = Duration(seconds: 3);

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

  /// The text that has not sounded yet and waits for the end of a word, which is [_phrase] then.
  _Phrase? _postponed;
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

  /// The model of the cloud voice: the choice of the user or the recommended one.
  String get cloudModel => _cloudModel;
  String _cloudModel = voiceModels.first;

  _Asked get _asked => (key: _cloudKey, model: _cloudModel);

  /// Of the last word or text the cloud voice was asked for, null if it has read it or is off.
  CloudFailure? get cloudFailure =>
      _hasCloudVoice ?? false ? _cloudFailure : null;
  CloudFailure? _cloudFailure;

  /// Requests on their way by the path of the recording.
  final _requests =
      <
        String,
        ({Future<_Answer> answer, bool isBatch, bool isDownload, _Asked asked})
      >{};

  /// Words of batches sent by a tap that were not read, by the path of the recording: after a
  /// change of the spelling it is another word. They go one by one until a restart.
  final _alone = <String>{};

  /// Those of [recordAgain], also by the path.
  final _again = <String, Future<SpeechResult?>>{};

  /// These are about the key or the model, not about the network or the phone.
  static const _refusals = {
    SpeechResult.limit,
    SpeechResult.wrongKey,
    SpeechResult.unfitModel,
  };

  /// The limit is used up, the key is wrong or the model does not fit. The key is here so that a
  /// new one works at once. A new model leaves only a wrong key here.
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

  /// Whether the user has decided that the cloud voice reads texts. Null if there is no decision
  /// yet, and also without the consent to send them. Means nothing while the voice is off.
  bool? get readsTexts =>
      _readsTexts == true && !_mayReadTexts ? null : _readsTexts;
  late bool? _readsTexts = _recordings.readsTexts;

  /// Whether the user has agreed to send texts. It goes away only with the key, so the user is not
  /// asked again after turning the texts off.
  bool get mayReadTexts => _mayReadTexts;
  bool _mayReadTexts = false;

  /// With true only after [AiKeys.agreeToTexts]. Recordings stay. Throws if the phone cannot save
  /// the choice.
  Future<void> setReadsTexts(bool value) {
    if (value) _recordings.readsTexts = true;
    _update(() => _readsTexts = value);
    // The last step: no text is sent any more even if it fails.
    if (!value) _recordings.readsTexts = false;
    return readCloudKey();
  }

  /// Whether the user has decided that a tap on a word in a text sends other words with it. Null if
  /// there is no decision yet. Means nothing while the voice is off.
  bool? get sendsBatches => _sendsBatches;
  late bool? _sendsBatches = _recordings.sendsBatches;

  /// Throws if the phone cannot save the choice. Then only the refusal is in force, until a restart.
  void setSendsBatches(bool value) {
    if (value) _recordings.sendsBatches = true;
    _update(() => _sendsBatches = value);
    // The last step: no batch is sent any more even if it fails.
    if (!value) _recordings.sendsBatches = false;
  }

  /// To be called after the key has been deleted, and the consent to texts with it. Throws if the
  /// phone cannot delete the choices.
  void forgetChoices() {
    _update(() {
      _readsTexts = _sendsBatches = null;
      _mayReadTexts = false;
    });
    try {
      _recordings.readsTexts = null;
    } finally {
      _recordings.sendsBatches = null;
    }
  }

  /// To be called after the key has changed.
  Future<void> readCloudKey() async {
    final read = ++_lastCloudRead;
    if (!_isCloudOn) _setCloudKey(null);
    final voice = await _keys.readVoiceKey(voiceProvider);
    if (read != _lastCloudRead) return;
    _setTextConsent(voice);
    if (_isCloudOn) _setCloudKey(voice?.key);
  }

  void _setTextConsent(VoiceKey? voice) =>
      _update(() => _mayReadTexts = voice?.coversTexts ?? false);

  void _setCloudKey(String? key) => _update(() {
    _hasCloudVoice = key != null;
    if (key == null) return closeDownload();
    if (key == _cloudKey) return;
    _cloudKey = key;
    _cloudFailure = null;
    _endLimitWait();
    if (_refusals.contains(_download?.stoppedBy)) closeDownload();
  });

  /// Recordings stay: a new model reads only the words that have none.
  void _setCloudModel(String model) => _update(() {
    _cloudModel = model;
    // Another model does not make the key right.
    if (_cloudFailure?.reason != SpeechResult.wrongKey) _cloudFailure = null;
    if (_refusal?.failure.reason != SpeechResult.wrongKey) _refusal = null;
    _endLimitWait();
    final stoppedBy = _download?.stoppedBy;
    if (stoppedBy != SpeechResult.wrongKey && _refusals.contains(stoppedBy)) {
      closeDownload();
    }
  });

  /// The limit was of the old key or model.
  void _endLimitWait() {
    if (_download?.waitsUntil == null) return;
    _download!.waitsUntil = null;
    _wake();
  }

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

  /// The models the provider offers for the key of the cloud voice. Throws an [AiException].
  Future<ModelList> listCloudModels({Future<void>? cancel}) async {
    final key = await _keys.readVoice(voiceProvider);
    if (key == null) throw const AiException(AiFailure.noKey);
    return listVoiceModels(_client, key, cancel: cancel);
  }

  /// Whether the cloud voice has read any word or text that is still in a lesson.
  bool get hasRecordings => _recordings.isNotEmpty;

  /// Whether a word of a lesson can be played without asking the cloud voice.
  bool hasRecording(int itemId, String term) =>
      _recordings.fileOf(itemId, term)?.existsSync() ?? false;

  /// Whether a saved text can be played without asking the cloud voice.
  bool hasTextRecording(int textId) =>
      _recordings.fileOfText(textId)?.existsSync() ?? false;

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
        _fetch(
          file,
          () => _request({file: term}, isAgain: true),
          isNeeded: () => _recordings.fileOf(itemId, term) != null,
        ).then((answer) => answer.reason).whenComplete(() {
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
    }, _now());
    _replacements = _store.replacements;
    keepScreenOn(true);
    notifyListeners();
    unawaited(_run(download));
  }

  /// Cancels the download or forgets how it has ended. An answer on its way is still saved: the
  /// request is already spent.
  void closeDownload() {
    final download = _download;
    if (download == null) return;
    // First, or it would look like an end that the user has waited for.
    _download = null;
    _endDownload(download);
    notifyListeners();
  }

  void _endDownload(VoiceDownload download, [SpeechResult? reason]) {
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
    // Has already waited for the limit of this key and model.
    _Asked? limited;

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
      if (missing.isEmpty) return _endDownload(download);
      if (_isHidden) {
        await _sleep();
        continue;
      }

      final fresh = {...missing}
        ..removeWhere(
          (id, word) =>
              alone.contains(id) ||
              _alone.contains(_recordings.fileOf(id, word)!.path),
        );
      final words = failedBatches == 2 || fresh.isEmpty
          ? {missing.keys.first: missing.values.first}
          : voiceBatches(fresh).first;
      download.requested = words.keys.toSet();
      notifyListeners();
      final (:reason, :isVoid, unsaved: _) = await _request({
        for (final MapEntry(:key, :value) in words.entries)
          _recordings.fileOf(key, value)!: value,
      }, download: download);
      if (!_isRunning(download)) return;
      if (isVoid) continue;

      final isBatch = words.length > 1;
      switch (reason) {
        case null || SpeechResult.noSpace:
          if (isBatch) failedBatches = 0;
          failedInRow = 0;
          if (reason != null) return _endDownload(download, reason);
        case SpeechResult.noAnswer when isBatch:
          failedBatches++;
          alone.addAll(words.keys);
        case SpeechResult.noAnswer:
          download.failed.addAll(words.keys);
          if (++failedInRow == 3) return _endDownload(download, reason);
        case SpeechResult.limit when limited != _asked:
          limited = _asked;
          download.waitsUntil = _now().add(_limitWait);
          notifyListeners();
          continue;
        case _:
          return _endDownload(download, reason);
      }
      limited = null;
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
  ///
  /// A word that begins by itself is not [isAsked] for by the user: it is silent in the silent mode
  /// of the phone, see also [ask] and [stopUnasked].
  ///
  /// A word with an [itemId] does not interrupt a text that has not sounded yet: the text begins
  /// after it.
  ///
  /// A word that is [tappedIn] a text may bring other words with it, see [sendsBatches]. With
  /// [isByPhone] nothing is sent and the voice of the phone reads.
  Future<SpeechResult> speak(
    String text, {
    bool isAsked = true,
    Object? owner,
    int? itemId,
    TappedIn? tappedIn,
    bool isByPhone = false,
    ValueChanged<bool>? onWait,
  }) async {
    var recording = itemId == null || isByPhone || _hasCloudVoice != true
        ? null
        : _recordings.fileOf(itemId, text);
    if (recording == null && _voice == null) return SpeechResult.noVoice;
    if (recording != null &&
        tappedIn != null &&
        !recording.existsSync() &&
        !_requests.containsKey(recording.path)) {
      if (_isSendingWords) {
        // The user would wait for other words.
        if (_voice != null) recording = null;
      } else if (_needsAnswer(_wordsWith(itemId!, text, tappedIn))) {
        return SpeechResult.needsAnswer;
      }
    }
    return _begin(
      _Phrase(text.trim().split(lineBreaks), owner, onWait, null)
        ..isAsked = isAsked,
      recording,
      (phrase, file) => tappedIn == null
          ? _fetchWord(phrase, file, () => _request({file: text}))
          : _fetchWord(
              phrase,
              file,
              () => _requestTapped(phrase, file, itemId!, text, tappedIn),
              // Nobody else would read it.
              isPatient: _voice == null,
            ),
      isWord: itemId != null,
    );
  }

  /// Whether a batch or a word of [download] is on its way, or will be soon.
  bool get _isSendingWords =>
      (_download?.isRunning ?? false) || _wordsOnTheirWay != null;

  Future<_Answer>? get _wordsOnTheirWay => _requests.values
      .where((request) => request.isBatch || request.isDownload)
      .firstOrNull
      ?.answer;

  /// What a tap on [word] sends: the word and, unless the user has refused, others without a
  /// recording.
  Map<int, String> _wordsWith(int itemId, String word, TappedIn tappedIn) {
    bool isFree(int id, String term) {
      final file = _recordings.fileOf(id, term);
      return file != null &&
          !file.existsSync() &&
          !_requests.containsKey(file.path) &&
          !_alone.contains(file.path);
    }

    if (_sendsBatches == false || !isFree(itemId, word)) return {itemId: word};
    final terms = {
      for (final item in _store.items(tappedIn.lessonId)) item.id: item.term,
    };
    final words = {itemId: word};
    for (final id in [...tappedIn.words, ...terms.keys]) {
      final term = terms[id];
      if (term != null && isFree(id, term)) words[id] ??= term;
    }
    return voiceBatches(words).firstWhere((batch) => batch.containsKey(itemId));
  }

  /// Not if nothing would be sent anyway.
  bool _needsAnswer(Map<int, String> words) =>
      words.length > 1 &&
      _sendsBatches == null &&
      _hasCloudVoice == true &&
      _refusalOf(_cloudKey!) == null;

  /// One request for a word that is [tappedIn] a text, or a wait for the words that are already on
  /// their way. After the wait the answer is void: what to send is decided anew.
  Future<_Answer> _requestTapped(
    _Phrase phrase,
    File file,
    int itemId,
    String word,
    TappedIn tappedIn,
  ) async {
    _Answer answer({SpeechResult? reason, bool isVoid = false}) =>
        (reason: reason, isVoid: isVoid, unsaved: null);
    // Recorded, edited or deleted during the wait.
    if (file.existsSync() || _recordings.fileOf(itemId, word) == null) {
      return answer();
    }
    if (_isSendingWords) {
      if (phrase.wait == null) phrase.startWaiting();
      // A download may be between two requests.
      await (_wordsOnTheirWay ?? _nextChange());
      return answer(isVoid: true);
    }
    final words = _wordsWith(itemId, word, tappedIn);
    if (_needsAnswer(words)) return answer(reason: SpeechResult.needsAnswer);
    return _request({
      for (final MapEntry(:key, :value) in words.entries)
        _recordings.fileOf(key, value)!: value,
    }, isTapped: true);
  }

  /// Completes when listeners are told of something.
  Future<void> _nextChange() {
    final changed = Completer<void>();
    void onChange() {
      removeListener(onChange);
      changed.complete();
    }

    addListener(onChange);
    return changed.future;
  }

  /// The user asks for the word that has begun by itself, while it is still waited for.
  void ask() {
    final phrase = _phrase;
    if (phrase == null || phrase.isAsked) return;
    phrase.isAsked = true;
    // The phone has already been told to keep it silent.
    if (phrase.id == null) return;
    if (phrase.recording case final file?) {
      _start(phrase, 'play', {'path': file.path});
    } else {
      _speak(phrase);
    }
  }

  /// Stops the word that has begun by itself, if it is the one being read.
  void stopUnasked() {
    if (_phrase?.isAsked == false) stop();
  }

  /// Reads a saved text, a story or a dialogue, and tells how it ended. [owner] is the route of the
  /// screen, see [stop]. The cloud voice is asked only if [readsTexts], and has two minutes. To
  /// read with the voice of the phone without waiting any longer, use [speakParts].
  ///
  /// [onWait] is the same as there. [onFailure] is told at once why the voice of the phone is going
  /// to read instead, which also ends the waiting. The phone begins when the future it returns
  /// completes. After the limit is used up the cloud voice is asked again [limitPause] later than
  /// [CloudFailure.at].
  ///
  /// After [SpeechResult.noSpace] it is still the cloud voice that reads, once and from memory. If
  /// that recording does not play, [onFailure] is told again, now [SpeechResult.noAnswer], and the
  /// phone reads.
  ///
  /// [onReply] is told which of the [lines] of a dialogue begins, from 0 and in order, and from 0
  /// again if the phone reads after a recording. Never for a story, and never if it is not sure
  /// where the replies are in a recording.
  ///
  /// [onStop] is told the place where the text was interrupted, after it has sounded. Not for a
  /// story read by the phone, a recording the phone had no space for, or a dialogue without
  /// [onReply]. With [from] that place the same voice reads on, or the phone if there is no
  /// recording any more. That never asks the cloud voice and never deletes the recording. If it is
  /// interrupted before it sounds, [onStop] is told [from] again.
  Future<SpeechResult> speakText(
    int textId,
    List<TextLine> lines, {
    Object? owner,
    ValueChanged<bool>? onWait,
    FutureOr<void> Function(CloudFailure failure)? onFailure,
    ValueChanged<int>? onReply,
    TextPlace? from,
    ValueChanged<TextPlace>? onStop,
  }) async {
    final isPhone = from != null && from.time == null;
    final recording = _hasCloudVoice == true && readsTexts == true && !isPhone
        ? _recordings.fileOfText(textId)
        : null;
    if (recording == null && _voice == null) return SpeechResult.noVoice;
    final phrase =
        _Phrase(
            [for (final line in lines) line.text],
            owner,
            onWait,
            lines.first.speaker == null ? null : onReply,
            onFailure,
          )
          ..isText = true
          ..from = from;
    final result = await _begin(
      phrase,
      recording,
      from != null
          ? null
          : (phrase, file) => _fetch(
              file,
              () => _requestText(file, lines),
              isNeeded: () => phrase == _phrase || phrase == _postponed,
            ),
    );
    if (phrase.stoppedAt case final place?) onStop?.call(place);
    return result;
  }

  /// Reads texts one after another with the voice of the phone, each by its lines. The result is
  /// not [SpeechResult.spoken] if one of them was not read to the end.
  ///
  /// [onReply], [from] and [onStop] are the same as in [speakText]. If a dialogue after the first
  /// one is interrupted before it sounds, the place is its beginning.
  Future<SpeechResult> speakParts(
    List<List<TextLine>> parts, {
    Object? owner,
    void Function(int part, int reply)? onReply,
    TextPlace? from,
    ValueChanged<TextPlace>? onStop,
  }) async {
    // One part at a time: the voice of Android takes no more than 4000 characters.
    for (var part = from?.part ?? 0; part < parts.length; part++) {
      if (_voice == null) return SpeechResult.noVoice;
      final lines = parts[part];
      final isContinued = part == from?.part;
      final tell = lines.first.speaker == null ? null : onReply;
      final phrase =
          _Phrase(
              [for (final line in lines) line.text],
              owner,
              null,
              tell == null ? null : (reply) => tell(part, reply),
            )
            ..part = part
            ..isText = isContinued
            ..from = isContinued
                ? from
                : part > 0 && tell != null
                ? (part: part, reply: 0, time: null, starts: null)
                : null;
      final result = await _begin(phrase, null, null);
      if (phrase.stoppedAt case final place?) onStop?.call(place);
      if (result != SpeechResult.spoken) return result;
    }
    return SpeechResult.spoken;
  }

  /// Plays the [recording]. If it is not there yet, it is fetched, and without [fetch] the voice of
  /// the phone reads, as it does without a [recording]. A text that has not sounded yet gives way
  /// to a word of a lesson.
  Future<SpeechResult> _begin(
    _Phrase phrase,
    File? recording,
    Future<_Answer> Function(_Phrase phrase, File file)? fetch, {
    bool isWord = false,
  }) {
    if (!isWord) {
      _endPostponed(SpeechResult.interrupted);
    } else if (_phrase case final text?
        when text.isText && text.startedAt == null) {
      // While it has no id it goes on by itself, see [_isTurnOf].
      if (text.id == null) text.begin = null;
      text.id = null;
      text.silence?.cancel();
      _postponed = text;
      _phrase = null;
    }
    _end(SpeechResult.interrupted);
    _phrase = phrase;
    if (recording == null) {
      _speak(phrase);
    } else if (fetch == null) {
      unawaited(_playOn(phrase, recording));
    } else {
      unawaited(_play(phrase, recording, () => fetch(phrase, recording)));
    }
    return phrase.result.future;
  }

  /// Waits until the word that [phrase] has given way to ends. Returns whether to read on.
  Future<bool> _isTurnOf(_Phrase phrase) async {
    // Another word may begin right after the first one.
    while (phrase == _postponed) {
      await _phrase!.result.future;
    }
    return phrase == _phrase;
  }

  /// To be called when a word has ended by itself.
  void _goOn() {
    final text = _postponed;
    if (text == null) return;
    _postponed = null;
    _phrase = text;
    text.begin?.call();
  }

  /// Reads with the voice of the phone, from the reply the phrase was stopped at. Without it the
  /// phrase ends as [otherwise].
  void _speak(_Phrase phrase, {SpeechResult otherwise = SpeechResult.failed}) {
    final voice = _voice;
    if (voice == null) return _finish(otherwise);
    phrase
      ..begin = (() => _speak(phrase, otherwise: otherwise))
      ..recording = null
      ..isUnsaved = false;
    final first = phrase.from?.reply ?? 0;
    final lines = [
      for (final (i, reply) in phrase.replies.indexed.skip(first))
        for (final line in reply.split(lineBreaks))
          if (line.trim().isNotEmpty) (reply: i, text: line),
    ];
    phrase.replyOfLine = [for (final line in lines) line.reply];
    _start(phrase, 'speak', {
      'lines': [for (final line in lines) line.text],
      'voice': voice,
    });
  }

  /// Tells the screen about the [failure] and waits for it. Returns whether to read on.
  Future<bool> _tell(_Phrase phrase, CloudFailure failure) async {
    if (phrase.onFailure case final tell?) {
      phrase.wait?.cancel();
      phrase.silence?.cancel();
      // The end of a recording that has just been stopped is not the end of the phrase.
      phrase.id = null;
      phrase.forgetReplies();
      await tell(failure);
    }
    return phrase == _phrase || await _isTurnOf(phrase);
  }

  /// Tells the screen about the [failure] before the voice of the phone reads.
  Future<void> _speakInstead(_Phrase phrase, CloudFailure failure) async {
    if (!await _tell(phrase, failure)) return;
    _speak(
      phrase,
      otherwise: failure.reason == SpeechResult.noSpace
          ? SpeechResult.failed
          : failure.reason,
    );
  }

  /// Plays a recording the phone had no space for. The next time it is requested again.
  Future<void> _playUnsaved(_Phrase phrase, Uint8List recording) async {
    final failure = (reason: SpeechResult.noSpace, at: _now());
    if (!await _tell(phrase, failure)) return;
    phrase.isUnsaved = true;
    return _startPlaying(phrase, {'data': recording}, () => recording);
  }

  /// [read] gives the same recording as [source] does, but always the whole of it.
  Future<void> _startPlaying(
    _Phrase phrase,
    Map<String, Object> source,
    FutureOr<Uint8List> Function() read,
  ) {
    phrase.begin = () => _startPlaying(phrase, source, read);
    final played = _start(phrase, 'play', source);
    unawaited(_findReplies(phrase, read));
    return played;
  }

  Future<void> _play(
    _Phrase phrase,
    File recording,
    Future<_Answer> Function() fetch,
  ) async {
    if (!recording.existsSync()) {
      // The previous word would go on sounding while this one is requested.
      _channel.invokeMethod<void>('stop').ignore();
      final key = _cloudKey;
      final pending = _requests[recording.path];
      // Nothing is requested after a refusal, so there is nothing to wait for.
      if (pending != null || key != null && _refusalOf(key) == null) {
        phrase.startWaiting();
      }
      final (:reason, :unsaved, isVoid: _) = await fetch();
      if (phrase != _phrase && !await _isTurnOf(phrase)) return;
      if (!recording.existsSync()) {
        if (unsaved != null) return _playUnsaved(phrase, unsaved);
        return switch (reason) {
          // The word was edited or the text was deleted meanwhile.
          null => _speak(phrase),
          // The voice was turned off meanwhile, that is no failure.
          SpeechResult.noVoice => _speak(phrase, otherwise: reason),
          SpeechResult.needsAnswer => _finish(reason),
          // The limit may have been used up earlier.
          _ => _speakInstead(
            phrase,
            _cloudFailure?.reason == reason
                ? _cloudFailure!
                : (reason: reason, at: _now()),
          ),
        };
      }
    }
    phrase.recording = recording;
    return _startPlaying(phrase, {
      'path': recording.path,
    }, recording.readAsBytes);
  }

  /// Plays the rest of the [recording] from memory, from the place the phrase was stopped at.
  Future<void> _playOn(_Phrase phrase, File recording) async {
    final (:reply, :time, :starts, part: _) = phrase.from!;
    var start = reply != null && starts != null
        ? starts[reply] - _beforeReply
        : time! - _stepBack;
    if (start.isNegative) start = Duration.zero;
    Uint8List? rest;
    var isFound = true;
    try {
      rest = await cutStart(await recording.readAsBytes(), start);
    } on FileSystemException {
      isFound = false;
    }
    if (phrase != _phrase && !await _isTurnOf(phrase)) return;
    if (!isFound) return _speak(phrase, otherwise: SpeechResult.noVoice);
    phrase.recording = recording;
    if (rest != null) phrase.skipped = start;
    return _startPlaying(
      phrase,
      rest == null ? {'path': recording.path} : {'data': rest},
      recording.readAsBytes,
    );
  }

  /// Finds the replies of the recording that has just begun to play, for [_Phrase.onReply].
  Future<void> _findReplies(
    _Phrase phrase,
    FutureOr<Uint8List> Function() read,
  ) async {
    if (phrase.onReply == null) return;
    final id = phrase.id;
    final List<Duration>? starts;
    try {
      starts =
          phrase.from?.starts ??
          await findReplies(await read(), phrase.replies);
    } on Exception {
      // The file has been deleted meanwhile.
      return;
    }
    if (phrase != _phrase || id != phrase.id) return;
    phrase.starts = starts;
    _tellReplies(phrase);
  }

  /// As soon as both the sound has begun and the replies are found, in any order.
  void _tellReplies(_Phrase phrase) {
    final _Phrase(:starts, :startedAt) = phrase;
    if (starts == null || startedAt == null) return;
    final passed = phrase.skipped + _now().difference(startedAt);
    var next = 0;
    if (phrase.from case final from?) {
      // Those before the current one have been read already, and it begins a bit later.
      final current = max(
        from.reply ?? 0,
        starts.lastIndexWhere((start) => start <= passed),
      );
      phrase.tellReply(current);
      next = current + 1;
    }
    phrase.replyTimers = [
      for (final (i, start) in starts.indexed.skip(next))
        Timer(start - passed, () => phrase.tellReply(i)),
    ];
  }

  /// [_fetch] for a word that is waited for: nobody waits long, unless [isPatient].
  Future<_Answer> _fetchWord(
    _Phrase phrase,
    File file,
    Future<_Answer> Function() request, {
    bool isPatient = false,
  }) {
    final answer = _fetch(
      file,
      request,
      // Not after the phone has read it instead.
      isNeeded: () => phrase == _phrase && phrase.id == null,
    );
    if (isPatient) return answer;
    return answer.timeout(
      const Duration(seconds: 4),
      onTimeout: () {
        // A batch takes longer, that is no failure.
        if (_requests[file.path] case (
          isBatch: false,
          :final asked,
          answer: _,
          isDownload: _,
        )) {
          _setCloudFailure(asked, (reason: SpeechResult.noAnswer, at: _now()));
        }
        return (reason: SpeechResult.noAnswer, isVoid: false, unsaved: null);
      },
    );
  }

  Future<void> _start(
    _Phrase phrase,
    String method,
    Map<String, Object> arguments,
  ) async {
    final id = phrase.id = ++_lastId;
    phrase.forgetReplies();
    phrase.silence?.cancel();
    phrase.silence = Timer(const Duration(seconds: 4), () {
      _channel.invokeMethod<void>('stop').ignore();
      _fail(phrase);
    });
    try {
      await _channel.invokeMethod<void>(method, {
        'id': id,
        'isQuiet': !phrase.isAsked,
        ...arguments,
      });
    } on Exception {
      if (phrase == _phrase && id == phrase.id) _fail(phrase);
    }
  }

  /// The voice of the phone gets a chance after a recording.
  void _fail(_Phrase phrase) {
    if (phrase.isUnsaved) {
      // The screen still says that the cloud voice reads.
      unawaited(
        _speakInstead(phrase, (reason: SpeechResult.noAnswer, at: _now())),
      );
    } else if (phrase.recording == null) {
      _finish(SpeechResult.failed);
    } else {
      _speak(phrase);
    }
  }

  /// Asks for one recording with [request], or waits for a request that is on its way. If the key
  /// or the model is changed meanwhile, a failure of the old one does not count and the new one is
  /// asked, as long as the recording [isNeeded].
  Future<_Answer> _fetch(
    File file,
    Future<_Answer> Function() request, {
    required bool Function() isNeeded,
  }) async {
    while (true) {
      final answer = await (_requests[file.path]?.answer ?? request());
      if (!answer.isVoid || !isNeeded()) return answer;
    }
  }

  /// Sends [words], one or a batch, by the files for their recordings.
  Future<_Answer> _request(
    Map<File, String> words, {
    VoiceDownload? download,
    bool isAgain = false,
    bool isTapped = false,
  }) {
    final language = _languages[_language!];
    final isBatch = words.length > 1;
    return _share(
      words.keys,
      _ask(
        (key, model) => _send(words, language, key, model),
        isBatch: isBatch,
        download: download,
        isAgain: isAgain,
        isTapped: isTapped,
      ).then((answer) {
        if (isTapped &&
            isBatch &&
            !answer.isVoid &&
            answer.reason == SpeechResult.noAnswer) {
          _alone.addAll([for (final file in words.keys) file.path]);
        }
        return answer;
      }),
      isDownload: download != null,
    );
  }

  /// Sends a text. Its recording goes to [file].
  Future<_Answer> _requestText(File file, List<TextLine> lines) {
    final language = _languages[_language!];
    return _share(
      [file],
      _ask(
        (key, model) => _sendText(file, lines, language, key, model),
        isText: true,
      ),
    );
  }

  /// Whoever needs one of [files] meanwhile finds the [answer] in [_requests].
  Future<_Answer> _share(
    Iterable<File> files,
    Future<_Answer> answer, {
    bool isDownload = false,
  }) {
    answer = answer.whenComplete(() {
      for (final file in files) {
        _requests.remove(file.path);
      }
    });
    for (final file in files) {
      _requests[file.path] = (
        answer: answer,
        isBatch: files.length > 1,
        isDownload: isDownload,
        asked: _asked,
      );
    }
    return answer;
  }

  Future<_Answer> _ask(
    _Send send, {
    bool isBatch = false,
    bool isText = false,
    VoiceDownload? download,
    bool isAgain = false,
    bool isTapped = false,
  }) async {
    const off = (reason: SpeechResult.noVoice, isVoid: false, unsaved: null);
    final timesHidden = _timesHidden;
    final voice = await _keys.readVoiceKey(voiceProvider);
    // Turned off meanwhile.
    if (_hasCloudVoice != true) return off;
    _setTextConsent(voice);
    _setCloudKey(voice?.key);
    // Deleted.
    if (voice == null || isText && readsTexts != true) return off;
    final key = voice.key;
    if (download != null && (_isHidden || !_isRunning(download))) {
      return (reason: SpeechResult.failed, isVoid: true, unsaved: null);
    }

    final asked = _asked;
    final refusal = _refusalOf(key);
    // After the limit the user may ask for a download or a new recording anyway.
    if (refusal != null &&
        (download == null && !isAgain ||
            refusal.reason != SpeechResult.limit)) {
      _setCloudFailure(asked, refusal);
      return (reason: refusal.reason, isVoid: false, unsaved: null);
    }
    // The user may have changed the decision meanwhile. A download has a consent of its own.
    if (isTapped && isBatch && _sendsBatches != true) {
      return (reason: SpeechResult.needsAnswer, isVoid: true, unsaved: null);
    }

    SpeechResult? reason;
    Uint8List? unsaved;
    var isCutOff = false;
    try {
      final sent = await send(key, asked.model);
      unsaved = sent.unsaved;
      if (!sent.isSaved) reason = SpeechResult.noSpace;
    } on AiException catch (error) {
      reason = switch (error.failure) {
        AiFailure.noNetwork ||
        AiFailure.connectionLost => SpeechResult.noNetwork,
        AiFailure.limit => SpeechResult.limit,
        AiFailure.wrongKey => SpeechResult.wrongKey,
        AiFailure.unfitModel => SpeechResult.unfitModel,
        AiFailure.noAnswer ||
        AiFailure.brokenText ||
        AiFailure.mixedSpeakers ||
        AiFailure.timedOut ||
        AiFailure.noKey ||
        AiFailure.cancelled => SpeechResult.noAnswer,
      };
      // The phone closes connections of an app in the background.
      isCutOff =
          (download != null || isText || isTapped) &&
          timesHidden != _timesHidden &&
          (error.failure == AiFailure.noNetwork ||
              error.failure == AiFailure.connectionLost ||
              error.failure == AiFailure.timedOut);
    }

    final isRefused = _refusals.contains(reason);
    // The provider has done its part even if there is no space.
    final failure = reason == null || reason == SpeechResult.noSpace
        ? null
        : (reason: reason, at: _now());
    final isCurrent = _isCurrent(asked, reason);
    if (failure != null && isRefused && isCurrent) {
      _refusal = (key: key, failure: failure);
    } else if (failure == null &&
        refusal != null &&
        refusal == _refusalOf(key)) {
      // The limit is not used up after all.
      _refusal = null;
    }
    // After a batch without an answer its words are sent one by one, that will tell.
    if (!isCutOff && !(isBatch && reason == SpeechResult.noAnswer)) {
      _setCloudFailure(asked, failure);
    }
    return (
      reason: reason,
      isVoid: isCutOff || failure != null && !isCurrent,
      unsaved: unsaved,
    );
  }

  /// Why [key] is not to be used now.
  CloudFailure? _refusalOf(String key) => switch (_refusal) {
    (key: final refused, :final failure)
        when refused == key &&
            (failure.reason != SpeechResult.limit ||
                // The clock of the phone may have gone back.
                _now().difference(failure.at).abs() < limitPause) =>
      failure,
    _ => null,
  };

  /// See [_Send].
  Future<({bool isSaved, Uint8List? unsaved})> _send(
    Map<File, String> words,
    Language language,
    String key,
    String model,
  ) async {
    final List<Uint8List> recordings;
    if (words.length == 1) {
      recordings = [
        await requestVoice(
          _client,
          key: key,
          model: model,
          word: words.values.single,
          language: language.englishName,
        ),
      ];
      // The word would stay silent: a saved recording is not asked for again.
      if (!hasSound(recordings.single)) {
        throw const AiException(AiFailure.noAnswer);
      }
    } else {
      final terms = [...words.values];
      final wav = await requestVoices(
        _client,
        key: key,
        model: model,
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
    // The phone reads a word instead.
    return (isSaved: isSaved, unsaved: null);
  }

  /// See [_Send].
  Future<({bool isSaved, Uint8List? unsaved})> _sendText(
    File file,
    List<TextLine> lines,
    Language language,
    String key,
    String model,
  ) async {
    final wav = await requestText(
      _client,
      key: key,
      model: model,
      lines: lines,
      language: language.englishName,
    );
    final isSaved = await _recordings.saveText(file, wav);
    notifyListeners();
    return (isSaved: isSaved, unsaved: isSaved ? null : wav);
  }

  /// A wrong key is wrong for every model.
  bool _isCurrent(_Asked asked, SpeechResult? reason) =>
      asked.key == _cloudKey &&
      (asked.model == _cloudModel || reason == SpeechResult.wrongKey);

  void _setCloudFailure(_Asked asked, CloudFailure? failure) {
    if (_isCurrent(asked, failure?.reason)) {
      _update(() => _cloudFailure = failure);
    }
  }

  /// With an [owner] stops only what that screen has started: the next screen may be speaking
  /// already.
  void stop({Object? owner, SpeechResult result = SpeechResult.interrupted}) {
    bool isIts(_Phrase? phrase) =>
        phrase != null && (owner == null || owner == phrase.owner);
    if (isIts(_postponed)) _endPostponed(result);
    if (!isIts(_phrase)) return;
    _end(result);
    _channel.invokeMethod<void>('stop').ignore();
    _goOn();
  }

  /// Opens the system page with voices. Android only.
  void openSettings() => _channel.invokeMethod<void>('openSettings').ignore();

  @override
  void dispose() {
    _isDisposed = true;
    closeDownload();
    _lastRequest++;
    _lastCloudRead++;
    _endPostponed(SpeechResult.interrupted);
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
    final model = _store.setting(Setting.voiceModel) ?? voiceModels.first;
    if (model != _cloudModel) _setCloudModel(model);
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
    // Without an answer a voice found earlier stays, but not without the speech engine.
    void giveUp({bool hasEngine = true}) {
      if (request != _lastRequest) return;
      if (!hasEngine || _hasSystemVoice == null) _setVoice(null);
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
    } on PlatformException catch (error) {
      giveUp(hasEngine: error.code != 'no_engine');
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
    (bool?, bool?, bool?, bool?, bool?, CloudFailure?, SpeechResult?) state() =>
        (
          hasVoice,
          hasSystemVoice,
          hasCloudVoice,
          readsTexts,
          sendsBatches,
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
      phrase.startedAt = _now();
      return _tellReplies(phrase);
    }
    // Only the voice of the phone tells about lines.
    if (call.method == 'line') {
      return phrase.tellReply(phrase.replyOfLine[rest.single! as int]);
    }
    switch (rest.single! as String) {
      case 'damaged':
        // Of a text that is read on, only the rest may be damaged.
        if (phrase.recording case final file? when phrase.from == null) {
          _recordings.delete(file);
        }
        if (phrase.onFailure == null) return _fail(phrase);
        // Not a failure of the cloud voice, but the next tap asks it again.
        unawaited(
          _speakInstead(phrase, (reason: SpeechResult.noAnswer, at: _now())),
        );
      case 'failed':
        _fail(phrase);
      case final name:
        final result = SpeechResult.values.byName(name);
        // By a phone call: the text must not begin during it.
        if (result == SpeechResult.interrupted) _endPostponed(result);
        _finish(result);
    }
  }

  void _endPostponed(SpeechResult result) {
    final text = _postponed;
    _postponed = null;
    text?.end(result, _now());
  }

  /// The phrase has ended by itself, so the text that waits for that begins.
  void _finish(SpeechResult result) {
    _end(result);
    _goOn();
  }

  void _end(SpeechResult result) {
    final phrase = _phrase;
    if (phrase == null) return;
    _phrase = null;
    phrase.end(result, _now());
    // Also connects to the speech engine of Android again.
    if (result == SpeechResult.failed) _refresh();
  }
}

class _Phrase {
  _Phrase(
    this.replies,
    this.owner,
    this.onWait,
    this.onReply, [
    this.onFailure,
  ]);

  /// Or the paragraphs of a story, or a word.
  final List<String> replies;
  final Object? owner;
  final ValueChanged<bool>? onWait;
  final ValueChanged<int>? onReply;

  /// Only of a text, see [Speech.speakText].
  final FutureOr<void> Function(CloudFailure failure)? onFailure;

  /// Whether it is a saved text, which gives way to a word until it sounds.
  bool isText = false;

  /// The number of the text in [Speech.speakParts].
  int part = 0;

  /// Where to read on from, null to read from the beginning.
  TextPlace? from;

  /// Where it was interrupted, null if there is nothing to read on.
  TextPlace? stoppedAt;

  /// The beginning of the recording that is not played.
  Duration skipped = Duration.zero;

  /// Begins the last attempt to read it anew. Null before the first one.
  VoidCallback? begin;

  /// Whether the user has asked for it. Otherwise it has begun by itself.
  bool isAsked = true;

  /// Of the last attempt to read it. Null while the cloud voice is asked or the screen is told of a
  /// failure.
  int? id;

  /// What is being played, null if the voice of the phone reads or the recording [isUnsaved].
  File? recording;

  /// Whether a recording is played that the phone had no space for. Only the player has it.
  bool isUnsaved = false;
  final result = Completer<SpeechResult>();
  Timer? silence, wait;

  /// The reply each line belongs to that the voice of the phone reads.
  List<int> replyOfLine = const [];

  /// Of the recording that is being played: where its replies are and when its sound has begun.
  List<Duration>? starts;
  DateTime? startedAt;
  List<Timer> replyTimers = const [];

  /// The last reply [onReply] was told about.
  int? lastReply;

  /// A reply may take several lines.
  void tellReply(int reply) {
    if (reply != lastReply) onReply?.call(lastReply = reply);
  }

  /// Before another attempt to read the phrase and at its end.
  void forgetReplies() {
    for (final timer in replyTimers) {
      timer.cancel();
    }
    replyTimers = const [];
    starts = startedAt = lastReply = null;
  }

  /// A shorter wait is not worth showing.
  void startWaiting() =>
      wait = Timer(const Duration(milliseconds: 300), () => onWait?.call(true));

  void stopWaiting() {
    wait?.cancel();
    onWait?.call(false);
  }

  TextPlace? _placeAt(DateTime now) {
    final startedAt = this.startedAt;
    if (startedAt == null) return from;
    if (isUnsaved) return null;
    if (recording == null) {
      if (onReply == null) return null;
      final reply = lastReply ?? from?.reply ?? 0;
      return (part: part, reply: reply, time: null, starts: null);
    }
    final starts = this.starts;
    final time = skipped + now.difference(startedAt);
    return (
      part: part,
      reply: starts == null
          ? null
          // The one told last may begin a bit later, see [Speech._beforeReply].
          : max(
              lastReply ?? 0,
              starts.lastIndexWhere((start) => start <= time),
            ),
      time: time,
      starts: starts,
    );
  }

  void end(SpeechResult how, DateTime now) {
    if (how == SpeechResult.interrupted) stoppedAt = _placeAt(now);
    silence?.cancel();
    wait?.cancel();
    forgetReplies();
    result.complete(how);
  }
}

/// Stops the voice when its screen is closed or covered by another one, and cancels the sounds
/// and touches that have not started. Every navigator needs its own.
class SpeechObserver extends NavigatorObserver {
  SpeechObserver(this._speech, this._sounds, this._haptics);

  final Speech _speech;
  final Sounds _sounds;
  final Haptics _haptics;

  void _stop({Object? owner}) {
    _speech.stop(owner: owner);
    _sounds.cancel();
    _haptics.cancel();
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
