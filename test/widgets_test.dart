import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openpagelex/ai/ai_keys.dart';
import 'package:openpagelex/app_scope.dart';
import 'package:openpagelex/data/backup.dart';
import 'package:openpagelex/theme/theme.dart';
import 'package:openpagelex/widgets/app_button.dart';
import 'package:openpagelex/widgets/app_card.dart';
import 'package:openpagelex/widgets/app_field.dart';
import 'package:openpagelex/widgets/app_icon.dart';
import 'package:openpagelex/widgets/app_page.dart';
import 'package:openpagelex/widgets/dialogs.dart';
import 'package:openpagelex/widgets/glass.dart';
import 'package:openpagelex/widgets/measure_text.dart';
import 'package:openpagelex/widgets/nav_bar.dart';
import 'package:openpagelex/widgets/note.dart';
import 'package:openpagelex/widgets/row_group.dart';
import 'package:openpagelex/widgets/steps.dart';
import 'package:openpagelex/widgets/tab_shell.dart';

import 'helpers.dart';

/// Every shared widget with [text] in every place that takes a text.
Widget everything(String text) => TabShell(
  label: 'Menu',
  tabs: [
    for (final icon in ['sun', 'book', 'gear'])
      AppTab(
        icon,
        text,
        AppPage(
          title: text,
          leading: NavButton.back(text),
          trailing: NavButton(text, onTap: () {}),
          footer: AppButton('Save 12 words', icon: 'book', onTap: () {}),
          children: [
            for (final kind in AppButtonKind.values)
              for (final work in [false, true])
                AppButton(
                  text,
                  kind: kind,
                  icon: 'book',
                  work: work,
                  onTap: () {},
                ),
            AppButton(text, onTap: null),
            Note.good(text),
            Note.warning(text),
            Note.calm(text),
            AppCard(onTap: () {}, child: Text(text)),
            RowGroup(
              children: [
                AppRow(text, value: text, icon: 'book', onTap: () {}),
                for (final selected in [true, false])
                  AppRow(text, value: text, selected: selected, onTap: () {}),
                AppRow(
                  text,
                  subtitle: text,
                  actions: [NavButton.icon('book', text, onTap: () {})],
                ),
              ],
            ),
            AppField(
              label: text,
              controller: TextEditingController(text: text),
              error: text,
            ),
            AppField(label: text, showLabel: false, placeholder: text),
          ],
        ),
      ),
  ],
);

void main() {
  testWidgets('a page begins under its bar, however high the bar is', (
    t,
  ) async {
    for (final height in [100.0, 44.0]) {
      await pumpApp(
        t,
        home: AppPage(
          bar: SizedBox(height: height),
          children: const [Text('First')],
        ),
      );
      await t.pumpAndSettle();
      expect(t.getRect(find.text('First')).top, 40 + height + 12);
    }
  });

  testWidgets('a page that goes on under the button: the tag is there until '
      'the end, a part of a point before it too', (t) async {
    for (final hasMore in [true, false]) {
      await pumpApp(
        t,
        home: AppPage(
          title: 'Page',
          footer: AppButton('Next', onTap: () {}),
          more: hasMore ? (fade: 36, tag: const Text('Tag')) : null,
          children: const [SizedBox(height: 2000)],
        ),
      );
      if (!hasMore) {
        expect(find.text('Tag'), findsNothing);
        expect(fadeOverButton, findsNothing);
        continue;
      }
      final tag = find.ancestor(
        of: find.text('Tag'),
        matching: find.byType(Opacity),
      );
      final page = t
          .state<ScrollableState>(find.byType(Scrollable).first)
          .position;
      for (final (rest, opacity) in [(500.0, 1), (2.0, 1), (.5, 0), (0.0, 0)]) {
        page.jumpTo(page.maxScrollExtent - rest);
        await t.pumpAndSettle();
        expect(t.widget<Opacity>(tag).opacity, opacity, reason: '$rest left');
      }
    }
  });

  for (final brightness in Brightness.values) {
    for (final scale in [1.0, 1.5, 3.12]) {
      for (final text in [longPhrase, longWord]) {
        testWidgets('no overflow: ${text.length} characters, x$scale, '
            '${brightness.name}', (t) async {
          final semantics = t.ensureSemantics();
          await pumpApp(
            t,
            home: everything(text),
            textScale: scale,
            brightness: brightness,
          );
          await expectLater(t, meetsGuideline(iOSTapTargetGuideline));
          await expectLater(t, meetsGuideline(labeledTapTargetGuideline));
          final list = t.state<ScrollableState>(
            find
                .descendant(
                  of: findPage,
                  matching: find.byWidgetPredicate(
                    (w) => w is Scrollable && w.axis == Axis.vertical,
                  ),
                )
                .first,
          );
          // The length of a lazy list is an estimate until its end is built.
          while (list.position.extentAfter > 0) {
            list.position.jumpTo(list.position.pixels + 300);
            await t.pump();
          }
          await t.pumpAndSettle();
          // The last field ends above the buttons and the menu.
          expect(
            t.getBottomLeft(find.byType(AppField).last).dy,
            lessThanOrEqualTo(
              t.getTopLeft(find.byType(AppButton).last).dy + .1,
            ),
          );
          semantics.dispose();
        });
      }
    }
  }

  for (final width in [320.0, 393.0]) {
    testWidgets('titles and big buttons keep words whole, $width pt', (
      t,
    ) async {
      // The default test font is much wider than the real one.
      final font = FontLoader('ShantellSans')
        ..addFont(rootBundle.load('assets/fonts/ShantellSans.ttf'));
      await font.load();
      for (final title in ['Параграфы', 'Настройки']) {
        await pumpApp(
          t,
          width: width,
          textScale: 3,
          home: AppPage(
            title: title,
            navBar: false,
            children: [
              AppButton('Продолжить', icon: 'book', onTap: () {}),
              AppButton(
                'Продолжить',
                kind: AppButtonKind.secondary,
                work: true,
                onTap: () {},
              ),
            ],
          ),
        );
        final texts = t.renderObjectList<RenderParagraph>(
          find.descendant(of: findPage, matching: find.byType(RichText)),
        );
        expect(texts, hasLength(3));
        for (final text in texts) {
          // The minimum width is the width of the longest word.
          expect(
            text.getMinIntrinsicWidth(double.infinity),
            lessThanOrEqualTo(text.constraints.maxWidth),
            reason: text.text.toPlainText(),
          );
        }
      }
    });
  }

  for (final width in [320.0, 393.0]) {
    for (final scale in [1.0, 1.35, 1.6]) {
      testWidgets('a value never splits a word of the title, $width pt, '
          'x$scale', (t) async {
        await pumpApp(
          t,
          width: width,
          textScale: scale,
          home: AppPage(
            title: 'Page',
            children: [
              // The test font is as wide as it is high, so 7 letters are a long word.
              AppRow('Letters of', value: 'Some long value', onTap: () {}),
              const AppRow('Cards', value: '20'),
            ],
          ),
        );
        final title = t.renderObject<RenderParagraph>(
          find.descendant(
            of: find.text('Letters of'),
            matching: find.byType(RichText),
          ),
        );
        expect(
          title.getMinIntrinsicWidth(double.infinity),
          lessThanOrEqualTo(title.constraints.maxWidth),
        );
        expect(
          t.getTopLeft(find.text('20')).dy,
          lessThan(t.getBottomLeft(find.text('Cards')).dy),
          reason: 'a short value stays on the right',
        );
      });
    }
  }

  group('an alert', () {
    Future<void> open(WidgetTester t, String text) async {
      unawaited(
        showAppAlert<void>(
          t.element(find.text('Page')),
          title: text,
          text: text,
          buttons: (context) => [AppButton('OK', onTap: () {})],
        ),
      );
      await t.pumpAndSettle();
    }

    for (final (screen, scale, width, side) in [
      (393.0, 1.0, 310.0, 16.0),
      (393.0, 1.6, 310.0, 16.0),
      (393.0, 1.64, 393.0 - 24, 12.0),
      (393.0, 3.12, 393.0 - 24, 12.0),
      (1024.0, 1.6, 310.0, 16.0),
      (1024.0, 2.0, 620.0, 12.0),
    ]) {
      testWidgets('is $width pt wide on $screen pt, x$scale', (t) async {
        await pumpApp(
          t,
          width: screen,
          textScale: scale,
          home: const Text('Page'),
        );
        await open(t, longPhrase);
        final scroll = find.byType(SingleChildScrollView);
        expect(t.getSize(scroll).width, moreOrLessEquals(width));
        expect(
          t.getTopLeft(find.byType(AppButton)).dx - t.getTopLeft(scroll).dx,
          moreOrLessEquals(side),
        );
      });
    }

    for (final text in [longPhrase, longWord]) {
      testWidgets('no overflow: ${text.length} characters, 320 pt, x3.12', (
        t,
      ) async {
        await pumpApp(t, width: 320, textScale: 3.12, home: const Text('Page'));
        await open(t, text);
        expect(t.takeException(), isNull);
      });
    }
  });

  Finder icon(String name) =>
      find.byWidgetPredicate((w) => w is AppIcon && w.name == name);

  // The test font is as wide as it is high, so 17 letters do not fit next to an icon.
  for (final (title, subtitle, scale, stacked) in [
    ('Save', null, 1.0, false),
    ('Save', null, 1.6, false),
    ('Save', null, 1.7, true),
    ('Seventeenletterss', null, 1.0, true),
    ('Save', 'Seventeenletterssandmore', 1.0, true),
  ]) {
    testWidgets('the icon and the arrow give way to $title, $subtitle, '
        'x$scale', (t) async {
      var taps = 0;
      await pumpApp(
        t,
        width: 393,
        textScale: scale,
        home: AppPage(
          title: 'Page',
          children: [
            AppRow(title, subtitle: subtitle, icon: 'up', onTap: () => taps++),
          ],
        ),
      );
      final row = t.getRect(find.byType(AppRow));
      final up = t.getRect(icon('up'));
      final text = t.getRect(find.text(title));
      expect(up.left, row.left);
      if (stacked) {
        expect(icon('chevron_right'), findsNothing);
        expect(text.topLeft, up.bottomLeft + const Offset(0, Space.s12));
      } else {
        expect(t.getRect(icon('chevron_right')).right, row.right);
        expect(text.left, up.right + Space.s12);
      }
      await t.tapAt(row.centerRight - const Offset(2, 0));
      expect(taps, 1, reason: 'the whole row is tapped');
    });
  }

  // 20 letters do not fit next to the check mark.
  for (final (title, scale, below) in [
    ('Save', 1.0, false),
    ('Save', 1.6, false),
    ('Save', 1.7, true),
    ('Twentyletterslongabc', 1.0, true),
  ]) {
    testWidgets('the check mark gives way to $title, x$scale', (t) async {
      final semantics = t.ensureSemantics();
      await pumpApp(
        t,
        width: 393,
        textScale: scale,
        home: AppPage(
          title: 'Page',
          children: [
            for (final selected in [true, false])
              AppRow(
                title,
                key: ValueKey(selected),
                subtitle: 'Sub',
                selected: selected,
                onTap: () {},
              ),
          ],
        ),
      );
      final chosen = find.byKey(const ValueKey(true));
      final row = t.getRect(chosen);
      final check = t.getRect(stillMark);
      if (below) {
        final text = t.getRect(find.text('Sub').first);
        expect(check.topLeft, text.bottomLeft + const Offset(0, Space.s12));
        expect(check.left, row.left);
      } else {
        expect(check.right, row.right);
        expect(check.center.dy, row.center.dy);
      }
      for (final selected in [true, false]) {
        expect(
          t.getSemantics(find.byKey(ValueKey(selected))),
          isSemantics(
            label: '$title\nSub',
            isButton: true,
            hasSelectedState: true,
            isSelected: selected,
          ),
        );
      }
      semantics.dispose();
    });
  }

  testWidgets('an icon, a value and a check mark together: all in one column '
      'with very large text', (t) async {
    final semantics = t.ensureSemantics();
    await pumpApp(
      t,
      width: 393,
      textScale: 1.7,
      home: AppPage(
        title: 'Page',
        children: [
          AppRow('Save', value: 'On', icon: 'up', selected: true, onTap: () {}),
        ],
      ),
    );
    final parts = [
      for (final part in [
        icon('up'),
        find.text('Save'),
        find.text('On'),
        stillMark,
      ])
        t.getRect(part),
    ];
    for (final (i, part) in parts.indexed) {
      expect(part.left, parts.first.left);
      if (i > 0) expect(part.top, greaterThanOrEqualTo(parts[i - 1].bottom));
    }
    expect(
      t.getSemantics(find.byType(AppRow)),
      isSemantics(label: 'Save\nOn', isSelected: true),
    );
    semantics.dispose();
  });

  testWidgets('a value with a word wider than half of the row goes under the '
      'title', (t) async {
    await pumpApp(
      t,
      home: AppPage(
        title: 'Page',
        children: [AppRow('Set', value: 'Automatically', onTap: () {})],
      ),
    );
    expect(
      t.getTopLeft(find.text('Automatically')),
      t.getBottomLeft(find.text('Set')),
    );
  });

  // In a line of 285 pt; the test font is as wide as it is high.
  for (final (name, text, scale, size) in [
    ('a word that fits keeps its size', 'Save it', 2.0, 34.0),
    ('a long word is smaller', 'Automatically so', 3.12, 284 / 13),
    ('40 letters', longWord, 1.0, 11.0),
    ('200 letters stop at the smallest size', longWord * 5, 3.12, 11.0),
    ('small text does not grow', longWord * 5, 0.5, 8.5),
    ('a name goes on in the next line', 'made-up-and-very-long', 3.12, 53.04),
    ('a name does not hide a long word', 'a-b Automatically', 3.12, 284 / 13),
    // A space that is not a break makes them parts of one long word.
    for (final text in [
      '0\u00a0из\u00a024.',
      'aaaaaa\u00a00:57.',
      '(3\u00a0из\u00a010),',
    ])
      ('$text is not a name', text, 3.12, 284 / text.length),
    for (final name in ['made-up-3', 'x-3.1-tts.'])
      ('$name is a name', name, 3.12, 53.04),
  ]) {
    testWidgets('text that fits: $name', (t) async {
      await pumpApp(
        t,
        textScale: scale,
        home: Center(
          child: SizedBox(
            width: 285,
            child: FittingText(text, style: AppText.body, width: 285),
          ),
        ),
      );
      final paragraph = t.renderObject<RenderParagraph>(
        find.descendant(of: find.text(text), matching: find.byType(RichText)),
      );
      expect(
        paragraph.textScaler.scale(17),
        moreOrLessEquals(size, epsilon: .1),
      );
      expect(t.takeException(), isNull);
    });
  }

  // The test font is as wide as it is high. Next to the text is the icon until x1.6.
  for (final (name, failure, text, scale, size) in [
    ('that fits keeps its size', 'Not saved.', 'Try it', 1.0, 15.0),
    ('of the text', 'Not saved.', 'Automatically', 3.12, (296 - 1) / 13),
    ('of the failure', 'Automatically', 'Try it', 3.12, (296 - 1) / 13),
    ('next to the icon', 'Automatically', '', 1.5, (296 - 37.5 - 8 - 1) / 13),
  ]) {
    testWidgets('both parts of a note have the size for the longest word: '
        '$name', (t) async {
      await pumpApp(
        t,
        textScale: scale,
        home: Center(child: Note.failure(failure, text)),
      );
      final paragraph = t.renderObject<RenderParagraph>(
        find.descendant(of: find.byType(Note), matching: find.byType(RichText)),
      );
      expect(paragraph.text.toPlainText(), '$failure $text');
      expect(
        paragraph.textScaler.scale(AppText.sub.fontSize!),
        moreOrLessEquals(size, epsilon: .1),
      );
      expect(t.takeException(), isNull);
    });
  }

  for (final (width, limit) in [(320.0, 1.7 * 320 / 393), (393.0, 1.7)]) {
    testWidgets('every kind of button limits its text growth, $width pt', (
      t,
    ) async {
      await pumpApp(
        t,
        width: width,
        textScale: 3,
        home: Column(
          children: [
            for (final kind in AppButtonKind.values)
              AppButton('Continue', kind: kind, onTap: () {}),
          ],
        ),
      );
      final texts = t.renderObjectList<RenderParagraph>(
        find.descendant(
          of: find.byType(AppButton),
          matching: find.byType(RichText),
        ),
      );
      expect(texts, hasLength(AppButtonKind.values.length));
      for (final text in texts) {
        expect(text.textScaler.scale(10), moreOrLessEquals(limit * 10));
      }
    });
  }

  group('the title of the navigation line stays clear of the buttons', () {
    /// The large title is not here, so [title] is found once.
    Future<RenderParagraph> pumpBar(
      WidgetTester t,
      String title, {
      NavButton? leading,
      NavButton? trailing,
      double width = 320,
    }) async {
      await pumpApp(
        t,
        width: width,
        textScale: 3,
        home: Align(
          alignment: Alignment.topCenter,
          child: NavBar(
            title: title,
            showTitle: true,
            leading: leading,
            trailing: trailing,
          ),
        ),
      );
      final text = t.getRect(find.text(title));
      for (final button in find.byType(NavButton).evaluate()) {
        final rect = t.getRect(find.byWidget(button.widget));
        expect(
          rect.center.dx < text.center.dx
              ? text.left - rect.right
              : rect.left - text.right,
          greaterThanOrEqualTo(Space.s8 - .01),
          reason: '$title, $width pt',
        );
      }
      return t.renderObject(
        find.descendant(of: find.text(title), matching: find.byType(RichText)),
      );
    }

    for (final title in [longPhrase, longWord]) {
      testWidgets('${title.length} characters', (t) async {
        final back = NavButton.back('$title back');
        final next = NavButton('$title next', onTap: () {});
        for (final trailing in [next, null]) {
          final text = await pumpBar(
            t,
            title,
            leading: back,
            trailing: trailing,
          );
          expect(text.didExceedMaxLines, isTrue);
          expect(text.textScaler.scale(10), 15);
          expect(find.text('Back'), findsOne);
        }
      });
    }

    // On some of these widths a centered title ends right next to the button.
    testWidgets('a short title', (t) async {
      for (var width = 320.0; width <= 345; width++) {
        await pumpBar(
          t,
          'Page',
          width: width,
          trailing: NavButton('Next', onTap: () {}),
        );
      }
    });
  });

  for (final width in [200.0, 256.0, 288.0]) {
    testWidgets('a bold word keeps the mark after it, $width pt', (t) async {
      await t.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(3.12)),
            child: Center(
              child: SizedBox(
                width: width,
                child: const MarkedText('Open Settings, then *Accessibility*.'),
              ),
            ),
          ),
        ),
      );
      final text = t.renderObject<RenderParagraph>(find.byType(RichText));
      expect(
        text.getMinIntrinsicWidth(double.infinity),
        lessThanOrEqualTo(width),
      );
    });
  }

  testWidgets('the back button says what it does', (t) async {
    final semantics = t.ensureSemantics();
    await pumpApp(
      t,
      width: 393,
      home: const AppPage(
        title: 'Page',
        leading: NavButton.back('Lessons'),
        children: [],
      ),
    );
    expect(
      t.getSemantics(find.text('Lessons')),
      isSemantics(label: 'Lessons', hint: 'Back', isButton: true),
    );
    semantics.dispose();
  });

  for (final (locale, back) in [('en', 'Back'), ('ru', 'Назад')]) {
    testWidgets('the back button says "$back" once', (t) async {
      t.platformDispatcher.localesTestValue = [Locale(locale)];
      final semantics = t.ensureSemantics();
      await pumpApp(
        t,
        home: AppPage(
          title: 'Page',
          leading: NavButton.back(back),
          children: const [],
        ),
      );
      expect(
        t.getSemantics(find.text(back)),
        isSemantics(label: back, hint: '', isButton: true),
      );
      semantics.dispose();
    });
  }

  testWidgets('a page is read from its bar to its bottom buttons', (t) async {
    final semantics = t.ensureSemantics();
    Future<void> open({
      NavButton? leading,
      NavButton? trailing,
      Widget? footer,
    }) => pumpApp(
      t,
      width: 393,
      home: AppPage(
        title: 'Page',
        leading: leading,
        trailing: trailing,
        footer: footer,
        children: const [Text('First'), SizedBox(height: 1000), Text('Last')],
      ),
    );
    const back = NavButton.back('Lessons');
    final edit = NavButton('Edit', onTap: () {});
    final save = AppButton('Save', onTap: () {});

    await open(
      leading: back,
      trailing: edit,
      footer: Column(
        children: [
          save,
          AppButton('Cancel', onTap: () {}),
        ],
      ),
    );
    expect(readingOrder(t), [
      'Lessons',
      'Edit',
      'Page',
      'First',
      'Save',
      'Cancel',
    ]);
    // Now the title is in the bar too.
    await t.drag(find.byType(CustomScrollView), const Offset(0, -20));
    await t.pumpAndSettle();
    expect(t.widget<NavBar>(find.byType(NavBar)).showTitle, isTrue);
    expect(readingOrder(t).where((label) => label == 'Page'), hasLength(1));
    await scrollTo(t, find.text('Last'));
    expect(readingOrder(t), ['Lessons', 'Edit', 'Last', 'Save', 'Cancel']);

    // A lone button is still a button.
    await t.pumpWidget(const SizedBox());
    await open(leading: back, footer: save);
    expect(readingOrder(t), ['Lessons', 'Page', 'First', 'Save']);
    for (final label in ['Lessons', 'Save']) {
      expect(
        t.getSemantics(find.text(label)),
        isSemantics(label: label, isButton: true, hasTapAction: true),
      );
    }

    // Without buttons there are no empty groups to stop at.
    await open();
    expect(readingOrder(t), ['Page', 'First']);
    expect(
      find.semantics.byPredicate(
        (node) => node.sortKey != null && !node.hasChildren,
      ),
      findsNothing,
    );
    semantics.dispose();
  });

  testWidgets('a disabled button does nothing and says so', (t) async {
    final semantics = t.ensureSemantics();
    await pumpApp(
      t,
      home: const AppPage(
        title: 'Page',
        children: [AppButton('Save', onTap: null)],
      ),
    );
    expect(
      t.getSemantics(find.text('Save')),
      isSemantics(
        label: 'Save',
        isButton: true,
        hasEnabledState: true,
        isEnabled: false,
      ),
    );
    semantics.dispose();
  });

  testWidgets('rows and a button inside a row are read separately', (t) async {
    final semantics = t.ensureSemantics();
    await pumpApp(
      t,
      home: AppPage(
        title: 'Page',
        children: [
          RowGroup(
            children: [
              const AppRow('Cards', value: '20'),
              AppRow(
                'Word',
                actions: [NavButton.icon('book', 'Play', onTap: () {})],
                onTap: () {},
              ),
            ],
          ),
        ],
      ),
    );
    expect(t.getSemantics(find.text('Cards')).label, 'Cards\n20');
    expect(t.getSemantics(find.text('Word')).label, 'Word');
    expect(find.bySemanticsLabel('Play'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('the field is read with its label and error', (t) async {
    final semantics = t.ensureSemantics();
    await pumpApp(
      t,
      home: const AppPage(
        title: 'Page',
        children: [AppField(label: 'API key', error: 'Wrong key')],
      ),
    );
    final node = t.getSemantics(find.byType(AppField));
    expect(node.label, allOf(contains('API key'), contains('Wrong key')));
    semantics.dispose();
  });

  group('floating panels', () {
    Widget page({int rows = 30}) => AppPage(
      title: 'Page',
      footer: AppButton('Save', onTap: () {}),
      children: [for (var i = 0; i < rows; i++) AppRow('Row $i')],
    );
    double lateTitle(WidgetTester t) => t
        .widget<AnimatedOpacity>(
          find.ancestor(
            of: find.text('Page').last,
            matching: find.byType(AnimatedOpacity),
          ),
        )
        .opacity;
    List<bool> shown(WidgetTester t) => [
      for (final glass in t.widgetList<Glass>(find.byType(Glass)))
        glass.strength == null ? glass.visible : glass.strength!.value == 1,
    ];

    testWidgets('show up only over content', (t) async {
      await pumpApp(t, home: page());
      expect(shown(t), [false, true]);
      expect(lateTitle(t), 0);

      await t.drag(findPage, const Offset(0, -300));
      await t.pumpAndSettle();
      expect(shown(t), [true, true]);
      expect(lateTitle(t), 1);

      await t.drag(findPage, const Offset(0, -5000));
      await t.pumpAndSettle();
      expect(shown(t), [true, false]);
      expect(
        t.getBottomLeft(find.text('Row 29')).dy,
        lessThan(t.getTopLeft(find.byType(AppButton)).dy),
      );
    });

    for (final reduce in [false, true]) {
      testWidgets('at the top follow the page in the same frame, '
          'less transparency: $reduce', (t) async {
        t.binding.defaultBinaryMessenger.setMockStreamHandler(
          const EventChannel('openpagelex/reduce_transparency'),
          MockStreamHandler.inline(onListen: (_, sink) => sink.success(reduce)),
        );
        var builds = 0;
        await pumpApp(
          t,
          home: AppPage(
            title: 'Page',
            children: [
              Builder(
                builder: (_) {
                  builds++;
                  return const SizedBox(height: 3000);
                },
              ),
            ],
          ),
        );
        final top = find.byWidgetPredicate((w) => w is Glass && !w.softTop);

        /// Of the panel itself, without its soft edge.
        ({String filter, double alpha})? look() {
          final fill = find.descendant(
            of: top,
            matching: find.byType(ColoredBox),
          );
          if (fill.evaluate().isEmpty) return null;
          final blur = find.ancestor(
            of: fill,
            matching: find.byType(BackdropFilter),
          );
          return (
            filter: blur.evaluate().isEmpty
                ? ''
                : '${t.widget<BackdropFilter>(blur).filter}',
            alpha: t.widget<ColoredBox>(fill).color.a,
          );
        }

        final scroll = t.state<ScrollableState>(find.byType(Scrollable));
        final full = reduce ? 1 : .8;
        expect(look(), isNull);
        final before = builds;
        for (final (offset, part) in [
          (6.0, .5),
          (12.0, 1.0),
          (0.0, 0.0),
          (400.0, 1.0),
          (6.0, .5),
        ]) {
          scroll.position.jumpTo(offset);
          await t.pump();
          final sigma = (Sizes.blur * part).toStringAsFixed(1);
          expect(
            look(),
            part == 0
                ? isNull
                : isA<({String filter, double alpha})>()
                      .having(
                        (look) => look.alpha,
                        'alpha',
                        moreOrLessEquals(full * part, epsilon: .001),
                      )
                      .having(
                        (look) => look.filter,
                        'filter',
                        reduce ? '' : contains('blur($sigma, $sigma'),
                      ),
            reason: '$offset pt',
          );
        }
        expect(builds, before);
      }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));
    }

    testWidgets('at the bottom come and go by themselves', (t) async {
      await pumpApp(
        t,
        home: AppPage(
          title: 'Page',
          footer: AppButton('Save', onTap: () {}),
          children: const [SizedBox(height: 3000)],
        ),
      );
      final fill = find.descendant(
        of: find.byWidgetPredicate((w) => w is Glass && w.softTop),
        matching: find.byType(ColoredBox),
      );
      double alpha() => t.widget<ColoredBox>(fill).color.a;
      expect(alpha(), moreOrLessEquals(.8, epsilon: .001));
      final scroll = t.state<ScrollableState>(find.byType(Scrollable));
      scroll.position.jumpTo(scroll.position.maxScrollExtent);
      await t.pump();
      expect(alpha(), moreOrLessEquals(.8, epsilon: .001));
      await t.pump(const Duration(milliseconds: 100));
      expect(alpha(), moreOrLessEquals(.4, epsilon: .001));
      await t.pump(const Duration(milliseconds: 100));
      expect(fill, findsNothing);
    });

    testWidgets('stay clear over a short page', (t) async {
      await pumpApp(t, home: page(rows: 1));
      expect(shown(t), [false, false]);
      expect(find.byType(BackdropFilter), findsNothing);
    });

    testWidgets('buttons stay above the keyboard', (t) async {
      await pumpApp(t, home: page());
      t.view
        ..viewInsets = const FakeViewPadding(bottom: 250)
        ..padding = const FakeViewPadding(top: 40);
      await t.pumpAndSettle();
      expect(
        t.getBottomLeft(find.byType(AppButton)).dy,
        lessThanOrEqualTo(640 - 250),
      );
    });

    testWidgets('are solid with reduced transparency', (t) async {
      final store = newStore();
      Future<void> pump({required bool reduce}) => t.pumpWidget(
        AppTheme(
          colors: darkColors,
          child: AppScopeData(
            now: DateTime.now,
            day: 0,
            store: store,
            photos: testPhotos(store),
            backup: Backup(newFolder(), store),
            languages: testLanguages,
            keys: const AiKeys(),
            ai: testAi(),
            speech: testSpeech(store),
            sounds: testSounds(store),
            haptics: testHaptics(store),
            hasVoice: true,
            postponedBecause: null,
            hasSystemVoice: true,
            phoneReducesMotion: false,
            reduceMotion: false,
            reduceTransparency: reduce,
            child: Glass(
              softTop: true,
              tint: darkColors.glass,
              solid: darkColors.sheet,
            ),
          ),
        ),
      );
      await pump(reduce: false);
      expect(find.byType(BackdropFilter), findsWidgets);
      await pump(reduce: true);
      expect(find.byType(BackdropFilter), findsNothing);
      expect(
        t.widget<ColoredBox>(find.byType(ColoredBox)).color,
        darkColors.sheet,
      );
    });
  });
}
