import 'dart:async';
import 'dart:math';

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../app_scope.dart';
import '../theme/theme.dart';
import 'ink_body.dart';
import 'ink_painter.dart';

/// Owns the three characters and their only clock. Sits above the screens, so
/// a character keeps its shape and speed when the screen changes.
///
/// While something moves, the clock runs at the full frame rate; at rest a timer
/// redraws about 30 times a second. When no blot was drawn since the last step
/// (scrolled away, hidden tab, covered screen, background), the clock stops, and
/// the next drawing starts it again.
class InkStage extends StatefulWidget {
  const InkStage({super.key, required this.child});

  final Widget child;

  static InkStageState of(BuildContext context) =>
      context.findAncestorStateOfType<InkStageState>()!;

  @override
  State<InkStage> createState() => InkStageState();
}

class InkStageState extends State<InkStage>
    with SingleTickerProviderStateMixin {
  final _characters = {for (final who in Ink.values) who: _Character(who)};
  final _frame = _Frame();
  late final Ticker _ticker = createTicker(_tick);
  Timer? _rest;
  Duration _last = Duration.zero;
  double _debt = 0;
  bool _still = false;

  InkBody body(Ink who) => _characters[who]!.body;

  /// Plays a movement. With reduced motion there is none.
  void play(Ink who, void Function(InkBody body) scene) {
    if (_still) return;
    scene(body(who));
    _wake();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still = AppScope.of(context).reduceMotion;
    if (!_still) return;
    _stop();
    for (final c in _characters.values) {
      c.fresh = true;
    }
  }

  @override
  void dispose() {
    _rest?.cancel();
    _ticker.dispose();
    _frame.dispose();
    super.dispose();
  }

  void _wake() {
    if (_still || _ticker.isActive) return;
    _rest?.cancel();
    _rest = null;
    _last = Duration.zero;
    unawaited(_ticker.start());
  }

  void _stop() {
    _ticker.stop();
    _rest?.cancel();
    _rest = null;
  }

  bool get _busy => _characters.values.any(
    (c) => c.places.any((p) => p.drawn) && c.body.busy,
  );

  void _tick(Duration now) {
    final passed = now - _last;
    _last = now;
    final busy = _busy;
    _advance(passed);
    if (busy || !_ticker.isActive) return;
    // A running Ticker asks for every frame of the screen, which costs battery.
    _ticker.stop();
    _rest = Timer.periodic(Motion.idleFrame, (_) {
      if (_busy) _wake();
      _advance(Motion.idleFrame);
    });
  }

  void _advance(Duration passed) {
    final shown = [
      for (final c in _characters.values)
        if (c.places.any((p) => p.drawn)) c,
    ];
    if (shown.isEmpty) return _stop();
    // After a long pause the movement goes on instead of jumping ahead.
    _debt += min(.05, passed.inMicroseconds / 1e6);
    final steps = _debt ~/ inkStep;
    _debt -= steps * inkStep;
    for (final c in shown) {
      c.follow(c.places.lastWhere((p) => p.drawn));
      for (var i = 0; i < steps; i++) {
        c.body.step();
      }
      for (final p in c.places) {
        p.drawn = false;
      }
    }
    _frame.next();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _Frame extends ChangeNotifier {
  void next() => notifyListeners();
}

/// Where a character is shown. During a transition there are two places at once.
class _Place {
  _Place(this.pose);

  InkPose pose;
  double width = 0;
  bool drawn = false;
}

class _Character {
  _Character(Ink who) : body = InkBody(who);

  final InkBody body;

  /// In the order they appeared; the last visible one sets the pose.
  final places = <_Place>[];
  _Place? lead;

  /// Not shown yet: starts in the pose of its first place, without a movement.
  bool fresh = true;

  void follow(_Place place) {
    if (lead == place) return;
    lead = place;
    body.pose = place.pose;
  }

  void onPaint(_Place place, double width) {
    if (fresh) {
      fresh = false;
      lead = place;
      body.settle(place.pose);
    } else if (lead == place && place.width > 0 && place.width != width) {
      body.resize(place.width / width);
    }
    place
      ..width = width
      ..drawn = true;
  }
}

/// A character in a square place of the given final [width]. Neighbours must
/// leave some room: hops and drops go beyond the square.
class Blot extends StatefulWidget {
  const Blot(this.who, {super.key, required this.pose, required this.width});

  final Ink who;
  final InkPose pose;
  final double width;

  @override
  State<Blot> createState() => _BlotState();
}

class _BlotState extends State<Blot> {
  late final _stage = InkStage.of(context);
  late final _place = _Place(widget.pose);
  late _Character _character;

  @override
  void initState() {
    super.initState();
    _enter();
  }

  void _enter() {
    _character = _stage._characters[widget.who]!;
    _character.places.add(_place);
  }

  void _leave() {
    _character.places.remove(_place);
    if (_character.lead == _place) _character.lead = null;
  }

  @override
  void didUpdateWidget(Blot old) {
    super.didUpdateWidget(old);
    if (widget.who != old.who) {
      _leave();
      _enter();
    }
    if (widget.pose == _place.pose) return;
    _place.pose = widget.pose;
    if (_character.lead == _place) _character.body.pose = widget.pose;
    _stage._wake();
  }

  @override
  void dispose() {
    _leave();
    super.dispose();
  }

  void _onPaint(double width) {
    _character.onPaint(_place, width);
    if (_stage._rest == null) _stage._wake();
  }

  @override
  Widget build(BuildContext context) {
    final colors = inkColors(AppTheme.of(context), widget.who);
    return ExcludeSemantics(
      child: RepaintBoundary(
        child: SizedBox.square(
          dimension: widget.width,
          child: AppScope.of(context).reduceMotion
              ? AnimatedSwitcher(
                  duration: Motion.poseFade,
                  // The old pose keeps its own width, which may be larger than the place.
                  child: OverflowBox(
                    key: ValueKey(widget.pose),
                    minWidth: widget.width,
                    maxWidth: widget.width,
                    minHeight: widget.width,
                    maxHeight: widget.width,
                    child: CustomPaint(
                      painter: InkPainter(
                        InkBody(widget.who)..settle(widget.pose),
                        colors,
                      ),
                    ),
                  ),
                )
              : CustomPaint(
                  painter: InkPainter(
                    _character.body,
                    colors,
                    onPaint: _onPaint,
                    repaint: _stage._frame,
                  ),
                ),
        ),
      ),
    );
  }
}
