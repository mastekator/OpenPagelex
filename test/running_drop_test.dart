import 'dart:typed_data';

import 'package:flutter/cupertino.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openpagelex/theme/theme.dart';
import 'package:openpagelex/widgets/app_icon.dart';
import 'package:openpagelex/widgets/app_switch.dart';
import 'package:openpagelex/widgets/pressable.dart';
import 'package:openpagelex/widgets/running_drop.dart';
import 'package:openpagelex/widgets/segments.dart';
import 'package:openpagelex/widgets/tab_shell.dart';

import 'helpers.dart';

const _frame = Duration(milliseconds: 16);

/// Chosen in the parent: by a tap or by the app itself.
final _place = ValueNotifier(0);

Widget _segments({List<String> labels = const ['Words · 12', 'Texts · 3']}) =>
    Center(
      child: ValueListenableBuilder(
        valueListenable: _place,
        builder: (_, place, _) => Segments(
          labels,
          selected: place,
          onSelect: (i) => _place.value = i,
        ),
      ),
    );

Widget _switch() => Center(
  child: ValueListenableBuilder(
    valueListenable: _place,
    builder: (_, place, _) => Pressable(
      label: 'Sounds',
      toggled: place == 1,
      onTap: () => _place.value = 1 - place,
      child: AppSwitch(place == 1),
    ),
  ),
);

Widget _menu({List<String> labels = const ['Today', 'Lessons', 'Settings']}) =>
    TabShell(
      label: 'Menu',
      tabs: [
        for (final (i, icon) in ['sun', 'book', 'gear'].indexed)
          AppTab(icon, labels[i], Center(child: Text('Screen $i'))),
      ],
    );

/// The switch as it was before the drop.
Widget _oldSwitch(AppColors c, {required bool on}) => Container(
  width: 51,
  height: 31,
  padding: EdgeInsets.symmetric(horizontal: on ? 0 : 3.5),
  alignment: on ? Alignment.centerRight : Alignment.centerLeft,
  decoration: ShapeDecoration(
    color: on ? c.link : null,
    shape: StadiumBorder(
      side: BorderSide(color: on ? c.link : c.line, width: 2),
    ),
  ),
  child: DecoratedBox(
    decoration: ShapeDecoration(
      color: on ? c.onLink : c.line,
      shape: const CircleBorder(),
    ),
    child: SizedBox.square(dimension: on ? 27 : 20),
  ),
);

Future<Uint8List> _pixels(WidgetTester t) async => (await t.runAsync(() async {
  // ignore: invalid_use_of_protected_member
  final layer = t.binding.renderViews.first.layer! as OffsetLayer;
  final image = await layer.toImage(Offset.zero & t.view.physicalSize);
  final data = await image.toByteData();
  image.dispose();
  return data!.buffer.asUint8List();
}))!;

/// The drop on the screen as it is drawn now, and whether it is the shape at rest.
(Rect, Color, bool) _drop(WidgetTester t) {
  final paint = find.descendant(
    of: find.byType(RunningDrop),
    matching: find.byWidgetPredicate(
      (w) => w is CustomPaint && w.painter != null && w.child == null,
    ),
  );
  late (Rect, Color, bool) drop;
  final box = t.renderObject<RenderBox>(paint.first);
  expect(
    box,
    paints..everything((method, arguments) {
      // The drop is above everything else.
      if (method == #drawPath || method == #drawRRect) {
        final isAtRest = method == #drawRRect;
        final bounds = isAtRest
            ? (arguments[0] as RRect).outerRect
            : (arguments[0] as Path).getBounds();
        drop = (bounds, (arguments[1] as Paint).color, isAtRest);
      }
      return true;
    }),
  );
  final (bounds, color, isAtRest) = drop;
  return (bounds.shift(box.localToGlobal(Offset.zero)), color, isAtRest);
}

void _expectRect(Rect actual, Rect expected) {
  expect(actual.left, closeTo(expected.left, .01));
  expect(actual.top, closeTo(expected.top, .01));
  expect(actual.right, closeTo(expected.right, .01));
  expect(actual.bottom, closeTo(expected.bottom, .01));
}

/// The place of a tab: the whole tab in a lesson, the icon in the menu.
Rect _spot(WidgetTester t, int i) {
  final icon = find.byType(AppIcon);
  return icon.evaluate().isEmpty
      ? t.getRect(find.byType(Pressable).at(i))
      : Rect.fromCenter(center: t.getCenter(icon.at(i)), width: 49, height: 29);
}

void _expectInPlace(WidgetTester t, int place) {
  final (rect, _, isAtRest) = _drop(t);
  expect(isAtRest, isTrue);
  _expectRect(rect, _spot(t, place));
}

void _expectAtRest(WidgetTester t, int place) {
  _expectInPlace(t, place);
  expect(t.binding.hasScheduledFrame, isFalse);
}

void main() {
  setUp(() => _place.value = 0);

  group('tabs of a lesson', () {
    testWidgets('the tab changes at once, the drop follows', (t) async {
      final semantics = t.ensureSemantics();
      await pumpApp(t, home: _segments());
      _expectAtRest(t, 0);
      final sizes = t.getRect(find.byType(Segments));

      await t.tap(find.text('Texts · 3'));
      await t.pump();
      expect(_place.value, 1);
      expect(
        find.semantics.byLabel('Texts · 3'),
        isSemantics(isButton: true, isSelected: true, hasTapAction: true),
      );
      await t.pump(_frame);
      await t.pump(_frame * 6);
      final (rect, _, isAtRest) = _drop(t);
      expect(isAtRest, isFalse);
      expect(rect.left, lessThan(_spot(t, 1).left - 10));
      expect(rect.right, greaterThan(_spot(t, 0).right + 10));

      await t.pumpAndSettle();
      _expectAtRest(t, 1);
      expect(t.getRect(find.byType(Segments)), sizes);
      semantics.dispose();
    });

    testWidgets('the app itself changes the tab', (t) async {
      await pumpApp(t, home: _segments());
      _place.value = 1;
      await t.pumpAndSettle();
      _expectAtRest(t, 1);
    });

    testWidgets('there and back quickly', (t) async {
      await pumpApp(t, home: _segments());
      for (final i in [1, 0, 1, 0]) {
        await t.tap(find.byType(Pressable).at(i));
        final before = t.binding.hasScheduledFrame ? null : _drop(t).$1;
        await t.pump();
        if (before != null) _expectRect(_drop(t).$1, before);
        await t.pump(_frame);
        await t.pump(_frame * 3);
        expect(_place.value, i);
      }
      await t.pumpAndSettle();
      _expectAtRest(t, 0);
    });

    testWidgets('a label is never lost on the drop or on the track', (t) async {
      await pumpApp(t, home: _segments(), brightness: Brightness.dark);
      Color? color(int i) => t
          .widget<Text>(
            find.descendant(
              of: find.byType(Pressable).at(i),
              matching: find.byType(Text),
            ),
          )
          .style!
          .color;
      expect((color(0), color(1)), (darkColors.bg, darkColors.ink));
      expect(_drop(t).$2, isSameColorAs(darkColors.ink));
      _place.value = 1;
      await t.pump();
      for (var i = 0; i < 60; i++) {
        await t.pump(_frame);
        final rect = _drop(t).$1;
        for (final tab in [0, 1]) {
          final x = _spot(t, tab).center.dx;
          expect(
            color(tab),
            rect.left <= x && x <= rect.right ? darkColors.bg : darkColors.ink,
            reason: 'tab $tab, frame $i',
          );
        }
      }
      expect((color(0), color(1)), (darkColors.ink, darkColors.bg));
    });

    testWidgets('comes to the screen in its place', (t) async {
      _place.value = 1;
      await pumpApp(t, home: _segments());
      _expectAtRest(t, 1);
    });
  });

  group('menu', () {
    testWidgets(
      'the screen changes at once, the drop runs through the middle',
      (t) async {
        final semantics = t.ensureSemantics();
        await pumpApp(t, home: _menu());
        _expectAtRest(t, 0);
        expect(_drop(t).$2, isSameColorAs(lightColors.pri));

        await t.tap(find.text('Settings'));
        await t.pump();
        expect(find.text('Screen 2'), findsOneWidget);
        expect(
          find.semantics.byLabel('Settings'),
          isSemantics(isButton: true, isSelected: true, hasTapAction: true),
        );
        var wasInTheMiddle = false;
        final middle = _spot(t, 1).center;
        for (var i = 0; i < 60; i++) {
          await t.pump(_frame);
          final isThere = _drop(t).$1.contains(middle);
          wasInTheMiddle |= isThere;
          expect(
            t.widget<AppIcon>(find.byType(AppIcon).at(1)).color,
            isThere ? lightColors.onPri : lightColors.ink,
          );
        }
        expect(wasInTheMiddle, isTrue);
        await t.pumpAndSettle();
        _expectAtRest(t, 2);
        semantics.dispose();
      },
    );

    testWidgets('the icon has the color of its place after a turn on the way', (
      t,
    ) async {
      await pumpApp(t, home: _menu(), width: 844, height: 390);
      await t.tap(find.byType(Pressable).at(1));
      await t.pump();
      await t.pump(_frame);
      // The drop is almost under the icon: in a narrow row it is already there.
      for (var i = 0; i < 5; i++) {
        await t.pump(_frame);
      }
      t.view.physicalSize = const Size(390, 844);
      await t.pumpAndSettle();
      _expectAtRest(t, 1);
      expect(
        [
          for (final icon in t.widgetList<AppIcon>(find.byType(AppIcon)))
            icon.color,
        ],
        [lightColors.ink, lightColors.onPri, lightColors.ink],
      );
    });
  });

  group('switch', () {
    testWidgets('changes at once, the ink follows the knob and drains back', (
      t,
    ) async {
      final semantics = t.ensureSemantics();
      await pumpApp(t, home: _switch());
      final node = find.semantics.byLabel('Sounds');
      for (final on in [true, false]) {
        await t.tap(find.byType(AppSwitch));
        await t.pump();
        expect(_place.value, on ? 1 : 0);
        expect(node, isSemantics(hasToggledState: true, isToggled: on));
        await t.pump(_frame);
        await t.pump(_frame * 3);
        expect(_drop(t).$3, isFalse);
        expect(t.getSize(find.byType(AppSwitch)), const Size(51, 31));
        await t.pumpAndSettle();
        expect(_drop(t).$3, isTrue);
        expect(t.binding.hasScheduledFrame, isFalse);
      }
      semantics.dispose();
    });

    for (final brightness in Brightness.values) {
      testWidgets('looks as before at rest, ${brightness.name}', (t) async {
        final colors = brightness == Brightness.dark ? darkColors : lightColors;
        for (final on in [false, true]) {
          await pumpApp(
            t,
            home: Center(child: _oldSwitch(colors, on: on)),
            brightness: brightness,
          );
          await t.pumpAndSettle();
          final old = await _pixels(t);
          // Comes to this state by moving.
          _place.value = on ? 0 : 1;
          await pumpApp(t, home: _switch(), brightness: brightness);
          _place.value = on ? 1 : 0;
          await t.pumpAndSettle();
          expect(await _pixels(t), old, reason: 'on: $on');
        }
      });
    }
  });

  for (final (name, screen, labels) in [
    ('tabs', _segments, ['Слова · 1234567', 'Тексты · 1234567']),
    ('menu', _menu, ['Сегодня', 'Параграфы', 'Настройки']),
  ]) {
    group('$name: the drop stays under its place', () {
      for (final moving in [false, true]) {
        testWidgets(moving ? 'on the way' : 'at rest', (t) async {
          await pumpApp(t, home: screen());
          Future<void> change({
            required int to,
            List<String>? labels,
            double width = 320,
            double height = 640,
            double textScale = 1,
          }) async {
            await t.tap(find.byType(Pressable).at(to));
            await t.pump();
            await t.pump(_frame);
            await t.pump(_frame * 6);
            if (!moving) await t.pumpAndSettle();
            await pumpApp(
              t,
              home: labels == null ? screen() : screen(labels: labels),
              width: width,
              height: height,
              textScale: textScale,
            );
            await t.pumpAndSettle();
            _expectAtRest(t, to);
          }

          await change(to: 1, width: 640, height: 320);
          await change(to: 0, textScale: 2);
          await change(to: 1, textScale: 3.1, labels: labels);
          await change(to: 0);
        });
      }
    });

    testWidgets('$name: reduced motion', (t) async {
      reduceMotion(t, true);
      await pumpApp(t, home: screen());
      reduceMotion(t, true);
      await t.pump();
      await t.tap(find.byType(Pressable).at(1));
      await t.pump();
      _expectInPlace(t, 1);
      await t.pump();
      _expectAtRest(t, 1);

      reduceMotion(t, false);
      await t.pump();
      await t.tap(find.byType(Pressable).at(0));
      await t.pump();
      await t.pump(_frame);
      await t.pump(_frame * 6);
      expect(_drop(t).$3, isFalse);
      reduceMotion(t, true);
      await t.pump();
      _expectInPlace(t, 0);
      await t.pump();
      _expectAtRest(t, 0);
    });
  }
}
