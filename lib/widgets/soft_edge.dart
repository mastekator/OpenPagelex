import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

import '../app_scope.dart';
import '../ink/ink_motion.dart';
import '../ink/ink_skin.dart';
import '../ink/ink_spill.dart';

/// Follows the finger on a big button: its edge gives way and comes to rest by itself. Only listens:
/// the tap itself belongs to a `Pressable`. What it builds is drawn anew when it notifies.
class SoftEdge extends StatefulWidget {
  const SoftEdge({
    super.key,
    required this.shape,
    this.isEnabled = true,
    this.isColored = false,
    this.isFirm = false,
    required this.builder,
  });

  final SkinShape shape;

  /// When false, a new touch is left out; the edge that is still moving comes to rest.
  final bool isEnabled;

  /// When it becomes true, the new color spreads from the last touch or from the middle.
  final bool isColored;

  /// The edge stays as it is, only the color moves.
  final bool isFirm;
  final Widget Function(BuildContext context, SoftEdgeState edge) builder;

  /// Whether edges move here at all: not with reduced motion and not in a [FirmEdges].
  static bool isAllowed(BuildContext context) =>
      !AppScope.of(context).reduceMotion &&
      context.dependOnInheritedWidgetOfExactType<FirmEdges>() == null;

  @override
  State<SoftEdge> createState() => SoftEdgeState();
}

/// Big buttons inside answer a touch by sinking only: a question in a window is a serious moment.
class FirmEdges extends InheritedWidget {
  const FirmEdges({super.key, required super.child});

  @override
  bool updateShouldNotify(FirmEdges old) => false;
}

class SoftEdgeState extends State<SoftEdge>
    with SingleTickerProviderStateMixin {
  late final _clock = InkClock(this, _advance);
  bool _isAllowed = false;

  /// Null at rest.
  InkSkin? _skin;

  /// Null when no color is spreading.
  InkSpill? _spill;

  /// The finger that holds the button and where it came down.
  PointerDownEvent? _finger;

  /// Where the finger was that has just been lifted: the tap comes right after it. A screen reader
  /// taps without a place.
  Offset? _touch;

  Listenable get repaint => _clock;
  bool get isMoving => _skin != null || _spill != null;
  double get depth => _skin?.depth ?? 0;

  /// Ready to draw. Null at rest.
  InkSkin? skinFor(Size size) => _skin?..fit(size);
  InkSpill? spillFor(Size size) => _spill?..fit(size);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _isAllowed = SoftEdge.isAllowed(context);
    if (!_isAllowed) _calm();
  }

  @override
  void didUpdateWidget(SoftEdge oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.shape != oldWidget.shape) {
      _finger = null;
      _skin = null;
    }
    if (!widget.isEnabled) _release();
    if (!widget.isColored) {
      _spill = null;
    } else if (!oldWidget.isColored && _isAllowed) {
      _spill = InkSpill(_touch);
      _clock.start();
    }
    _touch = null;
  }

  @override
  void dispose() {
    // The finger may still be down, and its events go on coming here.
    _calm();
    _clock.dispose();
    super.dispose();
  }

  void _calm() {
    _clock.stop();
    _finger = null;
    _skin = null;
    _spill = null;
  }

  bool _advance(Duration passed) {
    final skin = _skin?..advance(passed);
    final spill = _spill?..advance(passed);
    final isSoft = skin?.busy ?? false, isSpreading = spill?.busy ?? false;
    if (!isSoft && _finger == null) _skin = null;
    if (!isSpreading) _spill = null;
    return isSoft || isSpreading;
  }

  void _release() {
    if (_finger == null) return;
    _finger = null;
    _skin?.release();
    _clock.start();
  }

  void _onDown(PointerDownEvent event) {
    if (!_isAllowed || !widget.isEnabled || _finger != null) return;
    _finger = event;
    _touch = null;
    if (widget.isFirm) return;
    (_skin ??= InkSkin(context.size!, widget.shape)).press(event.localPosition);
    _clock.start();
  }

  /// Lets go exactly when the tap is canceled: the finger went away or scrolls.
  void _onMove(PointerMoveEvent event) {
    if (event.pointer != _finger?.pointer) return;
    final scrolls = Scrollable.maybeOf(context)?.position.isScrollingNotifier;
    if ((event.position - _finger!.position).distance > kTouchSlop ||
        (scrolls?.value ?? false)) {
      _release();
    }
  }

  void _onUp(PointerUpEvent event) {
    if (event.pointer != _finger?.pointer) return;
    _touch = _finger!.localPosition;
    _release();
  }

  void _onCancel(PointerCancelEvent event) {
    if (event.pointer == _finger?.pointer) _release();
  }

  @override
  Widget build(BuildContext context) => Listener(
    behavior: HitTestBehavior.opaque,
    onPointerDown: _onDown,
    onPointerMove: _onMove,
    onPointerUp: _onUp,
    onPointerCancel: _onCancel,
    child: widget.builder(context, this),
  );
}

/// A flat plate with a border on a [SoftEdge]. At rest it is exactly [decoration].
class SoftPlate extends StatelessWidget {
  const SoftPlate(
    this.edge, {
    super.key,
    required this.decoration,
    this.under,
    this.sinksChild = true,
    required this.child,
  });

  final SoftEdgeState edge;
  final BoxDecoration decoration;

  /// The face while the color of [decoration] is spreading over it.
  final Color? under;

  /// False when [child] has to stay in its place while the edge comes to rest.
  final bool sinksChild;
  final Widget child;

  static SkinShape shapeOf(BoxDecoration decoration) => (
    radius: decoration.borderRadius! as BorderRadius,
    border: decoration.padding as EdgeInsets,
    lip: 0,
  );

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: ListenableBuilder(
      listenable: edge.repaint,
      child: child,
      builder: (context, child) => CustomPaint(
        painter: _PlatePainter(edge, decoration, under),
        child: Transform.translate(
          offset: Offset(0, sinksChild ? 2 * edge.depth : 0),
          child: child,
        ),
      ),
    ),
  );
}

class _PlatePainter extends CustomPainter {
  _PlatePainter(this.edge, this.decoration, this.under)
    : isMoving = edge.isMoving;

  final SoftEdgeState edge;
  final BoxDecoration decoration;
  final Color? under;
  final bool isMoving;

  @override
  void paint(Canvas canvas, Size size) {
    final skin = edge.skinFor(size), spill = edge.spillFor(size);
    final flat = spill == null ? decoration : decoration.copyWith(color: under);
    final shape = SoftPlate.shapeOf(decoration);
    if (skin == null) {
      flat.createBoxPainter().paint(
        canvas,
        Offset.zero,
        ImageConfiguration(size: size),
      );
    } else {
      canvas.translate(0, 2 * skin.depth);
      if (decoration.border case final Border border?) {
        canvas.drawPath(skin.body, Paint()..color = border.top.color);
      }
      if (flat.color case final color?) {
        canvas.drawPath(skin.face, Paint()..color = color);
      }
    }
    if (spill == null) return;
    if (skin == null) {
      canvas.clipRRect(InkSkin.inside(size, shape.radius, shape.border));
    } else {
      canvas.clipPath(skin.face);
    }
    canvas.drawPath(spill.path, Paint()..color = decoration.color!);
  }

  @override
  bool shouldRepaint(_PlatePainter old) =>
      isMoving ||
      old.isMoving ||
      decoration != old.decoration ||
      under != old.under;
}
