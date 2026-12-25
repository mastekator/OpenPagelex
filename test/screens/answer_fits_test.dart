import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openpagelex/data/models.dart';
import 'package:openpagelex/data/store.dart';
import 'package:openpagelex/l10n/app_localizations.dart';
import 'package:openpagelex/screens/review.dart';
import 'package:openpagelex/widgets/app_button.dart';

import '../helpers.dart';

/// Apart from the other tests of the review: a loaded font stays until the file ends.
void main() {
  const words = [
    ItemInput('lumeta', translations: {'yy': 'one', 'phrase': 'uno'}),
    ItemInput('sirope', translations: {'yy': 'two', 'phrase': 'due'}),
    ItemInput('ibi', translations: {'yy': 'three', 'phrase': 'tre'}),
    ItemInput('obo', translations: {'yy': 'four', 'phrase': 'quattro'}),
  ];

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

  final session = find.byType(ReviewScreen);
  Finder text(String text) =>
      find.descendant(of: session, matching: find.text(text));

  for (final (phone, size, top) in [
    ('iPhone 18 Pro', const Size(402, 874), 62.0),
    ('iPhone 17e', const Size(390, 844), 47.0),
  ]) {
    for (final locale in AppLocalizations.supportedLocales) {
      for (final (direction, isTyped) in [
        for (final direction in Direction.values) (direction, false),
        (Direction.recall, true),
      ]) {
        for (final answer in ['right', 'wrong', 'unknown']) {
          final kind = isTyped ? 'typed' : direction.name;
          testWidgets('$phone, $locale, $kind, $answer: no scrolling', (
            t,
          ) async {
            final l10n = lookupAppLocalizations(locale);
            var now = DateTime(2030, 1, 1, 12);
            final store = readyStore(hints: ['yy', 'phrase'], now: () => now);
            store.createLesson('Lesson 1', [
              for (final word in words)
                ItemInput(
                  word.term,
                  translations: word.translations,
                  note: 'rare',
                ),
            ]);
            // A word learned with options is typed.
            for (final days in isTyped ? [1, 3, 7] : const <int>[]) {
              for (final card in store.today(canSpeak: true).cards) {
                store.answer(card, correct: true, canSpeak: true);
              }
              now = DateTime(2030, now.month, now.day + days, 12);
            }
            for (final card in store.today(canSpeak: true).cards) {
              if (card.direction != direction || card.item.term != 'lumeta') {
                store.answer(card, correct: true, canSpeak: true);
              }
            }
            final card = store.today(canSpeak: true).cards.single;
            expect(card.isTyped, isTyped);

            t.platformDispatcher.localesTestValue = [locale];
            final voice = FakePhoneVoice();
            await pumpApp(
              t,
              store: store,
              voice: voice,
              now: () => now,
              width: size.width,
              height: size.height,
            );
            final insets = FakeViewPadding(top: top, bottom: 34);
            t.view
              ..padding = insets
              ..viewPadding = insets;
            await tapOn(t, find.widgetWithText(AppButton, l10n.startReview));
            if (direction == Direction.listen) await voice.started();

            if (answer == 'unknown') {
              await t.tap(text(l10n.dontKnow));
            } else if (isTyped) {
              await t.enterText(
                find.byType(CupertinoTextField),
                answer == 'right' ? 'lumeta' : 'xyz',
              );
              await t.pump();
              await t.tap(find.widgetWithText(AppButton, l10n.check));
            } else {
              final option = words[answer == 'right' ? 0 : 1];
              await t.tap(
                text(
                  direction == Direction.recall
                      ? option.term
                      : option.translations['yy']!,
                ),
              );
            }
            await t.pumpAndSettle();

            expect(
              text(switch (answer) {
                'right' => l10n.correct,
                'wrong' => l10n.incorrect,
                _ => l10n.hereItIs,
              }),
              findsOneWidget,
            );
            expect(text(l10n.noteText('rare')), findsOneWidget);
            final page = t.state<ScrollableState>(
              find
                  .descendant(of: session, matching: find.byType(Scrollable))
                  .first,
            );
            expect(page.position.maxScrollExtent, 0);
          });
        }
      }
    }
  }
}
