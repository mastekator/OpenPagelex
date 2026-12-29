import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../theme/theme.dart';
import 'ink_body.dart';
import 'ink_motion.dart';
import 'ink_tilt.dart';

/// How the ink in the bars of the lessons leans when the phone is tilted. All of them lean alike.
class Sway extends InkMotion {
  /// To the lower side, -1..1, and the second, shorter wave.
  final lean = InkSpring(), wave = InkSpring();

  /// Where the bubbles are: 0 is their place, -1 and 1 are the ends of the tube.
  final bubbles = [for (final _ in Trails.bubbles) InkSpring()];

  double _pull = 0;

  /// The pull at which the ink came to rest.
  double _rest = 0;
  bool _busy = false;

  @override
  bool get busy => _busy;

  /// Compared with where the ink rests and not with the last pull, or a slow tilt would not move it.
  void feel(double pull) {
    _pull = pull;
    if ((pull - _rest).abs() > Trails.wake || pull == 0 && _rest != 0) {
      _busy = true;
    }
  }

  @override
  void step() {
    if (!_busy) return;
    lean.step(_pull, Springs.lean.k, Springs.lean.c);
    wave.step(-lean.v * Trails.waveBy, Springs.wave.k, Springs.wave.c);
    // Air goes up, against the pull.
    final up = (-_pull / Trails.far).clamp(-1.0, 1.0);
    for (final (i, one) in Trails.bubbles.indexed) {
      bubbles[i].step(up, one.k, one.c);
    }
    bool rests(InkSpring one, double goal) =>
        (one.at - goal).abs() < Trails.calm && one.v.abs() < Trails.calm * 5;
    if (!rests(lean, _pull) ||
        !rests(wave, 0) ||
        !bubbles.every((one) => rests(one, up))) {
      return;
    }
    _busy = false;
    _rest = _pull;
    if (_pull == 0) settle();
  }

  /// Level at once.
  void settle() {
    for (final one in [lean, wave, ...bubbles]) {
      one.at = one.v = 0;
    }
    _pull = _rest = 0;
    _busy = false;
  }
}

/// The only clock of the bars of the lessons. It runs while the ink of a bar on the screen moves; at
/// rest only the sensor is on. Its listeners draw the next frame.
class SwayClock extends ChangeNotifier {
  SwayClock(TickerProvider vsync, this._sensor, this._isTiltMoved) {
    _clock = InkClock(vsync, _advance)..addListener(notifyListeners);
  }

  final TiltSensor _sensor;

  /// Another clock moves the tilt now.
  final bool Function() _isTiltMoved;
  late final InkClock _clock;
  final sway = Sway();
  final _bars = <_RenderBar>{};
  bool _isWatching = false, _isDisposed = false;

  /// With reduced motion.
  bool _isStill = false;
  set isStill(bool isStill) {
    _isStill = isStill;
    check();
  }

  bool get isRunning => _clock.isRunning;

  Iterable<_RenderBar> get _seen => _bars.where((bar) => bar.isSeen);

  /// The tilt has changed.
  void feel() {
    sway.feel(_sensor.tilt.x);
    check();
  }

  /// To level, for a new zero.
  void letGo() {
    _clock.stop();
    sway.settle();
    notifyListeners();
  }

  /// Starts or stops the clock and the sensor.
  void check() {
    if (_isDisposed) return;
    // A frame asked for before the app was hidden may still come after that.
    final seen = _isStill || !SchedulerBinding.instance.framesEnabled
        ? const <_RenderBar>[]
        : _seen.toList();
    if (seen.isEmpty) {
      _clock.stop();
      return _sensor.free(this);
    }
    _sensor.need(this);
    // The frames are for the page while it scrolls.
    if (seen.any((bar) => bar.isScrolling)) {
      _clock.stop();
    } else if (sway.busy || seen.any((bar) => bar.ink.busy)) {
      _clock.start();
    }
  }

  bool _advance(Duration passed) {
    if (!_isTiltMoved()) _sensor.tilt.advance(passed);
    sway
      ..feel(_sensor.tilt.x)
      ..advance(passed);
    final seen = _seen.toList();
    for (final bar in seen) {
      bar.ink.advance(passed);
    }
    return sway.busy || seen.any((bar) => bar.ink.busy);
  }

  void _add(_RenderBar bar) {
    _bars.add(bar);
    if (_isWatching) return;
    _isWatching = true;
    SchedulerBinding.instance.addPostFrameCallback(_watch);
  }

  /// After every frame, whoever asked for it: a bar comes to the screen or leaves it only with one.
  void _watch(Duration _) {
    check();
    _isWatching = _bars.isNotEmpty && !_isDisposed;
    if (_isWatching) SchedulerBinding.instance.addPostFrameCallback(_watch);
  }

  @override
  void dispose() {
    _isDisposed = true;
    _clock.dispose();
    super.dispose();
  }
}

/// The picture of a bar with this [ink], which moves by this [clock].
class SwayBar extends SingleChildRenderObjectWidget {
  const SwayBar(this.clock, this.ink, {super.key, required Widget super.child});

  final SwayClock clock;
  final InkMotion ink;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderBar(clock, ink)..page = Scrollable.maybeOf(context)?.position;

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) =>
      (renderObject as _RenderBar)
        ..ink = ink
        ..page = Scrollable.maybeOf(context)?.position;
}

class _RenderBar extends RenderRepaintBoundary {
  _RenderBar(this._clock, this.ink);

  final SwayClock _clock;
  InkMotion ink;

  /// What it scrolls with.
  ScrollPosition? _page;
  set page(ScrollPosition? page) {
    if (page == _page) return;
    if (attached) _page?.isScrollingNotifier.removeListener(_clock.check);
    _page = page;
    if (attached) _page?.isScrollingNotifier.addListener(_clock.check);
  }

  bool get isScrolling => _page?.isScrollingNotifier.value ?? false;

  /// It is in the last drawn frame: not on a hidden tab, not under another screen and not scrolled
  /// away.
  bool get isSeen => layer?.attached ?? false;

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _page?.isScrollingNotifier.addListener(_clock.check);
    _clock._add(this);
  }

  @override
  void detach() {
    _page?.isScrollingNotifier.removeListener(_clock.check);
    _clock._bars.remove(this);
    super.detach();
  }
}
