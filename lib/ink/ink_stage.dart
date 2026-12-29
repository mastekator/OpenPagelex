import 'dart:async';
import 'dart:math';

import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../app_scope.dart';
import '../theme/theme.dart';
import 'ink_body.dart';
import 'ink_painter.dart';
import 'ink_scene.dart';
import 'ink_sway.dart';
import 'ink_tilt.dart';

/// Owns the three characters and their only clock. Sits above the screens, so
/// a character keeps its shape and speed when the screen changes.
///
/// While something moves, the clock runs at the full frame rate; at rest a timer
/// redraws about 30 times a second. When no blot was drawn since the last step
/// (scrolled away, hidden tab, covered screen, background), the clock stops, and
/// the next drawing starts it again. The tilt of the phone is read only while this clock runs or a
/// bar of a lesson is seen, see [bars].
class InkStage extends StatefulWidget {
  const InkStage({super.key, required this.child});

  final Widget child;

  static InkStageState of(BuildContext context) =>
      context.findAncestorStateOfType<InkStageState>()!;

  @override
  State<InkStage> createState() => InkStageState();
}

class InkStageState extends State<InkStage> with TickerProviderStateMixin {
  final _characters = {for (final who in Ink.values) who: _Character(who)};
  final _frame = _Frame();
  late final Ticker _ticker = createTicker(_tick);
  Timer? _rest;
  late final _sensor = TiltSensor(onRead: _onRead, onLetGo: _onLetGo);

  /// The bars of the lessons feel the same tilt, but have their own clock: they need no frames at
  /// rest.
  late final bars = SwayClock(this, _sensor, () => _isRunning);
  late final AppLifecycleListener _lifecycle;
  final _obstacles = <_RenderObstacle>{};
  Duration _last = Duration.zero;
  double _debt = 0;
  bool _still = false;

  /// A movement began in the last drawing. That frame may be slow, and its time is not a part of the
  /// movement.
  bool _hasBegun = false;
  bool _isLaunched = false;

  /// True only for the first caller: the first thing that the app shows decides whether the blots
  /// gather from drops.
  bool takeLaunch() {
    final isFirst = !_isLaunched;
    _isLaunched = true;
    return isFirst;
  }

  /// The tilt to the right, for ink with its own clock. To be asked with every drawing: the sensor
  /// goes off soon after the last one. The readings or another clock move the tilt.
  double tiltForDrawing(Object user) {
    _sensor
      ..need(user)
      ..free(user);
    return _sensor.tilt.x;
  }

  /// How much of the text in the way of the main blot is seen, 0..1.
  double get _text => _still ? 1 : _characters[Ink.blot]!.text;

  InkBody body(Ink who) => _characters[who]!.body;

  /// Plays a movement. With reduced motion there is none.
  void play(Ink who, void Function(InkBody body) scene) {
    if (_still) return;
    body(who).play(scene);
    _wake();
  }

  /// See [InkBody.gulp].
  void gulp(Ink who, double angle, double r) {
    if (_still) return;
    body(who).gulp(angle, r);
    _wake();
  }

  void _poke(InkBody body, double angle) {
    if (_still) return;
    body.poke(angle);
    AppScope.of(context).haptics.poke();
    _wake();
  }

  @override
  void initState() {
    super.initState();
    // The blots are drawn once more after the return, and that starts the clock.
    _lifecycle = AppLifecycleListener(onHide: _onHide, onShow: _frame.next);
  }

  /// A running Ticker would wait for a frame, which never comes in the background.
  void _onHide() {
    _stop();
    _sensor.letGo();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    bars.isStill = _still = AppScope.of(context).reduceMotion;
    if (!_still) return;
    _stop();
    _sensor.letGo();
    for (final c in _characters.values) {
      if (c.lead case final place?) c.body.settle(place.pose);
      c.lead = null;
    }
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _sensor.letGo();
    bars.dispose();
    _rest?.cancel();
    _ticker.dispose();
    _frame.dispose();
    super.dispose();
  }

  void _wake() {
    if (_still || _ticker.isActive) return;
    // A frame asked for before the app was hidden may still come after that.
    if (!SchedulerBinding.instance.framesEnabled) return;
    _rest?.cancel();
    _rest = null;
    _last = Duration.zero;
    unawaited(_ticker.start());
    _sensor.need(this);
  }

  void _stop() {
    _ticker.stop();
    _rest?.cancel();
    _rest = null;
    _sensor.free(this);
  }

  bool get _isRunning => _ticker.isActive || _rest != null;

  /// The tilt goes on by the time of one clock. At rest that is the time of the readings.
  void _onRead(Duration passed) {
    if (!_isRunning && !bars.isRunning) _sensor.tilt.advance(passed);
    bars.feel();
  }

  void _onLetGo() {
    bars.letGo();
    for (final c in _characters.values) {
      c.body.lean = inkUpright;
    }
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
    for (final c in _characters.values) {
      // Nothing is in the way, and the clock may stop.
      if (!shown.contains(c)) c.showText();
    }
    if (shown.isEmpty) {
      _frame.next();
      return _stop();
    }
    // After a long pause the movement goes on instead of jumping ahead.
    _debt += _hasBegun ? 0 : min(.05, passed.inMicroseconds / 1e6);
    _hasBegun = false;
    final steps = _debt ~/ inkStep;
    _debt -= steps * inkStep;
    for (final c in shown) {
      c.follow(c.places.lastWhere((p) => p.drawn));
    }
    for (var i = 0; i < steps; i++) {
      _sensor.tilt.step();
      for (final c in shown) {
        final share = c.lead!.tiltShare;
        c.body
          ..pullX = _sensor.tilt.x * share
          ..pullY = _sensor.tilt.y * share
          ..room = c.lead!.room
          ..step();
      }
    }
    for (final c in shown) {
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
  InkLean lean = inkUpright;
  InkRoom room = (left: 0, top: 0, right: 0, bottom: 0);

  /// See [Blot.tiltShare].
  double tiltShare = 1;

  /// The screen it is on, and the height of what covers the top of it.
  Object? page;
  double covered = 0;

  /// Some of it was seen under the top bar.
  bool get isInView => center.dy + width / 2 > covered;

  /// Not played yet, and since when.
  InkScene? _scene;
  Duration _sceneTime = Duration.zero;

  set scene(InkScene? scene) {
    _scene = scene;
    _sceneTime = _now;
  }

  /// The scene to start now. One that nobody could see in time is dropped.
  InkScene? takeScene(Ink who) {
    final scene = _scene;
    _scene = null;
    final isNew = scene?.playedBy.add(who) ?? false;
    return isNew && !_isOld(_sceneTime) ? scene : null;
  }

  /// How it looks while it is held, and until the first drawing after that.
  _Look? _look;

  void hold(InkPose pose) => _look = width == 0
      ? null
      : (pose: pose, width: width, center: center, lean: lean);

  void release() => _sceneTime = _now;

  _Look? takeLook() {
    final look = _look;
    _look = null;
    return look;
  }
}

/// How a blot was drawn on its page.
typedef _Look = ({InkPose pose, double width, Offset center, InkLean lean});

/// Time of the current frame, or of the last one between frames.
Duration get _now => SchedulerBinding.instance.currentSystemFrameTimeStamp;

/// A blot not drawn for so long is met in its final look. One slow frame is shorter.
bool _isOld(Duration time) => _now - time > Motion.unseen;

class _Character {
  _Character(this.who) : body = InkBody(who);

  final Ink who;
  final InkBody body;

  /// See [Blot.isHeld].
  final held = <_Place>{};

  /// A scene that has not started yet hides the text already.
  double get text =>
      [...places, ...held].any((p) => p._scene?.hidesText ?? false)
      ? 0
      : body.text;

  void showText() {
    for (final p in places) {
      if (p._scene?.hidesText ?? false) p.takeScene(who);
    }
    body.showText();
  }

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
      // The one that asks does not fly in from behind the top bar over its buttons.
      final isSeen =
          from != null &&
          !_isOld(from.time) &&
          (from == place || who != Ink.pink || from.isInView);
      final isSamePage = from != null && from.page == place.page;
      final scene = place.takeScene(who), look = place.takeLook();
      _isTakingOff = false;
      void fly() {
        final way = (from!.center - center) * (120 / width);
        body
          ..x += way.dx
          ..y += way.dy;
      }

      if (look != null) {
        body.lean = look.lean;
        body.settle(scene == null ? place.pose : look.pose);
        if (scene != null) body.stand(look, width, center);
      } else if (!isSeen || from != place && !isSamePage && scene != null) {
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
        if (scene.source case final source?) {
          body.source = (source - center) * (120 / width);
        }
        body.play(scene.play);
        isMoving = true;
      }
    }
    place
      ..center = center
      ..width = width
      ..time = _now
      ..lean = body.lean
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
    this.isHeld = false,
    this.tiltShare = 1,
  });

  final Ink who;
  final InkPose pose;
  final double width;

  /// Starts with the first drawing and ends in [pose].
  final InkScene? scene;

  /// Stands as it was last drawn here, with that pose, width and place, whatever the character does
  /// on another screen. After that [scene] starts from this look; without a scene the new look is
  /// there at once.
  final bool isHeld;

  /// How much of the movement a tilt of the phone gives it here.
  final double tiltShare;

  @override
  State<Blot> createState() => _BlotState();
}

class _BlotState extends State<Blot> {
  late final _stage = InkStage.of(context);
  late final _place = _Place(widget.pose)..scene = widget.scene;
  late _Character _character;
  ModalRoute<Object?>? _route;
  Size _screen = Size.zero;

  @override
  void initState() {
    super.initState();
    _enter();
  }

  void _enter() {
    _character = _stage._characters[widget.who]!;
    widget.isHeld ? _character.held.add(_place) : _character.places.add(_place);
  }

  void _leave() {
    _character.places.remove(_place);
    _character.held.remove(_place);
  }

  @override
  void didUpdateWidget(Blot old) {
    super.didUpdateWidget(old);
    if (widget.who != old.who || widget.isHeld != old.isHeld) {
      _leave();
      _enter();
    }
    if (widget.scene != old.scene) {
      _place.scene = widget.scene;
      // A resting blot would be drawn, and so would start, later than the rest of the screen.
      if (widget.scene != null) _stage._frame.next();
      if (widget.scene?.keepsLook ?? false) _place.hold(old.pose);
    }
    if (widget.isHeld != old.isHeld) {
      if (widget.isHeld) {
        _place.hold(old.pose);
        if (_character.lead == _place) {
          _character.body
            ..cancel()
            ..pose = old.pose;
        }
      } else {
        _place.release();
      }
      _stage._wake();
    }
    if (widget.pose == _place.pose) return;
    _place.pose = widget.pose;
    if (_character.lead == _place && !widget.isHeld) {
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

  RenderObject? get _page => _pageOf(_route);

  Offset get _center => centerOnPage(context, _route);

  /// Not only after a layout: the page scrolls, and the parts of a question come to their places.
  InkRoom _roomAt(Offset center, double width) {
    final isJoyful = widget.pose.joyful;
    // The drops hover on the sides and above.
    final side = width * (isJoyful ? .76 : .48);
    final page = _page;
    return inkRoom(
      Rect.fromLTRB(
        center.dx - side,
        center.dy - side,
        center.dx + side,
        center.dy + width / 2,
      ),
      _screen,
      [
        for (final o in _stage._obstacles)
          if (o.page == _route && o.isInWay)
            MatrixUtils.transformRect(
              o.getTransformTo(page),
              Offset.zero & o.size,
            ),
      ],
      full:
          _character.body.tilt.way +
          (2 * Tilt.sag + (isJoyful ? Tilt.drops : 0)) * width / 120,
    );
  }

  void _onPaint(double width) {
    final center = _center;
    _place.room = _roomAt(center, width);
    final isMoving = _character.onPaint(_place, width, center);
    if (isMoving) _stage._hasBegun = true;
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
    _place
      ..page = _route = ModalRoute.of(context)
      ..covered = MediaQuery.paddingOf(context).top
      ..tiltShare = widget.tiltShare;
    _screen = MediaQuery.sizeOf(context);
    if (isStill) {
      _place
        ..takeScene(widget.who)
        ..takeLook();
    }
    // Its own body: the character is busy on another screen.
    final held = widget.isHeld
        ? (InkBody(widget.who)
            ..lean = _place._look?.lean ?? inkUpright
            ..settle(_place._look?.pose ?? widget.pose))
        : null;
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
                        width: widget.width,
                      ),
                    ),
                  ),
                )
              // Takes no part in gestures, so scrolling and buttons work as without it.
              : Listener(
                  onPointerDown: _onTouch,
                  child: CustomPaint(
                    painter: held == null
                        ? InkPainter(
                            _character.body,
                            colors,
                            width: widget.width,
                            onPaint: _onPaint,
                            repaint: _stage._frame,
                          )
                        : InkPainter(
                            held,
                            colors,
                            width: widget.width,
                            onPaint: (width) {
                              if (_place._look case final look?) {
                                held.stand(look, width, _center);
                              }
                            },
                          ),
                  ),
                ),
        ),
      ),
    );
  }
}

/// Places are measured on it and not on the phone screen: a page moves while it opens.
RenderObject? _pageOf(ModalRoute<Object?>? route) =>
    route?.subtreeContext?.findRenderObject();

/// Where the middle of a widget on the page of [route] is, see [InkScene.source].
Offset centerOnPage(BuildContext context, ModalRoute<Object?>? route) {
  final box = context.findRenderObject()! as RenderBox;
  return box.localToGlobal(
    box.size.center(Offset.zero),
    ancestor: _pageOf(route),
  );
}

extension on InkBody {
  /// Drawn in a place of [width] at [center], it is seen as [look].
  void stand(_Look look, double width, Offset center) {
    final way = (look.center - center) * (120 / width);
    scale = look.width / width;
    x = way.dx;
    y = way.dy;
    for (final d in drops) {
      final (homeX, homeY, homeR) = d.home!;
      d
        ..x = homeX * scale
        ..y = homeY * scale
        ..r = homeR * scale;
    }
  }
}

/// A text or a button that the blots of its screen do not flow into when the phone is tilted.
class BlotObstacle extends SingleChildRenderObjectWidget {
  const BlotObstacle({super.key, required Widget super.child});

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderObstacle(InkStage.of(context))..page = ModalRoute.of(context);

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) =>
      (renderObject as _RenderObstacle).page = ModalRoute.of(context);
}

class _RenderObstacle extends RenderProxyBox {
  _RenderObstacle(this._stage);

  final InkStageState _stage;

  /// The screen it is on: the tabs that are not seen have their own.
  Object? page;
  bool isInWay = true;

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _stage._obstacles.add(this);
  }

  @override
  void detach() {
    _stage._obstacles.remove(this);
    super.detach();
  }
}

/// A text that the main blot may cover in a scene. It keeps its place and is read aloud at once, but
/// is seen only when the blot has left. Touches go through it. A tilt does not take a blot into it,
/// unless it [isInside] the blot.
class BlotText extends SingleChildRenderObjectWidget {
  const BlotText({
    super.key,
    this.isInside = false,
    required Widget super.child,
  });

  final bool isInside;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderBlotText(InkStage.of(context))
        ..page = ModalRoute.of(context)
        ..isInWay = !isInside;

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) =>
      (renderObject as _RenderBlotText)
        ..page = ModalRoute.of(context)
        ..isInWay = !isInside
        ..markNeedsPaint();
}

/// Looks at the blot while painting and not while building: a scene starts with a drawing.
class _RenderBlotText extends _RenderObstacle {
  _RenderBlotText(super.stage);

  double _shown = 1;

  @override
  bool get isRepaintBoundary => true;

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _stage._frame.addListener(_onFrame);
  }

  @override
  void detach() {
    _stage._frame.removeListener(_onFrame);
    super.detach();
  }

  void _onFrame() {
    if (_stage._text != _shown) markNeedsPaint();
  }

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) => false;

  @override
  void paint(PaintingContext context, Offset offset) {
    _shown = _stage._text;
    if (_shown == 1) return super.paint(context, offset);
    final k = Motion.ease.transform(_shown);
    if (k == 0) return;
    final scale = Motion.numberFrom + (1 - Motion.numberFrom) * k;
    final center = size.center(Offset.zero);
    context.pushOpacity(
      offset,
      (k * 255).round(),
      (context, offset) => context.pushTransform(
        true,
        offset,
        Matrix4.translationValues(center.dx, center.dy, 0)
          ..scaleByDouble(scale, scale, 1, 1)
          ..translateByDouble(-center.dx, -center.dy, 0, 1),
        super.paint,
      ),
    );
  }
}
