import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openpagelex/data/models.dart';
import 'package:openpagelex/screens/ai_settings.dart';
import 'package:openpagelex/screens/model.dart';
import 'package:openpagelex/screens/settings.dart';
import 'package:openpagelex/screens/voice.dart';
import 'package:openpagelex/widgets/note.dart';
import 'package:openpagelex/widgets/row_group.dart';

import '../helpers.dart';

/// The test font is much wider than the real one, so this checks the rule, not the real look.
void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  for (final (name, screen) in [
    ('Settings', const SettingsScreen()),
    ('Photos and texts', const AiSettingsScreen()),
    ('Model', const ModelScreen()),
    ('Voice', const VoiceScreen(back: 'Back')),
  ]) {
    for (final language in ['en', 'ru']) {
      for (final width in [320.0, 375.0]) {
        testWidgets(
          '$name: no word of a row or a note is split, $language, $width pt, '
          'x3.12',
          (t) async {
            // "Settings" has a note about it.
            reduceMotion(t, true);
            await pumpApp(
              t,
              home: screen,
              store: readyStore()
                ..setSetting(Setting.interfaceLanguage, language),
              width: width,
              // All rows are built.
              height: 6000,
              textScale: 3.12,
            );
            if (screen is SettingsScreen || screen is AiSettingsScreen) {
              expect(find.byType(Note), findsOneWidget);
            }
            final texts = t
                .renderObjectList<RenderParagraph>(
                  find.descendant(
                    of: find.byWidgetPredicate((w) => w is AppRow || w is Note),
                    matching: find.byType(RichText),
                  ),
                )
                // Names of models go on in the next line.
                .where((p) => !p.text.toPlainText().contains('-'));
            expect(texts, isNotEmpty);
            for (final text in texts) {
              expect(
                text.getMinIntrinsicWidth(double.infinity),
                lessThanOrEqualTo(text.constraints.maxWidth),
                reason: text.text.toPlainText(),
              );
            }
          },
        );
      }
    }
  }
}
