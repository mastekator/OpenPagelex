import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openpagelex/data/models.dart';
import 'package:openpagelex/screens/texts_offer.dart';

import '../helpers.dart';

void main() {
  // The test font is much wider than the real one of the labels.
  setUpAll(() async {
    final font = rootBundle.load('assets/fonts/ShantellSans.ttf');
    for (final family in ['ShantellSans', 'CupertinoSystemText']) {
      await (FontLoader(family)..addFont(font)).load();
    }
  });

  for (final (locale, create, decline) in [
    ('en', 'Create texts', 'Not now'),
    ('ru', 'Создать тексты', 'Не сейчас'),
  ]) {
    for (final width in [320.0, 360.0, 375.0, 393.0]) {
      testWidgets('the buttons are in one line if they fit: $locale, $width', (
        t,
      ) async {
        await pumpApp(
          t,
          store: readyStore()..setSetting(Setting.interfaceLanguage, locale),
          width: width,
          home: Padding(
            padding: const EdgeInsets.all(16),
            child: Align(
              alignment: Alignment.topCenter,
              child: TextsOffer(
                hasOldTexts: false,
                onCreate: () {},
                onDecline: () {},
              ),
            ),
          ),
        );
        final first = t.getRect(find.text(create));
        final second = t.getRect(find.text(decline));
        // One line each.
        expect(first.height, lessThan(30));
        expect(second.height, lessThan(30));
        if (locale == 'ru' && width == 320) {
          expect(second.top, greaterThan(first.bottom));
        } else {
          expect(
            second.center.dy,
            moreOrLessEquals(first.center.dy, epsilon: 2),
          );
          expect(second.left, greaterThan(first.right));
        }
      });
    }
  }
}
