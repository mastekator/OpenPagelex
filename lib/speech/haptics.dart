import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../data/store.dart';
import 'sounds.dart';

/// What the motor of the phone can do. The names come from the native code.
enum HapticAbility {
  none,

  /// Only to run for some time: an old or a cheap Android phone.
  onOff,
  strength,
}

enum _Kind {
  /// Round and wide: ink, drops, a mistake.
  soft(40),

  /// Short and clear: a right answer, joy.
  crisp(20);

  const _Kind(this.length);

  /// On Android, in milliseconds. iPhone has a touch of its own for each kind.
  final int length;
}

typedef _Touch = (int ms, _Kind kind, double strength);

/// The user may have looked away from a wait of this length, and its end is felt.
const longWait = Duration(seconds: 3);

// Everything the user feels. The time is in milliseconds from the first frame of the `InkScene`, or
// from the first drop that joins the blot, the strength is from 0 to 1. A moment that is not here has no touch.

const _usual = <Moment, List<_Touch>>{
  Moment.correct: [(20, _Kind.crisp, .6)],
  Moment.typo: [(20, _Kind.crisp, .3)],
  Moment.mistake: [(20, _Kind.soft, .8)],
  // The drops join the blot, the last one closes it.
  Moment.launch: [
    (0, _Kind.soft, .25),
    (75, _Kind.soft, .25),
    (150, _Kind.soft, .3),
    (215, _Kind.soft, .3),
    (285, _Kind.soft, .65),
  ],
  Moment.moreCards: [
    (0, _Kind.soft, .25),
    (75, _Kind.soft, .32),
    (150, _Kind.soft, .4),
    (215, _Kind.soft, .48),
    (285, _Kind.soft, .6),
  ],
  // The drops touch the ground.
  Moment.session: [
    (470, _Kind.soft, .5),
    (600, _Kind.soft, .4),
    (730, _Kind.soft, .32),
    (860, _Kind.soft, .25),
  ],
  // The jump, the flight and the landing.
  Moment.day: [
    (800, _Kind.crisp, .6),
    (920, _Kind.crisp, .75),
    (1050, _Kind.crisp, 1),
  ],
  Moment.perfect: [
    (20, _Kind.crisp, .6),
    (140, _Kind.crisp, .75),
    (270, _Kind.crisp, 1),
  ],
  Moment.mark: [(20, _Kind.crisp, .3)],
  Moment.waited: [(0, _Kind.crisp, .8)],
};

/// With reduced motion the blot is in its last pose at once.
const _still = <Moment, List<_Touch>>{
  Moment.correct: [(0, _Kind.crisp, .6)],
  Moment.typo: [(0, _Kind.crisp, .3)],
  Moment.mistake: [(0, _Kind.soft, .8)],
  Moment.moreCards: [(0, _Kind.soft, .6)],
  Moment.session: [(0, _Kind.soft, .5)],
  Moment.day: [(0, _Kind.crisp, 1)],
  Moment.perfect: [(0, _Kind.crisp, 1)],
  Moment.mark: [(0, _Kind.crisp, .3)],
  Moment.waited: [(0, _Kind.crisp, .8)],
};

/// For [HapticAbility.onOff]: one touch, longer instead of stronger. With reduced motion it comes
/// at once, if [_still] has the moment.
const _weak = <Moment, ({int ms, int length})>{
  Moment.correct: (ms: 20, length: 30),
  Moment.typo: (ms: 20, length: 20),
  Moment.mistake: (ms: 20, length: 60),
  Moment.launch: (ms: 285, length: 30),
  Moment.moreCards: (ms: 285, length: 30),
  Moment.session: (ms: 470, length: 25),
  Moment.day: (ms: 800, length: 100),
  Moment.perfect: (ms: 20, length: 100),
  Moment.mark: (ms: 20, length: 20),
  Moment.waited: (ms: 0, length: 40),
};

/// A touch outside of the tables, and its length on a weak phone.
typedef _Extra = ({_Kind kind, double strength, int length});

/// The word has a higher level: felt after the answer, when the drop reaches the mark. With reduced
/// motion nothing flies.
const _Extra _growth = (kind: _Kind.crisp, strength: .4, length: 20);
const _growthMs = 640;

/// A finger on a blot: the lightest touch.
const _Extra _poke = (kind: _Kind.soft, strength: .3, length: 20);

/// Short touches in the hand together with the movements of the blots. They depend neither on
/// [Sounds] nor on the voice, and the phone itself is silent when vibration is off in its settings.
class Haptics {
  Haptics(this._store) {
    _lifecycle = AppLifecycleListener(onHide: cancel);
    unawaited(_askAbility());
  }

  static const _channel = MethodChannel('openpagelex/haptics');

  final Store _store;
  late final AppLifecycleListener _lifecycle;
  final _ability = ValueNotifier(HapticAbility.none);
  final _timers = <Timer>[];

  /// The first frame of a scene has not come yet.
  bool _isWaiting = false;

  /// Changes when everything that has not started is cancelled.
  int _request = 0;

  /// [HapticAbility.none] until the phone answers: the start of the app does not wait for it.
  ValueListenable<HapticAbility> get ability => _ability;

  void dispose() {
    cancel();
    _lifecycle.dispose();
  }

  Future<void> _askAbility() async {
    final name = await _tell<String>('ability');
    _ability.value =
        HapticAbility.values.asNameMap()[name] ?? HapticAbility.none;
  }

  /// To be called as [Sounds.play]: the time is counted from the next frame. With [hasGrown] the
  /// answer has also made the level of its word higher.
  void play(
    Moment moment, {
    required bool reduceMotion,
    bool hasGrown = false,
  }) {
    cancel();
    final binding = WidgetsBinding.instance;
    // In the background the next frame comes only after the return, too late for a touch.
    if (!binding.framesEnabled || !_store.hasVibration) return;
    final request = _request;
    _isWaiting = true;
    binding
      ..ensureVisualUpdate()
      ..addPostFrameCallback((_) {
        if (request != _request) return;
        _isWaiting = false;
        for (final (ms, touch) in [
          ..._plan(moment, reduceMotion),
          if (hasGrown && !reduceMotion)
            if (_extra(_growth) case final touch?) (_growthMs, touch),
        ]) {
          _timers.add(Timer(Duration(milliseconds: ms), () => _start(touch)));
        }
      });
  }

  /// A finger has touched a blot. Cancels nothing, and is silent while a scene has touches left.
  void poke() {
    if (_isWaiting || _timers.any((timer) => timer.isActive)) return;
    if (_extra(_poke) case final touch?) _start(touch);
  }

  Map<String, Object>? _extra(_Extra touch) => switch (_ability.value) {
    HapticAbility.none => null,
    HapticAbility.onOff => {'length': touch.length},
    HapticAbility.strength => _strong(touch.kind, touch.strength),
  };

  List<(int, Map<String, Object>)> _plan(Moment moment, bool reduceMotion) =>
      switch (_ability.value) {
        HapticAbility.none => const [],
        HapticAbility.onOff => [
          if (_weak[moment] case (:final ms, :final length)
              when !reduceMotion || _still.containsKey(moment))
            (reduceMotion ? 0 : ms, {'length': length}),
        ],
        HapticAbility.strength => [
          for (final (ms, kind, strength)
              in (reduceMotion ? _still : _usual)[moment] ?? const <_Touch>[])
            (ms, _strong(kind, strength)),
        ],
      };

  static Map<String, Object> _strong(_Kind kind, double strength) => {
    'length': kind.length,
    'strength': strength,
    'isSoft': kind == _Kind.soft,
  };

  void _start(Map<String, Object> touch) {
    // It may have been turned off a moment ago.
    if (_store.hasVibration) unawaited(_tell<void>('touch', touch));
  }

  /// Cancels what has not started yet: its screen is gone.
  void cancel() {
    _request++;
    _isWaiting = false;
    for (final timer in _timers) {
      timer.cancel();
    }
    _timers.clear();
  }

  Future<T?> _tell<T>(String method, [Object? arguments]) async {
    try {
      return await _channel.invokeMethod<T>(method, arguments);
    } on PlatformException catch (_) {
    } on MissingPluginException catch (_) {}
    return null;
  }
}
