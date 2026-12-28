import 'package:flutter/widgets.dart';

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
  final Widget child;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;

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
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        onTapDown: enabled ? (_) => _set(true) : null,
        onTapUp: enabled ? (_) => _set(false) : null,
        onTapCancel: enabled ? () => _set(false) : null,
        child: Transform.translate(
          offset: Offset(0, _down && enabled && widget.sinks ? 2 : 0),
          child: widget.child,
        ),
      ),
    );
  }
}
