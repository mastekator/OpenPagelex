import 'package:flutter/cupertino.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openpagelex/data/models.dart';
import 'package:openpagelex/l10n/app_localizations.dart';
import 'package:openpagelex/screens/review.dart';
import 'package:openpagelex/theme/theme.dart';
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

  for (final (width, scale) in [
    (320.0, 1.5),
    (320.0, 3.1),
    (360.0, 1.0),
    (393.0, 1.0),
  ]) {
    for (final locale in AppLocalizations.supportedLocales) {
      final l10n = lookupAppLocalizations(locale);

      Future<FakePhoneVoice> open(
        WidgetTester t,
        String exercise, {
        int count = 1,
      }) async {
        t.platformDispatcher.localesTestValue = [locale];
        final store = readyStore();
        store.createLesson('Lesson 1', [
          for (var i = 0; i < count; i++)
            ItemInput('lumeta$i', translations: {'yy': '$i'}),
        ]);
        for (final card in store.today(canSpeak: true).cards) {
          if (card.direction != Direction.listen) {
            store.answer(card, correct: true, canSpeak: true);
          }
        }
        final voice = FakePhoneVoice();
        await pumpApp(
          t,
          store: store,
          voice: voice,
          width: width,
          textScale: scale,
        );
        if (exercise.isEmpty) {
          await tapOn(t, find.widgetWithText(AppButton, l10n.startReview));
          return voice;
        }
        await tapOn(t, find.text(l10n.lessons).last);
        await tapOn(t, find.text('Lesson 1'));
        await tapOn(t, find.widgetWithText(AppButton, l10n.exercises));
        await tapOn(t, startOf(exercise));
        return voice;
      }

      void expectWhole(WidgetTester t, String title) {
        final paragraph = t.renderObject<RenderParagraph>(text(title));
        for (final word in RegExp(r'\S+').allMatches(title)) {
          final boxes = paragraph.getBoxesForSelection(
            TextSelection(baseOffset: word.start, extentOffset: word.end),
          );
          expect({for (final box in boxes) box.top}, hasLength(1));
        }
        if (scale == 1) expect(paragraph.textScaler.scale(30), 30);
      }

      for (final (typed, title) in [
        ('lumeta0', l10n.correct),
        ('lumata0', l10n.correctWithTypo),
        ('xyz', l10n.incorrect),
        (null, l10n.hereItIs),
      ]) {
        testWidgets('$width, x$scale, $locale: “$title” is not split', (
          t,
        ) async {
          final voice = await open(t, l10n.spelling);
          if (typed == null) {
            await tapOn(t, text(l10n.dontKnow));
          } else {
            await t.enterText(find.byType(CupertinoTextField), typed);
            await t.pump();
            await tapOn(t, find.widgetWithText(AppButton, l10n.check));
          }
          expectWhole(t, title);
          await hearAnswer(t, voice);
        });
      }

      for (final count in [1, 2, 5]) {
        final title = count == 1 ? l10n.postponed : l10n.postponedMany(count);
        testWidgets('$width, x$scale, $locale: “$title” is not split', (
          t,
        ) async {
          final voice = await open(t, '', count: count + 1);
          // The first one goes alone, the others together: no voice is left for them.
          voice.voices = [];
          await voice.finished('failed');
          await t.pumpAndSettle();
          await t.pump(Motion.secondTap);
          expectWhole(t, l10n.postponed);
          await tapOn(t, text(l10n.next));
          expectWhole(t, title);
        });
      }
    }
  }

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
            await hearAnswer(t, voice);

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
