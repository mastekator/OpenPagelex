import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openpagelex/data/models.dart';
import 'package:openpagelex/data/store.dart';
import 'package:openpagelex/widgets/app_button.dart';
import 'package:openpagelex/widgets/app_field.dart';
import 'package:openpagelex/widgets/dialogs.dart';

import 'helpers.dart';

const frame = Duration(milliseconds: 16);

// The upper edge of a panel that has just come.
void main() {
  late Store store;
  var taps = 0;
  final panel = find.byType(AppSheet);
  final brim = find
      .descendant(of: panel, matching: find.byType(CustomPaint))
      .first;
  // One path is the edge; the handle is always there.
  final moves = paints..path();

  Future<void> frames(WidgetTester t, int count) async {
    for (var i = 0; i < count; i++) {
      await t.pump(frame);
    }
  }

  Future<void> open(
    WidgetTester t, {
    double textScale = 1,
    List<Widget>? children,
  }) async {
    taps = 0;
    store = readyStore();
    await pumpApp(
      t,
      store: store,
      textScale: textScale,
      home: const SizedBox.expand(),
    );
    unawaited(
      showAppSheet<void>(
        t.element(find.byType(SizedBox).last),
        title: 'Panel',
        builder: (_) => AppSheet(
          title: 'Title',
          children: children ?? [AppButton('Go', onTap: () => taps++)],
        ),
      ),
    );
    await t.pump();
  }

  double handle(WidgetTester t) {
    var top = double.nan;
    expect(
      brim,
      paints..something((method, arguments) {
        if (method != #drawRRect) return false;
        top = (arguments.first as RRect).top;
        return true;
      }),
    );
    return top;
  }

  testWidgets('goes on a little when the panel is in place, then rests', (
    t,
  ) async {
    await open(t);
    await frames(t, 20);
    final place = t.getRect(panel), text = t.getRect(find.text('Title'));
    expect(place.bottom, 640);
    expect(brim, moves);
    expect(handle(t), inInclusiveRange(8 - 3.6, 7));
    // A button does not wait for the edge.
    await t.tap(find.text('Go'));
    expect(taps, 1);
    await frames(t, 60);
    expect(brim, isNot(moves));
    expect(handle(t), 8);
    expect((t.getRect(panel), t.getRect(find.text('Title'))), (place, text));
    expect(t.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('stays still when the contents change later', (t) async {
    await open(t, children: const [_Growing()]);
    await t.pumpAndSettle();
    await t.tap(find.text('More'));
    await t.pump();
    await t.pump(frame);
    expect(brim, isNot(moves));
    expect(t.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('with reduced motion never moves', (t) async {
    await open(t);
    await frames(t, 20);
    expect(brim, moves);
    store.setSetting(Setting.reduceMotion, '1');
    await t.pump();
    expect(brim, isNot(moves));
    expect(handle(t), 8);
    await t.pump(frame);
    expect(t.binding.hasScheduledFrame, isFalse);
  });

  for (final after in [12, 20]) {
    for (final (name, close) in <(String, Future<void> Function(WidgetTester))>[
      ('a tap above', (t) => t.tapAt(const Offset(160, 60))),
      ('the system', (t) => t.binding.handlePopRoute()),
      (
        'a swipe down',
        (t) => t.fling(find.text('Title'), const Offset(0, 80), 900),
      ),
    ]) {
      testWidgets('$name closes the panel after $after frames', (t) async {
        await open(t);
        await frames(t, after);
        await close(t);
        await t.pumpAndSettle();
        expect(panel, findsNothing);
        expect(t.takeException(), isNull);
      });
    }
  }

  testWidgets('a panel as high as the screen stays under the status bar', (
    t,
  ) async {
    await open(
      t,
      textScale: 3.12,
      children: [
        AppField(label: longPhrase, controller: TextEditingController()),
        for (final text in [longPhrase, longWord]) Text(text),
        AppButton(longPhrase, onTap: () {}),
      ],
    );
    t.view.viewInsets = const FakeViewPadding(bottom: 200);
    addTearDown(t.view.resetViewInsets);
    await frames(t, 20);
    expect(brim, moves);
    expect(t.getTopLeft(panel).dy - 6, greaterThanOrEqualTo(40));
    expect(t.getBottomLeft(panel).dy, 440);
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
  });

  testWidgets('a question in the middle of the screen has no such edge', (
    t,
  ) async {
    await pumpApp(t, home: const SizedBox.expand());
    unawaited(
      showAppAlert<void>(
        t.element(find.byType(SizedBox).last),
        title: 'Sure?',
        buttons: (_) => [AppButton('Yes', onTap: () {})],
      ),
    );
    await t.pumpAndSettle(frame);
    final place = t.getRect(find.text('Sure?'));
    await frames(t, 20);
    expect(t.getRect(find.text('Sure?')), place);
    expect(t.binding.hasScheduledFrame, isFalse);
  });
}

class _Growing extends StatefulWidget {
  const _Growing();

  @override
  State<_Growing> createState() => _GrowingState();
}

class _GrowingState extends State<_Growing> {
  var _count = 1;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (var i = 0; i < _count; i++) Text('Line $i'),
      AppButton(
        'More',
        kind: AppButtonKind.quiet,
        onTap: () => setState(() => _count = 4),
      ),
    ],
  );
}
