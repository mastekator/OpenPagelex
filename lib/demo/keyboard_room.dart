import 'dart:math';

import 'package:flutter/widgets.dart';

import '../theme/theme.dart';

/// Tells the app of the keyboard of a phone. Flutter inside an element of a page keeps the old size
/// while a text is edited and reports no insets, so the keyboard would cover the field. The same with
/// the [corners] of the phone that the site draws, and with the labels for screen readers: they are
/// always on here, and Flutter takes them for a screen reader.
class KeyboardRoom extends StatefulWidget {
  const KeyboardRoom({
    super.key,
    required this.seenHeight,
    this.corners = EdgeInsets.zero,
    required this.child,
  });

  /// The height of the element with the app: the page makes it lower for the keyboard.
  final double Function() seenHeight;

  /// Where only the background of a screen goes.
  final EdgeInsets corners;
  final Widget child;

  @override
  State<KeyboardRoom> createState() => _KeyboardRoomState();
}

class _KeyboardRoomState extends State<KeyboardRoom>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeMetrics() {
    setState(() {});
    WidgetsBinding.instance.addPostFrameCallback((_) => _showField());
  }

  void _showField() {
    final context = primaryFocus?.context;
    if (context?.findAncestorStateOfType<EditableTextState>() == null) return;
    final field = context!.findRenderObject()! as RenderBox;
    field.showOnScreen(rect: field.paintBounds.inflate(Space.s20));
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final keyboard = max(0.0, media.size.height - widget.seenHeight());
    return MediaQuery(
      data: media.copyWith(
        viewInsets: EdgeInsets.only(bottom: keyboard),
        padding: widget.corners,
        viewPadding: widget.corners,
        // A browser does not tell of a real one. With it words are silent and nothing follows the voice.
        accessibleNavigation: false,
      ),
      child: widget.child,
    );
  }
}
