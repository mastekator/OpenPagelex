import 'package:flutter/cupertino.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openpagelex/widgets/app_button.dart';
import 'package:openpagelex/widgets/pressable.dart';

import 'helpers.dart';

const frame = Duration(milliseconds: 16);

/// How far the label has gone down with the button.
double sunk(WidgetTester t) =>
    t.getTopLeft(find.byType(Text).first).dy -
    t.getTopLeft(find.byType(AppButton).first).dy;

Future<void> frames(WidgetTester t, int count) async {
  for (var i = 0; i < count; i++) {
    await t.pump(frame);
  }
}

void main() {
  var taps = 0;
  setUp(() => taps = 0);

  Widget button({
    String label = 'Go',
    AppButtonKind kind = AppButtonKind.primary,
    bool work = false,
    bool enabled = true,
  }) => Align(
    alignment: Alignment.topCenter,
    child: AppButton(
      label,
      kind: kind,
      work: work,
      onTap: enabled ? () => taps++ : null,
    ),
  );

  /// The content can be changed while a finger is down.
  Future<ValueNotifier<Widget>> show(WidgetTester t, Widget child) async {
    final content = ValueNotifier(child);
    addTearDown(content.dispose);
    await pumpApp(
      t,
      home: ValueListenableBuilder(
        valueListenable: content,
        builder: (_, child, _) => child,
      ),
    );
    return content;
  }

  Offset center(WidgetTester t) => t.getCenter(find.byType(AppButton).first);

  testWidgets('sinks with a spring, acts at once and comes to rest', (t) async {
    await show(t, button());
    final rest = sunk(t);
    final size = t.getSize(find.byType(AppButton));
    final finger = await t.startGesture(center(t));
    await t.pump();
    expect(sunk(t), rest);
    await frames(t, 3);
    expect(sunk(t), inExclusiveRange(rest, rest + 2));
    await frames(t, 60);
    expect(sunk(t), moreOrLessEquals(rest + 2, epsilon: .05));
    expect(t.getSize(find.byType(AppButton)), size);
    // Held and calm: no more frames.
    expect(t.binding.hasScheduledFrame, isFalse);
    expect(taps, 0);

    await finger.up();
    expect(taps, 1);
    await frames(t, 2);
    expect(sunk(t), greaterThan(rest));
    await frames(t, 120);
    expect(sunk(t), rest);
    expect(t.binding.hasScheduledFrame, isFalse);
    expect(taps, 1);
  });

  testWidgets('a quick tap inside a list moves the edge too', (t) async {
    await show(t, ListView(children: [button()]));
    final rest = sunk(t);
    final finger = await t.startGesture(center(t));
    await t.pump();
    await frames(t, 3);
    expect(sunk(t), greaterThan(rest));
    await finger.up();
    expect(taps, 1);
    await t.pumpAndSettle();
    expect(sunk(t), rest);
  });

  testWidgets('a finger that goes away or is canceled lets go', (t) async {
    await show(t, button());
    final rest = sunk(t);
    final finger = await t.startGesture(center(t));
    await frames(t, 20);
    await finger.moveBy(const Offset(17, 0));
    await frames(t, 20);
    expect(sunk(t), greaterThan(rest + 1));
    await finger.moveBy(const Offset(2, 0));
    await frames(t, 120);
    expect(sunk(t), rest);
    await finger.up();

    final other = await t.startGesture(center(t));
    await frames(t, 20);
    await other.cancel();
    await frames(t, 120);
    expect(sunk(t), rest);
    expect(taps, 0);
  });

  testWidgets('scrolling lets go', (t) async {
    await show(t, ListView(children: [button(), const SizedBox(height: 2000)]));
    final rest = sunk(t);
    final finger = await t.startGesture(center(t));
    await frames(t, 3);
    for (var i = 0; i < 5; i++) {
      await finger.moveBy(const Offset(0, -6));
      await t.pump(frame);
    }
    await frames(t, 120);
    expect(sunk(t), rest);
    await finger.up();
    await t.pumpAndSettle();
    expect(taps, 0);
  });

  testWidgets('follows only the first finger', (t) async {
    await show(t, button());
    final rest = sunk(t);
    final first = await t.startGesture(center(t), pointer: 1);
    await frames(t, 20);
    final second = await t.startGesture(
      center(t) + const Offset(40, 0),
      pointer: 2,
    );
    await second.up();
    await frames(t, 60);
    expect(sunk(t), greaterThan(rest + 1));
    await first.up();
    await t.pumpAndSettle();
    expect(sunk(t), rest);
  });

  testWidgets('reduced motion gives a usual press, also halfway', (t) async {
    await show(t, button());
    final rest = sunk(t);
    final finger = await t.startGesture(center(t));
    await frames(t, 4);
    reduceMotion(t, true);
    await frames(t, 2);
    expect(sunk(t), moreOrLessEquals(rest + 2));
    expect(t.binding.hasScheduledFrame, isFalse);
    await finger.up();
    await t.pump();
    expect(sunk(t), rest);
    expect(taps, 1);
  });

  for (final (name, next) in [
    ('white', button(label: 'No', kind: AppButtonKind.secondary)),
    ('disabled', button(enabled: false)),
    ('gone', const SizedBox()),
  ]) {
    testWidgets('a $name button gets nothing from the pressed one', (t) async {
      final content = await show(t, button());
      final rest = sunk(t);
      final finger = await t.startGesture(center(t));
      await frames(t, 4);
      content.value = next;
      await frames(t, 2);
      expect(t.binding.hasScheduledFrame, isFalse);
      await finger.up();
      await t.pump();
      if (next is Align) expect(sunk(t), rest);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('other buttons keep the usual press', (t) async {
    for (final other in [
      button(work: true),
      button(kind: AppButtonKind.secondary),
      button(kind: AppButtonKind.quiet),
    ]) {
      await show(t, other);
      final rest = sunk(t);
      final finger = await t.startGesture(center(t));
      await t.pump(const Duration(milliseconds: 120));
      expect(sunk(t), rest + 2);
      expect(t.binding.hasScheduledFrame, isFalse);
      await finger.up();
      await t.pumpAndSettle();
    }
  });

  testWidgets('the label, the tap area and long texts stay as they are', (
    t,
  ) async {
    final handle = t.ensureSemantics();
    for (final text in [longPhrase, longWord]) {
      await pumpApp(t, textScale: 3, home: button(label: text));
      final node = t.getSemantics(find.byType(Pressable));
      final rest = (node.label, node.rect);
      final finger = await t.startGesture(center(t));
      await frames(t, 20);
      final held = t.getSemantics(find.byType(Pressable));
      expect((held.label, held.rect), rest);
      expect(held.label, text);
      await finger.up();
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
    }
    handle.dispose();
  });
}
