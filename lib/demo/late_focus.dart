import 'dart:ui';

/// Drops what the browser says about a focus that has already moved on. Flutter passes on the focus of
/// a text field only after the frame, and on a slow computer a quick Tab gets ahead of it: the focus
/// would jump back into the field.
class LateFocus {
  LateFocus(this._handle);

  final SemanticsActionEventCallback _handle;
  int? _focused;

  /// The browser has moved the focus to this node of the semantics tree.
  void onFocus(int? node) => _focused = node;

  /// A key may move the focus in the app, and the browser follows only in the next frame.
  void onKey() => _focused = null;

  void onAction(SemanticsActionEvent event) {
    if (event.type == SemanticsAction.focus && event.nodeId != _focused) return;
    _handle(event);
  }
}
