import 'dart:io';
import 'dart:math';

import 'package:flutter/cupertino.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openpagelex/data/models.dart';
import 'package:openpagelex/data/store.dart';
import 'package:openpagelex/demo/lesson.dart';
import 'package:openpagelex/screens/check.dart';
import 'package:openpagelex/screens/lesson_manual.dart';
import 'package:openpagelex/screens/review.dart';
import 'package:openpagelex/study/exercise.dart';
import 'package:openpagelex/theme/theme.dart';
import 'package:openpagelex/widgets/app_button.dart';
import 'package:openpagelex/widgets/app_card.dart';
import 'package:openpagelex/widgets/app_field.dart';
import 'package:openpagelex/widgets/app_page.dart';
import 'package:openpagelex/widgets/app_switch.dart';
import 'package:openpagelex/widgets/dialogs.dart';
import 'package:openpagelex/widgets/nav_bar.dart';
import 'package:openpagelex/widgets/pressable.dart';
import 'package:openpagelex/widgets/row_group.dart';
import 'package:openpagelex/widgets/speak_button.dart';
import 'package:openpagelex/widgets/word_row.dart';
import 'package:sqlite3/sqlite3.dart';

import 'helpers.dart';

const _enter = LogicalKeyboardKey.enter, _tab = LogicalKeyboardKey.tab;

/// The texts or the label of the button in focus, null without one.
String? focused() {
  final context = primaryFocus!.context!;
  final button = context.findAncestorWidgetOfExactType<Pressable>();
  if (button == null) return null;
  if (button.label case final label?) return label;
  final texts = <String>[];
  void collect(Element element) {
    if (element.widget case Text(:final data, :final textSpan)) {
      texts.add(data ?? textSpan!.toPlainText());
    }
    element.visitChildren(collect);
  }

  context.visitChildElements(collect);
  return texts.join(' ');
}

/// The buttons with the line around them.
Iterable<Element> marked() => find
    .byWidgetPredicate(
      (w) =>
          w is CustomPaint &&
          '${w.foregroundPainter.runtimeType}' == '_FocusPainter',
    )
    .evaluate();

Future<void> press(WidgetTester t, LogicalKeyboardKey key) async {
  await t.sendKeyEvent(key);
  await t.pumpAndSettle();
}

Future<void> pressBack(WidgetTester t) async {
  await t.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
  await press(t, _tab);
  await t.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
}

/// Tab until the focus is on a button with [text].
Future<void> goTo(WidgetTester t, String text) async {
  for (var i = 0; i < 40; i++) {
    if (focused()?.contains(text) ?? false) return;
    await press(t, _tab);
  }
  fail('Tab does not reach "$text"');
}

/// What the line has changed on the screen.
Future<Rect> lineOf(WidgetTester t) async {
  final on = await pixels(t);
  final mouse = await t.startGesture(
    Offset.zero,
    kind: PointerDeviceKind.mouse,
  );
  await mouse.cancel();
  await mouse.removePointer();
  await t.pump();
  final off = await pixels(t);
  final width = t.view.physicalSize.width.toInt();
  Rect? line;
  for (var i = 0; i < on.length; i += 4) {
    if (on[i] == off[i] && on[i + 2] == off[i + 2]) continue;
    final pixel = i ~/ 4;
    final rect =
        Offset(pixel % width * 1.0, (pixel ~/ width) * 1.0) & const Size(1, 1);
    line = line?.expandToInclude(rect) ?? rect;
  }
  return line!;
}

void main() {
  var presses = 0;
  setUp(() => presses = 0);
  void onTap() => presses++;

  Store demo() {
    final random = Random(1);
    final store = demoStore(
      sqlite3.openInMemory(),
      File('site/demo/lesson.json').readAsStringSync(),
      recorded: const [],
      now: testNow,
      newId: () => random.nextInt(1 << 32),
    );
    addTearDown(store.dispose);
    return store;
  }

  Widget page(List<Widget> children, {Widget? footer}) =>
      AppPage(title: 'Page', footer: footer, children: children);

  testWidgets('Enter and Space press once, also when they are held', (t) async {
    await pumpApp(t, home: page([AppButton('Go', onTap: onTap)]));
    await press(t, _tab);
    for (final key in [
      _enter,
      LogicalKeyboardKey.numpadEnter,
      LogicalKeyboardKey.space,
    ]) {
      presses = 0;
      await t.sendKeyDownEvent(key);
      await t.sendKeyRepeatEvent(key);
      await t.sendKeyRepeatEvent(key);
      await t.sendKeyUpEvent(key);
      expect(presses, 1, reason: '$key');
    }
  });

  testWidgets('a key does not press the button around the focus', (t) async {
    final field = TextEditingController();
    addTearDown(field.dispose);
    var inner = 0;
    await pumpApp(
      t,
      home: page([
        AppCard(
          onTap: onTap,
          child: Column(
            children: [
              AppField(label: 'Field', controller: field),
              AppButton('Inner', onTap: () => inner++),
            ],
          ),
        ),
      ]),
    );
    await press(t, _tab);
    await press(t, _tab);
    expect(
      t.widget<EditableText>(find.byType(EditableText)).focusNode.hasFocus,
      isTrue,
    );
    await press(t, _enter);
    await press(t, LogicalKeyboardKey.space);
    await goTo(t, 'Inner');
    await press(t, _enter);
    expect((presses, inner), (0, 1));
  });

  testWidgets('the line is seen only after a key', (t) async {
    await pumpApp(
      t,
      home: page([
        AppButton('One', onTap: () {}),
        const AppButton('Off', onTap: null),
        AppButton('Two', onTap: () {}),
      ]),
    );
    expect(marked(), isEmpty);
    await press(t, _tab);
    expect((focused(), marked().length), ('One', 1));

    for (final kind in [PointerDeviceKind.mouse, PointerDeviceKind.touch]) {
      final touch = await t.startGesture(const Offset(5, 300), kind: kind);
      await t.pump();
      expect(marked(), isEmpty, reason: '$kind');
      await touch.up();
      await touch.removePointer();
      await t.pump();
      expect((focused(), marked().length), ('One', 0), reason: '$kind');

      await press(t, _tab);
      expect((focused(), marked().length), ('Two', 1), reason: '$kind');
      await pressBack(t);
      expect((focused(), marked().length), ('One', 1), reason: '$kind');
    }
  });

  testWidgets('the keyboard on the screen of a phone shows no line', (t) async {
    final node = FocusNode();
    addTearDown(node.dispose);
    await pumpApp(
      t,
      home: page([AppButton('Go', focusNode: node, onTap: () {})]),
    );
    node.requestFocus();
    await t.pump();
    // As Android sends it: with FLAG_SOFT_KEYBOARD.
    for (final type in ['keydown', 'keyup']) {
      await t.binding.defaultBinaryMessenger.handlePlatformMessage(
        SystemChannels.keyEvent.name,
        SystemChannels.keyEvent.codec.encodeMessage({
          'type': type,
          'keymap': 'android',
          'keyCode': 67,
          'plainCodePoint': 0,
          'codePoint': 0,
          'scanCode': 0,
          'metaState': 0,
          'source': 0x101,
          'flags': 2,
        }),
        (_) {},
      );
    }
    await t.pump();
    expect((node.hasPrimaryFocus, marked().length), (true, 0));
  });

  testWidgets('a phone reads a button as before', (t) async {
    final semantics = t.ensureSemantics();
    await pumpApp(t, home: page([AppButton('Go', onTap: () {})]));
    await press(t, _tab);
    expect(
      t.getSemantics(find.byType(AppButton)),
      matchesSemantics(
        label: 'Go',
        isButton: true,
        hasEnabledState: true,
        isEnabled: true,
        hasTapAction: true,
      ),
    );
    semantics.dispose();
  });

  testWidgets('Tab goes over the page and then over the menu', (t) async {
    await pumpApp(t, store: demo(), width: 356, height: 612);
    await goTo(t, 'Settings');
    final seen = <String?>[];
    do {
      await press(t, _tab);
      seen.add(focused());
    } while (seen.last != 'Settings' && seen.length < 20);
    expect(seen.length, greaterThan(4));
    expect(seen.sublist(seen.length - 3), ['Today', 'Lessons', 'Settings']);

    final back = [focused()];
    while (back.length < seen.length) {
      await pressBack(t);
      back.add(focused());
    }
    expect(back.reversed, seen);
  });

  group('A button in focus is clear of the panels', () {
    const margin = Space.s20;
    Rect rect(WidgetTester t) =>
        t.getRect(find.byWidget(primaryFocus!.context!.widget));

    testWidgets('both ways', (t) async {
      await pumpApp(
        t,
        home: page([
          for (var i = 0; i < 15; i++) AppButton('Button $i', onTap: () {}),
        ], footer: AppButton('Footer', onTap: () {})),
      );
      final top = 40 + Sizes.navBar;
      final bottom = t.getTopLeft(find.byType(AppButton).last).dy - Space.s8;
      for (var i = 0; i < 15; i++) {
        await press(t, _tab);
        expect(focused(), 'Button $i');
        expect(rect(t).bottom, lessThanOrEqualTo(bottom - margin));
      }
      for (var i = 13; i > 0; i--) {
        await pressBack(t);
        expect(focused(), 'Button $i');
        expect(rect(t).top, greaterThanOrEqualTo(top + margin));
      }
    });

    testWidgets('a high one shows its beginning', (t) async {
      await pumpApp(
        t,
        textScale: 3,
        home: page([
          AppCard(onTap: () {}, child: const SizedBox(height: 300)),
          AppCard(onTap: () {}, child: Text(longPhrase * 3)),
        ]),
      );
      await press(t, _tab);
      await press(t, _tab);
      expect(rect(t).height, greaterThan(640));
      expect(rect(t).top, moreOrLessEquals(40 + Sizes.navBar + margin));
    });

    testWidgets('and of the button over the footer', (t) async {
      await pumpApp(
        t,
        home: AppPage(
          title: 'Page',
          footer: AppButton('Footer', onTap: () {}),
          over: (isShown: true, button: AppButton('Over', onTap: () {})),
          children: [
            for (var i = 0; i < 15; i++) AppButton('Button $i', onTap: () {}),
          ],
        ),
      );
      final over = t.getTopLeft(find.widgetWithText(AppButton, 'Over')).dy;
      for (var i = 0; i < 12; i++) {
        await press(t, _tab);
        expect(rect(t).bottom, lessThanOrEqualTo(over - margin));
      }
    });
  });

  testWidgets('Tab stays in a window, and the focus comes back', (t) async {
    var isThere = true;
    late StateSetter change;
    await pumpApp(
      t,
      home: StatefulBuilder(
        builder: (context, setState) {
          change = setState;
          return page([
            AppButton('First', onTap: () {}),
            if (isThere)
              AppButton(
                'Delete it',
                onTap: () => confirmDelete(
                  context,
                  title: 'Sure?',
                  action: 'Yes',
                ).then((agreed) => change(() => isThere = !agreed)),
              ),
          ]);
        },
      ),
    );
    await goTo(t, 'First');
    await goTo(t, 'Delete it');
    await press(t, _enter);
    expect(focused(), isNull);
    for (final name in ['Yes', 'Cancel', 'Yes', 'Cancel']) {
      await press(t, _tab);
      expect(focused(), name);
    }
    await pressBack(t);
    expect(focused(), 'Yes');

    await goTo(t, 'Cancel');
    await press(t, _enter);
    expect((focused(), marked().length), ('Delete it', 1));

    await press(t, _enter);
    await goTo(t, 'Yes');
    await press(t, _enter);
    // The button is gone: from the beginning, not from the button before it.
    expect((find.text('Delete it').evaluate().length, focused()), (0, null));
    await press(t, _tab);
    expect(focused(), 'First');
  });

  group('The panel of a word gives the focus back', () {
    /// Two words, the second one with a doubt.
    int draft(Store store) {
      final id = store.createDraft();
      FoundWord word(String term, {String? doubt}) => FoundWord(
        term,
        translations: const {'en': 'one'},
        note: '',
        otherTranslations: const {},
        doubt: doubt,
      );
      store.saveDraftWords(
        id,
        WordsAnswer(
          title: 'Rain',
          words: [
            word('aba'),
            word('ebe', doubt: 'blurred'),
          ],
          isComplete: true,
        ),
      );
      return id;
    }

    /// Opens the panel from the button with [text] and closes it by [close].
    Future<void> visit(WidgetTester t, String text, String close) async {
      await goTo(t, text);
      await press(t, _enter);
      expect(find.byType(EditableText), findsAtLeast(2));
      await goTo(t, close);
      await press(t, _enter);
      // The name of the lesson.
      expect(find.byType(EditableText), findsOneWidget);
    }

    for (final (name, screen) in <(String, Widget Function(Store))>[
      ('found words', (store) => CheckScreen(draft(store))),
      (
        'typed words',
        (store) => ManualLessonScreen(
          draftId: store.saveManualDraft(null, 'Rain', [
            const ItemInput('aba', translations: {'en': 'one'}),
          ]),
        ),
      ),
    ]) {
      testWidgets(name, (t) async {
        final store = demo();
        await pumpApp(t, store: store, height: 1200, home: screen(store));
        for (final close in ['Cancel', 'Done']) {
          await visit(t, 'aba', close);
          expect(focused(), contains('aba'), reason: close);
          expect(marked(), hasLength(1));
        }
      });
    }

    testWidgets('the words to check', (t) async {
      final store = demo();
      await pumpApp(
        t,
        store: store,
        height: 1200,
        home: CheckScreen(draft(store)),
      );
      await goTo(t, '1 to check');
      await press(t, _enter);
      await press(t, LogicalKeyboardKey.escape);
      expect((focused(), marked().length), ('1 to check', 1));
      await visit(t, '1 to check', 'Done');
      // The button is gone: from the beginning.
      expect(find.text('1 to check'), findsNothing);
      expect(focused(), isNull);
    });

    testWidgets('but not to the field of the name', (t) async {
      final store = demo();
      await pumpApp(
        t,
        store: store,
        height: 1200,
        home: CheckScreen(draft(store)),
      );
      await t.tap(find.byType(EditableText));
      await t.pumpAndSettle();
      expect(t.testTextInput.isVisible, isTrue);
      await t.tap(find.text('aba'));
      await t.pumpAndSettle();
      expect(t.testTextInput.isVisible, isFalse);
      await t.tap(find.text('Cancel'));
      await t.pumpAndSettle();
      expect(t.testTextInput.isVisible, isFalse);
    });
  });

  testWidgets('the focus stays on a button that gets another place', (t) async {
    await pumpApp(t, store: demo(), width: 520, height: 700);
    for (final name in ['Lessons', 'Weather', 'Texts', 'Dialogue']) {
      await goTo(t, name);
      await press(t, _enter);
    }
    await goTo(t, 'Translation');
    double way() =>
        t.getTopLeft(find.text('Delete')).dy -
        t.getTopLeft(find.textContaining('ranslation')).dy;
    expect(way(), lessThan(1));
    await press(t, _enter);
    // One under the other now.
    expect(way(), greaterThan(Sizes.quietButton));
    expect((focused(), marked().length), ('Hide translation', 1));
  });

  group('In a review', () {
    // The cards are random, and one with a voice waits for it for 4 seconds.
    const voice = Duration(seconds: 5);

    Future<void> start(WidgetTester t) async {
      final store = readyStore()
        ..createLesson('Made up', const [
          ItemInput('ako', translations: {'yy': 'one'}),
          ItemInput('beko', translations: {'yy': 'two'}),
          ItemInput('ceko', translations: {'yy': 'three'}),
          ItemInput('deko', translations: {'yy': 'four'}),
        ]);
      await pumpApp(t, store: store, home: const ReviewScreen());
    }

    testWidgets('an answer brings the focus to "Next"', (t) async {
      await start(t);
      await goTo(t, 'I don’t know');
      // The last option.
      await pressBack(t);
      await t.sendKeyDownEvent(_enter);
      await t.pump();
      for (var i = 0; i < 30; i++) {
        await t.pump(const Duration(milliseconds: 100));
        await t.sendKeyRepeatEvent(_enter);
        expect((focused(), marked().length), ('Next', 1), reason: '$i');
      }
      await t.sendKeyUpEvent(_enter);
      await press(t, _enter);
      expect((find.text('Next').evaluate().length, focused()), (0, null));
      await t.pump(voice);
    });

    testWidgets('the key that sends a typed word does not press "Next"', (
      t,
    ) async {
      final store = readyStore();
      final lesson = store.createLesson('Made up', const [
        ItemInput('ako', translations: {'yy': 'one'}),
        ItemInput('beko', translations: {'yy': 'two'}),
      ]);
      await pumpApp(
        t,
        store: store,
        home: ReviewScreen.exercise(
          Exercise.spelling,
          lessonId: lesson,
          cards: exerciseCards(
            Exercise.spelling,
            store.items(lesson),
            mainLanguage: 'yy',
          ),
        ),
      );
      await t.enterText(find.byType(CupertinoTextField), 'wrong');
      await t.sendKeyDownEvent(_enter);
      await t.testTextInput.receiveAction(TextInputAction.done);
      for (var i = 0; i < 10; i++) {
        await t.pump(const Duration(milliseconds: 100));
        await t.sendKeyRepeatEvent(_enter);
      }
      await t.sendKeyUpEvent(_enter);
      await t.pumpAndSettle();
      expect((focused(), marked().length), ('Next', 1));
      await press(t, _enter);
      // The next word is typed at once.
      expect(find.text('Next'), findsNothing);
      expect(t.testTextInput.hasAnyClients, isTrue);
      await t.pump(voice);
    });

    testWidgets('after a finger the focus stays where it is', (t) async {
      await start(t);
      await t.tap(find.text('I don’t know'));
      await t.pumpAndSettle();
      expect(find.text('Next'), findsOneWidget);
      expect((focused(), marked().length), (null, 0));
      await t.pump(voice);
    });
  });

  group('The line is whole', () {
    for (final (name, text) in [
      ('80 characters', longPhrase),
      ('a word of 40 characters', longWord),
    ]) {
      for (final scale in [1.0, 3.0]) {
        for (final (kind, widget, sides, ends)
            in <(String, Widget, double, double)>[
              ('around', AppCard(onTap: () {}, child: Text(text)), 6, 6),
              (
                'in a row',
                RowGroup(children: [AppRow(text, onTap: () {})]),
                8,
                -2,
              ),
              (
                'inside',
                AppButton(text, kind: AppButtonKind.quiet, onTap: () {}),
                0,
                0,
              ),
            ]) {
          testWidgets('$kind, $name, text $scale', (t) async {
            await pumpApp(
              t,
              height: 2400,
              textScale: scale,
              home: page([widget]),
            );
            await press(t, _tab);
            expect(marked(), hasLength(1));
            final button = t.getRect(find.byType(Pressable));
            final line = await lineOf(t);
            expect(
              line.left,
              moreOrLessEquals(button.left - sides, epsilon: 1),
            );
            expect(
              line.right,
              moreOrLessEquals(button.right + sides, epsilon: 1),
            );
            expect(line.top, moreOrLessEquals(button.top - ends, epsilon: 1));
            expect(
              line.bottom,
              moreOrLessEquals(button.bottom + ends, epsilon: 1),
            );
            expect(t.takeException(), isNull);
          });
        }
      }
    }

    for (final scale in [1.0, 1.5, 3.0]) {
      testWidgets('around a word with its sound, text $scale', (t) async {
        await pumpApp(
          t,
          height: 2400,
          textScale: scale,
          home: page([
            RowGroup(
              children: [
                WordRow(
                  ItemInput(longWord, translations: {'yy': longPhrase}),
                  onTap: () {},
                  trailing: SpeakButton(longWord),
                ),
              ],
            ),
          ]),
        );
        await press(t, _tab);
        final row = t.getRect(find.byType(WordRow));
        final line = await lineOf(t);
        expect(line.left, moreOrLessEquals(row.left - 8, epsilon: 1));
        expect(line.right, moreOrLessEquals(row.right + 8, epsilon: 1));

        await press(t, _tab);
        final sound = t.getRect(find.byType(SpeakButton));
        expect(await lineOf(t), rectMoreOrLessEquals(sound, epsilon: 1));
        expect(t.takeException(), isNull);
      });

      testWidgets('around a switch, text $scale', (t) async {
        final store = demo();
        final draft = store.createDraft();
        store.createLesson('Lesson', [ItemInput(longWord)]);
        store.saveDraftWords(
          draft,
          WordsAnswer(
            title: 'Rain',
            words: [
              FoundWord(
                longWord,
                translations: {'en': longPhrase},
                note: '',
                otherTranslations: const {},
                doubt: null,
              ),
            ],
            isComplete: true,
          ),
        );
        await pumpApp(
          t,
          store: store,
          height: 2400,
          textScale: scale,
          home: CheckScreen(draft),
        );
        await goTo(t, 'Add anyway');
        final toggle = t.getRect(find.byType(AppSwitch));
        expect(
          await lineOf(t),
          rectMoreOrLessEquals(toggle.inflate(6), epsilon: 1),
        );
        expect(t.takeException(), isNull);
      });

      testWidgets('clear of the text of a back button, text $scale', (t) async {
        await pumpApp(
          t,
          textScale: scale,
          home: const AppPage(
            title: 'Page',
            leading: NavButton.back('Lessons'),
            children: [],
          ),
        );
        await press(t, _tab);
        final button = t.getRect(find.byType(NavButton));
        final text = t.getRect(
          find.descendant(
            of: find.byType(NavButton),
            matching: find.byType(Text),
          ),
        );
        final line = await lineOf(t);
        expect(line.left, moreOrLessEquals(button.left, epsilon: 1));
        expect(line.right, moreOrLessEquals(text.right + 8, epsilon: 1));
      });
    }
  });
}
