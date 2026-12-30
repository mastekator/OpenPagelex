import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openpagelex/data/models.dart';
import 'package:openpagelex/data/store.dart';
import 'package:openpagelex/screens/settings.dart';
import 'package:openpagelex/theme/theme.dart';
import 'package:openpagelex/widgets/app_icon.dart';
import 'package:openpagelex/widgets/app_switch.dart';
import 'package:openpagelex/widgets/row_group.dart';

import '../helpers.dart';

void main() {
  Finder row(String title) => find.widgetWithText(AppRow, title);

  String? value(WidgetTester t, String title) =>
      t.widget<AppRow>(row(title)).value;

  Future<Store> open(
    WidgetTester t, {
    List<String> hints = const ['yy', 'zz-Aaaa'],
    String? screen,
    double textScale = 1,
    Brightness brightness = Brightness.light,
  }) async {
    final store = readyStore(hints: hints);
    await pumpApp(
      t,
      store: store,
      textScale: textScale,
      brightness: brightness,
    );
    await tapOn(t, find.text('Settings').last);
    if (screen != null) await tapOn(t, row(screen));
    return store;
  }

  group('learning language', () {
    testWidgets('changes while there are no lessons', (t) async {
      final store = await open(t, screen: 'Learning');
      expect(findLanguage('yy').hitTestable(), findsNothing);
      await tapOn(t, findLanguage('word').last);
      expect(store.learningLanguage, 'word');
    });

    testWidgets('stays the same if a lesson appears while the list is open', (
      t,
    ) async {
      final store = await open(t, screen: 'Learning');
      store.createLesson('Lesson 1', const []);
      await tapOn(t, findLanguage('word').last);
      expect(store.learningLanguage, 'xx');
      expect(find.byType(CupertinoTextField), findsNothing);
      expect(row('Learning').hitTestable(), findsOneWidget);
    });

    testWidgets('is locked by a draft too, with its own explanation', (
      t,
    ) async {
      final store = await open(t);
      store.createDraft();
      await tapOn(t, row('Learning'));
      expect(find.textContaining('You have a draft.'), findsOneWidget);
      expect(find.textContaining('You already have lessons'), findsNothing);
    });

    testWidgets('is locked after that, with an explanation', (t) async {
      final store = await open(t);
      store.createLesson('Lesson 1', const []);
      await tapOn(t, row('Learning'));
      expect(find.text('This language can’t be changed yet'), findsOneWidget);
      expect(find.textContaining('lessons in Xaxish.'), findsOne);
      expect(find.byType(CupertinoTextField), findsNothing);
      await tapOn(t, find.text('OK'));
      expect(find.text('This language can’t be changed yet'), findsNothing);
    });

    testWidgets('is named in the language of the app only in a sentence', (
      t,
    ) async {
      final store = readyStore()
        ..setSetting(Setting.interfaceLanguage, 'ru')
        ..createLesson('Lesson 1', const []);
      await pumpApp(t, store: store, home: const SettingsScreen());
      expect(row('Изучаемый язык').hitTestable(), findsOneWidget);
      expect(findLanguage('xx'), findsOneWidget);
      await tapOn(t, row('Изучаемый язык'));
      expect(
        find.text(
          'Параграфы уже есть, изучаемый язык\u00a0— ксакский. '
          'Сменить его можно, только пока параграфов нет.',
        ),
        findsOneWidget,
      );
    });
  });

  group('hint languages', () {
    testWidgets('are removed only after a question', (t) async {
      final store = await open(t, screen: 'Translations');
      await tapOn(t, find.bySemanticsLabel('Remove Yoyish'));
      expect(find.text('Remove Yoyish?'), findsOneWidget);
      await tapOn(t, find.text('Cancel'));
      expect(store.hintLanguages, ['yy', 'zz-Aaaa']);

      // The system "back" closes only the question.
      await tapOn(t, find.bySemanticsLabel('Remove Yoyish'));
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(find.text('Remove Yoyish?'), findsNothing);
      expect(store.hintLanguages, ['yy', 'zz-Aaaa']);

      await tapOn(t, find.bySemanticsLabel('Remove Yoyish'));
      await tapOn(t, find.text('Remove'));
      expect(store.hintLanguages, ['zz-Aaaa']);
      expect(find.bySemanticsLabel(RegExp('^Remove')), findsNothing);
    });

    testWidgets('are reordered by dragging', (t) async {
      final store = await open(t, screen: 'Translations');
      final handle = find.byWidgetPredicate(
        (w) => w is AppIcon && w.name == 'drag',
      );
      final drag = await t.startGesture(t.getCenter(handle.first));
      for (var i = 0; i < 10; i++) {
        await drag.moveBy(const Offset(0, 12));
        await t.pump(const Duration(milliseconds: 50));
      }
      await drag.up();
      await t.pumpAndSettle();
      expect(store.hintLanguages, ['zz-Aaaa', 'yy']);
    });

    for (final brightness in Brightness.values) {
      for (final scale in [1.0, 3.0]) {
        testWidgets('a dragged one is a card, ${brightness.name}, x$scale', (
          t,
        ) async {
          await open(
            t,
            hints: ['phrase', 'word'],
            screen: 'Translations',
            brightness: brightness,
            textScale: scale,
          );
          final lifted = find.byType(LiftedRow);
          final row = find.byKey(const ValueKey('word'));
          final handle = find.descendant(
            of: row,
            matching: find.byWidgetPredicate(
              (w) => w is AppIcon && w.name == 'drag',
            ),
          );
          await scrollTo(t, handle);
          final group = t.getRect(
            find.ancestor(of: row, matching: find.byType(RowSurface)),
          );
          final height = t.getSize(row).height;

          final drag = await t.startGesture(t.getCenter(handle));
          await drag.moveBy(const Offset(0, -20));
          await t.pump(const Duration(milliseconds: 50));
          final card = find.descendant(
            of: lifted,
            matching: find.byWidgetPredicate(
              (w) =>
                  w is DecoratedBox &&
                  w.decoration is BoxDecoration &&
                  (w.decoration as BoxDecoration).boxShadow != null,
            ),
          );
          final decoration =
              t.widget<DecoratedBox>(card).decoration as BoxDecoration;
          expect(decoration.borderRadius, BorderRadius.circular(16));
          final rect = t.getRect(card);
          expect((rect.left, rect.right), (group.left, group.right));
          expect(rect.height, height);

          await drag.up();
          await t.pumpAndSettle();
          expect(lifted, findsNothing);
          expect(t.getSize(row).height, height);
        });
      }
    }

    testWidgets('are reordered by a screen reader', (t) async {
      final semantics = t.ensureSemantics();
      final store = await open(t, screen: 'Translations');
      final node = t.getSemantics(
        find
            .ancestor(
              of: findLanguage('zz-Aaaa').hitTestable(),
              matching: find.byWidgetPredicate(
                (w) =>
                    w is Semantics &&
                    w.properties.customSemanticsActions != null,
              ),
            )
            .first,
      );
      final action = node.getSemanticsData().customSemanticsActionIds!.first;
      t.binding.performSemanticsAction(
        SemanticsActionEvent(
          type: SemanticsAction.customAction,
          nodeId: node.id,
          viewId: t.view.viewId,
          arguments: action,
        ),
      );
      await t.pumpAndSettle();
      expect(store.hintLanguages, ['zz-Aaaa', 'yy']);
      semantics.dispose();
    });

    testWidgets('a new one is added to the end', (t) async {
      final store = await open(t, screen: 'Translations');
      await tapOn(t, find.text('Add a language'));
      for (final taken in ['xx', 'yy', 'zz-Aaaa']) {
        expect(findLanguage(taken).hitTestable(), findsNothing);
      }
      await tapOn(t, findLanguage('word'));
      expect(store.hintLanguages, ['yy', 'zz-Aaaa', 'word']);
      await scrollTo(t, find.text('Add a language'));
      expect(find.text('Add a language'), findsOneWidget);
    });
  });

  testWidgets('the app language changes at once', (t) async {
    final store = await open(t, screen: 'App language');
    await tapOn(t, find.text('\u2066ru\u2069'));
    expect(find.text('Язык приложения'), findsWidgets);
    expect(find.text('Сегодня'), findsOneWidget, reason: 'the menu too');
    expect(store.setting(Setting.interfaceLanguage), 'ru');

    await tapOn(t, find.text('Как в системе'));
    expect(find.text('App language'), findsWidgets);
    expect(store.setting(Setting.interfaceLanguage), isNull);
  });

  testWidgets('an unknown app language falls back to the system one', (
    t,
  ) async {
    final store = readyStore()..setSetting(Setting.interfaceLanguage, 'qq');
    await pumpApp(t, store: store);
    expect(find.text('Today'), findsWidgets);
  });

  group('new cards per day', () {
    testWidgets('are saved only with Done', (t) async {
      final store = await open(t);
      expect(value(t, 'New cards per day'), '20');

      await tapOn(t, row('New cards per day'));
      await t.drag(find.byType(CupertinoPicker), const Offset(0, -36));
      await t.pumpAndSettle();
      await t.tapAt(const Offset(160, 50));
      await t.pumpAndSettle();
      expect(find.byType(CupertinoPicker), findsNothing);
      expect(store.newPerDay, 20);

      await tapOn(t, row('New cards per day'));
      await t.drag(find.byType(CupertinoPicker), const Offset(0, -5000));
      await t.pumpAndSettle();
      await tapOn(t, find.text('Done'));
      expect(store.newPerDay, 100);
      expect(value(t, 'New cards per day'), '100');
    });

    testWidgets('the wheel can be turned by a screen reader', (t) async {
      final semantics = t.ensureSemantics();
      final store = await open(t);
      await tapOn(t, row('New cards per day'));
      final wheel = find.semantics.byPredicate(
        (node) =>
            !node.isMergedIntoParent && node.getSemanticsData().value == '20',
      );
      expect(
        wheel,
        isSemantics(
          label: 'New cards per day',
          hasIncreaseAction: true,
          hasDecreaseAction: true,
        ),
      );
      t.semantics.increase(wheel);
      await t.pumpAndSettle();
      await tapOn(t, find.text('Done'));
      expect(store.newPerDay, 25);
      semantics.dispose();
    });

    testWidgets('a value between the steps starts at the closest one', (
      t,
    ) async {
      final store = await open(t);
      store.setSetting(Setting.newPerDay, '23');
      await t.pumpAndSettle();
      expect(value(t, 'New cards per day'), '23');
      await tapOn(t, row('New cards per day'));
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(store.newPerDay, 23);
      await tapOn(t, row('New cards per day'));
      await tapOn(t, find.text('Done'));
      expect(store.newPerDay, 25);
    });
  });

  testWidgets('sounds: off hides the choice, on brings it back', (t) async {
    final semantics = t.ensureSemantics();
    final store = readyStore();
    final phone = FakePhoneVoice();
    await pumpApp(t, home: const SettingsScreen(), store: store, voice: phone);
    await scrollTo(t, row('Notes'));
    final node = find.semantics.byLabel(RegExp('^Sounds'));
    bool? isChosen(String set) => t.widget<AppRow>(row(set)).selected;
    Future<void> tap(String title) async {
      await tapOn(t, row(title));
      await t.pump(const Duration(milliseconds: 20));
    }

    expect(node, isSemantics(hasToggledState: true, isToggled: true));
    expect((isChosen('Drops'), isChosen('Notes')), (true, false));
    expect(phone.sounds, isEmpty);

    await tap('Notes');
    expect((isChosen('Drops'), isChosen('Notes')), (false, true));
    expect(phone.sounds, ['notes/correct-1']);
    await tap('Notes');
    expect(phone.sounds, ['notes/correct-1', 'notes/correct-2']);

    await tap('Sounds');
    expect(node, isSemantics(hasToggledState: true, isToggled: false));
    expect(row('Drops'), findsNothing);
    expect(row('Notes'), findsNothing);
    expect(store.hasSounds, isFalse);
    expect(phone.sounds, hasLength(2));

    await tap('Sounds');
    expect(isChosen('Notes'), isTrue);
    expect(phone.sounds.skip(2), ['notes/correct-3']);
    semantics.dispose();
  });

  group('reduce motion', () {
    const onPhone = FakeAccessibilityFeatures(reduceMotion: true);
    final note = find.textContaining('either way');

    /// The switch in a row with this title.
    Finder toggleOf(String title) =>
        find.descendant(of: row(title), matching: find.byType(AppSwitch));

    /// The knob has one color while off and another while on. It is drawn last.
    (Color, {bool isAtRest}) knob(WidgetTester t) {
      late (Color, {bool isAtRest}) last;
      expect(
        find.descendant(
          of: find.byType(AppSwitch).last,
          matching: find.byType(CustomPaint),
        ),
        paints..everything((method, arguments) {
          if (method == #drawRRect || method == #drawPath) {
            last = (
              (arguments[1] as Paint).color,
              isAtRest: method == #drawRRect,
            );
          }
          return true;
        }),
      );
      return last;
    }

    // A Paint rounds its color a little.
    Color painted(Color color) => (Paint()..color = color).color;
    final off = (painted(lightColors.line), isAtRest: true);
    final on = (painted(lightColors.onLink), isAtRest: true);

    testWidgets('is off, then on at once', (t) async {
      final semantics = t.ensureSemantics();
      final store = readyStore();
      await pumpApp(t, home: const SettingsScreen(), store: store);
      await scrollTo(t, row('Reduce motion'));
      final node = find.semantics.byLabel(RegExp('^Reduce motion'));
      expect(node, isSemantics(hasToggledState: true, isToggled: false));
      expect(knob(t), off);
      expect(note, findsNothing);

      await t.tap(row('Reduce motion'));
      await t.pump();
      expect(store.reduceMotion, isTrue);
      expect(node, isSemantics(hasToggledState: true, isToggled: true));
      expect(knob(t), on, reason: 'does not slide any more');
      expect(note, findsNothing, reason: 'the phone has nothing to do with it');

      await t.tap(row('Reduce motion'));
      await t.pumpAndSettle();
      expect(store.setting(Setting.reduceMotion), isNull);
      expect(knob(t), off);
      semantics.dispose();
    });

    testWidgets('stops the knob halfway through', (t) async {
      final value = ValueNotifier(false);
      addTearDown(value.dispose);
      await pumpApp(
        t,
        home: Center(
          child: ValueListenableBuilder(
            valueListenable: value,
            builder: (_, value, _) => AppSwitch(value),
          ),
        ),
      );
      value.value = true;
      await t.pump();
      await t.pump(const Duration(milliseconds: 50));
      expect(knob(t).isAtRest, isFalse);
      t.platformDispatcher.accessibilityFeaturesTestValue = onPhone;
      await t.pump();
      expect(knob(t), on);
    });

    testWidgets(
      'works when the phone reduces motion too, and says so',
      (t) async {
        final store = readyStore();
        t.platformDispatcher.accessibilityFeaturesTestValue = onPhone;
        await pumpApp(t, home: const SettingsScreen(), store: store);
        await scrollTo(t, note);
        expect(
          find.textContaining('iPhone Settings'),
          defaultTargetPlatform == TargetPlatform.iOS
              ? findsOneWidget
              : findsNothing,
        );
        for (final on in [true, false]) {
          await tapOn(t, row('Reduce motion'));
          expect(store.reduceMotion, on);
          await scrollTo(t, note);
          expect(note, findsOneWidget);
        }
      },
      variant: const TargetPlatformVariant({
        TargetPlatform.iOS,
        TargetPlatform.android,
      }),
    );

    // At 320 pt a word of the English text, not of the title, does not fit next to the switch;
    // at 430 pt all of them do.
    for (final (language, scale, width, below) in [
      ('ru', 1.0, 320.0, false),
      ('ru', 1.5, 320.0, true),
      ('en', 1.6, 320.0, true),
      ('en', 1.6, 430.0, false),
      ('en', 1.7, 430.0, true),
    ]) {
      testWidgets(
        'the switch does not split words, x$scale, $width pt, $language',
        (t) async {
          final store = readyStore()
            ..setSetting(Setting.interfaceLanguage, language);
          await pumpApp(
            t,
            home: const SettingsScreen(),
            store: store,
            width: width,
            textScale: scale,
          );
          final name = language == 'ru'
              ? 'Уменьшить движение'
              : 'Reduce motion';
          await scrollTo(t, toggleOf(name));
          final toggle = t.getRect(toggleOf(name));
          final title = find.text(name);
          final text = t.getRect(
            find.textContaining(
              language == 'ru' ? 'Простые анимации' : 'Simple animations',
            ),
          );
          if (below) {
            expect(
              toggle.topLeft,
              text.bottomLeft + const Offset(0, Space.s12),
            );
          } else {
            expect(toggle.left, greaterThan(text.right));
          }
          final paragraph = t.renderObject<RenderParagraph>(
            find.descendant(of: title, matching: find.byType(RichText)),
          );
          expect(
            paragraph.size.width,
            greaterThanOrEqualTo(
              paragraph.getMinIntrinsicWidth(double.infinity),
            ),
          );

          await tapOn(t, title);
          expect(store.reduceMotion, isTrue, reason: 'the whole row is tapped');
        },
      );
    }

    for (final language in ['en', 'ru']) {
      for (final scale in [1.0, 1.5, 3.0]) {
        testWidgets('no overflow, x$scale, $language', (t) async {
          final semantics = t.ensureSemantics();
          t.platformDispatcher.accessibilityFeaturesTestValue = onPhone;
          await pumpApp(
            t,
            home: const SettingsScreen(),
            store: readyStore()
              ..setSetting(Setting.interfaceLanguage, language),
            textScale: scale,
          );
          for (final part in [
            toggleOf(language == 'ru' ? 'Звуки' : 'Sounds'),
            row(language == 'ru' ? 'Нотки' : 'Notes'),
            toggleOf(language == 'ru' ? 'Уменьшить движение' : 'Reduce motion'),
            find.byWidgetPredicate((w) => w is AppIcon && w.name == 'calm'),
          ]) {
            await scrollTo(t, part);
            expect(part.hitTestable(), findsOneWidget);
            await expectLater(t, meetsGuideline(iOSTapTargetGuideline));
            await expectLater(t, meetsGuideline(labeledTapTargetGuideline));
          }
          semantics.dispose();
        });
      }
    }
  });

  for (final brightness in Brightness.values) {
    for (final scale in [1.0, 1.5, 3.0]) {
      testWidgets('no overflow, x$scale, ${brightness.name}', (t) async {
        final semantics = t.ensureSemantics();
        Future<void> check() async {
          await expectLater(t, meetsGuideline(iOSTapTargetGuideline));
          await expectLater(t, meetsGuideline(labeledTapTargetGuideline));
        }

        Future<void> back() async {
          await t.binding.handlePopRoute();
          await t.pumpAndSettle();
        }

        final store = await open(
          t,
          hints: ['phrase', 'word'],
          textScale: scale,
          brightness: brightness,
        );
        await check();
        for (final screen in ['Learning', 'App language', 'Translations']) {
          await tapOn(t, row(screen));
          await check();
          if (screen != 'Translations') await back();
        }
        await tapOn(t, find.bySemanticsLabel('Remove $longPhrase'));
        await check();
        await back();
        await back();
        await tapOn(t, row('New cards per day'));
        await check();
        await back();
        store.createLesson(longPhrase, const []);
        await tapOn(t, row('Learning'));
        await check();
        semantics.dispose();
      });
    }
  }
}
