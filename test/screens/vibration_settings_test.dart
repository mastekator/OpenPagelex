import 'dart:async';

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openpagelex/data/models.dart';
import 'package:openpagelex/data/store.dart';
import 'package:openpagelex/l10n/app_localizations.dart';
import 'package:openpagelex/screens/settings.dart';
import 'package:openpagelex/speech/haptics.dart';
import 'package:openpagelex/widgets/row_group.dart';

import '../helpers.dart';

void main() {
  // The test font is much wider than a real one.
  setUpAll(() async {
    final font = rootBundle.load('assets/fonts/ShantellSans.ttf');
    for (final family in [
      'ShantellSans',
      'CupertinoSystemText',
      'CupertinoSystemDisplay',
    ]) {
      await (FontLoader(family)..addFont(font)).load();
    }
  });

  final row = find.widgetWithText(AppRow, 'Vibration');
  final note = find.textContaining('Vibration works');

  Future<(Store, FakePhoneVoice)> open(
    WidgetTester t, {
    String language = 'en',
    double textScale = 1,
  }) async {
    final store = readyStore()..setSetting(Setting.interfaceLanguage, language);
    final phone = FakePhoneVoice();
    await pumpApp(
      t,
      home: const SettingsScreen(),
      store: store,
      voice: phone,
      // Everything is on the screen.
      height: 8000,
      textScale: textScale,
    );
    return (store, phone);
  }

  testWidgets('on at first, works at once and apart from the sounds', (
    t,
  ) async {
    final semantics = t.ensureSemantics();
    final motor = FakeMotor();
    final (store, phone) = await open(t);
    final node = find.semantics.byLabel(RegExp('^Vibration\n'));
    Future<void> tap(String title) async {
      await tapOn(t, find.widgetWithText(AppRow, title));
      await t.pump(const Duration(milliseconds: 20));
    }

    expect(node, isSemantics(hasToggledState: true, isToggled: true));
    expect(node.evaluate().single.label, contains('when a wait ends'));
    expect(note, findsOneWidget);
    expect([
      for (final title in ['Sounds', 'Vibration', 'Reduce motion'])
        t.getTopLeft(find.widgetWithText(AppRow, title)).dy,
    ], isSorted<num>());

    await tap('Vibration');
    expect(node, isSemantics(hasToggledState: true, isToggled: false));
    expect(store.hasVibration, isFalse);
    expect(note, findsOneWidget);
    expect(motor.touches, isEmpty);

    // A sample of the sounds is only heard.
    await tap('Notes');
    expect(phone.sounds, ['notes/correct-1']);
    await tap('Sounds');
    expect(motor.touches, isEmpty);

    await tap('Vibration');
    expect(node, isSemantics(hasToggledState: true, isToggled: true));
    expect(store.hasVibration, isTrue);
    expect(motor.strengths, [.6]);
    await tap('Sounds');
    expect(motor.touches, hasLength(1));
    expect(phone.sounds, hasLength(2), reason: 'none with the vibration');
    semantics.dispose();
  });

  testWidgets('no card on a phone that cannot vibrate, the choice stays', (
    t,
  ) async {
    FakeMotor(HapticAbility.none);
    final (store, _) = await open(t);
    store.setSetting(Setting.vibration, '0');
    await t.pumpAndSettle();
    expect(row, findsNothing);
    expect(note, findsNothing);
    expect(find.widgetWithText(AppRow, 'Reduce motion'), findsOneWidget);
    expect(store.hasVibration, isFalse);
  });

  testWidgets('the card appears when the phone answers', (t) async {
    final answer = Completer<void>();
    FakeMotor(HapticAbility.onOff).answer = answer.future;
    await open(t);
    expect(row, findsNothing);
    answer.complete();
    await t.pumpAndSettle();
    expect(row, findsOneWidget);
  });

  for (final language in ['en', 'ru']) {
    for (final scale in [1.0, 3.12]) {
      testWidgets('no word is split at 320 pt, x$scale, $language', (t) async {
        final semantics = t.ensureSemantics();
        FakeMotor();
        await open(t, language: language, textScale: scale);
        final l10n = lookupAppLocalizations(Locale(language));
        for (final text in [
          l10n.soundsText,
          l10n.vibration,
          l10n.vibrationText,
          l10n.vibrationOnPhone,
          l10n.soundsInSilentMode,
        ]) {
          final paragraph = t.renderObject<RenderParagraph>(
            find.byWidgetPredicate(
              (w) => w is RichText && w.text.toPlainText() == text,
            ),
          );
          expect(
            paragraph.getMinIntrinsicWidth(double.infinity),
            lessThanOrEqualTo(paragraph.constraints.maxWidth),
            reason: text,
          );
        }
        await expectLater(t, meetsGuideline(iOSTapTargetGuideline));
        await expectLater(t, meetsGuideline(labeledTapTargetGuideline));
        semantics.dispose();
      });
    }
  }
}
