import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:openpagelex/demo/late_focus.dart';

void main() {
  const field = 1, button = 2;
  late List<(int, SemanticsAction)> handled;
  late LateFocus focus;

  void send(int node, [SemanticsAction action = SemanticsAction.focus]) => focus
      .onAction(SemanticsActionEvent(type: action, viewId: 0, nodeId: node));

  setUp(() {
    handled = [];
    focus = LateFocus((event) => handled.add((event.nodeId, event.type)));
  });

  test('a focus that is still there gets to the app', () {
    // The key comes first when the browser itself moves the focus by Tab.
    focus
      ..onKey()
      ..onFocus(field);
    send(field);
    expect(handled, [(field, SemanticsAction.focus)]);
  });

  test('a field does not take the focus back after a quick Tab', () {
    focus
      ..onFocus(field)
      ..onKey();
    send(field);
    focus.onFocus(button);
    send(field);
    expect(handled, isEmpty);
  });

  test('other actions always get to the app', () {
    focus.onKey();
    send(button, SemanticsAction.tap);
    expect(handled, [(button, SemanticsAction.tap)]);
  });
}
