import 'package:flutter/cupertino.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openpagelex/data/models.dart';
import 'package:openpagelex/data/store.dart';
import 'package:openpagelex/screens/ai_request.dart';
import 'package:openpagelex/screens/check.dart';
import 'package:openpagelex/screens/lesson.dart';
import 'package:openpagelex/screens/lesson_manual.dart';
import 'package:openpagelex/screens/no_voice.dart';
import 'package:openpagelex/screens/photos.dart';
import 'package:openpagelex/screens/review.dart';
import 'package:openpagelex/study/schedule.dart';
import 'package:openpagelex/widgets/app_button.dart';
import 'package:openpagelex/widgets/app_field.dart';
import 'package:openpagelex/widgets/language_list.dart';
import 'package:sqlite3/sqlite3.dart';

import '../helpers.dart';

/// What the user sees when the database cannot save anything.
void main() {
  const words = [
    ItemInput('aba', translations: {'yy': 'one'}),
    ItemInput('ebe', translations: {'yy': 'two'}),
  ];
  late Database db;
  late Store store;
  var now = testNow();

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    now = testNow();
    db = sqlite3.openInMemory();
    store = readyStore(db: db, hints: ['yy', 'zz-Aaaa'], now: () => now);
  });

  Future<void> open(WidgetTester t, [String? tab]) async {
    await pumpApp(t, store: store, now: () => now);
    if (tab != null) await tapOn(t, find.text(tab).last);
  }

  Finder field(String label) => find.descendant(
    of: find.byWidgetPredicate((w) => w is AppField && w.label.contains(label)),
    matching: find.byType(CupertinoTextField),
  );

  Future<void> type(WidgetTester t, String label, String text) async {
    await t.enterText(field(label), text);
    await t.pumpAndSettle();
  }

  final noSpace = find.text('Not enough space on the phone');

  testWidgets('the tip about audio still leads to the instructions', (t) async {
    store.createLesson('Lesson 1', words);
    await pumpApp(
      t,
      store: store,
      voice: FakePhoneVoice(voices: []),
    );
    await tapOn(t, find.text('Lessons').last);
    await tapOn(t, find.text('Lesson 1'));
    fillDatabase(db);
    await tapOn(t, find.text('How to turn it on'));
    expect(find.byType(NoVoiceScreen), findsOneWidget);
    expect(noSpace, findsNothing);
  });

  Future<void> closeMessage(WidgetTester t) async {
    expect(noSpace, findsOneWidget);
    await tapOn(t, find.text('OK'));
    expect(noSpace, findsNothing);
  }

  /// [act] fails with a message, then works when there is space again.
  Future<void> failAndRepeat(
    WidgetTester t,
    Future<void> Function() act,
  ) async {
    fillDatabase(db);
    await act();
    await closeMessage(t);
    repair(db);
    await act();
    expect(noSpace, findsNothing);
  }

  Future<void> swipe(WidgetTester t, String row, String action) async {
    await t.drag(find.text(row), const Offset(-300, 0));
    await t.pumpAndSettle();
    await tapOn(t, find.text(action));
  }

  FoundWord found(String term) => FoundWord(
    term,
    translations: const {'yy': 'one'},
    note: '',
    otherTranslations: const {},
    doubt: null,
  );

  testWidgets('Today opens with a share that is not saved', (t) async {
    store.createLesson('Lesson 1', words);
    for (final card in store.today(canSpeak: true).cards) {
      store.answer(card, correct: true, canSpeak: true);
    }
    // Finished, but the saved share says otherwise.
    db.execute('DELETE FROM day');
    fillDatabase(db);
    await open(t);
    expect(find.text('All done for today'), findsOneWidget);
    expect(store.overview(canSpeak: true).minLeft, 0);
    expect(db.select('SELECT * FROM day'), isEmpty);

    repair(db);
    store.overview(canSpeak: true);
    expect(db.select('SELECT * FROM day'), hasLength(1));
  });

  testWidgets('more cards are taken with the second try', (t) async {
    store
      ..createLesson('Lesson 1', words)
      ..setSetting(Setting.newPerDay, '4');
    for (final card in store.today(canSpeak: true).cards) {
      store.answer(card, correct: true, canSpeak: true);
    }
    await open(t);
    final more = find.widgetWithText(AppButton, '2\u00a0more new cards');
    fillDatabase(db);
    await tapOn(t, more);
    expect(store.today(canSpeak: true).cards, isEmpty);
    expect(find.text('All done for today'), findsOneWidget);
    await closeMessage(t);
    repair(db);
    await tapOn(t, more);
    expect(noSpace, findsNothing);
    expect(find.bySemanticsLabel('2 cards'), findsOneWidget);
  });

  test('Today reports any other error of the database', () {
    store.createLesson('Lesson 1', words);
    for (final card in store.today(canSpeak: true).cards) {
      store.answer(card, correct: true, canSpeak: true);
    }
    db.execute('DELETE FROM day');
    fillDatabase(db, broken: true);
    final errors = <FlutterErrorDetails>[];
    final old = FlutterError.onError;
    FlutterError.onError = errors.add;
    addTearDown(() => FlutterError.onError = old);
    expect(store.overview(canSpeak: true).minLeft, 0);
    expect(errors, hasLength(1));
  });

  testWidgets('an answer can be given again', (t) async {
    store.createLesson('Lesson 1', words);
    db.execute("DELETE FROM card WHERE direction <> 'recall'");
    final phone = FakePhoneVoice();
    await pumpApp(t, store: store, voice: phone, now: () => now);
    await tapOn(t, find.widgetWithText(AppButton, 'Review'));
    final first = store.today(canSpeak: true).cards.length;
    await failAndRepeat(t, () {
      expect(phone.sounds, isEmpty, reason: 'nothing was saved');
      return tapOn(t, find.text('I don’t know'));
    });
    expect(phone.sounds, ['drops/skip']);
    await hearAnswer(t, phone);
    expect(phone.words, hasLength(1));
    expect(find.byType(ReviewScreen), findsOneWidget);
    expect(db.select('SELECT * FROM answer'), hasLength(1));
    expect(store.today(canSpeak: true).cards, hasLength(first));
  });

  testWidgets('a typed answer stays in the field', (t) async {
    final lesson = store.createLesson('Lesson 1', words);
    final id = store.items(lesson).first.id;
    db
      ..execute(
        'UPDATE card SET introduced_on = 1, last_on = 1, '
        'due_on = ${dayNumber(now) + 9}',
      )
      ..execute(
        'UPDATE card SET step = 3, streak = 3, due_on = ${dayNumber(now)} '
        "WHERE item_id = $id AND direction = 'recall'",
      );
    final phone = FakePhoneVoice();
    await pumpApp(t, store: store, voice: phone, now: () => now);
    await tapOn(t, find.widgetWithText(AppButton, 'Review'));
    await t.enterText(find.byType(CupertinoTextField), 'aba');
    await t.pumpAndSettle();
    await failAndRepeat(t, () async {
      expect(find.text('aba'), findsOneWidget);
      await tapOn(t, find.widgetWithText(AppButton, 'Check'));
    });
    await hearAnswer(t, phone);
    expect(db.select('SELECT typed, correct FROM answer').single.values, [
      'aba',
      1,
    ]);
  });

  testWidgets('an answer in an exercise can be given again', (t) async {
    store.createLesson('Lesson 1', words.take(1).toList());
    final phone = FakePhoneVoice();
    final motor = FakeMotor();
    await pumpApp(t, store: store, voice: phone, now: () => now);
    await tapOn(t, find.text('Lessons').last);
    await tapOn(t, find.text('Lesson 1'));
    await tapOn(t, find.widgetWithText(AppButton, 'Exercises'));
    await tapOn(t, startOf('Spelling'));
    await t.enterText(find.byType(CupertinoTextField), 'qqq');
    await t.pumpAndSettle();
    await failAndRepeat(t, () async {
      expect(find.text('qqq'), findsOneWidget);
      expect(phone.sounds, isEmpty, reason: 'nothing was saved');
      expect(motor.touches, isEmpty, reason: 'nothing was saved');
      await tapOn(t, find.widgetWithText(AppButton, 'Check'));
    });
    expect(motor.strengths, [.8]);
    expect(db.select('SELECT correct FROM exercise_answer').single.values, [0]);
    await tapOn(t, find.text('Next'));
    // The answer that was not saved is not in the score or in the mistakes.
    expect(find.text('0\u00a0of\u00a01 correct'), findsOneWidget);
    expect(find.text('aba').hitTestable(), findsOneWidget);
  });

  testWidgets('a word stays in its panel', (t) async {
    final lesson = store.createLesson('Lesson 1', words);
    await open(t, 'Lessons');
    await tapOn(t, find.text('Lesson 1'));
    await tapOn(t, find.text('aba'));
    await type(t, 'Note', 'rare');
    await failAndRepeat(t, () async {
      expect(find.text('rare'), findsOneWidget);
      await tapOn(t, find.text('Done'));
    });
    expect(field('Note'), findsNothing);
    expect(store.items(lesson).first.note, 'rare');

    await tapOn(t, find.text('aba'));
    await failAndRepeat(t, () async {
      await tapOn(t, find.text('Delete word'));
      await tapOn(t, find.text('Delete'));
    });
    expect(store.items(lesson), hasLength(1));
  });

  testWidgets('a lesson is renamed and deleted from its screen', (t) async {
    store.createLesson('Lesson 1', words);
    await open(t, 'Lessons');
    await tapOn(t, find.text('Lesson 1'));
    await tapOn(t, find.bySemanticsLabel('Lesson actions'));
    await tapOn(t, find.text('Rename'));
    await type(t, 'Lesson name', 'Rain');
    await failAndRepeat(t, () => tapOn(t, find.text('Done')));
    expect(store.lessons().single.title, 'Rain');

    await failAndRepeat(t, () async {
      expect(find.byType(LessonScreen), findsOneWidget);
      await tapOn(t, find.bySemanticsLabel('Lesson actions'));
      await tapOn(t, find.text('Delete lesson'));
      await tapOn(t, find.text('Delete'));
    });
    expect(find.byType(LessonScreen), findsNothing);
    expect(store.lessons(), isEmpty);
  });

  testWidgets('a swiped lesson or draft comes back', (t) async {
    store
      ..createLesson('Lesson 1', words)
      ..saveManualDraft(null, 'Rain', const []);
    await open(t, 'Lessons');
    for (final row in ['Lesson 1', 'Rain']) {
      await failAndRepeat(t, () async {
        expect(find.text(row).hitTestable(), findsOneWidget);
        await swipe(t, row, 'Delete');
      });
      expect(find.text(row), findsNothing);
    }
    expect(store.lessons(), isEmpty);
    expect(store.drafts(), isEmpty);
  });

  testWidgets('a swiped text or part comes back', (t) async {
    LessonText text(String title) => LessonText(
      title: title,
      body: 'Aba.',
      translation: 'It rains.',
      translationLanguage: 'yy',
      length: TextLength.short,
      used: 1,
      total: 1,
    );
    final id = store.createLesson('Lesson 1', words);
    store
      ..addText(id, text('Rain'))
      ..addSeries(id, [text('One'), text('Two')]);
    await open(t, 'Lessons');
    await tapOn(t, find.text('Lesson 1'));
    await tapOn(t, find.text('Texts · 3'));
    for (final row in ['Rain', 'One']) {
      await scrollTo(t, find.text(row));
      await failAndRepeat(t, () async {
        expect(find.text(row).hitTestable(), findsOneWidget);
        await swipe(t, row, 'Delete');
      });
      expect(find.text(row), findsNothing);
    }
    expect(store.texts(id).single.title, 'Two');
  });

  group('a lesson entered by hand', () {
    Future<void> openNew(WidgetTester t) async {
      await open(t);
      await tapOn(t, find.text('Enter words by hand'));
    }

    testWidgets('tells about the title once', (t) async {
      await openNew(t);
      fillDatabase(db);
      await type(t, 'Lesson name', 'R');
      await closeMessage(t);
      await type(t, 'Lesson name', 'Ra');
      expect(noSpace, findsNothing);

      repair(db);
      await type(t, 'Lesson name', 'Rai');
      expect(store.drafts().single.title, 'Rai');
      fillDatabase(db);
      await type(t, 'Lesson name', 'Rain');
      await closeMessage(t);
      expect(find.text('Rain'), findsOneWidget);
    });

    testWidgets('is saved with the second try', (t) async {
      store.saveManualDraft(null, 'Rain', words);
      await open(t, 'Lessons');
      await tapOn(t, find.text('Rain'));
      await failAndRepeat(t, () => tapOn(t, find.text('Save 2 words')));
      expect(store.lessons().single.itemCount, 2);
      expect(store.drafts(), isEmpty);
    });

    for (final (button, stays) in [
      ('Keep as a draft', true),
      ('Delete draft', false),
    ]) {
      testWidgets('is left with "$button"', (t) async {
        store.saveManualDraft(null, 'Rain', words);
        await open(t, 'Lessons');
        await tapOn(t, find.text('Rain'));
        fillDatabase(db);
        await tapOn(t, find.text('Cancel'));
        await tapOn(t, find.text(button));
        expect(find.byType(ManualLessonScreen), findsOneWidget);
        await closeMessage(t);
        expect(
          find.byType(ManualLessonScreen),
          stays ? findsOneWidget : findsNothing,
        );
        expect(find.text('Rain').hitTestable(), findsOneWidget);
        expect(store.drafts(), hasLength(1));
      });
    }
  });

  group('the found words', () {
    Future<void> openCheck(WidgetTester t) async {
      store.createLesson('Lesson 1', words);
      final draft = store.createDraft();
      store.saveDraftWords(
        draft,
        WordsAnswer(
          title: 'Rain',
          words: [found('aba'), found('ibi'), found('obo')],
          isComplete: true,
        ),
      );
      await open(t, 'Lessons');
      await tapOn(t, find.textContaining('not checked yet'));
      expect(find.byType(CheckScreen), findsOneWidget);
    }

    testWidgets('are changed and saved with the second try', (t) async {
      await openCheck(t);
      await failAndRepeat(
        t,
        () => tapOn(t, find.bySemanticsLabel('Add anyway')),
      );
      await scrollTo(t, find.text('ibi'));
      await failAndRepeat(t, () async {
        await scrollTo(t, find.text('ibi'));
        await swipe(t, 'ibi', 'Remove');
      });
      expect(find.text('ibi'), findsNothing);

      await type(t, 'Lesson name', 'Snow');
      fillDatabase(db);
      await type(t, 'Lesson name', 'Sun');
      await closeMessage(t);
      await type(t, 'Lesson name', 'Suns');
      expect(noSpace, findsNothing);
      repair(db);

      await failAndRepeat(t, () => tapOn(t, find.text('Save 2 words')));
      expect(find.byType(CheckScreen), findsNothing);
      expect(store.drafts(), isEmpty);
      expect(store.lessons().map((l) => l.title), contains('Suns'));
    });

    for (final (button, stays) in [
      ('Keep as a draft', true),
      ('Delete draft', false),
    ]) {
      testWidgets('are left with "$button"', (t) async {
        await openCheck(t);
        fillDatabase(db);
        await tapOn(t, find.text('Close'));
        await tapOn(t, find.text(button));
        expect(find.byType(CheckScreen), findsOneWidget);
        await closeMessage(t);
        expect(find.byType(CheckScreen), stays ? findsOneWidget : findsNothing);
        expect(store.drafts(), hasLength(1));
      });
    }
  });

  testWidgets('settings are changed with the second try', (t) async {
    await open(t, 'Settings');
    await failAndRepeat(t, () => tapOn(t, find.text('Reduce motion')));
    expect(store.reduceMotion, isTrue);

    await tapOn(t, find.text('New cards per day'));
    fillDatabase(db);
    await tapOn(t, find.text('Done'));
    await closeMessage(t);
    expect(find.text('Done'), findsOneWidget);
    repair(db);
    await tapOn(t, find.text('Done'));
    expect(find.text('Done'), findsNothing);

    await tapOn(t, find.text('App language'));
    await failAndRepeat(t, () => tapOn(t, find.text('\u2066en\u2069')));
    expect(store.setting(Setting.interfaceLanguage), 'en');
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();

    await tapOn(t, find.text('Learning'));
    await failAndRepeat(t, () => tapOn(t, findLanguage('word')));
    expect(store.learningLanguage, 'word');
  });

  testWidgets('the provider is chosen with the second try', (t) async {
    await open(t, 'Settings');
    await tapOn(t, find.text('Google Gemini'));
    await tapOn(t, find.text('Provider'));
    await failAndRepeat(t, () => tapOn(t, find.text('OpenAI')));
    expect(store.setting(Setting.provider), isNotNull);
    expect(find.text('Model'), findsOneWidget);
  });

  testWidgets('hint languages stay as they were', (t) async {
    await open(t, 'Settings');
    await tapOn(t, find.text('Translations'));
    List<String> shown() =>
        t.widget<HintLanguageRows>(find.byType(HintLanguageRows)).codes;

    fillDatabase(db);
    t.widget<HintLanguageRows>(find.byType(HintLanguageRows)).onReorder([
      'zz-Aaaa',
      'yy',
    ]);
    await t.pumpAndSettle();
    await closeMessage(t);
    expect(shown(), ['yy', 'zz-Aaaa']);
    repair(db);

    await tapOn(t, find.text('Add a language'));
    await failAndRepeat(t, () => tapOn(t, findLanguage('word')));
    expect(shown(), ['yy', 'zz-Aaaa', 'word']);

    await failAndRepeat(t, () async {
      await tapOn(t, find.bySemanticsLabel('Remove Zuzish'));
      await tapOn(t, find.text('Remove'));
    });
    expect(shown(), ['yy', 'word']);
  });

  testWidgets('the first run is finished with the second try', (t) async {
    db = sqlite3.openInMemory();
    store = newStore(db: db);
    t.platformDispatcher.localeTestValue = const Locale('yy');
    await pumpApp(t, store: store);
    await tapOn(t, findLanguage('xx'));
    await tapOn(t, find.text('Next'));
    await tapOn(t, find.text('Next'));
    await failAndRepeat(t, () => tapOn(t, find.text('Skip for now')));
    expect(store.learningLanguage, 'xx');
  });

  testWidgets('photos are sent although the notice is not saved as seen', (
    t,
  ) async {
    FlutterSecureStorage.setMockInitialValues({'google': 'key-1'});
    final picker = FakePicker()..pictures.add(testPicture());
    final photos = testPhotos(store, picker: picker);
    await t.runAsync(() => photos.pick(.gallery));
    await pumpApp(t, store: store, photos: photos);
    await tapOn(t, find.text('Lessons').last);
    await scrollTo(t, find.textContaining('not sent yet'));
    await t.tap(find.textContaining('not sent yet'));
    await settlePhotos(t);
    fillDatabase(db);
    await tapOn(t, find.text('Next'));
    await tapOn(t, find.text('OK'));
    await closeMessage(t);
    expect(find.byType(AiRequestScreen<WordsAnswer>), findsOneWidget);
    expect(find.text('Send').hitTestable(), findsWidgets);
    expect(store.setting(Setting.aiNoticeSeen), isNull);
  });

  testWidgets('an empty draft of photos does not hold the user', (t) async {
    final picker = FakePicker()..pictures.add(testPicture());
    final photos = testPhotos(store, picker: picker);
    await t.runAsync(() => photos.pick(.gallery));
    await pumpApp(t, store: store, photos: photos);
    await tapOn(t, find.text('Lessons').last);
    await t.tap(find.textContaining('not sent yet'));
    await settlePhotos(t);
    fillDatabase(db);
    await tapOn(t, find.bySemanticsLabel('Delete photo 1'));
    await tapOn(t, find.text('Close'));
    expect(find.byType(PhotosScreen), findsNothing);
    expect(noSpace, findsNothing);
    expect(store.drafts(), hasLength(1));

    repair(db);
    await t.runAsync(photos.restore);
    expect(store.drafts(), isEmpty);
  });

  testWidgets('another error is not called a lack of space', (t) async {
    store.createLesson('Lesson 1', words);
    await pumpApp(t, store: store, textScale: 3);
    await tapOn(t, find.text('Settings').last);
    fillDatabase(db, broken: true);
    await tapOn(t, find.text('Reduce motion'));
    expect(t.takeException(), isA<SqliteException>());
    expect(noSpace, findsNothing);
    expect(find.text('The change could not be saved'), findsOneWidget);
    await t.ensureVisible(find.text('OK'));
    await tapOn(t, find.text('OK'));
    expect(store.reduceMotion, isFalse);
  });
}
