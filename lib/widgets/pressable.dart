import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../theme/theme.dart';

/// Where the line goes when the keyboard is on a button. It takes no room.
class FocusLine {
  /// Inside the tap area, for a button without a shape of its own.
  const FocusLine.inside()
    : _out = EdgeInsets.zero,
      _width = null,
      _radius = const BorderRadius.all(Radius.circular(Radii.work));

  /// Around a button with the corners of [shape].
  FocusLine.around(BorderRadius shape)
    : _out = const EdgeInsets.all(Sizes.focusGap + Sizes.focus),
      // Larger by the way to the shape.
      _radius =
          shape +
          const BorderRadius.all(Radius.circular(Sizes.focusGap + Sizes.focus)),
      _width = null;

  /// Around a switch in the middle of a tap area as high as [Sizes.touch].
  FocusLine.toggle()
    : _out = EdgeInsets.symmetric(
        horizontal: Sizes.focusGap + Sizes.focus,
        vertical:
            Sizes.focusGap +
            Sizes.focus -
            (Sizes.touch - Sizes.toggle.height) / 2,
      ),
      _width = null,
      _radius = const BorderRadius.all(Radius.circular(Sizes.touch));

  /// Inside the tap area, but clear of a text that goes up to its end.
  const FocusLine.pastEnd()
    : _out = const EdgeInsetsDirectional.only(end: Sizes.focusRow),
      _width = null,
      _radius = const BorderRadius.all(Radius.circular(Radii.work));

  /// Around a row in a card, clear of its text. The [width] is of the whole row, if the button is
  /// only its beginning.
  const FocusLine.row({this._width})
    : _out = const EdgeInsets.symmetric(
        horizontal: Sizes.focusRow,
        vertical: -Sizes.focusRowEnds,
      ),
      _radius = const BorderRadius.all(Radius.circular(Radii.work));

  /// The same around a row that has no room of its own over and under its text.
  const FocusLine.tightRow()
    : _out = const EdgeInsets.all(Sizes.focusRow),
      _width = null,
      _radius = const BorderRadius.all(Radius.circular(Radii.work));

  /// The same in a row as wide as its card.
  const FocusLine.wideRow()
    : _width = null,
      _out = const EdgeInsets.symmetric(
        horizontal: -Sizes.focusRow,
        vertical: -Sizes.focusRowEnds,
      ),
      _radius = const BorderRadius.all(Radius.circular(Radii.work));

  /// From the tap area to the outer edge of the line.
  final EdgeInsetsGeometry _out;

  /// Null is the width of the tap area.
  final double? _width;
  final BorderRadius _radius;
}

/// What covers the end of a page over its bottom padding: a button in focus stays clear of it.
class CoveredEnd extends InheritedWidget {
  const CoveredEnd(this.height, {super.key, required super.child});

  final double height;

  @override
  bool updateShouldNotify(CoveredEnd old) => false;
}

/// To be called on every touch of the app. Flutter hides the focus only after a finger, here a mouse
/// does the same until the next key.
void hideFocusFromMouse(PointerDownEvent event) {
  final focus = FocusManager.instance;
  if (event.kind != PointerDeviceKind.mouse &&
          event.kind != PointerDeviceKind.trackpad ||
      focus.highlightStrategy == FocusHighlightStrategy.alwaysTouch) {
    return;
  }
  focus.highlightStrategy = FocusHighlightStrategy.alwaysTouch;
  HardwareKeyboard.instance.addHandler(_showFocusAgain);
}

bool _showFocusAgain(KeyEvent _) {
  FocusManager.instance.highlightStrategy = FocusHighlightStrategy.automatic;
  HardwareKeyboard.instance.removeHandler(_showFocusAgain);
  return false;
}

/// Whether the last thing that the user touched was the keyboard.
bool get isKeyboardUsed =>
    FocusManager.instance.highlightMode == FocusHighlightMode.traditional;

/// Tap area read as one button; the content sinks by 2 pt while a finger holds it.
class Pressable extends StatefulWidget {
  const Pressable({
    super.key,
    required this.onTap,
    this.label,
    this.hint,
    this.selected,
    this.toggled,
    this.checked,
    this.sinks = true,
    this.focusLine = const FocusLine.inside(),
    this.focusNode,
    required this.child,
  });

  /// Null means disabled.
  final VoidCallback? onTap;

  /// Needed only when [child] has no text.
  final String? label;

  /// Read aloud after the label.
  final String? hint;
  final bool? selected;

  /// Not null for a switch.
  final bool? toggled;

  /// Not null for a check box.
  final bool? checked;

  /// False when [child] moves under the finger by itself.
  final bool sinks;
  final FocusLine focusLine;

  /// To put the focus here. Always the same one.
  final FocusNode? focusNode;
  final Widget child;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;
  late final _node = widget.focusNode ?? FocusNode();
  bool _isMarked = false;

  /// Whether the focus was here when the button was taken out of its place.
  bool _isMoving = false;

  @override
  void initState() {
    super.initState();
    _node.addListener(_mark);
    FocusManager.instance.addHighlightModeListener(_onMode);
  }

  @override
  void didUpdateWidget(Pressable old) {
    super.didUpdateWidget(old);
    if (widget.onTap == null) _leave();
  }

  @override
  void deactivate() {
    _isMoving = _node.hasPrimaryFocus;
    _leave();
    super.deactivate();
  }

  /// Comes with a [GlobalKey] when the layout around the button has changed.
  @override
  void activate() {
    super.activate();
    if (_isMoving) _node.requestFocus();
  }

  @override
  void dispose() {
    FocusManager.instance.removeHighlightModeListener(_onMode);
    _node.removeListener(_mark);
    if (widget.focusNode == null) _node.dispose();
    super.dispose();
  }

  /// Otherwise the focus would go to the button that had it before, such as the one that closes the
  /// screen, and the next key would press that.
  void _leave() {
    if (_node.hasPrimaryFocus) _node.unfocus();
  }

  void _onMode(FocusHighlightMode _) => _mark();

  void _mark() {
    final isMarked = _node.hasPrimaryFocus && isKeyboardUsed;
    if (isMarked == _isMarked) return;
    setState(() => _isMarked = isMarked);
    if (isMarked) _comeIntoSight();
  }

  /// Scrolls so that the button is clear of the floating panels. Of one that is higher than the
  /// free room the beginning is seen.
  void _comeIntoSight() {
    final page = Scrollable.maybeOf(context)?.position;
    if (page == null) return;
    final covered = context.getInheritedWidgetOfExactType<CoveredEnd>()?.height;
    final margin =
        MediaQuery.paddingOf(context) +
        EdgeInsets.fromLTRB(0, Space.s20, 0, Space.s20 + (covered ?? 0));
    final box = context.findRenderObject()! as RenderBox;
    final room = max(0.0, page.viewportDimension - margin.vertical);
    box.showOnScreen(
      rect: margin.inflateRect(
        Offset.zero & Size(box.size.width, min(box.size.height, room)),
      ),
    );
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    // A key for a button or a field inside this one.
    if (!node.hasPrimaryFocus || !_keys.contains(event.logicalKey)) {
      return KeyEventResult.ignored;
    }
    // Not when the key is held: it would press what comes next.
    if (event is KeyDownEvent) {
      // Forgets the earlier buttons: if this one is gone when the user comes back, the focus must
      // not go to one of them.
      node
        ..unfocus()
        ..requestFocus();
      widget.onTap!();
    }
    return KeyEventResult.handled;
  }

  static final _keys = {
    LogicalKeyboardKey.enter,
    LogicalKeyboardKey.numpadEnter,
    LogicalKeyboardKey.space,
  };

  void _set(bool down) {
    _down = down;
    // Disabled under the finger: the tap is canceled in the middle of a build.
    if (widget.onTap != null) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null;
    return Semantics(
      container: true,
      button: widget.toggled == null && widget.checked == null,
      toggled: widget.toggled,
      checked: widget.checked,
      enabled: enabled,
      selected: widget.selected,
      label: widget.label,
      hint: widget.hint,
      child: Focus(
        focusNode: _node,
        canRequestFocus: enabled,
        // A phone reads the button as before.
        includeSemantics: kIsWeb,
        onKeyEvent: _onKey,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          onTapDown: enabled ? (_) => _set(true) : null,
          onTapUp: enabled ? (_) => _set(false) : null,
          onTapCancel: enabled ? () => _set(false) : null,
          child: CustomPaint(
            foregroundPainter: _isMarked
                ? _FocusPainter(
                    widget.focusLine,
                    AppTheme.of(context).ink,
                    Directionality.of(context),
                  )
                : null,
            child: Transform.translate(
              offset: Offset(0, _down && enabled && widget.sinks ? 2 : 0),
              child: widget.child,
            ),
          ),
        ),
      ),
    );
  }
}

class _FocusPainter extends CustomPainter {
  _FocusPainter(this.line, this.color, this.direction);

  final FocusLine line;
  final Color color;
  final TextDirection direction;

  @override
  void paint(Canvas canvas, Size size) {
    final FocusLine(:_out, _radius: radius, :_width) = line;
    final rest = (_width ?? size.width) - size.width;
    final out = _out
        .add(EdgeInsetsDirectional.only(end: rest))
        .resolve(direction);
    canvas.drawRRect(
      radius
          .toRRect(out.inflateRect(Offset.zero & size))
          .deflate(Sizes.focus / 2),
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = Sizes.focus,
    );
  }

  @override
  bool shouldRepaint(_FocusPainter old) =>
      line != old.line || color != old.color || direction != old.direction;
}
