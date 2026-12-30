import 'dart:async';
import 'dart:math';

import 'package:flutter/cupertino.dart' show CupertinoPicker;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openpagelex/data/models.dart';
import 'package:openpagelex/data/store.dart';
import 'package:openpagelex/ink/ink_body.dart';
import 'package:openpagelex/ink/ink_level.dart';
import 'package:openpagelex/ink/ink_stage.dart';
import 'package:openpagelex/l10n/app_localizations.dart';
import 'package:openpagelex/screens/check.dart';
import 'package:openpagelex/screens/lesson.dart';
import 'package:openpagelex/screens/lesson_manual.dart';
import 'package:openpagelex/screens/photos.dart';
import 'package:openpagelex/screens/review.dart';
import 'package:openpagelex/speech/speech.dart';
import 'package:openpagelex/study/word_level.dart';
import 'package:openpagelex/theme/theme.dart';
import 'package:openpagelex/widgets/app_button.dart';
import 'package:openpagelex/widgets/empty_state.dart';
import 'package:openpagelex/widgets/row_group.dart';

import '../helpers.dart';

void main() {
  List<ItemInput> words(int count, [String prefix = 'w']) => [
    for (var i = 0; i < count; i++)
      ItemInput('$prefix$i', translations: {'yy': 'to $prefix$i'}),
  ];

  final review = find.widgetWithText(AppButton, 'Review');

  Blot blot(WidgetTester t) => t
      .widgetList<Blot>(find.byType(Blot))
      .singleWhere((blot) => blot.who == Ink.blot);

  /// Also stops the voice, if the first of the shuffled cards is a listening one.
  Future<void> closeReview(WidgetTester t) async {
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
  }

  void answer(Store store, int count) {
    for (final card in store.today(canSpeak: true).cards.take(count)) {
      store.answer(card, correct: true, canSpeak: true);
    }
  }

  testWidgets('the frame of the text for VoiceOver leaves out the buttons', (
    t,
  ) async {
    final semantics = t.ensureSemantics();
    await pumpApp(t, store: readyStore());
    final text = find.text('Start with a page from your textbook');
    final node = t.getSemantics(text);
    expect(node.rect.height, t.getSize(find.byType(EmptyState)).height);
    semantics.dispose();
  });

  testWidgets('without lessons offers a photo and typing', (t) async {
    final store = readyStore();
    await pumpApp(t, store: store);
    expect(find.text('Start with a page from your textbook'), findsOneWidget);
    expect(find.widgetWithText(AppButton, 'Add pages'), findsOneWidget);
    expect(blot(t).pose, InkPose.calm);
    await tapOn(t, find.text('Enter words by hand'));
    expect(find.text('Lesson name'), findsOneWidget);
  });

  group('the photo button without lessons asks where to take photos from', () {
    final button = find.widgetWithText(AppButton, 'Add pages');

    for (final (source, count) in [
      ('Take a photo', 1),
      ('Choose from library', 2),
    ]) {
      testWidgets(source, (t) async {
        final store = readyStore();
        final picker = FakePicker()
          ..pictures.addAll([for (var i = 0; i < 2; i++) testPicture()]);
        final photos = testPhotos(store, picker: picker);
        await pumpApp(t, store: store, photos: photos);
        await tapOn(t, button);
        expect(find.text('New lesson'), findsOneWidget);
        // It is on the screen under the panel already.
        expect(
          find.widgetWithText(AppRow, 'Enter words by hand'),
          findsNothing,
        );
        expect(store.drafts(), isEmpty);

        await t.tap(find.widgetWithText(AppRow, source));
        await settlePhotos(t);
        expect(find.byType(PhotosScreen), findsOneWidget);
        expect(photos.of(store.drafts().single.id), hasLength(count));
      });
    }

    testWidgets('a closed panel leaves no draft', (t) async {
      final store = readyStore();
      await pumpApp(t, store: store);
      await tapOn(t, button);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(find.text('Choose from library'), findsNothing);
      expect(store.drafts(), isEmpty);
      expect(button, findsOneWidget);
    });

    for (final locale in ['en', 'ru']) {
      testWidgets('fits a narrow phone with a large text, $locale', (t) async {
        t.platformDispatcher.localesTestValue = [Locale(locale)];
        final l10n = lookupAppLocalizations(Locale(locale));
        await pumpApp(t, store: readyStore(), width: 320, textScale: 3);
        await tapOn(t, find.widgetWithText(AppButton, l10n.addPages));
        for (final text in [
          l10n.takePhoto,
          l10n.chooseFromLibrary,
          l10n.chooseFromPdf,
        ]) {
          final row = find.widgetWithText(AppRow, text);
          await scrollTo(t, row);
          expect(row.hitTestable(), findsOneWidget);
        }
        expect(t.takeException(), isNull);
      });
    }
  });

  group('a draft without lessons', () {
    final goOn = find.widgetWithText(AppButton, 'Continue draft');
    final takePhoto = find.widgetWithText(AppButton, 'Add pages');
    const found = WordsAnswer(
      title: 'Lesson 1',
      words: [
        FoundWord(
          'aba',
          translations: {'yy': 'one'},
          note: '',
          otherTranslations: {},
          doubt: null,
        ),
      ],
      isComplete: true,
    );

    /// A store whose clock never stands still: the order of drafts depends on it.
    Store tickingStore() {
      var now = testNow();
      return readyStore(
        now: () => now = now.add(const Duration(milliseconds: 1)),
      );
    }

    Future<void> back(WidgetTester t) async {
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
    }

    testWidgets('with photos is offered as soon as it has one', (t) async {
      final store = readyStore();
      final picker = FakePicker()..pictures.add(testPicture());
      final photos = testPhotos(store, picker: picker);
      await pumpApp(t, store: store, photos: photos);
      expect(goOn, findsNothing);
      await t.runAsync(() => photos.pick(.camera));
      await t.pumpAndSettle();
      expect(find.text('You started a new lesson'), findsOneWidget);
      expect(find.text('Start with a page from your textbook'), findsNothing);
      expect(takePhoto, findsNothing);
      await scrollTo(t, goOn);
      await t.tap(goOn);
      await settlePhotos(t);
      expect(find.byType(PhotosScreen), findsOneWidget);
      await back(t);

      store.deleteDraft(store.drafts().single.id);
      await t.pumpAndSettle();
      expect(goOn, findsNothing);
      expect(takePhoto, findsOneWidget);
    });

    testWidgets('with found words opens them', (t) async {
      final store = readyStore();
      store.saveDraftWords(store.createDraft(), found);
      await pumpApp(t, store: store);
      await tapOn(t, goOn);
      expect(find.byType(CheckScreen), findsOneWidget);
    });

    testWidgets('by hand becomes a lesson, and the day begins', (t) async {
      final store = readyStore()..saveManualDraft(null, 'Lesson 1', words(2));
      await pumpApp(t, store: store);
      await tapOn(t, goOn);
      expect(find.byType(ManualLessonScreen), findsOneWidget);
      await tapOn(t, find.text('Save 2 words'));
      expect(store.lessons(), hasLength(1));
      expect(find.byType(LessonScreen), findsNothing);
      expect(goOn, findsNothing);
      expect(review, findsOneWidget);
    });

    testWidgets('is the newest one that is not empty', (t) async {
      final store = tickingStore()
        ..saveManualDraft(null, 'Lesson 1', words(1))
        // Even if it has only a title.
        ..saveManualDraft(null, 'Lesson 2', const [])
        // The camera is open.
        ..createDraft();
      await pumpApp(t, store: store);
      await tapOn(t, goOn);
      expect(find.text('Lesson 2'), findsOneWidget);
      await back(t);
      await tapOn(t, find.text('Keep as a draft'));

      await tapOn(t, find.widgetWithText(AppButton, 'Enter words by hand'));
      expect(find.byType(ManualLessonScreen), findsOneWidget);
      expect(find.text('Lesson 2'), findsNothing);
    });

    testWidgets('an empty one is not offered', (t) async {
      final store = readyStore()..createDraft();
      await pumpApp(t, store: store);
      expect(goOn, findsNothing);
      expect(takePhoto, findsOneWidget);
    });

    testWidgets('is not offered when there is a lesson', (t) async {
      final store = readyStore()
        ..createLesson('Lesson 1', words(2))
        ..saveManualDraft(null, 'Lesson 2', words(1));
      await pumpApp(t, store: store);
      expect(goOn, findsNothing);
      expect(review, findsOneWidget);
    });

    for (final locale in ['en', 'ru']) {
      testWidgets('fits a narrow phone with a large text, $locale', (t) async {
        t.platformDispatcher.localesTestValue = [Locale(locale)];
        final l10n = lookupAppLocalizations(Locale(locale));
        final store = readyStore()
          ..saveManualDraft(null, '$longPhrase $longWord', const []);
        await pumpApp(t, store: store, textScale: 3);
        for (final text in [
          l10n.draftStartedText,
          l10n.continueDraft,
          l10n.enterByHand,
        ]) {
          await scrollTo(t, find.text(text));
          expect(find.text(text).hitTestable(), findsOneWidget);
        }
      });
    }
  });

  for (final (name, items) in [
    ('one word', words(1)),
    ('an empty lesson', <ItemInput>[]),
  ]) {
    testWidgets('$name is not a finished day', (t) async {
      final store = readyStore();
      final lesson = store.createLesson('Lesson 1', items);
      await pumpApp(t, store: store);
      expect(find.text('Add at least one more word'), findsOneWidget);
      expect(find.text('All done for today'), findsNothing);
      expect(store.overview(canSpeak: true).minLeft, 1);
      await tapOn(t, find.widgetWithText(AppButton, 'Add a word'));
      await t.enterText(find.byType(EditableText).first, 'new');
      await t.enterText(find.byType(EditableText).at(1), 'to new');
      await t.pumpAndSettle();
      await tapOn(t, find.text('Done'));
      expect(store.items(lesson).last.term, 'new');
    });
  }

  testWidgets('words without translations lead to their lesson', (t) async {
    final store = readyStore();
    final lesson = store.createLesson('Lesson 1', words(3));
    store
      ..createLesson('Lesson 2', const [])
      ..addHintLanguage('zz')
      ..removeHintLanguage('yy');
    await pumpApp(t, store: store);
    expect(find.text('Your words have no translation'), findsOneWidget);
    expect(find.text('Add at least one more word'), findsNothing);
    expect(find.text('All done for today'), findsNothing);
    await tapOn(t, find.widgetWithText(AppButton, 'Open lesson'));
    expect(t.widget<LessonScreen>(find.byType(LessonScreen)).id, lesson);

    Future<void> translateAndGoBack(int index) async {
      final item = store.items(lesson)[index];
      store.updateItem(
        item.id,
        ItemInput(item.term, translations: {'zz': 'to $index'}),
      );
      await t.pumpAndSettle();
      await tapOn(t, find.bySemanticsLabel('Today').hitTestable().first);
      expect(find.byType(LessonScreen), findsNothing);
    }

    await translateAndGoBack(0);
    expect(find.text('Translate one more word'), findsOneWidget);
    expect(find.text('Add at least one more word'), findsNothing);
    await tapOn(t, find.widgetWithText(AppButton, 'Open lesson'));
    expect(t.widget<LessonScreen>(find.byType(LessonScreen)).id, lesson);

    await translateAndGoBack(1);
    expect(review, findsOneWidget);
  });

  testWidgets('one more translation: skips a translated lesson', (t) async {
    final store = readyStore();
    final lesson = store.createLesson('Lesson 1', const [ItemInput('aba')]);
    store.createLesson('Lesson 2', words(1));
    await pumpApp(t, store: store);
    expect(find.text('Translate one more word'), findsOneWidget);
    await tapOn(t, find.widgetWithText(AppButton, 'Open lesson'));
    expect(t.widget<LessonScreen>(find.byType(LessonScreen)).id, lesson);
  });

  for (final locale in ['en', 'ru']) {
    final l10n = lookupAppLocalizations(Locale(locale));
    for (final (translated, title, text) in [
      (0, l10n.wordsNotTranslated, l10n.noTranslations),
      (1, l10n.oneMoreTranslation, l10n.oneMoreWordText),
    ]) {
      testWidgets('$title: fits a large text', (t) async {
        t.platformDispatcher.localesTestValue = [Locale(locale)];
        final store = readyStore()
          ..createLesson('$longPhrase $longWord', [
            ItemInput(longWord),
            ...words(translated),
          ]);
        await pumpApp(t, store: store, width: 320, textScale: 3);
        for (final line in [title, text, l10n.openLesson]) {
          await scrollTo(t, find.text(line));
          expect(find.text(line).hitTestable(), findsOneWidget);
        }
        await tapOn(t, find.text(l10n.openLesson));
        expect(find.byType(LessonScreen), findsOneWidget);
        expect(t.takeException(), isNull);
      });
    }
  }

  testWidgets('shows one number, how much is left in all', (t) async {
    final semantics = t.ensureSemantics();
    final store = readyStore()
      ..createLesson('Lesson 1', words(2))
      ..createLesson('Lesson 2', words(3, 'x'));
    store.setSetting(Setting.newPerDay, '8');
    await pumpApp(t, store: store, width: 393, height: 852);
    final numbers = find.textContaining(RegExp(r'^\d+$'));
    final spoken = find.bySemanticsLabel(RegExp(r'\d+ cards?'));
    expect(t.widget<Text>(numbers).data, '8');
    expect(spoken, findsOneWidget);
    expect(find.bySemanticsLabel('8 cards'), findsOneWidget);
    expect(find.text('8 of them are new'), findsOneWidget);
    for (final title in ['Lesson 1', 'Lesson 2']) {
      expect(
        t.getSemantics(find.text(title)),
        isSemantics(label: title, isButton: true, hasTapAction: true),
      );
    }
    expect(blot(t).pose, InkPose.day(1, numberOutside: false));
    answer(store, 6);
    await t.pumpAndSettle();
    expect(find.text('Lesson 1'), findsNothing);
    expect(find.text('Lesson 2'), findsOneWidget);
    expect(t.widget<Text>(numbers).data, '2');
    expect(spoken, findsOneWidget);
    expect(blot(t).pose, InkPose.day(.25, numberOutside: true));
    semantics.dispose();
  });

  testWidgets('a lesson with only new cards is hidden after the limit', (
    t,
  ) async {
    var now = testNow();
    final store = readyStore(now: () => now)
      ..createLesson('Lesson 1', words(2))
      ..createLesson('Lesson 2', words(3, 'x'));
    store.setSetting(Setting.newPerDay, '6');
    answer(store, 6);
    now = now.add(const Duration(days: 1));
    await pumpApp(t, store: store, now: () => now);
    await scrollTo(t, find.text('Lesson 2'));
    expect(find.text('Lesson 2'), findsOneWidget);
    for (final card in store.today(canSpeak: true).cards) {
      if (card.progress.introducedOn != null) continue;
      store.answer(card, correct: true, canSpeak: true);
    }
    await t.pumpAndSettle();
    expect(find.bySemanticsLabel('6 cards'), findsOneWidget);
    expect(find.text('Lesson 2'), findsNothing);
    await tapOn(t, find.text('Lesson 1'));
    expect(find.text('1 of 6'), findsOneWidget);
    await closeReview(t);
  });

  testWidgets('a tap on a lesson reviews only its cards', (t) async {
    final store = readyStore()
      ..createLesson('Lesson 1', words(2))
      ..createLesson('Lesson 2', words(1, 'x'));
    await pumpApp(t, store: store);
    await tapOn(t, find.text('Lesson 2'));
    expect(find.text('1 of 3'), findsOneWidget);
    await closeReview(t);
  });

  testWidgets('a lesson counts its cards within the limit', (t) async {
    final store = readyStore()
      ..createLesson('Lesson 1', words(2))
      ..createLesson('Lesson 2', words(3, 'x'));
    store.setSetting(Setting.newPerDay, '4');
    await pumpApp(t, store: store);
    await tapOn(t, find.text('Lessons').last);
    await tapOn(t, find.text('Lesson 2'));
    await tapOn(t, find.widgetWithText(AppButton, 'Review 4'));
    expect(find.text('1 of 4'), findsOneWidget);
    await closeReview(t);
  });

  testWidgets('the blot does not grow after a new lesson', (t) async {
    final store = readyStore()..createLesson('Lesson 1', words(2));
    await pumpApp(t, store: store, width: 393, height: 852);
    expect(blot(t).width, Sizes.blot);
    answer(store, 3);
    await t.pumpAndSettle();
    final width = blot(t).width;
    expect(width, closeTo(Sizes.blot * .72, .01));
    final top = t.getTopLeft(review).dy;
    store.createLesson('Lesson 2', words(9, 'x'));
    await t.pumpAndSettle();
    expect(blot(t).width, width);
    expect(find.bySemanticsLabel('17 cards'), findsOneWidget);
    expect(t.getTopLeft(review).dy, top, reason: 'the button stays');
  });

  testWidgets('a higher limit after a finished day fills the blot again', (
    t,
  ) async {
    final store = readyStore()..createLesson('Lesson 1', words(10));
    store.setSetting(Setting.newPerDay, '10');
    await pumpApp(t, store: store, width: 393, height: 852);
    final full = blot(t).width;
    // Through a review: its movement must not come back with the new cards.
    await tapOn(t, review);
    answer(store, 10);
    await closeReview(t);
    expect(find.text('All done for today'), findsOneWidget);
    expect(blot(t).pose, InkPose.day(0, numberOutside: true));
    expect(blot(t).width, lessThan(full));

    await tapOn(t, find.text('Settings').last);
    await tapOn(t, find.text('New cards per day'));
    await t.drag(find.byType(CupertinoPicker), const Offset(0, -5000));
    await t.pumpAndSettle();
    await tapOn(t, find.text('Done'));
    await tapOn(t, find.text('Today').last);
    expect(find.text('All done for today'), findsNothing);
    expect(review, findsOneWidget);
    expect(blot(t).pose, InkPose.day(1, numberOutside: false));
    expect(blot(t).width, full);
    expect(
      find.descendant(of: find.byType(Stack), matching: find.text('20')),
      findsWidgets,
    );

    answer(store, 10);
    await t.pumpAndSettle();
    expect(store.overview(canSpeak: true).minLeft, .5);
    expect(blot(t).width, lessThan(full));
    answer(store, 10);
    await t.pumpAndSettle();
    expect(find.text('All done for today'), findsOneWidget);
    expect(find.textContaining('30\u00a0cards'), findsOneWidget);
    expect(blot(t).pose, InkPose.day(0, numberOutside: true));
  });

  group('how many words have grown today', () {
    List<WordLevel> marks(WidgetTester t) => [
      for (final mark in t.widgetList<LevelMark>(find.byType(LevelMark)))
        mark.level,
    ];
    const all = [WordLevel.started, WordLevel.growing, WordLevel.learned];

    for (final (count, en, ru) in [
      (1, '1\u00a0word grew today', 'Сегодня подросло 1\u00a0слово'),
      (2, '2\u00a0words grew today', 'Сегодня подросло 2\u00a0слова'),
      (6, '6\u00a0words grew today', 'Сегодня подросло 6\u00a0слов'),
      (21, '21\u00a0words grew today', 'Сегодня подросло 21\u00a0слово'),
    ]) {
      testWidgets('$count', (t) async {
        final store = readyStore()
          ..createLesson('Lesson 1', words(max(2, count)))
          ..setSetting(Setting.newPerDay, count == 1 ? '1' : '99');
        answer(store, 99);
        for (final (language, line, scale) in [
          ('en', en, 1.0),
          ('ru', ru, 1.0),
          ('ru', ru, 3.0),
        ]) {
          store.setSetting(Setting.interfaceLanguage, language);
          await pumpApp(t, store: store, height: 2000, textScale: scale);
          expect(find.text(line), findsOneWidget);
          expect(marks(t), all.sublist(3 - min(3, count)));
        }
      });
    }

    testWidgets('none: no line', (t) async {
      var now = testNow();
      final store = readyStore(now: () => now)
        ..createLesson('Lesson 1', words(2));
      for (final days in [1, 1]) {
        answer(store, 99);
        now = now.add(Duration(days: days));
      }
      await pumpApp(t, store: store, now: () => now);
      expect(find.text('All done for today'), findsOneWidget);
      expect(find.textContaining('grew'), findsNothing);
      expect(marks(t), isEmpty);
    });

    testWidgets('only on a finished day, with the cards taken after it', (
      t,
    ) async {
      final store = readyStore()
        ..createLesson('Lesson 1', words(9))
        ..setSetting(Setting.newPerDay, '9');
      await pumpApp(t, store: store, width: 393, height: 852);
      answer(store, 8);
      await t.pumpAndSettle();
      expect(find.textContaining('grew'), findsNothing);

      answer(store, 1);
      await t.pumpAndSettle();
      final first = store.grownToday();
      final line = find.textContaining('$first\u00a0word');
      final button = find.widgetWithText(AppButton, '9\u00a0more new cards');
      expect(
        t.getBottomLeft(find.textContaining('Tomorrow')).dy,
        lessThan(t.getTopLeft(line).dy),
      );
      expect(t.getBottomLeft(line).dy, lessThan(t.getTopLeft(button).dy));

      await tapOn(t, button);
      expect(find.textContaining('grew'), findsNothing);
      answer(store, 9);
      await t.pumpAndSettle();
      expect(store.grownToday(), greaterThan(first));
      expect(
        find.textContaining('${store.grownToday()}\u00a0words grew'),
        findsOneWidget,
      );
    });
  });

  group('more cards on a finished day', () {
    final returns = find.text('You’ll review them in the coming days.');
    Finder more(int count) =>
        find.widgetWithText(AppButton, '$count\u00a0more new cards');

    /// A finished day with [count] words, three new cards in each.
    Store finished(int count, {int limit = 4}) {
      final store = readyStore()
        ..createLesson('Lesson 1', words(count))
        ..setSetting(Setting.newPerDay, '$limit');
      answer(store, limit);
      return store;
    }

    testWidgets('are taken as many as the button tells, again and again', (
      t,
    ) async {
      final semantics = t.ensureSemantics();
      final store = finished(4);
      await pumpApp(t, store: store, width: 393, height: 852);
      expect(find.bySemanticsLabel('4\u00a0more new cards'), findsOneWidget);
      expect(returns, findsOneWidget);
      expect(find.text('Practice before class'), findsOneWidget);
      await tapOn(t, more(4));
      expect(find.bySemanticsLabel('4 cards'), findsOneWidget);
      expect(find.text('4 of them are new'), findsOneWidget);
      expect(find.byType(ReviewScreen), findsNothing);
      expect(more(4), findsNothing);
      expect(blot(t).pose, InkPose.day(1, numberOutside: false));
      expect(blot(t).width, Sizes.blot);
      expect(store.newPerDay, 4);

      answer(store, 4);
      await t.pumpAndSettle();
      expect(find.textContaining('8\u00a0cards reviewed.'), findsOneWidget);
      expect(
        find.text(
          'These are your last new cards. You’ll review them in the coming days.',
        ),
        findsOneWidget,
      );
      await tapOn(t, more(4));
      answer(store, 4);
      await t.pumpAndSettle();
      expect(more(4), findsNothing);
      expect(
        find.text('No new cards for now. Add a lesson to keep learning.'),
        findsOneWidget,
      );
      semantics.dispose();
    });

    testWidgets('one card', (t) async {
      final store = finished(2, limit: 5);
      await pumpApp(t, store: store);
      expect(
        find.text(
          'This is your last new card. You’ll review it in the coming days.',
        ),
        findsOneWidget,
      );
      await tapOn(t, find.text('1\u00a0more new card'));
      expect(find.bySemanticsLabel('1 card'), findsOneWidget);
    });

    testWidgets('one card of many, by the limit', (t) async {
      await pumpApp(t, store: finished(2, limit: 1));
      expect(find.text('1\u00a0more new card'), findsOneWidget);
      expect(find.text('You’ll review it in the coming days.'), findsOneWidget);
    });

    testWidgets('without a voice the number is the same', (t) async {
      final store = readyStore()
        ..createLesson('Lesson 1', words(3))
        ..setSetting(Setting.newPerDay, '4');
      for (final card in store.today(canSpeak: false).cards) {
        store.answer(card, correct: true, canSpeak: false);
      }
      await pumpApp(
        t,
        store: store,
        voice: FakePhoneVoice(voices: []),
      );
      await tapOn(t, more(2));
      expect(find.bySemanticsLabel('2 cards'), findsOneWidget);
    });

    testWidgets('are off with the limit of 0, but no cards come first', (
      t,
    ) async {
      final store = finished(2);
      store.setSetting(Setting.newPerDay, '0');
      await pumpApp(t, store: store);
      final off = find.text(
        'New cards are off: the limit in Settings is 0\u00a0a\u00a0day.',
      );
      expect(off, findsOneWidget);
      expect(find.textContaining('more new'), findsNothing);
      store.setSetting(Setting.newPerDay, '20');
      answer(store, 20);
      store.setSetting(Setting.newPerDay, '0');
      await t.pumpAndSettle();
      expect(off, findsNothing);
      expect(find.textContaining('No new cards for now.'), findsOneWidget);
    });

    testWidgets('a quick second press takes nothing', (t) async {
      final store = finished(9);
      await pumpApp(t, store: store, width: 393, height: 852);
      await t.tap(more(4));
      await t.tap(more(4));
      await t.pumpAndSettle();
      expect(store.today(canSpeak: true).cards, hasLength(4));
      expect(find.text('OK'), findsNothing);
    });

    testWidgets('after midnight there is the new day and no message', (
      t,
    ) async {
      var now = testNow();
      final store = readyStore(now: () => now)
        ..createLesson('Lesson 1', words(9))
        ..setSetting(Setting.newPerDay, '4');
      answer(store, 4);
      await pumpApp(t, store: store, now: () => now, width: 393, height: 852);
      now = now.add(const Duration(days: 1));
      final scene = blot(t).scene;
      await tapOn(t, more(4));
      expect(blot(t).scene, same(scene), reason: 'no drops');
      expect(find.text('OK'), findsNothing);
      expect(find.bySemanticsLabel('8 cards'), findsOneWidget);
    });

    testWidgets('a screen reader goes to the number', (t) async {
      final semantics = t.ensureSemantics();
      final focused = <int>[];
      t.binding.defaultBinaryMessenger.setMockDecodedMessageHandler<Object?>(
        SystemChannels.accessibility,
        (message) async {
          if (message case {'type': 'focus', 'nodeId': final int id}) {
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
      await pumpApp(t, store: finished(9), textScale: 3);
      await tapOn(t, more(4));
      expect(focused, [t.getSemantics(find.bySemanticsLabel('4 cards')).id]);
      semantics.dispose();
    });

    for (final (locale, scale) in [
      for (final locale in ['en', 'ru'])
        for (final scale in [1.0, 1.5, 3.0]) (locale, scale),
    ]) {
      testWidgets('fit a narrow phone, $locale, x$scale', (t) async {
        t.platformDispatcher.localesTestValue = [Locale(locale)];
        addTearDown(t.platformDispatcher.clearLocalesTestValue);
        final store = readyStore()
          ..setSetting(Setting.newPerDay, '99')
          ..createLesson(longPhrase, words(40))
          ..createLesson(longWord, words(40, 'x'));
        answer(store, 99);
        await pumpApp(t, store: store, textScale: scale);
        void expectPinkClear() => expect(
          t
              .getRect(
                find.byWidgetPredicate((w) => w is Blot && w.who == Ink.pink),
              )
              .bottom,
          closeTo(t.getRect(find.byWidget(blot(t))).bottom, .1),
        );
        expectPinkClear();
        final button = find.textContaining(RegExp('99\u00a0(more|новых)'));
        await scrollTo(t, button);
        final paragraph = t.renderObject<RenderParagraph>(button);
        expect(paragraph.didExceedMaxLines, isFalse);
        expect(paragraph.size.width, lessThan(320));
        await scrollTo(t, find.text(longWord));
        await tapOn(t, button);
        expect(
          find.bySemanticsLabel(RegExp('^99 (cards|карточек)\$')),
          findsOneWidget,
        );
        // The number is under the blot.
        if (scale > 1.2) expectPinkClear();
      });
    }
  });

  testWidgets('a finished day tells about tomorrow', (t) async {
    var now = testNow();
    final store = readyStore(now: () => now)
      ..createLesson('Lesson 1', words(2));
    answer(store, 6);
    await pumpApp(t, store: store, now: () => now);
    expect(find.text('All done for today'), findsOneWidget);
    expect(
      find.text('6\u00a0cards reviewed. Tomorrow:\u00a06.'),
      findsOneWidget,
    );
    expect(review, findsNothing);
    expect(blot(t).pose, InkPose.day(0, numberOutside: true));

    // The app stays in memory until the morning.
    now = now.add(const Duration(days: 1));
    for (final state in const [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      t.binding.handleAppLifecycleStateChanged(state);
    }
    await t.pumpAndSettle();
    expect(find.bySemanticsLabel('6 cards'), findsOneWidget);

    answer(store, 6);
    await t.pumpAndSettle();
    expect(
      find.text('6\u00a0cards reviewed. Nothing to review tomorrow.'),
      findsOneWidget,
    );
  });

  testWidgets('a finished day offers the exercises of each lesson', (t) async {
    final store = readyStore()
      ..createLesson('Lesson 1', words(2))
      ..createLesson('Empty', const [])
      ..createLesson('Lesson 2', words(1, 'x'));
    await pumpApp(t, store: store);
    expect(find.text('Practice before class'), findsNothing);
    answer(store, 9);
    await t.pumpAndSettle();
    await scrollTo(t, find.text('Lesson 2'));
    expect(find.text('Practice before class'), findsOneWidget);
    expect(find.text('Empty'), findsNothing);
    await tapOn(t, find.text('Lesson 2'));
    expect(
      find.textContaining('Lesson 2\u2069. Exercises do not change'),
      findsOneWidget,
    );
    await tapOn(t, startOf('Spelling'));
    expect(find.text('to x0'), findsOneWidget);
    // Back to the exercises, then to the day.
    for (var i = 0; i < 2; i++) {
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
    }
    expect(find.text('All done for today'), findsOneWidget);
  });

  for (final scale in [1.0, 3.0]) {
    testWidgets('a finished day fits, x$scale', (t) async {
      final store = readyStore()
        ..createLesson(longPhrase, words(1))
        ..createLesson(longWord, words(1, 'x'));
      answer(store, 6);
      await pumpApp(t, store: store, textScale: scale);
      await scrollTo(t, find.text(longWord));
      expect(find.text(longWord).hitTestable(), findsOneWidget);
    });
  }

  testWidgets('nothing is counted until the voice is known', (t) async {
    final phone = FakePhoneVoice();
    final gate = Completer<void>();
    phone.answer = gate.future;
    final store = readyStore()..createLesson('Lesson 1', words(2));
    // Only listening is left.
    for (final card in store.today(canSpeak: true).cards) {
      if (card.direction == Direction.listen) continue;
      store.answer(card, correct: true, canSpeak: true);
    }
    await pumpApp(t, store: store, voice: phone);
    expect(find.text('All done for today'), findsNothing);
    expect(review, findsNothing);
    await tapOn(t, find.text('Lessons').last);
    await tapOn(t, find.text('Lesson 1'));
    expect(t.widget<AppButton>(review).onTap, isNull);
    gate.complete();
    await t.pumpAndSettle();
    expect(find.widgetWithText(AppButton, 'Review 2'), findsOneWidget);
    expect(store.overview(canSpeak: true).minLeft, closeTo(1 / 3, .01));
  });

  testWidgets('says why only listening is left', (t) async {
    const reason =
        'Only Listen cards are left: they could not be played last time.';
    final phone = FakePhoneVoice();
    final store = readyStore()..createLesson('Lesson 1', words(2));
    for (final card in store.today(canSpeak: true).cards) {
      if (card.direction == Direction.listen) continue;
      store.answer(card, correct: true, canSpeak: true);
    }
    await pumpApp(t, store: store, voice: phone);
    expect(find.text(reason), findsNothing);
    await tapOn(t, review);
    await phone.finished('failed');
    await t.pumpAndSettle();
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.text(reason), findsOneWidget);
    await tapOn(t, review);
    await phone.finished('spoken');
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.text(reason), findsNothing);
  });

  testWidgets('names the reason of Gemini', (t) async {
    final store = readyStore()..createLesson('Lesson 1', words(2));
    for (final card in store.today(canSpeak: true).cards) {
      if (card.direction == Direction.listen) continue;
      store.answer(card, correct: true, canSpeak: true);
    }
    final phone = FakePhoneVoice();
    final speech = testSpeech(store);
    await pumpApp(t, store: store, voice: phone, speech: speech);
    for (final (reason, part) in [
      (SpeechResult.noNetwork, 'there was no internet'),
      (SpeechResult.limit, 'the Gemini limit was reached'),
      (SpeechResult.wrongKey, 'Google rejected the voice key'),
      (SpeechResult.unfitModel, 'the voice model didn’t work'),
      (SpeechResult.noAnswer, 'Gemini did not answer'),
    ]) {
      speech.postponedBecause = reason;
      await t.pumpAndSettle();
      expect(
        find.text('Only Listen cards are left: $part last time.'),
        findsOneWidget,
      );
    }
  });

  for (final (locale, scale) in [
    for (final locale in ['en', 'ru'])
      for (final scale in [1.0, 1.2, 1.5, 3.0]) (locale, scale),
  ]) {
    testWidgets('three digits and long titles fit, $locale, x$scale', (
      t,
    ) async {
      t.platformDispatcher.localesTestValue = [Locale(locale)];
      addTearDown(t.platformDispatcher.clearLocalesTestValue);
      final store = readyStore();
      store.setSetting(Setting.newPerDay, '100');
      store
        ..createLesson(longPhrase, words(40))
        ..createLesson(longWord, words(40, 'x'));
      await pumpApp(t, store: store, textScale: scale);
      final number = find.text('100');
      final place = t.getRect(find.byWidget(blot(t)));
      final rect = t.getRect(number);
      if (scale <= 1.2) {
        expect(place.contains(rect.topLeft), isTrue);
        expect(place.contains(rect.bottomRight), isTrue);
      } else {
        expect(rect.top, greaterThanOrEqualTo(place.bottom));
        final pink = find.byWidgetPredicate(
          (widget) => widget is Blot && widget.who == Ink.pink,
        );
        expect(
          t
              .getRect(find.text(locale == 'en' ? 'cards' : 'карточек'))
              .overlaps(t.getRect(pink)),
          isFalse,
        );
      }
      for (final title in [longPhrase, longWord]) {
        await scrollTo(t, find.text(title));
        expect(find.text(title).hitTestable(), findsOneWidget);
        final paragraph = t.renderObject<RenderParagraph>(find.text(title));
        expect(paragraph.didExceedMaxLines, isFalse);
        expect(paragraph.size.width, lessThan(320));
      }
    });
  }

  for (final (perDay, width, scale) in [
    (8, 393.0, 1.0),
    (24, 393.0, 1.2),
    (24, 320.0, 1.0),
    (132, 430.0, 1.0),
    (132, 320.0, 1.2),
  ]) {
    testWidgets('$perDay cards never cover the face, $width x$scale', (
      t,
    ) async {
      final store = readyStore();
      store.setSetting(Setting.newPerDay, '$perDay');
      store.createLesson('Lesson 1', words(50));
      await pumpApp(t, store: store, width: width, textScale: scale);
      for (var left = perDay; left >= perDay * .75; left--) {
        final Blot(:pose, width: size) = blot(t);
        final place = t.getRect(find.byWidget(blot(t)));
        final number = t.getRect(find.text('$left').first);
        // The painter draws in 1/120 of the width, 3 below the center; the line of the closed
        // mouth ends 6.2 below its corners.
        double y(double y) => place.center.dy + (y + 3) * size / 120;
        expect(pose.open, 0);
        expect(number.top, greaterThan(y(pose.mouthY + 6.2)), reason: '$left');
        expect(number.top, greaterThan(y(pose.eyeY + pose.eyeR)));
        expect(t.getRect(find.text('cards')).bottom, lessThan(place.bottom));
        answer(store, 1);
        await t.pumpAndSettle();
      }
    });
  }

  testWidgets('titles stop growing with a very large text', (t) async {
    final store = readyStore()..createLesson('Lesson 1', words(1));
    await pumpApp(t, store: store, width: 393, height: 852, textScale: 3);
    double scaleOf(String text) =>
        MediaQuery.textScalerOf(t.element(find.text(text))).scale(1);
    expect(scaleOf('Add at least one more word'), closeTo(1.7, .01));
    store.addItems(store.lessons().single.id, words(1, 'x'));
    answer(store, 6);
    await t.pumpAndSettle();
    expect(scaleOf('All done for today'), closeTo(1.7, .01));
  });

  testWidgets('the blots stand in the empty list of lessons', (t) async {
    await pumpApp(t);
    await tapOn(t, find.text('Lessons').last);
    expect(find.text('No lessons yet'), findsOneWidget);
    expect(find.byType(Blot), findsNWidgets(2));
  });
}
