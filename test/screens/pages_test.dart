import 'dart:async';
import 'dart:math';

import 'package:flutter/cupertino.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openpagelex/data/draft_photos.dart';
import 'package:openpagelex/data/models.dart';
import 'package:openpagelex/data/pdf.dart';
import 'package:openpagelex/data/store.dart';
import 'package:openpagelex/l10n/app_localizations.dart';
import 'package:openpagelex/screens/pages.dart';
import 'package:openpagelex/screens/photos.dart';
import 'package:openpagelex/theme/theme.dart';
import 'package:openpagelex/widgets/app_button.dart';
import 'package:openpagelex/widgets/file_face.dart';
import 'package:openpagelex/widgets/nav_bar.dart';
import 'package:openpagelex/widgets/row_group.dart';

import '../helpers.dart';

void main() {
  late Store store;
  late FakePicker picker;
  late DraftPhotos photos;
  late FakePdf pdf;
  late FakeMotor motor;

  void prepare() {
    store = readyStore();
    picker = FakePicker();
    photos = testPhotos(store, picker: picker);
    pdf = FakePdf();
    motor = FakeMotor();
  }

  Future<void> open(
    WidgetTester t, {
    double width = 393,
    double height = 800,
    double textScale = 1,
    Brightness brightness = Brightness.light,
  }) => pumpApp(
    t,
    store: store,
    photos: photos,
    width: width,
    height: height,
    textScale: textScale,
    brightness: brightness,
  );

  /// Also waits for the pages that are seen.
  Future<void> settle(WidgetTester t) async {
    await settlePhotos(t);
    final loading = find.bySemanticsLabel(RegExp(r'(Loading|Загружается)$'));
    for (var i = 0; i < 200 && loading.evaluate().isNotEmpty; i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)),
      );
      await t.pump();
    }
    await t.pumpAndSettle();
  }

  /// Preparing reads a real file, also for a page that was not saved: no ring tells about it.
  Future<void> waitUntil(WidgetTester t, bool Function() isDone) async {
    for (var i = 0; i < 2000 && !isDone(); i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)),
      );
      await t.pump();
    }
    await t.pumpAndSettle();
  }

  Future<void> tap(WidgetTester t, Finder finder) async {
    await scrollTo(t, finder);
    await t.tap(finder);
    await settle(t);
  }

  /// Opens the panel on "Today" and chooses the third row in it. [isSettled] is false to look at the
  /// first moments of the screen.
  Future<void> choosePdf(WidgetTester t, {bool isSettled = true}) async {
    await tapOn(t, find.widgetWithText(AppButton, 'Add pages'));
    final row = find.widgetWithText(AppRow, 'Choose from a PDF');
    await scrollTo(t, row);
    await t.tap(row);
    if (isSettled) await settle(t);
  }

  Finder page(int number, {int of = 12}) =>
      find.bySemanticsLabel('Page $number of $of');
  Finder place(int number) =>
      find.bySemanticsLabel('Page $number is marked. Show it');
  Finder add(String label) => find.widgetWithText(AppButton, label);

  /// A draft with [count] photos whose screen is open.
  Future<int> openDraftWith(WidgetTester t, int count) async {
    picker.pictures.addAll([for (var i = 0; i < count; i++) testPicture()]);
    final id = await t.runAsync(() => photos.pick(.gallery));
    await t.runAsync(() => photos.prepare(id!));
    await open(t);
    await tap(t, find.text('Continue draft'));
    expect(find.byType(PhotosScreen), findsOneWidget);
    return id!;
  }

  /// Every word of the text of [finder] is in one line.
  void expectWhole(WidgetTester t, Finder finder) {
    final paragraph = t.renderObject<RenderParagraph>(
      find.descendant(
        of: finder,
        matching: find.byType(RichText),
        matchRoot: true,
      ),
    );
    expect(
      paragraph.getMinIntrinsicWidth(double.infinity),
      lessThanOrEqualTo(paragraph.constraints.maxWidth),
      reason: paragraph.text.toPlainText(),
    );
  }

  Future<void> choosePdfForDraft(WidgetTester t) async {
    await tap(t, find.text('Add more'));
    await tap(t, find.text('Choose from a PDF'));
  }

  testWidgets('marked pages become a new draft in the order of the file', (
    t,
  ) async {
    prepare();
    await open(t);
    await choosePdf(t);
    expect(find.text(FakePdf.name), findsOneWidget);
    expect(find.textContaining('12\u00a0pages'), findsOneWidget);
    expect(find.text('Mark the pages'), findsOneWidget);
    expect(find.text('Up to 4'), findsOneWidget);
    expect(t.widget<AppButton>(add('Add')).onTap, isNull);

    await tap(t, page(3));
    expect(find.text('1 marked'), findsOneWidget);
    expect(find.text('You can add 3 more'), findsOneWidget);
    await tap(t, page(1));
    await tap(t, page(2));
    await tap(t, page(2));
    expect(place(2), findsNothing);
    expect(t.getCenter(place(1)).dx, lessThan(t.getCenter(place(3)).dx));
    expect(store.drafts(), isEmpty);

    await tap(t, add('Add 2\u00a0pages'));
    expect(find.byType(PagesScreen), findsNothing);
    expect(find.byType(PhotosScreen), findsOneWidget);
    expect(pdf.calls.where((c) => c.startsWith('save')), [
      'save 1 0',
      'save 1 2',
    ]);
    expect(pdf.calls.last, 'close 1');
    expect(find.bySemanticsLabel('Crop photo 2'), findsOneWidget);
    expect(t.widget<AppButton>(add('Next')).onTap, isNotNull);

    // "Back" does not lead to the pages.
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.text('Continue draft'), findsOneWidget);
    expect(photos.of(store.drafts().single.id), hasLength(2));
  });

  group('nothing changes when', () {
    testWidgets('the window of the system is closed', (t) async {
      prepare();
      pdf.isCancelled = true;
      await open(t);
      await choosePdf(t);
      expect(find.byType(PagesScreen), findsNothing);
      expect(store.drafts(), isEmpty);
    });

    for (final (way, close) in <(String, Future<void> Function(WidgetTester))>[
      ('"Cancel"', (t) => t.tap(find.text('Cancel'))),
      ('"back"', (t) => t.binding.handlePopRoute()),
      ('a swipe from the edge', swipeBack),
    ]) {
      testWidgets('the pages are closed with $way', (t) async {
        prepare();
        await open(t);
        await choosePdf(t);
        await tap(t, page(1));
        await close(t);
        await t.pumpAndSettle();
        expect(find.byType(PagesScreen), findsNothing);
        expect(store.drafts(), isEmpty);
        expect(pdf.calls.last, 'close 1');
      });
    }

    testWidgets('the pages for a draft are closed', (t) async {
      prepare();
      final id = await openDraftWith(t, 2);
      final before = photos.of(id);
      await choosePdfForDraft(t);
      await tap(t, page(1));
      await tap(t, find.text('Cancel'));
      expect(find.byType(PhotosScreen), findsOneWidget);
      expect(photos.of(id), before);
      expect(pdf.calls.last, 'close 1');
    });
  });

  group('the limit counts the draft:', () {
    for (final (have, first, full) in [
      (0, 'Up to 4', '4 of 4 marked'),
      (1, 'Up to 3. 1 already in the draft', '3 of 3 marked'),
      (3, 'Only 1. 3 already in the draft', '1 of 1 marked'),
    ]) {
      testWidgets('$have photos', (t) async {
        prepare();
        if (have == 0) {
          await open(t);
          await choosePdf(t);
        } else {
          await openDraftWith(t, have);
          await choosePdfForDraft(t);
        }
        expect(find.text(first), findsOneWidget);
        final room = maxPhotos - have;
        for (var i = 1; i <= room; i++) {
          await tap(t, page(i));
        }
        expect(find.text(full), findsOneWidget);
        expect(find.textContaining('No more room.'), findsOneWidget);
        expect(motor.strengths, List.filled(room, .3));

        motor.touches.clear();
        await tap(t, page(room + 1));
        expect(motor.strengths, [.8]);
        expect(place(room + 1), findsNothing);

        await tap(t, page(1));
        await tap(t, page(room + 1));
        expect(place(room + 1), findsOneWidget);
        final button = add(
          room == 1 ? 'Add 1\u00a0page' : 'Add $room\u00a0pages',
        );
        await tap(t, button);
        expect(photos.of(store.drafts().single.id), hasLength(maxPhotos));
        expect(find.text('Add more'), findsNothing);
      });
    }
  });

  testWidgets('added pages are not counted twice while the screen closes', (
    t,
  ) async {
    prepare();
    await openDraftWith(t, 1);
    await choosePdfForDraft(t);
    for (var i = 1; i <= 3; i++) {
      await tap(t, page(i));
    }
    reduceMotion(t, false);
    await t.pump();
    await t.tap(add('Add 3\u00a0pages'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 100));
    // The screen is still seen.
    expect(find.byType(PagesScreen), findsOneWidget);
    expect(find.text('3 of 3 marked'), findsOneWidget);
    reduceMotion(t, true);
    await settle(t);
    expect(find.byType(PagesScreen), findsNothing);
  });

  testWidgets('a place shows its page and keeps the mark', (t) async {
    prepare();
    pdf.count = 500;
    await open(t);
    await choosePdf(t);
    await tap(t, page(2, of: 500));
    final position = t
        .state<ScrollableState>(find.byType(Scrollable).last)
        .position;
    position.jumpTo(position.maxScrollExtent);
    await settle(t);
    expect(page(500, of: 500).hitTestable(), findsOneWidget);
    // Only what is seen is built and drawn.
    expect(pdf.calls.where((c) => c.startsWith('thumb')).length, lessThan(40));
    await tap(t, page(499, of: 500));
    await t.tap(place(2));
    await settle(t);
    expect(page(2, of: 500).hitTestable(), findsOneWidget);
    // Right under the bar.
    expect(t.getRect(page(2, of: 500)).top, 40 + 44 + 12);
    expect(place(2), findsOneWidget);
    await t.tap(place(499));
    await settle(t);
    expect(page(499, of: 500).hitTestable(), findsOneWidget);
  });

  group('by number', () {
    final go = find.widgetWithText(NavButton, 'Go');
    final field = find.byType(CupertinoTextField);

    Future<void> openMany(WidgetTester t, {int count = 500}) async {
      prepare();
      pdf.count = count;
      await open(t);
      await choosePdf(t);
    }

    Future<void> goTo(WidgetTester t, String number) async {
      await t.tap(find.text('By number'));
      await t.pumpAndSettle();
      t.view.viewInsets = const FakeViewPadding(bottom: 250);
      await t.pumpAndSettle();
      await t.enterText(field, number);
      await t.pump();
      await t.tap(go);
      // The keyboard is still there when the page is found.
      await t.pump();
      await t.pump();
      await t.pump();
      t.view.viewInsets = FakeViewPadding.zero;
      await settle(t);
    }

    double top(WidgetTester t, int number, {int of = 500}) =>
        t.getRect(page(number, of: of)).top;
    const underBar = 40 + 44 + 12;

    /// The width of the ring around the page [number]. Null without a ring.
    double? ring(WidgetTester t, int number) {
      final boxes = t.widgetList<DecoratedBox>(
        find.descendant(
          of: page(number, of: 500),
          matching: find.byType(DecoratedBox),
        ),
      );
      for (final box in boxes) {
        final border = (box.decoration as BoxDecoration).border;
        if (border is Border &&
            border.top.strokeAlign >= BorderSide.strokeAlignOutside) {
          return border.top.width;
        }
      }
      return null;
    }

    testWidgets('a page comes under the bar, the marks stay', (t) async {
      addTearDown(() => t.view.viewInsets = FakeViewPadding.zero);
      await openMany(t);
      await tap(t, page(2, of: 500));
      await goTo(t, '46');
      expect(field, findsNothing);
      expect(top(t, 46), underBar);
      expect(place(2), findsOneWidget);
      expect(find.text('Add 1\u00a0page'), findsOneWidget);

      // From the middle of the file too.
      await goTo(t, '0');
      expect(top(t, 1), underBar);
      expect(ring(t, 1), Sizes.pageFrame);
      await goTo(t, '300');
      expect(top(t, 300), underBar);
      await goTo(t, '900');
      expect(ring(t, 500), Sizes.pageFrame);
    });

    testWidgets('a number over the last one opens the last page and draws '
        'only what is seen', (t) async {
      addTearDown(() => t.view.viewInsets = FakeViewPadding.zero);
      await openMany(t);
      await goTo(t, '900');
      final last = t.getRect(page(500, of: 500));
      expect(last.top, greaterThan(underBar));
      expect(
        last.bottom,
        lessThanOrEqualTo(t.getRect(find.text('Mark the pages')).top),
      );
      final drawn = pdf.calls.where((call) => call.startsWith('thumb'));
      expect(drawn, contains('thumbnail 1 499'));
      expect(drawn.length, lessThan(40));
    });

    testWidgets('the last page stays whole when the keyboard leaves after the '
        'jump', (t) async {
      await openMany(t);
      await t.tap(find.text('By number'));
      await t.pumpAndSettle();
      // As Android tells it: the room for the system comes back with the end of the keyboard.
      void keyboard(double height) {
        t.view.viewInsets = FakeViewPadding(bottom: height);
        t.view.padding = FakeViewPadding(top: 40, bottom: max(0, 30 - height));
      }

      keyboard(336);
      await t.pumpAndSettle();
      await t.enterText(field, '500');
      await t.pump();
      await t.tap(go);
      for (var i = 0; i < 3; i++) {
        await t.pump();
      }
      for (final height in [321.0, 26.0, 12.0, 0.0]) {
        keyboard(height);
        await t.pump(const Duration(milliseconds: 16));
      }
      // The found pages take a long frame, in which the list springs back to its end.
      await t.pump(const Duration(milliseconds: 500));
      await settle(t);
      final position = t
          .state<ScrollableState>(
            find.ancestor(
              of: page(500, of: 500),
              matching: find.byType(Scrollable),
            ),
          )
          .position;
      expect(position.extentAfter, moreOrLessEquals(0, epsilon: 1));
      expect(
        t.getRect(page(500, of: 500)).bottom,
        lessThan(t.getRect(find.text('Mark the pages')).top),
      );

      // The list is left where the user scrolls it.
      await t.drag(page(500, of: 500), const Offset(0, 300));
      await settle(t);
      final left = position.pixels;
      expect(position.extentAfter, greaterThan(100));
      keyboard(336);
      await t.pumpAndSettle();
      keyboard(0);
      await t.pumpAndSettle();
      expect(position.pixels, left);
    });

    testWidgets('an empty field goes nowhere, and only digits get there', (
      t,
    ) async {
      await openMany(t);
      await t.tap(find.text('By number'));
      await t.pumpAndSettle();
      expect(find.text('of 500'), findsOneWidget);
      expect(find.byType(AppButton).hitTestable(), findsNothing);
      expect(t.testTextInput.setClientArgs!['inputType'], {
        'name': 'TextInputType.number',
        'signed': false,
        'decimal': false,
      });
      final before = top(t, 1);
      expect(t.widget<NavButton>(go).onTap, isNull);
      await t.testTextInput.receiveAction(TextInputAction.done);
      await t.pumpAndSettle();
      expect(top(t, 1), before);
      await t.enterText(field, 'a-12 b34567');
      expect(find.text('12345'), findsOneWidget);
      await t.enterText(field, '46');
      await t.testTextInput.receiveAction(TextInputAction.done);
      await settle(t);
      expect(top(t, 46), underBar);
    });

    testWidgets('is not offered for one page', (t) async {
      await openMany(t, count: 1);
      expect(find.byType(NavButton), findsOneWidget);
      expect(find.text('By number'), findsNothing);
    });

    testWidgets('"back" closes the number first, "Cancel" the screen', (
      t,
    ) async {
      await openMany(t);
      for (final close in <Future<void> Function()>[
        t.binding.handlePopRoute,
        () => swipeBack(t),
        () => t.tap(find.text('Close')),
      ]) {
        await t.tap(find.text('By number'));
        await t.pumpAndSettle();
        expect(field, findsOneWidget);
        await close();
        await t.pumpAndSettle();
        expect(field, findsNothing);
        expect(find.byType(PagesScreen), findsOneWidget);
      }
      await t.tap(find.text('By number'));
      await t.pumpAndSettle();
      await t.tap(find.text('Cancel'));
      await t.pumpAndSettle();
      expect(find.byType(PagesScreen), findsNothing);
      expect(pdf.calls.last, 'close 1');
    });

    testWidgets('a screen reader goes to the page and stays on it when it '
        'turns out to be broken', (t) async {
      final semantics = t.ensureSemantics();
      final focused = <Object?>[];
      t.binding.defaultBinaryMessenger.setMockDecodedMessageHandler<Object?>(
        SystemChannels.accessibility,
        (message) async {
          if (message case {'type': 'focus', 'nodeId': final id}) {
            focused.add(id);
          }
          return null;
        },
      );
      addTearDown(
        () => t.binding.defaultBinaryMessenger
            .setMockDecodedMessageHandler<Object?>(
              SystemChannels.accessibility,
              null,
            ),
      );
      await openMany(t);
      pdf.badPages[45] = 'cannotOpen';
      for (final (number, label) in [
        ('46', 'Page 46 of 500. Did not open'),
        ('301', 'Page 301 of 500'),
      ]) {
        focused.clear();
        await goTo(t, number);
        expect(focused, [t.getSemantics(find.bySemanticsLabel(label)).id]);
      }
      semantics.dispose();
    });

    testWidgets('the ring stays with reduced motion until the page is marked '
        'or another one is found', (t) async {
      await openMany(t);
      await goTo(t, '46');
      expect(t.hasRunningAnimations, isFalse);
      await t.pump(const Duration(seconds: 5));
      expect(ring(t, 46), Sizes.pageFrame);
      expect(ring(t, 45), isNull);
      await goTo(t, '48');
      expect(ring(t, 48), Sizes.pageFrame);
      await t.tap(page(48, of: 500));
      await settle(t);
      expect(ring(t, 48), isNull);
      await t.tap(page(48, of: 500));
      await settle(t);
      expect(ring(t, 48), isNull);
    });

    testWidgets('the jump is instant with motion too', (t) async {
      await openMany(t);
      await t.tap(find.text('By number'));
      await t.pumpAndSettle();
      await t.enterText(field, '500');
      reduceMotion(t, false);
      await t.pump();
      await t.tap(go);
      for (var i = 0; i < 4; i++) {
        await t.pump();
      }
      expect(find.text('500').hitTestable(), findsOneWidget);
      reduceMotion(t, true);
      await settle(t);
    });

    testWidgets('the ring fades in 1.5 seconds', (t) async {
      await openMany(t);
      await t.tap(find.text('By number'));
      await t.pumpAndSettle();
      await t.enterText(field, '3');
      await t.pump();
      reduceMotion(t, false);
      await t.pump();
      await t.tap(go);
      for (var i = 0; i < 3; i++) {
        await t.pump();
      }
      expect(ring(t, 3), Sizes.foundRing);
      await t.pump(const Duration(milliseconds: 500));
      expect(ring(t, 3), Sizes.foundRing);
      await t.pump(const Duration(milliseconds: 200));
      expect(ring(t, 3), inExclusiveRange(0, Sizes.foundRing));
      await t.pump(const Duration(milliseconds: 850));
      expect(ring(t, 3), isNull);
      reduceMotion(t, true);
      await settle(t);
    });

    /// The boxes with a border that is not thinner than the frame, from the page out.
    List<(Rect, Rect)> borders(WidgetTester t, int number) => [
      for (final box
          in find
              .descendant(
                of: page(number, of: 500),
                matching: find.byType(DecoratedBox),
              )
              .evaluate())
        if ((box.widget as DecoratedBox).decoration
            case BoxDecoration(border: Border(:final top))
            when top.width >= Sizes.pageFrame)
          (
            t.getRect(find.byWidget(box.widget)).deflate(top.strokeInset),
            t.getRect(find.byWidget(box.widget)).inflate(top.strokeOutset),
          ),
    ];

    /// The place of the number under a page.
    Rect pill(WidgetTester t, int number) => t.getRect(
      find
          .ancestor(
            of: find.descendant(
              of: page(number, of: 500),
              matching: find.text('$number'),
            ),
            matching: find.byType(DecoratedBox),
          )
          .first,
    );
    for (final (width, scale) in [(393.0, 1.0), (320.0, 3.12)]) {
      testWidgets('the ring of a marked page is around its frame and touches '
          'nothing, $width x$scale', (t) async {
        prepare();
        pdf.count = 500;
        await open(t, width: width, textScale: scale);
        await choosePdf(t);
        for (final number in [3, 4]) {
          await tap(t, page(number, of: 500));
        }
        final hash = find.bySemanticsLabel('Go to a page by number');
        for (final number in [3, 4]) {
          await t.tap(scale > 1.2 ? hash : find.text('By number'));
          await t.pumpAndSettle();
          await t.enterText(field, '$number');
          await t.pump();
          reduceMotion(t, false);
          await t.pump();
          await t.tap(go);
          for (var i = 0; i < 4; i++) {
            await t.pump();
          }
          final [(ringIn, ring), (_, frame)] = borders(t, number);
          expect(ringIn, rectMoreOrLessEquals(frame, epsilon: .01));
          expect(ring.width - ringIn.width, moreOrLessEquals(14));
          expect(ring.left, greaterThan(0));
          expect(ring.right, lessThan(width));
          // The bar does not cover the ring even of a picture as high as its place.
          expect(
            t.getRect(page(number, of: 500)).top -
                t.getRect(find.byType(NavBar)).bottom,
            greaterThan(ring.width / 2 - frame.width / 2 + 6),
          );
          expect(ring.overlaps(pill(t, number)), isFalse);
          final other = 7 - number;
          expect(ring.overlaps(borders(t, other).single.$2), isFalse);
          expect(ring.overlaps(pill(t, other)), isFalse);
          // The next row.
          expect(ring.bottom, lessThan(t.getRect(page(5, of: 500)).top));
          expect(
            pill(t, number).bottom,
            lessThan(t.getRect(page(5, of: 500)).top),
          );

          await t.pump(const Duration(milliseconds: 1550));
          expect(borders(t, number), hasLength(1));
          expect(pill(t, number).top, pill(t, other).top);
          reduceMotion(t, true);
          await settle(t);
        }

        // Without motion the frame is enough.
        await t.tap(scale > 1.2 ? hash : find.text('By number'));
        await t.pumpAndSettle();
        await t.enterText(field, '3');
        await t.pump();
        await t.tap(go);
        await settle(t);
        expect(borders(t, 3), hasLength(1));
        expect(t.takeException(), isNull);
      });
    }

    for (final locale in ['en', 'ru']) {
      for (final (width, scale) in [
        (320.0, 1.0),
        (320.0, 1.15),
        (320.0, 1.2),
        (393.0, 1.3),
        (320.0, 3.12),
      ]) {
        testWidgets('fits over the keyboard, $locale, $width x$scale', (
          t,
        ) async {
          prepare();
          store.setSetting(Setting.interfaceLanguage, locale);
          final l10n = lookupAppLocalizations(Locale(locale));
          pdf.count = 1204;
          await open(t, width: width, height: 568, textScale: scale);
          await tapOn(t, find.widgetWithText(AppButton, l10n.addPages));
          await tap(t, find.widgetWithText(AppRow, l10n.chooseFromPdf));
          final isLarge = scale > 1.2;
          await t.tap(
            isLarge
                ? find.bySemanticsLabel(l10n.goToPageByNumber)
                : find.text(l10n.byNumber),
          );
          await t.pumpAndSettle();
          expect(
            isLarge
                ? find.bySemanticsLabel(l10n.closePageNumber)
                : find.text(l10n.close),
            findsOneWidget,
          );
          t.view.viewInsets = const FakeViewPadding(bottom: 216);
          addTearDown(() => t.view.viewInsets = FakeViewPadding.zero);
          await t.pumpAndSettle();
          await t.enterText(field, '1204');
          await t.pumpAndSettle();
          expect(
            t.getSize(field).width,
            lessThan(width - 2 * 16),
            reason: 'the field',
          );
          // The digits of the test font are almost twice as wide as real ones.
          if (scale < 3) expectWhole(t, find.text(l10n.ofPages(1204)));
          expectWhole(t, find.text(l10n.pageNumberNote));
          final button = find.widgetWithText(NavButton, l10n.goToPage);
          expect(t.getRect(button).bottom, lessThan(568 - 216));
          expect(t.getSize(button).shortestSide, greaterThanOrEqualTo(44));
          expect(t.takeException(), isNull);
          await t.tap(button);
          t.view.viewInsets = FakeViewPadding.zero;
          await settle(t);
          expect(field, findsNothing);
          expect(
            find.bySemanticsLabel(l10n.pageOf(1204, 1204)).hitTestable(),
            findsOneWidget,
          );
          expect(t.takeException(), isNull);
        });
      }
    }
  });

  group('opening', () {
    testWidgets('is not explained when it is quick', (t) async {
      prepare();
      pdf.opening = Completer();
      await open(t);
      await choosePdf(t, isSettled: false);
      await t.pump();
      await t.pump(const Duration(milliseconds: 390));
      expect(find.byType(PagesScreen), findsOneWidget);
      expect(find.text('Opening the file'), findsNothing);
      pdf.opening!.complete();
      await t.pump();
      await t.pump(const Duration(milliseconds: 100));
      expect(find.text('Opening the file'), findsNothing);
      expect(find.text('Mark the pages'), findsOneWidget);
      await settle(t);
    });

    testWidgets('can be cancelled', (t) async {
      prepare();
      pdf.opening = Completer();
      await open(t);
      await choosePdf(t, isSettled: false);
      await t.pump();
      await t.pump(const Duration(milliseconds: 500));
      await t.pump(const Duration(milliseconds: 500));
      expect(find.text('Opening the file'), findsOneWidget);
      expect(find.text(FakePdf.name), findsOneWidget);
      await t.tap(find.text('Cancel'));
      await t.pumpAndSettle();
      expect(find.byType(PagesScreen), findsNothing);
      expect(pdf.calls, ['open 1', 'close 1']);
      expect(store.drafts(), isEmpty);
    });

    testWidgets('waits until the pages of another draft are saved', (t) async {
      prepare();
      pdf.saving = Completer();
      final first = await pdf.pick();
      await first.open();
      final id = photos.addPages(first, {1}).draftId;
      photos.hide(id);
      await open(t);
      // There is a draft already, so not from "Today".
      await tapOn(t, find.text('Lessons').last);
      await tapOn(t, find.bySemanticsLabel('New lesson').first);
      await t.tap(find.text('Choose from a PDF'));
      for (var i = 0; i < 10; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
      expect(find.text('Opening the file'), findsOneWidget);
      expect(pdf.calls, isNot(contains('open 2')));
      pdf.saving!.complete();
      await settle(t);
      expect(find.text('Mark the pages'), findsOneWidget);
    });

    const other = 'Choose another file', photo = 'Take a photo';
    const again = 'Try again';
    for (final (code, mood, title, text, buttons) in [
      (
        'password',
        FileMood.locked,
        'This file has a password',
        'OpenPagelex can’t open files like this. Choose another one or take photos of the pages.',
        [other, photo],
      ),
      (
        'cannotOpen',
        FileMood.bad,
        'The file did not open',
        'It may be damaged or protected by the store. Choose another one or take photos of the pages.',
        [other, photo],
      ),
      (
        'cannotLoad',
        FileMood.lost,
        'The file did not download',
        'It is in the cloud, and there is no internet. Connect and try again. '
            'A file saved to the phone opens without internet.',
        [again, photo],
      ),
      (
        'noSpace',
        FileMood.calm,
        'Not enough space on the phone',
        'Free up some space and try again.',
        [again, other],
      ),
    ]) {
      testWidgets('that fails with $code says so and offers a way out', (
        t,
      ) async {
        prepare();
        final reports = <String>[];
        final report = FlutterError.onError;
        FlutterError.onError = (details) => reports.add('$details');
        pdf.openError = code;
        await open(t);
        await choosePdf(t);
        FlutterError.onError = report;
        expect(reports, isEmpty);
        expect(find.text(title), findsOneWidget);
        expect(find.text(text), findsOneWidget);
        expect(find.text(FakePdf.name), findsOneWidget);
        expect(t.widget<FileFace>(find.byType(FileFace)).mood, mood);
        expect([
          for (final button in t.widgetList<AppButton>(
            find.descendant(
              of: find.byType(PagesScreen),
              matching: find.byType(AppButton),
            ),
          ))
            button.label,
        ], buttons);
        await tap(t, find.text('Close'));
        expect(find.byType(PagesScreen), findsNothing);
        expect(pdf.calls, ['open 1', 'close 1']);
        expect(store.drafts(), isEmpty);
      });

      testWidgets('for a draft that fails with $code keeps its photos', (
        t,
      ) async {
        prepare();
        final id = await openDraftWith(t, 2);
        final before = photos.of(id);
        pdf.openError = code;
        await choosePdfForDraft(t);
        expect(
          find.text('$text The photos in the draft are safe.'),
          findsOneWidget,
        );
        expect(photos.of(id), before);
        if (buttons.contains(photo)) {
          picker.pictures.add(testPicture());
          await tap(t, find.text(photo));
          expect(photos.of(id), [...before, anything]);
        } else {
          await tap(t, find.text('Close'));
          expect(photos.of(id), before);
        }
        expect(find.byType(PhotosScreen), findsOneWidget);
        expect(pdf.calls.last, 'close 1');
      });

      if (buttons.contains(photo)) {
        testWidgets('that fails with $code leads to the camera', (t) async {
          prepare();
          pdf.openError = code;
          picker.pictures.add(testPicture());
          await open(t);
          await choosePdf(t);
          await tap(t, find.text(photo));
          expect(find.byType(PagesScreen), findsNothing);
          expect(find.bySemanticsLabel('Crop photo 1'), findsOneWidget);
        });
      }

      if (buttons.contains(other)) {
        testWidgets('that fails with $code leads to another file', (t) async {
          prepare();
          pdf.openError = code;
          await open(t);
          await choosePdf(t);

          // Nothing is chosen instead: all is as it was.
          pdf.isCancelled = true;
          await tap(t, find.text(other));
          expect(find.text(title), findsOneWidget);
          expect(pdf.calls, ['open 1']);

          pdf
            ..isCancelled = false
            ..openError = null
            ..fileName = 'Another.pdf';
          await tap(t, find.text(other));
          expect(find.text('Another.pdf'), findsOneWidget);
          expect(find.text('Mark the pages'), findsOneWidget);
          expect(pdf.calls.take(3), ['open 1', 'close 1', 'open 2']);
        });
      }

      if (buttons.contains(again)) {
        testWidgets('that fails with $code can be tried again', (t) async {
          prepare();
          pdf.openError = code;
          await open(t);
          await choosePdf(t);
          if (buttons.contains(other)) {
            pdf.isCancelled = true;
            await tap(t, find.text(other));
          }
          await tap(t, find.text(again));
          expect(find.text(title), findsOneWidget);

          pdf
            ..openError = null
            ..opening = Completer();
          await t.tap(find.text(again));
          await t.pump();
          // At once. The phone did not say that the file was in the cloud, the failure did.
          expect(find.text('Opening the file'), findsOneWidget);
          expect(
            find.textContaining('coming from the cloud'),
            code == 'cannotLoad' ? findsOneWidget : findsNothing,
          );
          pdf.opening!.complete();
          await settle(t);
          expect(find.text('Mark the pages'), findsOneWidget);
          expect(pdf.calls.take(4), [
            for (var i = 0; i < 3; i++) 'open 1',
            'thumbnail 1 0',
          ]);
          await tap(t, find.text('Cancel'));
          expect(pdf.calls.where((c) => c.startsWith('close')), ['close 1']);
        });
      }
    }

    testWidgets('from the cloud says so and can be cancelled', (t) async {
      prepare();
      pdf
        ..isInCloud = true
        ..opening = Completer();
      await open(t);
      await choosePdf(t, isSettled: false);
      await t.pump();
      await t.pump(const Duration(milliseconds: 500));
      await t.pump(const Duration(milliseconds: 500));
      expect(find.text('Opening the file'), findsOneWidget);
      expect(
        find.text(
          'It is coming from the cloud. How long it takes depends on the internet.',
        ),
        findsOneWidget,
      );
      await t.tap(find.text('Cancel'));
      await t.pumpAndSettle();
      expect(find.byType(PagesScreen), findsNothing);
      expect(pdf.calls, ['open 1', 'close 1']);
      expect(store.drafts(), isEmpty);
    });

    testWidgets('fails without a name when there is no window', (t) async {
      prepare();
      pdf.pickError = 'cannotOpen';
      await open(t);
      await choosePdf(t);
      expect(find.text('The file did not open'), findsOneWidget);
      await tap(t, find.text('Close'));
      expect(find.byType(PagesScreen), findsNothing);
    });
  });

  group('a page that did not open', () {
    testWidgets('cannot be marked and says why', (t) async {
      final semantics = t.ensureSemantics();
      final broken = find.bySemanticsLabel('Page 2 of 12. Did not open');
      prepare();
      pdf.badPages[1] = 'cannotOpen';
      await open(t);
      await choosePdf(t);
      expect(find.text('Did not open'), findsOneWidget);
      expect(
        t.getSemantics(broken),
        isSemantics(
          label: 'Page 2 of 12. Did not open',
          hasCheckedState: true,
          isChecked: false,
          hasEnabledState: true,
          isEnabled: false,
          hasTapAction: false,
        ),
      );
      await tap(t, page(1));
      motor.touches.clear();
      await tap(t, broken);
      expect(find.text('Page 2 did not open'), findsOneWidget);
      expect(find.text('You can take a photo of it.'), findsOneWidget);
      expect(find.text('1 marked'), findsNothing);
      expect(place(2), findsNothing);
      expect(motor.touches, isEmpty);

      await tap(t, page(3));
      expect(find.text('Page 2 did not open'), findsNothing);
      expect(find.text('2 marked'), findsOneWidget);
      expect(t.takeException(), isNull);
      semantics.dispose();
    });

    testWidgets(
      'loses its mark and gets another chance when it is seen again',
      (t) async {
        prepare();
        pdf.count = 100;
        await open(t);
        await choosePdf(t);
        await tap(t, page(1, of: 100));
        await tap(t, page(2, of: 100));
        final position = t
            .state<ScrollableState>(find.byType(Scrollable).last)
            .position;
        Future<void> comeBack() async {
          position.jumpTo(position.maxScrollExtent);
          await settle(t);
          imageCache.clear();
          position.jumpTo(0);
          await settle(t);
        }

        pdf.badPages[1] = 'cannotOpen';
        await comeBack();
        final broken = find.bySemanticsLabel('Page 2 of 100. Did not open');
        expect(broken, findsOneWidget);
        expect(find.text('1 marked'), findsOneWidget);
        expect(place(2), findsNothing);

        await tap(t, broken);
        pdf.badPages.clear();
        await comeBack();
        expect(find.text('Page 2 did not open'), findsNothing);
        await tap(t, page(2, of: 100));
        expect(find.text('2 marked'), findsOneWidget);
      },
    );

    testWidgets('like all the others means that the file did not', (t) async {
      prepare();
      pdf
        ..count = 3
        ..badPages.addAll({for (var i = 0; i < 3; i++) i: 'cannotOpen'});
      await open(t);
      await choosePdf(t);
      expect(find.text('The file did not open'), findsOneWidget);

      // The next one does not wait for it for ever.
      pdf.badPages.clear();
      await tap(t, find.text('Choose another file'));
      expect(find.text('Mark the pages'), findsOneWidget);
      expect(page(1, of: 3), findsOneWidget);
    });
  });

  group('photos', () {
    testWidgets('take nothing more while the pages are being saved', (t) async {
      prepare();
      pdf.saving = Completer();
      await open(t);
      await choosePdf(t);
      await t.tap(page(1));
      await t.pumpAndSettle();
      await t.tap(add('Add 1\u00a0page'));
      for (var i = 0; i < 10; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
      expect(find.bySemanticsLabel('Please wait'), findsOneWidget);
      expect(t.widget<AppButton>(add('Next')).onTap, isNull);
      await t.tap(find.text('Add more'));
      await t.pump(const Duration(seconds: 1));
      expect(find.text('Choose from a PDF'), findsNothing);

      // Closed meanwhile: the draft is there.
      await t.tap(find.text('Close'));
      await t.pump();
      await t.pump(const Duration(seconds: 1));
      expect(find.text('Continue draft'), findsOneWidget);
      await t.tap(find.text('Continue draft'));
      await t.pump();
      await t.pump(const Duration(seconds: 1));
      pdf.saving!.complete();
      await settle(t);
      expect(find.bySemanticsLabel('Crop photo 1'), findsOneWidget);
      await tap(t, find.text('Add more'));
      expect(find.text('Choose from a PDF'), findsOneWidget);
    });

    testWidgets('tell once about the pages that were not added', (t) async {
      prepare();
      pdf.badPages[4] = 'cannotOpen';
      final id = await openDraftWith(t, 1);
      await choosePdfForDraft(t);
      pdf.badPages.clear();
      // The thumbnail of page 5 is not there, those of the others are.
      for (final number in [1, 2, 3]) {
        await tap(t, page(number));
      }
      pdf.badPages.addAll({0: 'cannotOpen', 2: 'cannotOpen'});
      await tap(t, add('Add 3\u00a0pages'));
      final message = find.text('Pages 1 and 3 were not added');
      await waitUntil(t, () => t.any(message));
      expect(message, findsOneWidget);
      expect(
        find.text(
          'Take photos of them or try again. The rest are in the draft.',
        ),
        findsOneWidget,
      );
      expect(photos.of(id), hasLength(2));
      await tap(t, find.text('OK'));
      expect(find.textContaining('not added'), findsNothing);
      t.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await settle(t);
      expect(find.textContaining('not added'), findsNothing);
    });

    testWidgets('of an empty draft stay open and do not mention the rest', (
      t,
    ) async {
      prepare();
      await open(t);
      await choosePdf(t);
      await tap(t, page(1));
      // Fails before the next screen is there.
      pdf.badPages[0] = 'cannotOpen';
      await tap(t, add('Add 1\u00a0page'));
      expect(find.text('Page 1 was not added'), findsOneWidget);
      expect(
        find.text('Take a photo of this page or try again.'),
        findsOneWidget,
      );
      expect(store.drafts(), hasLength(1));
      await tap(t, find.text('OK'));
      await tap(t, find.text('Close'));
      expect(store.drafts(), isEmpty);
    });

    testWidgets('say once that there is no space', (t) async {
      prepare();
      await open(t);
      await choosePdf(t);
      await tap(t, page(1));
      await tap(t, page(2));
      pdf.badPages.addAll({0: 'noSpace', 1: 'noSpace'});
      await tap(t, add('Add 2\u00a0pages'));
      expect(find.text('Not enough space on the phone'), findsOneWidget);
      await tap(t, find.text('OK'));
      expect(find.text('Not enough space on the phone'), findsNothing);
    });

    testWidgets('that are closing let the empty draft go', (t) async {
      prepare();
      pdf.saving = Completer();
      await open(t);
      await choosePdf(t);
      await tap(t, page(1));
      pdf.badPages[0] = 'cannotOpen';
      await t.tap(add('Add 1\u00a0page'));
      await t.pump();
      await t.pump(const Duration(seconds: 1));
      reduceMotion(t, false);
      await t.pump();
      await t.tap(find.text('Close'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 100));
      // The screen is still seen.
      expect(find.byType(PhotosScreen), findsOneWidget);
      expect(store.drafts(), hasLength(1));
      final photo = photos.of(store.drafts().single.id).single;
      pdf.saving!.complete();
      await t.runAsync(pumpEventQueue);
      await t.pump();
      expect(store.drafts(), isEmpty);
      // Else it may end after the test, when `photos` is disposed.
      await waitUntil(t, () => !photos.isBusy(photo));
      expect(photos.isBusy(photo), isFalse);
      reduceMotion(t, true);
      await t.pumpAndSettle();
      expect(find.textContaining('not added'), findsNothing);
    });
  });

  testWidgets('a screen reader hears the page, its mark and the limit', (
    t,
  ) async {
    final semantics = t.ensureSemantics();
    prepare();
    await open(t);
    await choosePdf(t);
    expect(
      t.getSemantics(page(1)),
      isSemantics(
        label: 'Page 1 of 12',
        hint: '',
        hasCheckedState: true,
        isChecked: false,
        isButton: false,
        isEnabled: true,
        hasTapAction: true,
      ),
    );
    for (var i = 1; i <= 4; i++) {
      await tap(t, page(i));
    }
    expect(t.getSemantics(page(1)), isSemantics(isChecked: true, hint: ''));
    expect(
      t.getSemantics(find.text('4 of 4 marked')),
      isSemantics(
        label:
            '4 of 4 marked\n'
            'No more room. Tap a number to find a page and unmark it.',
        isLiveRegion: true,
      ),
    );
    await scrollTo(t, page(5));
    expect(
      t.getSemantics(page(5)).getSemanticsData().hint,
      startsWith('No more room.'),
    );
    semantics.dispose();
  });

  testWidgets('nothing moves with reduced motion', (t) async {
    prepare();
    pdf.opening = Completer();
    await open(t);
    await choosePdf(t, isSettled: false);
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    expect(find.byType(FileFace), findsOneWidget);
    // The bar only breathes, as everywhere.
    pdf.opening!.complete();
    await settle(t);
    await t.tap(page(1));
    await t.pump();
    expect(t.hasRunningAnimations, isFalse);
  });

  for (final locale in ['en', 'ru']) {
    for (final (what, name, count) in [
      ('80 characters', '$longPhrase.pdf', 1204),
      ('40 characters without spaces', '$longWord.pdf', 1),
      ('right to left', 'كتاب المظلة الزرقاء.pdf', 120),
    ]) {
      testWidgets('fits a narrow phone with the largest text: $what, $locale', (
        t,
      ) async {
        prepare();
        store.setSetting(Setting.interfaceLanguage, locale);
        final l10n = lookupAppLocalizations(Locale(locale));
        pdf
          ..fileName = name
          ..count = count
          ..opening = Completer();
        await open(t, width: 320, height: 568, textScale: 3.12);
        await tapOn(t, find.widgetWithText(AppButton, l10n.addPages));
        final row = find.widgetWithText(AppRow, l10n.chooseFromPdf);
        await scrollTo(t, row);
        await t.tap(row);
        await t.pump();
        await t.pump(const Duration(seconds: 1));
        expect(find.text(l10n.openingFile), findsOneWidget);
        expect(t.takeException(), isNull);
        pdf.opening!.complete();
        await settle(t);
        final direction = t.widget<Text>(find.text(name)).textDirection;
        expect(
          direction,
          what == 'right to left' ? TextDirection.rtl : TextDirection.ltr,
        );
        final position = t
            .state<ScrollableState>(find.byType(Scrollable).last)
            .position;
        position.jumpTo(position.maxScrollExtent);
        await settle(t);
        for (var i = count; i > count - 4 && i > 0; i--) {
          final last = find.bySemanticsLabel(l10n.pageOf(i, count));
          await Scrollable.ensureVisible(t.element(last), alignment: .5);
          await settle(t);
          await t.tap(last);
          await t.pumpAndSettle();
        }
        expect(
          find.text(l10n.addPagesCount(count == 1 ? 1 : maxPhotos)),
          findsOneWidget,
        );
        expect(t.takeException(), isNull);
        final button = find.byType(AppButton).hitTestable();
        await t.tap(button);
        await settle(t);
        expect(find.byType(PhotosScreen), findsOneWidget);
        await scrollTo(t, find.text(l10n.photosIntro));
        expect(t.takeException(), isNull);
      });
    }

    for (final problem in PdfProblem.values) {
      testWidgets('$problem fits a narrow phone, $locale', (t) async {
        prepare();
        store.setSetting(Setting.interfaceLanguage, locale);
        final l10n = lookupAppLocalizations(Locale(locale));
        pdf
          ..fileName = '$longWord$longWord.pdf'
          ..openError = problem.name;
        await open(t, width: 320, height: 568, textScale: 3.12);
        await tapOn(t, find.widgetWithText(AppButton, l10n.addPages));
        await tap(t, find.widgetWithText(AppRow, l10n.chooseFromPdf));
        final (title, text) = switch (problem) {
          .password => (l10n.fileLocked, l10n.fileLockedText),
          .cannotOpen => (l10n.fileNotOpened, l10n.fileNotOpenedText),
          .cannotLoad => (l10n.fileNotLoaded, l10n.fileNotLoadedText),
          .noSpace => (l10n.noSpace, l10n.noSpaceText),
        };
        expectWhole(t, find.text(title));
        expectWhole(t, find.text(text));
        final buttons = find.byType(AppButton).hitTestable();
        expect(buttons, findsNWidgets(2));
        expect(t.takeException(), isNull);
      });
    }

    testWidgets('no word is split on a narrow phone, $locale', (t) async {
      prepare();
      store.setSetting(Setting.interfaceLanguage, locale);
      final l10n = lookupAppLocalizations(Locale(locale));
      pdf.badPages[1] = 'cannotOpen';
      await open(t, width: 320, height: 568, textScale: 3.12);
      await tapOn(t, find.widgetWithText(AppButton, l10n.addPages));
      await tap(t, find.widgetWithText(AppRow, l10n.chooseFromPdf));
      expectWhole(t, find.text(l10n.pagesInFile(12)));
      expectWhole(t, find.text(l10n.markPages));
      expectWhole(t, find.text(l10n.markUpTo(4)));
      final broken = find.bySemanticsLabel(l10n.pageBroken(l10n.pageOf(2, 12)));
      await tap(t, broken);
      expectWhole(t, find.text(l10n.didNotOpen));
      expectWhole(t, find.text(l10n.pageDidNotOpen(2)));
      expectWhole(t, find.text(l10n.pageDidNotOpenText));

      for (final number in [1, 3]) {
        final tile = find.bySemanticsLabel(l10n.pageOf(number, 12));
        // Between the bar and the footer, which leave little room here.
        await Scrollable.ensureVisible(t.element(tile), alignment: .3);
        await settle(t);
        await t.tap(tile);
        await settle(t);
      }
      pdf.badPages[0] = 'cannotOpen';
      await t.tap(find.text(l10n.addPagesCount(2)));
      await settle(t);
      final title = find.text(l10n.pagesNotAdded(1, '', 1));
      final text = find.text(
        '${l10n.pagesNotAddedText(1)} ${l10n.restInDraft}',
      );
      expectWhole(t, title);
      expectWhole(t, text);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('one page that was not added: first what to do, then the rest', (
    t,
  ) async {
    prepare();
    store.setSetting(Setting.interfaceLanguage, 'ru');
    await open(t);
    await tapOn(t, find.widgetWithText(AppButton, 'Добавить страницы'));
    await tap(t, find.widgetWithText(AppRow, 'Выбрать из PDF'));
    await tap(t, find.bySemanticsLabel('Страница 1 из 12'));
    await tap(t, find.bySemanticsLabel('Страница 2 из 12'));
    pdf.badPages[0] = 'cannotOpen';
    await tap(t, add('Добавить 2\u00a0страницы'));
    expect(
      find.text(
        'Сфотографируйте эту страницу или попробуйте ещё раз. Остальные в черновике.',
      ),
      findsOneWidget,
    );
  });
}
