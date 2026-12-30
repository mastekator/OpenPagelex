import 'package:flutter/cupertino.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openpagelex/data/models.dart';
import 'package:openpagelex/data/store.dart';
import 'package:openpagelex/l10n/app_localizations.dart';
import 'package:openpagelex/screens/lesson.dart';
import 'package:openpagelex/screens/lesson_manual.dart';
import 'package:openpagelex/screens/lessons.dart';
import 'package:openpagelex/widgets/app_button.dart';
import 'package:openpagelex/widgets/app_card.dart';
import 'package:openpagelex/widgets/app_field.dart';
import 'package:openpagelex/widgets/nav_bar.dart';

import '../helpers.dart';

void main() {
  Future<void> open(
    WidgetTester t,
    Store store, {
    String? lesson,
    double textScale = 1,
    Brightness brightness = Brightness.light,
  }) async {
    await pumpApp(
      t,
      store: store,
      textScale: textScale,
      brightness: brightness,
    );
    await tapOn(t, find.text('Lessons').last);
    if (lesson != null) await tapOn(t, find.text(lesson));
  }

  /// The text field under the label that starts with [label].
  Finder field(String label) => find.descendant(
    of: find.byWidgetPredicate((w) => w is AppField && w.label.contains(label)),
    matching: find.byType(CupertinoTextField),
  );

  Future<void> type(WidgetTester t, String label, String text) async {
    await t.enterText(field(label), text);
    await t.pumpAndSettle();
  }

  Future<void> back(WidgetTester t) async {
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
  }

  Future<void> tapAbovePanel(WidgetTester t) async {
    await t.tapAt(const Offset(160, 20));
    await t.pumpAndSettle();
  }

  bool enabled(WidgetTester t, String button) =>
      t.widget<AppButton>(find.widgetWithText(AppButton, button)).onTap != null;

  bool doneEnabled(WidgetTester t) =>
      t.widget<NavButton>(find.widgetWithText(NavButton, 'Done')).onTap != null;

  bool focused(WidgetTester t, String label) => t
      .widget<EditableText>(
        find.descendant(of: field(label), matching: find.byType(EditableText)),
      )
      .focusNode
      .hasFocus;

  Store storeWith(List<ItemInput> words, {List<String> hints = const ['yy']}) =>
      readyStore(hints: hints)..createLesson('Lesson 1', words);

  const word = ItemInput('aba', translations: {'yy': 'one'}, note: 'hm');

  group('a lesson by hand', () {
    Future<void> addWord(WidgetTester t, String term) async {
      await tapOn(t, find.text('Add a word'));
      await type(t, 'Xaxa', term);
      await tapOn(t, find.text('Done'));
    }

    testWidgets('is saved with a name and a word, then opens', (t) async {
      final store = readyStore();
      await open(t, store);
      expect(find.text('No lessons yet'), findsOneWidget);
      await tapOn(t, find.widgetWithText(AppButton, 'New lesson'));
      await tapOn(t, find.text('Enter words by hand'));
      expect(enabled(t, 'Save'), isFalse);

      await type(t, 'Lesson name', 'Lesson 1');
      expect(enabled(t, 'Save'), isFalse);
      await addWord(t, 'aba');
      expect(enabled(t, 'Save 1 word'), isTrue);
      // The keyboard does not come back for the name.
      expect(t.testTextInput.isVisible, isFalse);
      await type(t, 'Lesson name', '  ');
      expect(enabled(t, 'Save 1 word'), isFalse);
      await type(t, 'Lesson name', ' Lesson 1 ');
      await addWord(t, 'ebe');
      expect(store.lessons(), isEmpty);
      await tapOn(t, find.text('Save 2 words'));

      final lesson = store.lessons().single;
      expect((lesson.title, lesson.itemCount), ('Lesson 1', 2));
      expect(find.byType(LessonScreen), findsOneWidget);
      await scrollTo(t, find.text('ebe'));
      expect(find.text('ebe'), findsOneWidget);
      await back(t);
      expect(find.text('Not started yet\u00a0· 2\u00a0words'), findsOneWidget);
    });

    testWidgets('asks for a name when only the name is missing', (t) async {
      final semantics = t.ensureSemantics();
      final hint = find.text('Add a name');
      await open(t, readyStore());
      await tapOn(t, find.bySemanticsLabel('New lesson').first);
      await tapOn(t, find.text('Enter words by hand'));
      expect(hint, findsNothing);
      await addWord(t, 'aba');
      expect(
        t.getSemantics(hint),
        isSemantics(label: 'Add a name', isLiveRegion: true),
      );
      await type(t, 'Lesson name', 'L');
      expect(hint, findsNothing);
      await type(t, 'Lesson name', '  ');
      expect(hint, findsOneWidget);
      await type(t, 'Lesson name', 'Lesson 1');
      expect(hint, findsNothing);
      await tapOn(t, find.text('aba'));
      await tapOn(t, find.text('Delete word'));
      await tapOn(t, find.text('Delete'));
      await type(t, 'Lesson name', '');
      expect(hint, findsNothing);
      semantics.dispose();
    });

    testWidgets('its words can be changed and deleted', (t) async {
      final store = readyStore();
      await open(t, store);
      await tapOn(t, find.bySemanticsLabel('New lesson').first);
      await tapOn(t, find.text('Enter words by hand'));
      await addWord(t, 'aba');
      await tapOn(t, find.text('aba'));
      // There is no progress to talk about yet.
      expect(find.textContaining('progress'), findsNothing);
      await type(t, 'Xaxa', 'ebe');
      await tapOn(t, find.text('Done'));
      await tapOn(t, find.text('ebe'));
      await tapOn(t, find.text('Delete word'));
      expect(find.text('Delete “\u2066ebe\u2069”?'), findsOneWidget);
      expect(find.textContaining('progress'), findsNothing);
      await tapOn(t, find.text('Delete'));
      expect(find.text('ebe'), findsNothing);
      expect(find.textContaining('Add the first word'), findsOneWidget);
    });

    Future<void> start(WidgetTester t) async {
      await tapOn(t, find.bySemanticsLabel('New lesson').first);
      await tapOn(t, find.text('Enter words by hand'));
    }

    testWidgets('leaving asks only when there is something to lose', (t) async {
      final store = readyStore();
      await open(t, store);
      for (final leave in [
        back,
        swipeBack,
        (WidgetTester t) => tapOn(t, find.text('Cancel')),
      ]) {
        await start(t);
        await type(t, 'Lesson name', ' ');
        await leave(t);
        expect(find.byType(ManualLessonScreen), findsNothing);
        expect(store.drafts(), isEmpty);

        await start(t);
        await type(t, 'Lesson name', 'Lesson 1');
        await leave(t);
        expect(find.text('Keep the lesson for later?'), findsOneWidget);
        await tapOn(t, find.text('Keep editing'));
        expect(find.text('Lesson 1'), findsOneWidget);
        await leave(t);
        await tapOn(t, find.text('Delete draft'));
        expect(find.byType(ManualLessonScreen), findsNothing);
        expect(store.drafts(), isEmpty);
        expect(find.text('No lessons yet'), findsOneWidget);

        await start(t);
        await type(t, 'Lesson name', 'Lesson 1');
        await addWord(t, 'aba');
        await leave(t);
        await tapOn(t, find.text('Keep as a draft'));
        expect(find.byType(ManualLessonScreen), findsNothing);
        expect(store.lessons(), isEmpty);
        expect(find.text('Lesson 1'), findsOneWidget);
        store.deleteDraft(store.drafts().single.id);
        await t.pumpAndSettle();
      }
    });

    testWidgets('is in the draft after every change', (t) async {
      final store = readyStore();
      List<String> saved() => [
        for (final word in store.manualDraft(store.drafts().single.id)!.words)
          word.term,
      ];
      await open(t, store);
      await start(t);
      var notifications = 0;
      store.addListener(() => notifications++);
      await type(t, 'Lesson name', 'L');
      await type(t, 'Lesson name', 'Lesson 1');
      expect(store.drafts().single.title, 'Lesson 1');
      // "Today" under this screen must not be counted again on every letter.
      expect(notifications, 0);

      await addWord(t, 'aba');
      await addWord(t, 'ebe');
      expect(saved(), ['aba', 'ebe']);
      expect(notifications, 2);
      await tapOn(t, find.text('aba'));
      await type(t, 'Xaxa', 'abaca');
      await type(t, 'Yoyo', 'one');
      await tapOn(t, find.text('Done'));
      expect(saved(), ['abaca', 'ebe']);
      await tapOn(t, find.text('ebe'));
      await tapOn(t, find.text('Delete word'));
      await tapOn(t, find.text('Delete'));
      expect(saved(), ['abaca']);

      await type(t, 'Lesson name', 'Lesson 2');
      await back(t);
      await tapOn(t, find.text('Keep as a draft'));
      expect(find.text('Lesson 2'), findsOneWidget);
      expect(find.text('1 word, not saved yet'), findsOneWidget);
    });

    testWidgets('goes on from the draft after a restart', (t) async {
      final store = readyStore(hints: ['yy', 'zz-Aaaa']);
      store.saveManualDraft(null, 'Lesson 1', const [
        ItemInput('ebe', translations: {'yy': 'two'}, note: 'hm'),
        word,
      ]);
      store
        ..removeHintLanguage('zz-Aaaa')
        ..addHintLanguage('word');
      final photos = testPhotos(store);
      await photos.restore();
      await pumpApp(t, store: store, photos: photos);
      await tapOn(t, find.text('Lessons').last);
      await tapOn(t, find.text('2 words, not saved yet'));
      expect(find.byType(ManualLessonScreen), findsOneWidget);
      expect(find.text('Lesson 1'), findsOneWidget);
      expect(
        t.getTopLeft(find.text('ebe')).dy,
        lessThan(t.getTopLeft(find.text('aba')).dy),
      );
      await tapOn(t, find.text('ebe'));
      expect(find.text('two'), findsWidgets);
      expect(find.text('hm'), findsOneWidget);
      await back(t);

      await tapOn(t, find.text('Save 2 words'));
      expect(find.byType(LessonScreen), findsOneWidget);
      expect(store.lessons().single.itemCount, 2);
      expect(store.drafts(), isEmpty);
    });

    testWidgets('a late correction of the title brings no draft back', (
      t,
    ) async {
      final store = readyStore();
      for (final button in ['Save 1 word', 'Delete draft']) {
        await open(t, store);
        await start(t);
        await type(t, 'Lesson name', 'Lesson 1');
        await addWord(t, 'aba');
        final title = t.widget<CupertinoTextField>(field('Lesson name'));
        if (button == 'Delete draft') await back(t);
        reduceMotion(t, false);
        await t.pump();
        await t.tap(find.text(button));
        await t.pump();
        title.controller!.text = 'Lesson one';
        reduceMotion(t, true);
        await t.pumpAndSettle();
        expect(store.drafts(), isEmpty, reason: button);
        expect(store.lessons(), hasLength(1));
        await t.pumpWidget(const SizedBox());
      }
    });

    testWidgets('an emptied draft goes away without a question', (t) async {
      final store = readyStore()
        ..saveManualDraft(null, 'Lesson 1', const [word]);
      await open(t, store);
      Future<void> empty() async {
        await tapOn(t, find.text('Lesson 1'));
        await type(t, 'Lesson name', '');
        await tapOn(t, find.text('aba'));
        await tapOn(t, find.text('Delete word'));
        await tapOn(t, find.text('Delete'));
      }

      await empty();
      await tapOn(t, find.text('Cancel'));
      expect(find.byType(ManualLessonScreen), findsNothing);
      expect(find.text('Lesson 1'), findsNothing);
      expect(find.text('No lessons yet'), findsOneWidget);

      store.saveManualDraft(null, 'Lesson 1', const [word]);
      await t.pumpAndSettle();
      await empty();
      await type(t, 'Lesson name', 'Lesson 2');
      await type(t, 'Lesson name', 'Lesson 22');
      expect(store.drafts().single.title, 'Lesson 22');
    });

    testWidgets('a new one starts empty, the draft stays', (t) async {
      final store = readyStore()
        ..saveManualDraft(null, 'Lesson 1', const [word]);
      await open(t, store);
      await start(t);
      expect(find.text('Lesson 1'), findsNothing);
      expect(find.text('aba'), findsNothing);
      await type(t, 'Lesson name', 'Lesson 2');
      await back(t);
      await tapOn(t, find.text('Keep as a draft'));
      expect([
        for (final draft in store.drafts()) draft.title,
      ], unorderedEquals(['Lesson 1', 'Lesson 2']));
      expect(find.text('Draft, no words yet'), findsOneWidget);
    });

    testWidgets('a draft with only a title is deleted without an empty line', (
      t,
    ) async {
      final store = readyStore()..saveManualDraft(null, 'Lesson 1', const []);
      await open(t, store);
      await t.drag(find.text('Lesson 1'), const Offset(-300, 0));
      await t.pumpAndSettle();
      expect(find.text('Delete the draft?'), findsOneWidget);
      expect(find.text(''), findsNothing);
      await tapOn(t, find.text('Delete'));
      expect(store.drafts(), isEmpty);
    });

    testWidgets('its draft is deleted from the list', (t) async {
      final semantics = t.ensureSemantics();
      final store = readyStore()..saveManualDraft(null, ' ', const [word]);
      await open(t, store);
      await t.drag(find.text('Draft'), const Offset(-300, 0));
      await t.pumpAndSettle();
      expect(find.text('Delete the draft?'), findsOneWidget);
      expect(find.textContaining('words you entered'), findsOneWidget);
      expect(find.textContaining('photo'), findsNothing);
      await tapOn(t, find.text('Cancel'));
      expect(store.drafts(), hasLength(1));

      t.semantics.customAction(
        find.semantics.byPredicate(
          (node) =>
              node.mergeAllDescendantsIntoThisNode &&
              node.getSemanticsData().label.contains('1 word, not saved yet'),
        ),
        const CustomSemanticsAction(label: 'Delete'),
      );
      await t.pumpAndSettle();
      await tapOn(t, find.text('Delete'));
      expect(store.drafts(), isEmpty);
      semantics.dispose();
    });
  });

  group('lessons', () {
    testWidgets('go in the order they were added', (t) async {
      final store = storeWith(const [])..createLesson('Lesson 2', const []);
      await open(t, store);
      expect(
        t.getTopLeft(find.text('Lesson 1')).dy,
        lessThan(t.getTopLeft(find.text('Lesson 2')).dy),
      );
    });

    testWidgets('are deleted by a swipe, after a question', (t) async {
      final store = storeWith(const [word]);
      await open(t, store);
      Future<void> swipe() async {
        await t.drag(find.text('Lesson 1'), const Offset(-300, 0));
        await t.pumpAndSettle();
      }

      await swipe();
      expect(find.text('Delete “\u2068Lesson 1\u2069”?'), findsOneWidget);
      expect(find.textContaining('Its word and review'), findsOneWidget);
      await tapOn(t, find.text('Cancel'));
      expect(store.lessons(), hasLength(1));
      expect(find.text('Lesson 1').hitTestable(), findsOneWidget);
      await swipe();
      await tapOn(t, find.text('Delete'));
      expect(store.lessons(), isEmpty);
      expect(find.text('No lessons yet'), findsOneWidget);
    });

    for (final wait in const [Duration.zero, Duration(milliseconds: 100)]) {
      testWidgets(
        'and drafts are deleted when the tab changes in ${wait.inMilliseconds} ms',
        (t) async {
          final store = storeWith(const [word])
            ..saveManualDraft(null, 'Rain', const []);
          await open(t, store);
          for (final row in ['Rain', 'Lesson 1']) {
            await t.drag(find.text(row), const Offset(-300, 0));
            await t.pumpAndSettle();
            await t.tap(find.text('Delete'));
            await t.pump(wait);
            await t.tap(find.text('Today').last);
            await t.pumpAndSettle();
            expect(find.byType(LessonsScreen), findsNothing);
            if (row == 'Rain') {
              expect(store.drafts(), isEmpty);
              await tapOn(t, find.text('Lessons').last);
            }
          }
          expect(store.lessons(), isEmpty);
          expect(find.text('Enter words by hand'), findsOneWidget);
        },
      );
    }

    testWidgets('two taps on "Done" in one frame close only the panel', (
      t,
    ) async {
      final store = storeWith(const [word]);
      await open(t, store, lesson: 'Lesson 1');
      await tapOn(t, find.bySemanticsLabel('Lesson actions'));
      await tapOn(t, find.text('Rename'));
      await type(t, 'Lesson name', 'Lesson 9');
      // By a screen reader: the navigator itself drops only touches until the next frame.
      t.semantics.tap(find.semantics.byLabel('Done'));
      t.semantics.tap(find.semantics.byLabel('Done'));
      await t.pumpAndSettle();
      expect(find.text('Done'), findsNothing);
      expect(find.byType(LessonScreen), findsOneWidget);
      expect(store.lessons().single.title, 'Lesson 9');
    });

    testWidgets('are renamed and deleted from the menu', (t) async {
      final store = storeWith(const [word]);
      await open(t, store, lesson: 'Lesson 1');
      final menu = find.bySemanticsLabel('Lesson actions');

      await tapOn(t, menu);
      await tapOn(t, find.text('Rename'));
      expect(focused(t, 'Lesson name'), isTrue);
      await type(t, 'Lesson name', ' ');
      expect(doneEnabled(t), isFalse);
      await type(t, 'Lesson name', 'Lesson 9');
      await tapOn(t, find.text('Done'));
      expect(store.lessons().single.title, 'Lesson 9');
      expect(find.text('Lesson 9'), findsWidgets);

      await tapOn(t, menu);
      await tapOn(t, find.text('Delete lesson'));
      await tapOn(t, find.text('Cancel'));
      expect(store.lessons(), hasLength(1));

      await scrollTo(t, find.text('aba'));
      await tapOn(t, menu);
      await tapOn(t, find.text('Delete lesson'));
      reduceMotion(t, false);
      await t.pump();
      await t.tap(find.text('Delete'));
      // The screen outlives its lesson while it closes.
      await t.pump();
      await t.pump(const Duration(milliseconds: 100));
      expect(store.lessons(), isEmpty);
      expect(find.text('aba'), findsOneWidget);
      reduceMotion(t, true);
      await t.pumpAndSettle();
      expect(find.byType(LessonScreen), findsNothing);
      expect(find.text('No lessons yet'), findsOneWidget);
    });
  });

  group('nothing to review in a lesson:', () {
    var now = testNow();
    setUp(() => now = testNow());

    void answerAll(Store store) {
      for (final card in store.today(canSpeak: true).cards) {
        store.answer(card, correct: true, canSpeak: true);
      }
    }

    Future<void> openLesson(WidgetTester t, Store store) =>
        pumpApp(t, store: store, home: LessonScreen(store.lessons().first.id));

    const pair = [
      word,
      ItemInput('ebe', translations: {'yy': 'two'}),
    ];

    testWidgets('all is done, some cards come tomorrow', (t) async {
      final semantics = t.ensureSemantics();
      final store = readyStore(now: () => now)
        ..createLesson('Lesson 1', pair)
        ..createLesson('Lesson 2', const [
          ItemInput('ibi', translations: {'yy': 'three'}),
        ]);
      await openLesson(t, store);
      expect(enabled(t, 'Review 6'), isTrue);
      expect(find.textContaining('All done'), findsNothing);

      answerAll(store);
      await t.pumpAndSettle();
      expect(enabled(t, 'Review'), isFalse);
      expect(
        find.bySemanticsLabel('All done for today. Tomorrow:\u00a06.'),
        findsOneWidget,
      );
      semantics.dispose();
    });

    testWidgets('all is done, tomorrow is empty', (t) async {
      final store = readyStore(now: () => now)..createLesson('Lesson 1', pair);
      answerAll(store);
      now = now.add(const Duration(days: 1));
      answerAll(store);
      await openLesson(t, store);
      expect(
        find.text('All done for today. Nothing to review tomorrow.'),
        findsOneWidget,
      );
    });

    testWidgets('no word has a translation', (t) async {
      await openLesson(t, storeWith(const [ItemInput('aba')]));
      expect(enabled(t, 'Review'), isFalse);
      expect(
        find.text(
          'Words without a translation are not reviewed. Add a translation.',
        ),
        findsOneWidget,
      );
      expect(find.textContaining('All done'), findsNothing);
    });

    testWidgets('there are no wrong options', (t) async {
      await openLesson(t, storeWith(const [word]));
      expect(enabled(t, 'Review'), isFalse);
      expect(
        find.textContaining('Answer options need at least two words'),
        findsOneWidget,
      );
      expect(find.textContaining('All done'), findsNothing);
    });

    testWidgets('an empty lesson has its own text', (t) async {
      await openLesson(t, storeWith(const []));
      expect(find.textContaining('There are no words here'), findsOneWidget);
      expect(find.textContaining('All done'), findsNothing);
    });
  });

  group('a word', () {
    testWidgets('is added from the menu', (t) async {
      final store = storeWith(const []);
      await open(t, store, lesson: 'Lesson 1');
      expect(find.textContaining('no words here'), findsOneWidget);
      await tapOn(t, find.bySemanticsLabel('Lesson actions'));
      await tapOn(t, find.text('Add a word').last);
      expect(doneEnabled(t), isFalse);
      expect(find.text('Delete word'), findsNothing);
      expect(find.textContaining('progress'), findsNothing);
      await type(t, 'Xaxa', '  ');
      expect(doneEnabled(t), isFalse);
      await type(t, 'Xaxa', ' aba ');
      await type(t, 'Yoyo', 'one');
      await type(t, 'Note', 'hm');
      await tapOn(t, find.text('Done'));
      final item = store.items(store.lessons().single.id).single;
      expect(
        (item.term, item.translations['yy'], item.note),
        ('aba', 'one', 'hm'),
      );
      await scrollTo(t, find.text('aba'));
      expect(find.text('aba'), findsOneWidget);
    });

    testWidgets('keeps its progress after an edit', (t) async {
      final store = storeWith(const [
        word,
        ItemInput('ebe', translations: {'yy': 'two'}),
      ]);
      final id = store.lessons().single.id;
      final card = store
          .today(canSpeak: false)
          .cards
          .firstWhere((card) => card.item.term == 'aba');
      store.answer(card, correct: true, canSpeak: false);
      final left = store.today(canSpeak: false).cards.length;

      await open(t, store, lesson: 'Lesson 1');
      await tapOn(t, find.text('aba'));
      expect(find.text('Editing does not reset progress.'), findsOneWidget);
      await type(t, 'Xaxa', 'abaca');
      await type(t, 'Yoyo', 'three');
      await tapOn(t, find.text('Done'));
      expect(store.items(id).first.term, 'abaca');
      expect(store.items(id).first.translations, {'yy': 'three'});
      expect(store.today(canSpeak: false).cards, hasLength(left));
    });

    testWidgets('is deleted after a question', (t) async {
      final store = storeWith(const [word]);
      final id = store.lessons().single.id;
      await open(t, store, lesson: 'Lesson 1');
      await tapOn(t, find.text('aba'));
      await tapOn(t, find.text('Delete word'));
      expect(find.textContaining('Its cards'), findsOneWidget);
      await tapOn(t, find.text('Cancel').last);
      expect(store.items(id), hasLength(1));
      await tapOn(t, find.text('Delete word'));
      await tapOn(t, find.text('Delete'));
      expect(store.items(id), isEmpty);
      expect(find.textContaining('no words here'), findsOneWidget);
    });

    testWidgets('without edits closes at once', (t) async {
      await open(t, storeWith(const [word]), lesson: 'Lesson 1');
      for (final leave in [back, tapAbovePanel]) {
        await tapOn(t, find.text('aba'));
        await leave(t);
        expect(find.byType(AppField), findsNothing);
      }
    });

    testWidgets('with edits asks on every way out', (t) async {
      final store = storeWith(const [word]);
      final id = store.lessons().single.id;
      await open(t, store, lesson: 'Lesson 1');
      for (final leave in [
        back,
        tapAbovePanel,
        (WidgetTester t) => tapOn(t, find.text('Cancel')),
      ]) {
        await tapOn(t, find.text('aba'));
        await type(t, 'Note', 'new');
        await leave(t);
        expect(find.text('You edited “\u2066aba\u2069”.'), findsOneWidget);
        await tapOn(t, find.text('Keep editing'));
        expect(find.text('new'), findsOneWidget);
        await leave(t);
        await tapOn(t, find.text('Don’t save'));
        expect(find.byType(AppField), findsNothing);
        expect(store.items(id).single.note, 'hm');
      }

      await tapOn(t, find.text('aba'));
      await type(t, 'Xaxa', ' ');
      await back(t);
      expect(find.text('The word is not saved'), findsOneWidget);
      expect(find.text('Save'), findsNothing);
      await tapOn(t, find.text('Keep editing'));
      await type(t, 'Xaxa', 'ebe');
      await back(t);
      await tapOn(t, find.text('Save'));
      expect(find.byType(AppField), findsNothing);
      expect(store.items(id).single.term, 'ebe');
    });

    testWidgets('explains a missing main translation', (t) async {
      final store = storeWith(const [ItemInput('aba')], hints: ['yy', 'word']);
      await open(t, store, lesson: 'Lesson 1');
      final note = find.textContaining('skipped in Recall');
      await tapOn(t, find.text('aba'));
      expect(note, findsOneWidget);
      expect(doneEnabled(t), isTrue);
      await type(t, 'Yoyo', 'one');
      expect(note, findsNothing);
      await tapOn(t, find.text('Done'));

      // In a new word only after the user has been in the field.
      await tapOn(t, find.bySemanticsLabel('Lesson actions'));
      await tapOn(t, find.text('Add a word'));
      await type(t, 'Xaxa', 'ebe');
      expect(note, findsNothing);
      await t.showKeyboard(field('Yoyo'));
      await t.pumpAndSettle();
      expect(note, findsNothing);
      await t.showKeyboard(field('Note'));
      await t.pumpAndSettle();
      expect(note, findsOneWidget);
    });
  });

  testWidgets('direction and voice come from the language of the text', (
    t,
  ) async {
    final semantics = t.ensureSemantics();
    TextDirection? direction(String label) =>
        t.widget<CupertinoTextField>(field(label)).textDirection;
    final store = newStore()
      ..setUpLanguages(learning: 'zz-Aaaa', hints: ['yy'])
      ..createLesson('Lesson 1', const [word]);
    await open(t, store, lesson: 'Lesson 1');

    await scrollTo(t, find.text('aba'));
    final text = t.widget<Text>(find.text('aba'));
    expect(text.textDirection, TextDirection.rtl);
    expect(t.widget<Text>(find.text('one')).textDirection, TextDirection.ltr);
    List<String> voices(Finder finder, {bool value = false}) {
      final data = t.getSemantics(finder).getSemanticsData();
      return [
        for (final attribute
            in (value ? data.attributedValue : data.attributedLabel).attributes)
          if (attribute is LocaleStringAttribute)
            attribute.locale.toLanguageTag(),
      ];
    }

    final card = find.widgetWithText(AppCard, 'aba');
    expect(voices(card), ['zz-Aaaa', 'yy']);
    // The level is read last, after the words in their own voices.
    expect(
      t.getSemantics(card).label.replaceAll(RegExp('[\u202a-\u2069]'), ''),
      'aba\nYoyo\none\nLevel: New',
    );

    await tapOn(t, find.text('aba'));
    expect(direction('Zuzu'), TextDirection.rtl);
    expect(direction('Yoyo'), TextDirection.ltr);
    // The interface decides.
    expect(direction('Note'), isNull);
    expect(voices(field('Zuzu'), value: true), ['zz-Aaaa']);
    expect(t.widget<CupertinoTextField>(field('Zuzu')).autocorrect, isFalse);
    expect(t.widget<CupertinoTextField>(field('Note')).autocorrect, isTrue);
    semantics.dispose();
  });

  testWidgets('the panel stays above the keyboard', (t) async {
    await open(t, storeWith(const [word]), lesson: 'Lesson 1');
    await tapOn(t, find.text('aba'));
    t.view.viewInsets = const FakeViewPadding(bottom: 300);
    await t.showKeyboard(field('Note'));
    await t.pumpAndSettle();
    expect(t.getBottomLeft(field('Note')).dy, lessThanOrEqualTo(340));
  });

  testWidgets('"Done" stays in place while the fields scroll', (t) async {
    const hints = ['yy', 'zz-Aaaa', 'phrase', 'word'];
    final store = storeWith(const [word], hints: hints);
    await open(t, store, lesson: 'Lesson 1');
    await tapOn(t, find.text('aba'));
    final done = find.widgetWithText(NavButton, 'Done');
    t.view.viewInsets = const FakeViewPadding(bottom: 300);
    await t.showKeyboard(field('Note'));
    await t.pumpAndSettle();
    expect(field('Xaxa').hitTestable(), findsNothing);
    expect(field('Note').hitTestable(), findsOneWidget);
    await type(t, 'Note', 'new');
    await t.tap(done.hitTestable());
    await t.pumpAndSettle();
    expect(store.items(store.lessons().single.id).single.note, 'new');
  });

  testWidgets('the return key leads through the fields of a word', (t) async {
    final store = storeWith(const [word], hints: ['yy', 'zz-Aaaa']);
    await open(t, store, lesson: 'Lesson 1');
    // A saved word opens without the keyboard.
    await tapOn(t, find.text('aba'));
    expect(t.testTextInput.isVisible, isFalse);
    await back(t);

    await tapOn(t, find.bySemanticsLabel('Lesson actions'));
    await tapOn(t, find.text('Add a word'));
    for (final label in ['Xaxa', 'Yoyo', 'Zuzu']) {
      expect(focused(t, label), isTrue, reason: label);
      await t.testTextInput.receiveAction(TextInputAction.next);
      await t.pumpAndSettle();
    }
    expect(focused(t, 'Note'), isTrue);
    await t.testTextInput.receiveAction(TextInputAction.done);
    await t.pumpAndSettle();
    expect(t.testTextInput.isVisible, isFalse);
  });

  /// Fails if a part of the text of the field is cut off, or if the field is one line high.
  void expectWhole(WidgetTester t, String label) {
    final text = t.state<EditableTextState>(
      find.descendant(of: field(label), matching: find.byType(EditableText)),
    );
    final render = text.renderEditable;
    expect(render.maxScrollExtent, 0, reason: label);
    expect(
      render.size.height,
      greaterThan(render.preferredLineHeight * 1.5),
      reason: label,
    );
    expect(
      t.getSize(field(label)).height,
      greaterThan(render.size.height),
      reason: label,
    );
  }

  /// The keyboard takes the lowest 300 points.
  void expectCaretVisible(WidgetTester t, String label) {
    final render = t
        .state<EditableTextState>(
          find.descendant(
            of: field(label),
            matching: find.byType(EditableText),
          ),
        )
        .renderEditable;
    final caret = render.getLocalRectForCaret(render.selection!.extent);
    final bottom = render.localToGlobal(caret.bottomLeft).dy;
    expect(bottom, inInclusiveRange(0, 340), reason: label);
  }

  for (final scale in [1.0, 3.0]) {
    for (final text in [longPhrase, longWord]) {
      testWidgets('fields grow around ${text.length} characters, x$scale', (
        t,
      ) async {
        const hints = ['yy', 'zz-Aaaa', 'phrase', 'word'];
        final store = storeWith(const [word], hints: hints);
        await open(t, store, lesson: 'Lesson 1', textScale: scale);

        await tapOn(t, find.bySemanticsLabel('Lesson actions'));
        await t.ensureVisible(find.text('Rename'));
        await t.pumpAndSettle();
        await tapOn(t, find.text('Rename'));
        t.view.viewInsets = const FakeViewPadding(bottom: 300);
        await type(t, 'Lesson name', text);
        expectWhole(t, 'Lesson name');
        expectCaretVisible(t, 'Lesson name');
        await tapOn(t, find.text('Done'));
        t.view.viewInsets = FakeViewPadding.zero;

        await tapOn(t, find.text('aba'));
        t.view.viewInsets = const FakeViewPadding(bottom: 300);
        final labels = [
          'Xaxa',
          for (final code in hints) testLanguages[code].label,
          'Note',
        ];
        for (final label in labels) {
          await t.showKeyboard(field(label));
          await t.pumpAndSettle();
          final low = t.getSize(field(label)).height;
          await type(t, label, text);
          expect(t.getSize(field(label)).height, greaterThan(low));
          expectWhole(t, label);
          expectCaretVisible(t, label);
        }
        await tapOn(t, find.text('Done'));
        final saved = store.items(store.lessons().single.id).single;
        expect(saved.term, text);
        expect(saved.translations, {for (final code in hints) code: text});
        expect(saved.note, text);
      });

      testWidgets('the name of a new lesson grows, ${text.length} characters, '
          'x$scale', (t) async {
        await open(t, readyStore(), textScale: scale);
        await tapOn(t, find.widgetWithText(AppButton, 'New lesson'));
        await t.ensureVisible(find.text('Enter words by hand'));
        await t.pumpAndSettle();
        await tapOn(t, find.text('Enter words by hand'));
        t.view.viewInsets = const FakeViewPadding(bottom: 300);
        await t.showKeyboard(field('Lesson name'));
        await type(t, 'Lesson name', text);
        expectWhole(t, 'Lesson name');
        expectCaretVisible(t, 'Lesson name');
      });
    }
  }

  for (final locale in const [Locale('en'), Locale('ru')]) {
    for (final scale in [1.0, 1.5, 3.0]) {
      testWidgets('the name is in sight when it is asked for, $locale '
          'x$scale', (t) async {
        t.platformDispatcher.localesTestValue = [locale];
        final store = readyStore();
        final id = store.saveManualDraft(null, '', [
          ItemInput(longWord, translations: {'yy': longPhrase}),
        ]);
        await pumpApp(
          t,
          store: store,
          home: ManualLessonScreen(draftId: id),
          textScale: scale,
        );
        final hint = find.text(
          locale.languageCode == 'ru' ? 'Добавьте название' : 'Add a name',
        );
        // As on a phone: the keyboard covers the system bar at the bottom.
        t.view
          ..viewInsets = const FakeViewPadding(bottom: 300)
          ..padding = const FakeViewPadding(top: 40);
        final name = find.byType(CupertinoTextField);
        void expectInSight() {
          final render = t
              .state<EditableTextState>(find.byType(EditableText))
              .renderEditable;
          final caret = MatrixUtils.transformRect(
            render.getTransformTo(null),
            render.getLocalRectForCaret(render.selection!.extent),
          );
          // Below the top bar, and at least half of the line is above the hint. The test font
          // is twice as wide as a real one, so here the hint takes more lines.
          expect(caret.top, greaterThanOrEqualTo(84));
          expect(caret.center.dy, lessThan(t.getRect(hint).top));
        }

        await t.showKeyboard(name);
        await t.pumpAndSettle();
        expectInSight();
        await t.enterText(name, 'L');
        await t.pumpAndSettle();
        expect(hint, findsNothing);
        await t.enterText(name, '');
        await t.pumpAndSettle();
        expectInSight();
      });
    }
  }

  for (final brightness in Brightness.values) {
    for (final locale in const [Locale('en'), Locale('ru')]) {
      for (final scale in [1.0, 1.5, 3.0]) {
        testWidgets('why there is nothing to review fits, $locale x$scale, '
            '${brightness.name}', (t) async {
          t.platformDispatcher.localesTestValue = [locale];
          final l10n = lookupAppLocalizations(locale);
          for (final (words, text) in [
            ([ItemInput(longWord)], l10n.noTranslations),
            (
              [
                ItemInput(longPhrase, translations: {'yy': longWord}),
              ],
              l10n.oneMoreWordText,
            ),
            (
              [
                ItemInput(longPhrase, translations: {'yy': longWord}),
                ItemInput(longWord, translations: {'yy': longPhrase}),
              ],
              '${l10n.allDone}. ${l10n.tomorrow(6)}',
            ),
          ]) {
            final store = storeWith(words);
            for (final card in store.today(canSpeak: true).cards) {
              store.answer(card, correct: true, canSpeak: true);
            }
            await pumpApp(
              t,
              store: store,
              home: LessonScreen(store.lessons().single.id),
              textScale: scale,
              brightness: brightness,
            );
            await scrollTo(t, find.text(text));
            final reason = t.getRect(find.text(text));
            expect(reason.left, greaterThanOrEqualTo(16));
            expect(reason.right, lessThanOrEqualTo(304));
            await t.pumpWidget(const SizedBox());
          }
        });
      }
    }
  }

  testWidgets('pasted line breaks become spaces', (t) async {
    final store = storeWith(const [word]);
    await open(t, store, lesson: 'Lesson 1');
    await tapOn(t, find.text('aba'));
    await type(t, 'Xaxa', 'aba\nebe');
    await type(t, 'Yoyo', 'one\r\n\n  two');
    await type(t, 'Note', 'a\u2028b\u2029c');
    await tapOn(t, find.text('Done'));
    final saved = store.items(store.lessons().single.id).single;
    expect(saved.term, 'aba ebe');
    expect(saved.translations, {'yy': 'one two'});
    expect(saved.note, 'a b c');
  });

  testWidgets('"Cancel" of a screen is in line with the fields', (t) async {
    await open(t, readyStore());
    await tapOn(t, find.widgetWithText(AppButton, 'New lesson'));
    await tapOn(t, find.text('Enter words by hand'));
    expect(
      t.getTopLeft(find.text('Cancel')).dx,
      t.getTopLeft(find.byType(AppField)).dx,
    );
  });

  testWidgets('a lesson of 52 words is shown to the end', (t) async {
    final store = storeWith([
      for (var i = 1; i <= 52; i++)
        ItemInput('aba$i', translations: const {'yy': 'one'}),
    ]);
    await open(t, store);
    expect(find.text('Not started yet\u00a0· 52\u00a0words'), findsOneWidget);
    await tapOn(t, find.text('Lesson 1'));
    await tapOn(t, find.text('aba52'));
    expect(field('Xaxa'), findsOneWidget);
  });

  for (final brightness in Brightness.values) {
    for (final scale in [1.0, 1.5, 3.0]) {
      for (final term in [longPhrase, longWord]) {
        testWidgets('no overflow: ${term.length} characters, x$scale, '
            '${brightness.name}', (t) async {
          final semantics = t.ensureSemantics();
          Future<void> check() async {
            await expectLater(t, meetsGuideline(iOSTapTargetGuideline));
            await expectLater(t, meetsGuideline(labeledTapTargetGuideline));
          }

          // Fields cut by the edge of a panel look too small to the guideline, so there
          // are no checks in the middle of a panel.
          Future<void> scrollTo(Finder finder) async {
            await t.ensureVisible(finder);
            await t.pumpAndSettle();
          }

          const hints = ['yy', 'zz-Aaaa', 'phrase', 'word'];
          final store = readyStore(hints: hints);
          await open(t, store, textScale: scale, brightness: brightness);
          await check();
          await tapOn(t, find.widgetWithText(AppButton, 'New lesson'));
          await t.ensureVisible(find.text('Enter words by hand'));
          await t.pumpAndSettle();
          await tapOn(t, find.text('Enter words by hand'));
          await check();
          await type(t, 'Lesson name', term);
          await back(t);
          await check();
          await scrollTo(find.text('Keep as a draft'));
          await t.tap(find.text('Keep as a draft'));
          await t.pumpAndSettle();
          await check();
          store.deleteDraft(store.drafts().single.id);

          store.createLesson(term, [
            ItemInput(
              term,
              translations: {for (final code in hints) code: term},
              note: term,
            ),
          ]);
          await t.pumpAndSettle();
          await check();
          await tapOn(t, find.text(term));
          await check();
          await tapOn(t, find.bySemanticsLabel('Lesson actions'));
          await check();
          await scrollTo(find.text('Rename'));
          await t.tap(find.text('Rename'));
          await t.pumpAndSettle();
          await check();
          await back(t);
          await tapOn(t, find.byType(AppCard));
          await check();
          await type(t, 'Note', 'new');
          await back(t);
          await check();
          await back(t);
          await scrollTo(find.text('Delete word'));
          await t.tap(find.text('Delete word'));
          await t.pumpAndSettle();
          await check();
          semantics.dispose();
        });
      }
    }
  }

  for (final (width, scale, isRow) in [
    // Letters of the test font are twice as wide as real ones.
    (600.0, 1.0, true),
    (510.0, 1.0, true),
    (320.0, 1.0, false),
    (600.0, 3.0, false),
  ]) {
    testWidgets('both buttons of a lesson fit, $width x$scale', (t) async {
      t.platformDispatcher.localesTestValue = const [Locale('ru')];
      final store = readyStore();
      store.setSetting(Setting.newPerDay, '100');
      final id = store.createLesson('Lesson 1', [
        for (var i = 0; i < 20; i++)
          ItemInput('w$i', translations: {'yy': 'to w$i'}),
      ]);
      await pumpApp(
        t,
        store: store,
        home: LessonScreen(id),
        width: width,
        height: 852,
        textScale: scale,
      );
      final review = t.getRect(find.widgetWithText(AppButton, 'Повторять 60'));
      final exercises = t.getRect(find.widgetWithText(AppButton, 'Упражнения'));
      expect(review.top == exercises.top, isRow);
      expect(exercises.top >= review.bottom, !isRow);
      expect(review.height, exercises.height, reason: 'labels in one line');
    });
  }
}
