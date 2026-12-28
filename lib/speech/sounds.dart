import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../data/models.dart';
import '../data/store.dart';

/// What the user hears and feels. Nothing else has a sound.
enum Moment {
  /// The first drop has joined the blot of the day after the start of the app.
  launch,

  /// The same after more cards are taken on a finished day.
  moreCards,

  correct,
  typo,
  mistake,

  /// "I don't know".
  skip,

  /// The blot of the day got smaller after a review, and cards are left.
  session,

  /// The same, but nothing is left for today.
  day,

  /// The result of an exercise without mistakes.
  perfect,

  /// The result of any other exercise.
  result,

  /// A page is marked or unmarked. Only for the hand, without a sound.
  mark,

  /// The end of a [longWait], good or bad. It has no sound.
  waited,
}

/// Plays short sounds together with the movements of the blots. A word read aloud is more
/// important: the phone drops a sound that comes meanwhile, see `SystemVoice`.
///
/// A sound that fails is only silent: everything it means is also on the screen.
class Sounds {
  Sounds(this._store) {
    _lifecycle = AppLifecycleListener(onHide: cancel);
    _store.addListener(_onStore);
    _onStore();
  }

  static const _channel = MethodChannel('openpagelex/speech');

  /// Close versions that take turns, so that a hundred answers do not sound the same.
  static const _correct = ['correct-1', 'correct-2', 'correct-3'];

  /// Files of every set.
  static const files = [
    ..._correct,
    'typo',
    'mistake',
    'skip',
    'drops',
    'finish',
    _gather,
  ];

  /// The only sound that has no sense without its movement: not played late, and not heard to the
  /// end when its screen is gone.
  static const _gather = 'gather';

  /// How long the files sound, in milliseconds.
  static const lengths = {
    SoundSet.drops: {
      'correct-1': 201,
      'correct-2': 201,
      'correct-3': 201,
      'typo': 351,
      'mistake': 567,
      'skip': 136,
      'drops': 536,
      'finish': 1119,
      _gather: 566,
    },
    SoundSet.notes: {
      'correct-1': 649,
      'correct-2': 622,
      'correct-3': 651,
      'typo': 639,
      'mistake': 687,
      'skip': 230,
      'drops': 882,
      'finish': 1569,
      _gather: 595,
    },
  };

  /// The phone starts a sound a little later than it is asked, headphones even more.
  static const _reserve = 100;

  static String asset(SoundSet set, String file) =>
      'assets/sounds/${set.name}/$file.wav';

  /// Files and when they start, in milliseconds from the first frame of the `InkScene` or, for
  /// [_gather], from the first drop that joins the blot.
  static List<(String, int)> _plan(Moment moment, bool reduceMotion) =>
      switch (moment) {
        Moment.launch when reduceMotion => const [],
        Moment.launch || Moment.moreCards => const [(_gather, 0)],
        Moment.correct => const [('correct', 20)],
        Moment.typo => const [('typo', 20)],
        Moment.mistake => const [('mistake', 20)],
        Moment.skip => const [('skip', 20)],
        // The blot is in its last pose at once.
        Moment.session when reduceMotion => const [('drops', 0)],
        Moment.day when reduceMotion => const [('finish', 0)],
        Moment.session => const [('drops', 460)],
        Moment.day => const [('drops', 390), ('finish', 800)],
        Moment.perfect => const [('finish', 20)],
        Moment.result => const [('drops', 0)],
        Moment.mark => const [],
        Moment.waited => const [],
      };

  final Store _store;
  late final AppLifecycleListener _lifecycle;

  /// What the phone has been told to prepare. Null when the sounds are off.
  SoundSet? _set;
  Future<void> _ready = Future.value();

  /// How many sets are still being loaded.
  int _loading = 0;
  int _turn = 0;

  /// Changes when everything that has not started is cancelled.
  int _request = 0;
  final _timers = <Timer>[];

  /// Whether [_gather] was the last to start.
  bool _isGathering = false;

  void dispose() {
    cancel();
    _lifecycle.dispose();
    _store.removeListener(_onStore);
  }

  /// The store reports every answer, but the files are loaded only when the choice changes.
  void _onStore() {
    final set = _store.hasSounds ? _store.soundSet : null;
    if (set == _set) return;
    _set = set;
    cancel();
    _loading++;
    _ready = _tell('prepareSounds', [
      if (set != null)
        for (final file in files) asset(set, file),
    ]).whenComplete(() => _loading--);
  }

  /// To be called together with the change that starts the scene: the time is counted from the
  /// next frame. [reduceMotion] is that of `AppScopeData`.
  ///
  /// [then] runs when the sound is over, or in the next frame if the sounds are off. It is
  /// cancelled together with the sounds.
  void play(Moment moment, {required bool reduceMotion, VoidCallback? then}) {
    cancel();
    if (_set == null && then == null) return;
    final request = _request;
    // A sample in "Settings" may change nothing on the screen.
    WidgetsBinding.instance.ensureVisualUpdate();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (request != _request) return;
      if (_set == null) return then?.call();
      final plan = _plan(moment, reduceMotion);
      for (final (i, (file, ms)) in plan.indexed) {
        final next = i == plan.length - 1 ? then : null;
        _timers.add(
          Timer(Duration(milliseconds: ms), () => _start(file, request, next)),
        );
      }
    });
  }

  Future<void> _start(String file, int request, VoidCallback? then) async {
    if (file == _gather && _loading > 0) return;
    // A set chosen a moment ago is still being loaded.
    await _ready;
    final set = _set;
    if (request != _request || set == null) return;
    final name = file == 'correct' ? _correct[_turn++ % _correct.length] : file;
    // Before the phone answers: the user may leave meanwhile.
    _isGathering = file == _gather;
    await _tell('playSound', asset(set, name));
    // Cancelled while the phone was answering.
    if (request != _request || then == null) return;
    final length = lengths[set]![name]! + _reserve;
    _timers.add(Timer(Duration(milliseconds: length), then));
  }

  /// Cancels what has not started yet: its screen is gone. A sound that is heard goes on,
  /// except [_gather].
  void cancel() {
    _request++;
    for (final timer in _timers) {
      timer.cancel();
    }
    _timers.clear();
    if (!_isGathering) return;
    _isGathering = false;
    unawaited(_tell('hushSound'));
  }

  Future<void> _tell(String method, [Object? arguments]) async {
    try {
      await _channel.invokeMethod<void>(method, arguments);
    } on PlatformException catch (_) {
    } on MissingPluginException catch (_) {}
  }
}
