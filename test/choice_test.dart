import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openpagelex/data/models.dart';
import 'package:openpagelex/data/store.dart';
import 'package:openpagelex/theme/theme.dart';
import 'package:openpagelex/widgets/choice_card.dart';
import 'package:openpagelex/widgets/language_list.dart';
import 'package:openpagelex/widgets/row_group.dart';
import 'package:openpagelex/widgets/soft_edge.dart';

import 'helpers.dart';

const frame = Duration(milliseconds: 16);

/// Icons never load from it.
class _NoIcons extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) => key.endsWith('.svg')
      ? Completer<ByteData>().future
      : rootBundle.load(key);
}

// Rows and cards of choices: the check mark and the color of the chosen one.
void main() {
  late Store store;
  late String chosen;

  Finder inside(String name, Finder what) => find.descendant(
    of: find.ancestor(
      of: find.text(name),
      matching: find.byWidgetPredicate((w) => w is AppRow || w is ChoiceCard),
    ),
    matching: what,
  );

  Future<void> show(
    WidgetTester t, {
    required bool cards,
    List<String> names = const ['One', 'Two', 'Three'],
    String? first,
    double textScale = 1,
    Brightness brightness = Brightness.light,
    AssetBundle? icons,
  }) async {
    chosen = first ?? names.first;
    store = readyStore();
    await pumpApp(
      t,
      store: store,
      textScale: textScale,
      brightness: brightness,
      home: DefaultAssetBundle(
        bundle: icons ?? rootBundle,
        child: StatefulBuilder(
          builder: (context, setState) => ListView(
            padding: const EdgeInsets.all(Space.s16),
            children: [
              for (final name in names)
                cards
                    ? ChoiceCard(
                        name,
                        subtitle: 'About $name',
                        isSelected: name == chosen,
                        onTap: () => setState(() => chosen = name),
                      )
                    : AppRow(
                        name,
                        subtitle: 'About $name',
                        selected: name == chosen,
                        onTap: () => setState(() => chosen = name),
                      ),
            ],
          ),
        ),
      ),
    );
  }

  for (final cards in [false, true]) {
    group(cards ? 'cards' : 'rows', () {
      testWidgets('the mark is drawn after a tap and then stands there', (
        t,
      ) async {
        await show(t, cards: cards);
        expect(inside('One', stillMark), findsOneWidget);
        expect(drawnMark, findsNothing);
        expect(t.binding.hasScheduledFrame, isFalse);

        await t.tap(find.text('Two'));
        expect(chosen, 'Two');
        await t.pump();
        expect(inside('Two', drawnMark), findsOneWidget);
        final size = t.getSize(drawnMark);
        // The old choice goes without a trace.
        expect(stillMark, findsNothing);
        await t.pump(frame * 10);
        expect(inside('Two', drawnMark), findsOneWidget);
        await t.pumpAndSettle();
        expect(drawnMark, findsNothing);
        expect(inside('Two', stillMark), findsOneWidget);
        expect(t.getSize(stillMark), size);
        expect(t.binding.hasScheduledFrame, isFalse);
      });

      testWidgets('the first mark never disappears while icons load', (
        t,
      ) async {
        await show(t, cards: cards, first: 'nothing', icons: _NoIcons());
        final color = AppTheme.of(t.element(find.text('Two'))).link;
        await t.tap(find.text('Two'));
        await t.pump();
        final area = t.getRect(drawnMark);

        Future<int> ink() async {
          final shot = ByteData.sublistView(await pixels(t));
          final width = t.view.physicalSize.width.toInt();
          var count = 0;
          for (var y = area.top.ceil(); y < area.bottom; y++) {
            for (var x = area.left.ceil(); x < area.right; x++) {
              final rgba = shot.getUint32((y * width + x) * 4);
              if (Color((rgba & 0xFF) << 24 | rgba >> 8) == color) count++;
            }
          }
          return count;
        }

        final seen = <int>[];
        while (t.binding.hasScheduledFrame) {
          await t.pump(frame);
          seen.add(await ink());
        }
        await t.pump(frame);
        seen.add(await ink());
        expect(seen.length, greaterThan(10));
        expect(seen.last, greaterThan(10));
        expect(seen, everyElement(isPositive));
      });

      testWidgets('another choice on the way leaves no trace', (t) async {
        await show(t, cards: cards);
        await t.tap(find.text('Two'));
        await t.pump();
        await t.pump(frame * 5);
        await t.tap(find.text('Three'));
        await t.pump();
        expect(drawnMark, findsOneWidget);
        expect(inside('Three', drawnMark), findsOneWidget);
        expect(stillMark, findsNothing);
        await t.pump(frame * 5);
        await t.tap(find.text('Two'));
        await t.pump();
        expect(inside('Two', drawnMark), findsOneWidget);
        await t.pumpAndSettle();
        expect(inside('Two', stillMark), findsOneWidget);
        expect(stillMark, findsOneWidget);
      });

      testWidgets('a tap on the chosen one starts nothing', (t) async {
        await show(t, cards: cards);
        await t.tap(find.text('One'));
        await t.pump();
        await t.pump(frame);
        expect(drawnMark, findsNothing);
        expect(t.binding.hasScheduledFrame, isFalse);
      });

      testWidgets('with reduced motion everything is there at once', (t) async {
        await show(t, cards: cards);
        await t.tap(find.text('Two'));
        await t.pump();
        await t.pump(frame * 5);
        store.setSetting(Setting.reduceMotion, '1');
        await t.pump();
        expect(inside('Two', stillMark), findsOneWidget);
        await t.pump(frame);
        expect(t.binding.hasScheduledFrame, isFalse);
        await t.tap(find.text('Three'));
        await t.pump();
        expect(drawnMark, findsNothing);
        expect(inside('Three', stillMark), findsOneWidget);
        await t.pump(frame);
        expect(t.binding.hasScheduledFrame, isFalse);
      });

      testWidgets('are read as before', (t) async {
        final handle = t.ensureSemantics();
        await show(t, cards: cards);
        for (final pumps in [0, 5, 60]) {
          if (pumps == 0) await t.tap(find.text('Two'));
          await t.pump(frame * pumps);
          for (final name in ['One', 'Two']) {
            expect(
              t.getSemantics(find.text(name)),
              isSemantics(
                label: '$name\nAbout $name',
                isButton: true,
                isEnabled: true,
                hasEnabledState: true,
                hasTapAction: true,
                hasSelectedState: true,
                isSelected: name == 'Two',
              ),
            );
          }
        }
        handle.dispose();
      });
    });
  }

  testWidgets('a search does not draw the mark again', (t) async {
    var chosen = 'xx';
    await pumpApp(
      t,
      home: SingleChildScrollView(
        child: StatefulBuilder(
          builder: (context, setState) => LanguageList(
            selected: chosen,
            onPick: (code) => setState(() => chosen = code),
          ),
        ),
      ),
    );
    await t.tap(findLanguage('yy'));
    await t.pump();
    expect(drawnMark, findsOneWidget);
    await t.pumpAndSettle();
    for (final query in ['zuz', '']) {
      await t.enterText(find.byType(CupertinoTextField), query);
      await t.pump();
      expect(drawnMark, findsNothing);
    }
    expect(stillMark, findsOneWidget);
  });

  group('the color of a card', () {
    SoftEdgeState edge(WidgetTester t, String name) =>
        t.state(inside(name, find.byType(SoftEdge)));

    Offset? start(WidgetTester t, String name) {
      final state = edge(t, name);
      return state.spillFor(state.context.size!)?.path.getBounds().center;
    }

    testWidgets('spreads from the finger while the texts stay', (t) async {
      await show(t, cards: true);
      final texts = t.getRect(find.text('About Two'));
      final card = t.getRect(find.widgetWithText(ChoiceCard, 'Two'));
      final finger = card.topLeft + const Offset(40, 20);
      final touch = await t.startGesture(finger);
      await t.pump(const Duration(milliseconds: 150));
      // The whole card sinks and its edge is firm.
      expect(t.getRect(find.text('About Two')).top, texts.top + 2);
      expect(edge(t, 'Two').isMoving, isFalse);
      await touch.up();
      await t.pump();
      expect(start(t, 'Two')!.dx, moreOrLessEquals(40, epsilon: 1));
      expect(start(t, 'Two')!.dy, moreOrLessEquals(20, epsilon: 1));
      expect(t.getRect(find.text('About Two')), texts);
      expect(edge(t, 'One').isMoving, isFalse);
      await t.pump(frame * 3);
      await t.tap(find.text('One'));
      await t.pump();
      expect(edge(t, 'Two').isMoving, isFalse);
      await t.pumpAndSettle();
      expect(edge(t, 'One').isMoving, isFalse);
      expect(t.getRect(find.text('About Two')), texts);
      expect(t.getRect(find.widgetWithText(ChoiceCard, 'Two')), card);
    });

    testWidgets('spreads from the middle for a screen reader', (t) async {
      final handle = t.ensureSemantics();
      await show(t, cards: true);
      t.binding.performSemanticsAction(
        SemanticsActionEvent(
          type: SemanticsAction.tap,
          viewId: t.view.viewId,
          nodeId: t.getSemantics(find.text('Two')).id,
        ),
      );
      await t.pump();
      expect(chosen, 'Two');
      final middle = edge(t, 'Two').context.size!.center(Offset.zero);
      expect(start(t, 'Two')!.dx, moreOrLessEquals(middle.dx, epsilon: 1));
      handle.dispose();
    });
  });

  for (final brightness in Brightness.values) {
    for (final scale in [1.0, 1.5, 3.12]) {
      testWidgets('cards fit 320 pt, x$scale, ${brightness.name}', (t) async {
        await show(
          t,
          cards: true,
          names: [longPhrase, longWord],
          textScale: scale,
          brightness: brightness,
        );
        final card = find.widgetWithText(ChoiceCard, longWord);
        await scrollTo(t, card);
        final size = t.getSize(card);
        expect(size.height, greaterThanOrEqualTo(Sizes.card));
        await t.tap(card.hitTestable());
        await t.pumpAndSettle();
        expect(chosen, longWord);
        expect(t.getSize(card), size);
        expect(t.takeException(), isNull);
      });
    }
  }
}
