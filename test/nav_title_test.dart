import 'package:flutter/cupertino.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openpagelex/data/models.dart';
import 'package:openpagelex/l10n/app_localizations.dart';
import 'package:openpagelex/screens/crop.dart';
import 'package:openpagelex/screens/lesson.dart';
import 'package:openpagelex/theme/theme.dart';
import 'package:openpagelex/widgets/measure_text.dart';
import 'package:openpagelex/widgets/nav_bar.dart';

import 'helpers.dart';

/// Apart from the other tests of widgets: a loaded font stays until the file ends.
void main() {
  // The test font is much wider than a real one and equally wide in bold.
  setUpAll(() async {
    final font = rootBundle.load('assets/fonts/ShantellSans.ttf');
    for (final family in ['CupertinoSystemText', 'CupertinoSystemDisplay']) {
      await (FontLoader(family)..addFont(font)).load();
    }
  });

  void useBoldText(WidgetTester t, bool isBold) =>
      t.platformDispatcher.accessibilityFeaturesTestValue =
          FakeAccessibilityFeatures(boldText: isBold);

  group('a title that is read aloud is always whole', () {
    final cancel = NavButton('Cancel', onTap: () {});
    final done = NavButton('Done', strong: true, onTap: () {});

    /// Returns whether [title] is under the buttons.
    Future<bool> pumpBar(
      WidgetTester t,
      String title, {
      NavButton? trailing,
      double width = 320,
      double textScale = 1,
      bool readAloud = true,
    }) async {
      await pumpApp(
        t,
        width: width,
        textScale: textScale,
        home: Align(
          alignment: Alignment.topCenter,
          child: NavBar(
            title: title,
            showTitle: true,
            readAloud: readAloud,
            leading: cancel,
            trailing: trailing,
          ),
        ),
      );
      final text = t.getRect(find.text(title));
      final bar = t.getRect(find.byType(NavBar));
      final isBelow = text.top >= bar.top + Sizes.navBar;
      final paragraph = t.renderObject<RenderParagraph>(
        find.descendant(of: find.text(title), matching: find.byType(RichText)),
      );
      final reason = '$title, $width pt, x$textScale';
      expect(paragraph.didExceedMaxLines, !readAloud, reason: reason);
      expect(
        bar.height,
        Sizes.navBar + (isBelow ? text.height : 0),
        reason: reason,
      );
      if (isBelow) {
        expect(text.center.dx, moreOrLessEquals(width / 2), reason: reason);
      }
      return isBelow;
    }

    // On some of these widths the title takes all the room between the buttons.
    for (final isBold in [false, true]) {
      testWidgets('on every width, bold text: $isBold', (t) async {
        useBoldText(t, isBold);
        for (final scale in [1.0, 1.3, 3.0]) {
          final below = {
            for (var width = 280.0; width <= 600; width += 5.3)
              await pumpBar(
                t,
                'Rename this lesson',
                trailing: done,
                width: width,
                textScale: scale,
              ),
          };
          expect(below, {true, false}, reason: 'x$scale');
        }
      });
    }

    testWidgets('with one button and in several lines', (t) async {
      expect(await pumpBar(t, 'Проверка 3 из 12', width: 393), isFalse);
      expect(await pumpBar(t, 'Проверка 3 из 12', textScale: 3), isTrue);
      for (final title in [longPhrase, longWord]) {
        expect(await pumpBar(t, title, trailing: done, textScale: 3), isTrue);
      }
    });

    testWidgets('but not when the page has it too', (t) async {
      expect(
        await pumpBar(t, longPhrase, trailing: done, readAloud: false),
        isFalse,
      );
    });
  });

  for (final locale in AppLocalizations.supportedLocales) {
    testWidgets('no label of a panel is cut off, $locale', (t) async {
      final l10n = lookupAppLocalizations(locale);
      for (final isBold in [false, true]) {
        useBoldText(t, isBold);
        for (final scale in [1.0, 1.1, 1.2, 1.3, 1.4, 1.5]) {
          for (final (leading, title, trailing) in [
            (l10n.cancel, l10n.word, l10n.done),
            (l10n.close, l10n.checkStep(3, 12), null),
            (l10n.cancel, l10n.rename, l10n.done),
          ]) {
            await pumpApp(
              t,
              textScale: scale,
              home: Center(
                child: SizedBox(
                  width: 320 - 2 * Space.s8, // As in [AppSheet].
                  child: NavBar(
                    leading: NavButton(leading, onTap: () {}),
                    title: title,
                    showTitle: true,
                    readAloud: true,
                    trailing: trailing == null
                        ? null
                        : NavButton(trailing, strong: true, onTap: () {}),
                  ),
                ),
              ),
            );
            final cut = [
              for (final p in t.renderObjectList<RenderParagraph>(
                find.descendant(
                  of: find.byType(NavBar),
                  matching: find.byType(RichText),
                ),
              ))
                if (p.didExceedMaxLines) p.text.toPlainText(),
            ];
            expect(cut, isEmpty, reason: 'x$scale, bold text: $isBold');
          }
        }
      }
    });
  }

  for (final locale in AppLocalizations.supportedLocales) {
    testWidgets('a back button is always whole, $locale', (t) async {
      t.platformDispatcher.localesTestValue = [locale];
      final l10n = lookupAppLocalizations(locale);
      final semantics = t.ensureSemantics();

      /// Returns what the button says.
      Future<String> pumpBack(
        String label,
        double scale, {
        String title = 'Page',
        bool readAloud = false,
        double width = 320,
      }) async {
        await pumpApp(
          t,
          width: width,
          textScale: scale,
          home: Align(
            alignment: Alignment.topCenter,
            child: NavBar(
              leading: NavButton.back(label),
              title: title,
              showTitle: true,
              readAloud: readAloud,
            ),
          ),
        );
        final text = find.descendant(
          of: find.byType(NavButton),
          matching: find.byType(RichText),
        );
        final paragraph = t.renderObject<RenderParagraph>(text.last);
        final shown = paragraph.text.toPlainText();
        expect(paragraph.didExceedMaxLines, isFalse, reason: shown);
        expect(
          t.getSemantics(find.text(shown)),
          isSemantics(
            label: shown,
            hint: shown == l10n.back ? '' : l10n.back,
            isButton: true,
          ),
        );
        return shown;
      }

      for (final isBold in [false, true]) {
        useBoldText(t, isBold);
        for (final scale in [1.0, 1.5, 3.1]) {
          for (final long in [longPhrase, longWord]) {
            expect(await pumpBack(long, scale), l10n.back);
          }
          // It fits at every size.
          expect(await pumpBack('Abc', scale), 'Abc');
        }
        expect(await pumpBack(l10n.exercises, 1, width: 393), l10n.exercises);
        expect(await pumpBack(l10n.exercises, 3.1), l10n.back);
      }

      // The title takes the room that the short button leaves: it stays in the line.
      useBoldText(t, false);
      const title = 'Page 3 of 12';
      await pumpBack(longPhrase, 1.4, title: title, readAloud: true);
      expect(t.getSize(find.byType(NavBar)).height, Sizes.navBar);
      // Without a title in the line there is more room for the button.
      expect(
        await pumpBack(l10n.exercises, 3.1, title: longPhrase, readAloud: true),
        l10n.exercises,
      );
      semantics.dispose();
    });
  }

  testWidgets('bold text of the system is measured as it is shown', (t) async {
    final widths = <double>[];
    for (final isBold in [false, true]) {
      useBoldText(t, isBold);
      await pumpApp(
        t,
        home: const Center(child: Text('Rename', style: AppText.body)),
      );
      final text = find.text('Rename');
      final measured = measureText(t.element(text), 'Rename', AppText.body);
      expect(measured.line, moreOrLessEquals(t.getSize(text).width));
      widths.add(measured.line);
    }
    expect(widths.last, greaterThan(widths.first));
  });

  for (final locale in AppLocalizations.supportedLocales) {
    final l10n = lookupAppLocalizations(locale);

    void expectTitle(WidgetTester t, String title, {required bool isBelow}) {
      final text = find.descendant(
        of: find.byType(NavBar).last,
        matching: find.text(title),
      );
      final paragraph = t.renderObject<RenderParagraph>(
        find.descendant(of: text, matching: find.byType(RichText)),
      );
      expect(paragraph.didExceedMaxLines, isFalse);
      expect(
        t.getRect(text).top >= t.getRect(find.text(l10n.cancel)).bottom,
        isBelow,
      );
      final headers = find.semantics.byPredicate(
        (node) => node.label == title && node.flagsCollection.isHeader,
      );
      expect(headers, findsOne);
      // Not the whole panel.
      expect(headers.evaluate().single.rect.size, t.getSize(text));
    }

    for (final scale in [1.0, 3.1]) {
      // The shortest English titles always fit.
      final isLarge = scale > 1 && locale.languageCode == 'ru';

      testWidgets('titles of the panels are whole, $locale x$scale', (t) async {
        t.platformDispatcher.localesTestValue = [locale];
        final store = readyStore();
        final id = store.createLesson('Lesson 1', const [
          ItemInput('aba', translations: {'yy': 'one'}),
        ]);
        await pumpApp(
          t,
          store: store,
          home: LessonScreen(id),
          textScale: scale,
        );
        await tapOn(t, find.text('aba'));
        expectTitle(t, l10n.word, isBelow: isLarge);
        t.view.viewInsets = const FakeViewPadding(bottom: 300);
        await t.pumpAndSettle();
        expectTitle(t, l10n.word, isBelow: isLarge);
        t.view.viewInsets = FakeViewPadding.zero;
        await tapOn(t, find.text(l10n.cancel));

        await tapOn(t, find.bySemanticsLabel(l10n.lessonActions));
        await t.ensureVisible(find.text(l10n.rename));
        await t.pumpAndSettle();
        await tapOn(t, find.text(l10n.rename));
        // In Russian it does not fit even at the usual size.
        final isBelow = scale > 1 || locale.languageCode == 'ru';
        expectTitle(t, l10n.rename, isBelow: isBelow);
        t.view.viewInsets = const FakeViewPadding(bottom: 300);
        await t.pumpAndSettle();
        expectTitle(t, l10n.rename, isBelow: isBelow);
      });

      testWidgets('the title of the crop is whole, $locale x$scale', (t) async {
        t.platformDispatcher.localesTestValue = [locale];
        final store = readyStore();
        final photos = testPhotos(
          store,
          picker: FakePicker()..pictures.add(testPicture()),
        );
        final id = await t.runAsync(() => photos.pick(.gallery));
        await pumpApp(
          t,
          store: store,
          photos: photos,
          home: Builder(
            builder: (context) => CupertinoButton(
              child: const Text('open'),
              onPressed: () => Navigator.push(
                context,
                CupertinoPageRoute<void>(
                  builder: (_) => CropScreen(photos.of(id!).single),
                ),
              ),
            ),
          ),
          textScale: scale,
        );
        await t.tap(find.text('open'));
        await settlePhotos(t);
        expectTitle(t, l10n.crop, isBelow: isLarge);
      });
    }
  }
}
