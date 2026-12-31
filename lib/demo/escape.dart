import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Esc closes the panel or the question that is open in the app. Without one it calls [onLeave]:
/// the site takes the keyboard back.
class EscapeToSite extends StatefulWidget {
  const EscapeToSite({super.key, required this.onLeave, required this.child});

  final VoidCallback onLeave;
  final Widget child;

  @override
  State<EscapeToSite> createState() => _EscapeToSiteState();
}

class _EscapeToSiteState extends State<EscapeToSite> {
  static const _escape = SingleActivator(LogicalKeyboardKey.escape);

  /// Before the widgets: a text field of Flutter takes Esc and does nothing with it.
  @override
  void initState() {
    super.initState();
    FocusManager.instance.addEarlyKeyEventHandler(_onKey);
  }

  @override
  void dispose() {
    FocusManager.instance.removeEarlyKeyEventHandler(_onKey);
    super.dispose();
  }

  KeyEventResult _onKey(KeyEvent event) {
    if (!_escape.accepts(event, HardwareKeyboard.instance)) {
      return KeyEventResult.ignored;
    }
    // Around the app there is no navigator to ask.
    final focused = primaryFocus?.context;
    final field = focused?.findAncestorStateOfType<EditableTextState>();
    // Esc first cancels the letters that an input method is still putting together.
    if (field?.textEditingValue.isComposingRangeValid ?? false) {
      return KeyEventResult.ignored;
    }
    final navigator = focused == null
        ? null
        : Navigator.maybeOf(focused, rootNavigator: true);
    Route<void>? top;
    navigator?.popUntil((route) {
      top = route;
      return true;
    });
    top is PopupRoute ? navigator!.maybePop() : widget.onLeave();
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
