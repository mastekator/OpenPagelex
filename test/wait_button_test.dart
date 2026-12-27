import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openpagelex/l10n/app_localizations.dart';
import 'package:openpagelex/theme/theme.dart';
import 'package:openpagelex/widgets/app_button.dart';
import 'package:openpagelex/widgets/app_page.dart';
import 'package:openpagelex/widgets/measure_text.dart';
import 'package:openpagelex/widgets/wait_ring.dart';

import 'helpers.dart';

/// Apart from the other tests of the widgets: a loaded font stays until the file ends.
void main() {
  // The test font is much wider than a real one.
  setUpAll(() async {
    final font = rootBundle.load('assets/fonts/ShantellSans.ttf');
    await (FontLoader('ShantellSans')..addFont(font)).load();
  });

  final ring = find.byType(WaitRing);
  late ValueNotifier<bool> busy;

  Future<void> open(
    WidgetTester t,
    String label, {
    double width = 320,
    double textScale = 1,
    AppButtonKind kind = AppButtonKind.primary,
    Brightness brightness = Brightness.light,
  }) async {
    busy = ValueNotifier(false);
    addTearDown(busy.dispose);
    await pumpApp(
      t,
      width: width,
      textScale: textScale,
      brightness: brightness,
      home: AppPage(
        title: '',
        children: [
          ValueListenableBuilder(
            valueListenable: busy,
            builder: (_, busy, _) => AppButton(
              label,
              kind: kind,
              work: true,
              busy: busy,
              onTap: () {},
            ),
          ),
        ],
      ),
    );
  }

  final labels = [
    for (final locale in AppLocalizations.supportedLocales)
      if (lookupAppLocalizations(locale) case final l10n) ...[
        l10n.checkAndSave,
        l10n.checkKey,
        l10n.turnOn,
      ],
  ];

  for (final (width, scale) in [(375.0, 1.0), (320.0, 1.0), (320.0, 3.1)]) {
    testWidgets('the label stays put, $width x$scale', (t) async {
      for (final label in labels) {
        await open(t, label, width: width, textScale: scale);
        final text = find.text(label);
        final (place, size) = (
          t.getRect(text),
          t.getSize(find.byType(AppButton)),
        );
        expect(place.center.dx, closeTo(width / 2, .01));
        final word = measureText(t.element(text), label, AppText.button).word;
        expect(word, lessThanOrEqualTo(place.width), reason: label);
        if (width == 375) {
          final line = measureText(t.element(text), label, AppText.button).line;
          expect(place.width, greaterThanOrEqualTo(line), reason: label);
        }

        busy.value = true;
        await t.pump();
        await t.pump(const Duration(milliseconds: 100));
        expect(t.getRect(text), place);
        expect(t.getSize(find.byType(AppButton)), size);
        expect(t.getSize(ring), const Size.square(Sizes.ringSmall));
        expect(t.getRect(ring).right, lessThanOrEqualTo(place.left));

        busy.value = false;
        await t.pumpAndSettle();
        expect(ring, findsNothing);
        expect(t.getRect(text), place);
      }
    });
  }

  for (final brightness in Brightness.values) {
    testWidgets('the ring is seen on a waiting button, ${brightness.name}', (
      t,
    ) async {
      for (final kind in [AppButtonKind.primary, AppButtonKind.secondary]) {
        await open(t, labels.first, kind: kind, brightness: brightness);
        busy.value = true;
        await t.pump();
        expectRingIsSeen(t, AppTheme.of(t.element(ring)).off);
        busy.value = false;
        await t.pump();
      }
    });
  }
}
