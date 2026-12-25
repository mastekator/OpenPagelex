import 'dart:async';
import 'dart:math';

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../app_scope.dart';
import '../theme/theme.dart';
import 'ink_body.dart';
import 'ink_painter.dart';
import 'ink_scene.dart';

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
    body(who).play(scene);
    _wake();
  }

  void _poke(InkBody body, double angle) {
    if (_still) return;
    body.poke(angle);
    _wake();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still = AppScope.of(context).reduceMotion;
    if (!_still) return;
    _stop();
    for (final c in _characters.values) {
      if (c.lead case final place?) c.body.settle(place.pose);
      c.lead = null;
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

  /// The last drawing: the center on the page, the width and the time of the frame.
  Offset center = Offset.zero;
  double width = 0;
  Duration time = Duration.zero;
  bool drawn = false;

  /// The screen it is on.
  Object? page;

  /// Not played yet, and since when.
  InkScene? _scene;
  Duration _sceneTime = Duration.zero;

  set scene(InkScene? scene) {
    _scene = scene;
    _sceneTime = _now;
  }

  /// The scene to start now. One that nobody could see in time is dropped.
  InkScene? takeScene() {
    final scene = _isOld(_sceneTime) ? null : _scene;
    _scene = null;
    return scene;
  }
}

/// Time of the current frame, or of the last one between frames.
Duration get _now => SchedulerBinding.instance.currentSystemFrameTimeStamp;

/// A blot not drawn for so long is met in its final look. One slow frame is shorter.
bool _isOld(Duration time) => _now - time > Motion.unseen;

class _Character {
  _Character(Ink who) : body = InkBody(who);

  final InkBody body;

  /// In the order they appeared; the last visible one sets the pose.
  final places = <_Place>[];

  /// The place it was in last, maybe already gone. Null when it was not shown yet: then it starts
  /// in the pose of its first place, without a movement.
  _Place? lead;

  /// Flew off to a new place in the last drawing. The page may scroll to this place only after it
  /// has been laid out, so the start is corrected once more.
  bool _isTakingOff = false;

  void follow(_Place place) {
    if (lead == place) return;
    lead = place;
    _isTakingOff = false;
    body
      ..cancel()
      ..x = 0
      ..y = 0
      ..vx = 0
      ..vy = 0
      ..pose = place.pose;
  }

  /// Returns true when a movement has started.
  bool onPaint(_Place place, double width, Offset center) {
    var isMoving = false;
    if (lead == place || place == places.last) {
      final from = lead, isTakingOff = _isTakingOff;
      final isSeen = from != null && !_isOld(from.time);
      final isSamePage = from != null && from.page == place.page;
      final scene = place.takeScene();
      _isTakingOff = false;
      void fly() {
        final way = (from!.center - center) * (120 / width);
        body
          ..x += way.dx
          ..y += way.dy;
      }

      if (!isSeen || from != place && !isSamePage && scene != null) {
        body.settle(place.pose);
        if (from != place && (scene?.fromBelow ?? false)) body.sink();
      } else if (from == place) {
        if (from.width != width) body.resize(from.width / width);
        if (isTakingOff) fly();
      } else if (isSamePage) {
        body
          ..cancel()
          ..resize(from.width / width)
          ..pose = place.pose;
        fly();
        _isTakingOff = isMoving = true;
      } else {
        follow(place);
      }
      lead = place;
      if (scene != null) {
        body.play(scene.play);
        isMoving = true;
      }
    }
    place
      ..center = center
      ..width = width
      ..time = _now
      ..drawn = true;
    return isMoving;
  }
}

/// A character in a square place of the given final [width]. Neighbours must
/// leave some room: hops and drops go beyond the square.
class Blot extends StatefulWidget {
  const Blot(
    this.who, {
    super.key,
    required this.pose,
    required this.width,
    this.scene,
  });

  final Ink who;
  final InkPose pose;
  final double width;

  /// Starts with the first drawing and ends in [pose].
  final InkScene? scene;

  @override
  State<Blot> createState() => _BlotState();
}

class _BlotState extends State<Blot> {
  late final _stage = InkStage.of(context);
  late final _place = _Place(widget.pose)..scene = widget.scene;
  late _Character _character;
  ModalRoute<Object?>? _route;

  @override
  void initState() {
    super.initState();
    _enter();
  }

  void _enter() {
    _character = _stage._characters[widget.who]!;
    _character.places.add(_place);
  }

  void _leave() => _character.places.remove(_place);

  @override
  void didUpdateWidget(Blot old) {
    super.didUpdateWidget(old);
    if (widget.who != old.who) {
      _leave();
      _enter();
    }
    if (widget.scene != old.scene) _place.scene = widget.scene;
    if (widget.pose == _place.pose) return;
    _place.pose = widget.pose;
    if (_character.lead == _place) {
      _character.body
        ..cancel()
        ..pose = widget.pose;
    }
    _stage._wake();
  }

  // Not in dispose: the new place is drawn before that.
  @override
  void deactivate() {
    _leave();
    super.deactivate();
  }

  @override
  void activate() {
    super.activate();
    _enter();
  }

  void _onPaint(double width) {
    final box = context.findRenderObject()! as RenderBox;
    // On the page and not on the phone screen: a page moves while it opens.
    final page = _route?.subtreeContext?.findRenderObject();
    final center = box.localToGlobal(
      box.size.center(Offset.zero),
      ancestor: page,
    );
    final isMoving = _character.onPaint(_place, width, center);
    if (isMoving || _stage._rest == null) _stage._wake();
  }

  void _onTouch(PointerDownEvent event) {
    final way = event.localPosition - context.size!.center(Offset.zero);
    _stage._poke(_character.body, atan2(way.dx, -way.dy));
  }

  @override
  Widget build(BuildContext context) {
    final colors = inkColors(AppTheme.of(context), widget.who);
    final isStill = AppScope.of(context).reduceMotion;
    _place.page = _route = ModalRoute.of(context);
    if (isStill) _place.scene = null;
    return ExcludeSemantics(
      child: RepaintBoundary(
        child: SizedBox.square(
          dimension: widget.width,
          child: isStill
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
              // Takes no part in gestures, so scrolling and buttons work as without it.
              : Listener(
                  onPointerDown: _onTouch,
                  child: CustomPaint(
                    painter: InkPainter(
                      _character.body,
                      colors,
                      onPaint: _onPaint,
                      repaint: _stage._frame,
                    ),
                  ),
                ),
        ),
      ),
    );
  }
}
