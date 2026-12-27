import 'package:flutter/cupertino.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openpagelex/theme/theme.dart';
import 'package:openpagelex/widgets/app_button.dart';
import 'package:openpagelex/widgets/dialogs.dart';
import 'package:openpagelex/widgets/pressable.dart';
import 'package:openpagelex/widgets/soft_edge.dart';

import 'helpers.dart';

const frame = Duration(milliseconds: 16);

final _button = find.byType(AppButton).first;

/// How far the label has gone down with the button.
double sunk(WidgetTester t) =>
    t.getTopLeft(find.descendant(of: _button, matching: find.byType(Text))).dy -
    t.getTopLeft(_button).dy;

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

  for (final (name, content) in [
    ('of a study screen', button()),
    ('of a work screen', button(work: true)),
    ('that is second', button(kind: AppButtonKind.secondary)),
    (
      'that is second at work',
      button(kind: AppButtonKind.secondary, work: true),
    ),
  ]) {
    testWidgets(
      'a button $name sinks with a spring, acts at once and comes to rest',
      (t) async {
        await show(t, content);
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
      },
    );
  }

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

  /// Sinks at once and asks for no frames.
  Future<void> expectUsual(WidgetTester t) async {
    final rest = sunk(t);
    final finger = await t.startGesture(center(t));
    await t.pump(const Duration(milliseconds: 120));
    expect(sunk(t), rest + 2);
    expect(t.binding.hasScheduledFrame, isFalse);
    await finger.up();
    await t.pumpAndSettle();
  }

  testWidgets('buttons without a plate keep the usual press', (t) async {
    for (final kind in [AppButtonKind.quiet, AppButtonKind.danger]) {
      await show(t, button(kind: kind));
      await expectUsual(t);
    }
  });

  testWidgets('so does every button of a question in a window', (t) async {
    for (final kind in AppButtonKind.values) {
      await show(t, const SizedBox());
      showAppAlert<void>(
        t.element(find.byType(SizedBox).last),
        title: 'Really?',
        buttons: (_) => [button(kind: kind, work: true)],
      ).ignore();
      await t.pumpAndSettle();
      await expectUsual(t);
      expect(taps, 1);
      taps = 0;
      await t.pumpWidget(const SizedBox());
    }
  });

  testWidgets('a button that starts to wait comes to rest by itself and takes '
      'no new touch', (t) async {
    late StateSetter update;
    var isWaiting = false;
    const plate = BoxDecoration(
      color: Color(0xFF000000),
      borderRadius: Radii.blobbyCard,
    );
    await show(
      t,
      Center(
        child: StatefulBuilder(
          builder: (context, setState) {
            update = setState;
            return SoftEdge(
              shape: SoftPlate.shapeOf(plate),
              isEnabled: !isWaiting,
              builder: (context, edge) => SoftPlate(
                edge,
                decoration: plate,
                child: const SizedBox(width: 300, height: 74),
              ),
            );
          },
        ),
      ),
    );
    final edge = t.state<SoftEdgeState>(find.byType(SoftEdge));
    final place = t.getCenter(find.byType(SoftEdge));
    final finger = await t.startGesture(place);
    await frames(t, 20);
    final depth = edge.depth;
    expect(depth, greaterThan(.9));
    update(() => isWaiting = true);
    await t.pump(Duration.zero);
    expect(edge.depth, depth);
    await frames(t, 2);
    expect(edge.depth, inExclusiveRange(.2, depth));
    await frames(t, 100);
    expect(edge.isMoving, isFalse);
    expect(t.binding.hasScheduledFrame, isFalse);
    await finger.up();
    final other = await t.startGesture(place);
    await t.pump(frame);
    expect(edge.isMoving, isFalse);
    await other.up();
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
