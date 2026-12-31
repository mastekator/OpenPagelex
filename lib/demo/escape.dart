import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Esc closes the panel or the question that is open in the app. Without one it calls [onLeave]:
/// the site takes the keyboard back.
class EscapeToSite extends StatelessWidget {
  const EscapeToSite({super.key, required this.onLeave, required this.child});

  final VoidCallback onLeave;
  final Widget child;

  void _onEscape() {
    // Around the app there is no navigator to ask.
    final focused = primaryFocus?.context;
    final navigator = focused == null
        ? null
        : Navigator.maybeOf(focused, rootNavigator: true);
    Route<void>? top;
    navigator?.popUntil((route) {
      top = route;
      return true;
    });
    top is PopupRoute ? navigator!.maybePop() : onLeave();
  }

  /// A panel closes by the shortcuts of Flutter before the key gets here, a question does not.
  @override
  Widget build(BuildContext context) => CallbackShortcuts(
    bindings: {const SingleActivator(LogicalKeyboardKey.escape): _onEscape},
    child: child,
  );
}
