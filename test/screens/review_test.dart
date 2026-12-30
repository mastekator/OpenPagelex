import 'dart:async';

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:openpagelex/app_scope.dart';
import 'package:openpagelex/data/models.dart';
import 'package:openpagelex/data/store.dart';
import 'package:openpagelex/ink/ink_body.dart';
import 'package:openpagelex/ink/ink_stage.dart';
import 'package:openpagelex/screens/review.dart';
import 'package:openpagelex/speech/speech.dart';
import 'package:openpagelex/theme/theme.dart';
import 'package:openpagelex/widgets/app_button.dart';
import 'package:openpagelex/widgets/ink_bars.dart';
import 'package:openpagelex/widgets/speak_button.dart';
import 'package:openpagelex/widgets/voice_reason.dart';
import 'package:openpagelex/widgets/wait_ring.dart';

import '../helpers.dart';

void main() {
  const words = [
    ItemInput('aba', translations: {'yy': 'one', 'zz-Aaaa': 'uno'}),
    ItemInput('ebe', translations: {'yy': 'two'}),
    ItemInput('ibi', translations: {'yy': 'three'}),
    ItemInput('obo', translations: {'yy': 'four'}, note: 'rare'),
  ];
  late Store store;
  late int lesson;

  setUp(() {
    store = readyStore(hints: ['yy', 'zz-Aaaa']);
    lesson = store.createLesson('Lesson 1', words);
  });

  final session = find.byType(ReviewScreen);
  Finder inSession(Finder finder) =>
      find.descendant(of: session, matching: finder);
  Finder text(String text) => inSession(find.text(text));
  Finder progress(int number, int total) => text('$number of $total');

  /// How many parts of the bar are full, and of how many.
  (int, int) filled(WidgetTester t) {
    final bar = t.widget<FillBar>(inSession(find.byType(FillBar)));
    return (bar.done, bar.of);
  }

  List<StudyCard> left({bool canSpeak = true}) =>
      store.today(canSpeak: canSpeak).cards;

  /// Leaves only cards of [direction] for today, in all lessons.
  void keep(Direction direction, {int? count}) {
    var kept = 0;
    for (final card in left()) {
      if (card.direction == direction && (count == null || kept++ < count)) {
        continue;
      }
      store.answer(card, correct: true, canSpeak: true);
    }
  }

  Future<FakePhoneVoice> open(
    WidgetTester t, {
    FakePhoneVoice? voice,
    Speech? speech,
    double textScale = 1,
    double width = 393,
    double height = 852,
    Brightness brightness = Brightness.light,
  }) async {
    final phone = voice ?? FakePhoneVoice();
    await pumpApp(
      t,
      store: store,
      voice: phone,
      speech: speech,
      textScale: textScale,
      width: width,
      height: height,
      brightness: brightness,
    );
    await tapOn(t, find.widgetWithText(AppButton, 'Review'));
    return phone;
  }

  /// The word of the question on the screen: its answer options and its text name it.
  Item asked(WidgetTester t) {
    final cards = left();
    return cards
        .firstWhere(
          (card) => switch (card.direction) {
            Direction.recognize => text(card.item.term).evaluate().isNotEmpty,
            Direction.recall => text(
              card.item.translations['yy']!,
            ).evaluate().isNotEmpty,
            Direction.listen => false,
          },
        )
        .item;
  }

  InkPose pose(WidgetTester t, Ink who) => t
      .widgetList<Blot>(inSession(find.byType(Blot)))
      .singleWhere((blot) => blot.who == who)
      .pose;

  /// Every label and value a screen reader could read in the session.
  String spokenTexts(WidgetTester t) {
    final all = StringBuffer();
    bool visit(SemanticsNode node) {
      all.writeln('${node.label} ${node.value} ${node.hint}');
      node.visitChildren(visit);
      return true;
    }

    visit(t.getSemantics(session));
    return all.toString();
  }

  for (final (direction, hint) in [
    (Direction.recognize, 'What does this mean?'),
    (Direction.recall, 'How do you say this?'),
  ]) {
    String answerOf(Item item) =>
        direction == Direction.recall ? item.term : item.translations['yy']!;

    group('${direction.name}:', () {
      testWidgets('a right answer', (t) async {
        keep(direction);
        final motor = FakeMotor();
        final phone = await open(t);
        expect(text(hint), findsOneWidget);
        expect(progress(1, 4), findsOneWidget);
        // The word may not be heard before the answer when it is the answer.
        expect(
          inSession(find.byType(SpeakButton)),
          direction == Direction.recall ? findsNothing : findsOneWidget,
        );
        final item = asked(t);
        await tapOn(t, text(answerOf(item)));
        expect(phone.sounds, ['drops/correct-1']);
        expect(motor.strengths, [.6]);
        expect(text('Correct!'), findsOneWidget);
        expect(text('Correct answer'), findsNothing);
        expect(text('This word will come back in this session.'), findsNothing);
        expect(inSession(find.byType(SpeakButton)), findsOneWidget);
        expect(pose(t, Ink.blot), InkPose.good);
        expect(left(), hasLength(3));

        // Nothing moves on by itself, also after the word is read.
        await t.pump(const Duration(seconds: 1));
        expect(phone.words, [item.term]);
        if (direction == Direction.recall) await phone.finished('spoken');
        await t.pump(const Duration(minutes: 1));
        expect(text('Correct!'), findsOneWidget);
        expect(progress(1, 4), findsOneWidget);
        await tapOn(t, text('Next'));
        expect(text('Correct!'), findsNothing);
        expect(progress(2, 4), findsOneWidget);
      });

      testWidgets('a mistake comes back and does not move the count', (
        t,
      ) async {
        keep(direction, count: 1);
        await open(t);
        final item = asked(t);
        final wrong = words.firstWhere(
          (word) =>
              word.term != item.term &&
              text(
                direction == Direction.recall
                    ? word.term
                    : word.translations['yy']!,
              ).evaluate().isNotEmpty,
        );
        await tapOn(
          t,
          text(
            direction == Direction.recall
                ? wrong.term
                : wrong.translations['yy']!,
          ),
        );
        expect(text('Incorrect'), findsOneWidget);
        expect(text('Your answer'), findsOneWidget);
        expect(text('Correct answer'), findsOneWidget);
        expect(
          text('This word will come back in this session.'),
          findsOneWidget,
        );
        expect(pose(t, Ink.blot), InkPose.bad);
        expect(pose(t, Ink.pink), InkPose.calm);
        expect(left().single.progress.lapsed, isTrue);
        expect(filled(t), (0, 1), reason: 'the word will come back');

        await tapOn(t, text('Next'));
        expect(progress(1, 1), findsOneWidget);
        expect(filled(t), (0, 1));
        await tapOn(t, text(answerOf(item)));
        expect(filled(t), (1, 1), reason: 'the last answer');
        await tapOn(t, text('Next'));
        expect(session, findsNothing);
        expect(left(), isEmpty);
        expect(find.text('All done for today'), findsOneWidget);
      });

      testWidgets('"I don’t know" shows the answer', (t) async {
        keep(direction);
        final phone = await open(t);
        await tapOn(t, text('I don’t know'));
        await hearAnswer(t, phone);
        expect(text('Here it is'), findsOneWidget);
        expect(text('Your answer'), findsNothing);
        expect(text('Correct answer'), findsOneWidget);
        expect(left(), hasLength(4));
        expect(left().where((card) => card.progress.lapsed), hasLength(1));
      });
    });
  }

  testWidgets('the bar grows after an answer, not with a question', (t) async {
    keep(Direction.recognize);
    await open(t);
    for (var number = 1; number <= 4; number++) {
      expect(progress(number, 4), findsOneWidget);
      expect(filled(t), (number - 1, 4));
      await tapOn(t, text(asked(t).translations['yy']!));
      expect(filled(t), (number, 4));
      await tapOn(t, text('Next'));
    }
    expect(session, findsNothing);
  });

  testWidgets('the answer has every translation and the note', (t) async {
    keep(Direction.recall);
    await open(t);
    for (var i = 0; i < 4; i++) {
      final item = asked(t);
      await tapOn(t, text('I don’t know'));
      for (final translation in item.translations.values) {
        expect(text(translation), findsWidgets);
      }
      expect(
        text('Note: rare'),
        item.note.isEmpty ? findsNothing : findsOneWidget,
      );
      await tapOn(t, text('Next'));
    }
  });

  group('on the second day', () {
    /// Reviews [items] on the day after all of them were answered right.
    void setUpSecondDay(List<ItemInput> items, Direction direction) {
      var now = testNow();
      store = readyStore(hints: ['yy', 'zz-Aaaa'], now: () => now)
        ..createLesson('Lesson 1', items);
      for (final card in left()) {
        store.answer(card, correct: true, canSpeak: true);
      }
      now = now.add(const Duration(days: 1));
      keep(direction);
    }

    /// The languages in which a screen reader reads [label].
    Set<Locale> spokenIn(WidgetTester t, String label) => {
      for (final attribute
          in t
              .getSemantics(text(label))
              .getSemanticsData()
              .attributedLabel
              .attributes)
        if (attribute is LocaleStringAttribute) attribute.locale,
    };

    for (final direction in [Direction.recognize, Direction.listen]) {
      testWidgets('${direction.name} has options in the second language', (
        t,
      ) async {
        final semantics = t.ensureSemantics();
        setUpSecondDay(const [
          ItemInput('aba', translations: {'yy': 'one', 'zz-Aaaa': 'uno'}),
          ItemInput('ebe', translations: {'yy': 'two', 'zz-Aaaa': 'due'}),
        ], direction);
        final phone = await open(t);
        if (direction == Direction.listen) await phone.finished('spoken');
        for (final option in ['uno', 'due']) {
          expect(text(option), findsOneWidget);
          expect(spokenIn(t, option), {testLanguages['zz-Aaaa'].locale});
        }
        expect(text('one'), findsNothing);
        expect(text('two'), findsNothing);

        await tapOn(t, text('I don’t know'));
        // The answer has both translations.
        final isAba = text('one').evaluate().isNotEmpty;
        expect(text(isAba ? 'one' : 'two'), findsOneWidget);
        expect(text(isAba ? 'uno' : 'due'), findsNWidgets(2));
        await tapOn(t, text('Next'));
        if (direction == Direction.listen) await phone.finished('spoken');

        // The other word is still asked in the second language, then this one in the main.
        await tapOn(t, text(isAba ? 'due' : 'uno'));
        await tapOn(t, text('Next'));
        if (direction == Direction.listen) await phone.finished('spoken');
        for (final option in ['one', 'two']) {
          expect(text(option), findsOneWidget);
          expect(spokenIn(t, option), {testLanguages['yy'].locale});
        }
        expect(text('uno'), findsNothing);
        expect(text('due'), findsNothing);
        semantics.dispose();
      });

      for (final (name, term) in [
        ('80 characters', longPhrase),
        ('40 letters', longWord),
      ]) {
        testWidgets('$name fit, ${direction.name}', (t) async {
          setUpSecondDay([
            for (var i = 0; i < 4; i++)
              ItemInput(
                '$i${term.substring(1)}',
                translations: {
                  'yy': 'yy$i',
                  'zz-Aaaa': '$i${term.substring(1)}',
                },
              ),
          ], direction);
          final phone = await open(t, width: 320, height: 640, textScale: 3);
          if (direction == Direction.listen) await phone.started();
          expect(text('yy0'), findsNothing);
          await scrollTo(t, find.text('nothing'));
          await tapOn(t, text('I don’t know'));
          await scrollTo(t, text('Here it is'));
          expect(text('Here it is'), findsOneWidget);
          await scrollTo(t, find.text('nothing'));
        });
      }
    }
  });

  group('listening:', () {
    testWidgets('the word is a secret until the answer', (t) async {
      final semantics = t.ensureSemantics();
      keep(Direction.listen);
      final phone = await open(t);
      final word = phone.words.single! as String;
      expect(text(word), findsNothing);
      expect(spokenTexts(t), isNot(contains(word)));
      expect(find.bySemanticsLabel('Play again'), findsOneWidget);
      expect(inSession(find.byType(SpeakButton)), findsNothing);

      await phone.finished('spoken');
      await tapOn(t, find.bySemanticsLabel('Play again'));
      await phone.started();
      expect(phone.words, [word, word]);
      expect(spokenTexts(t), isNot(contains(word)));

      await tapOn(t, text('I don’t know'));
      // In the question and, with the only button, in the answer.
      expect(text(word), findsNWidgets(2));
      expect(find.bySemanticsLabel('Play: $word'), findsOneWidget);
      expect(
        t.getCenter(inSession(find.byType(SpeakButton))).dy,
        greaterThan(t.getCenter(text('Here it is')).dy),
      );
      semantics.dispose();
    });

    testWidgets('a word that cannot be played is postponed', (t) async {
      final semantics = t.ensureSemantics();
      keep(Direction.listen);
      final before = store.overview(canSpeak: true).minLeft;
      final motor = FakeMotor();
      final phone = await open(t);
      final word = phone.words.single! as String;
      await phone.finished('failed');
      await t.pumpAndSettle();
      await t.pump(Motion.secondTap);
      expect(text('Let’s keep it for later'), findsOneWidget);
      expect(phone.sounds, isEmpty);
      expect(motor.touches, isEmpty);
      expect(text('This is not a mistake.'), findsOneWidget);
      expect(text('The voice did not answer'), findsOneWidget);
      // It will be asked again.
      expect(spokenTexts(t), isNot(contains(word)));
      expect(text('Correct answer'), findsNothing);
      expect(left(), hasLength(4));
      expect(left().every((card) => !card.progress.lapsed), isTrue);
      expect(store.overview(canSpeak: true).minLeft, before);

      await tapOn(t, text('Next'));
      expect(progress(1, 3), findsOneWidget);
      expect(phone.words.last, isNot(word));
      await phone.started();
      semantics.dispose();
    });

    testWidgets('without any voice all such cards are postponed at once', (
      t,
    ) async {
      keep(Direction.listen);
      final phone = await open(t);
      phone.voices = [];
      await phone.finished('failed');
      await t.pumpAndSettle();
      await t.pump(Motion.secondTap);
      await tapOn(t, text('Next'));
      expect(text('3 cards for later'), findsOneWidget);
      expect(text('No voice on the phone'), findsOneWidget);
      reduceMotion(t, false);
      await t.pump();
      await t.tap(text('Next'));
      await t.pump();
      // The screen is built again while it is closing, now without a single card.
      t.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
      await t.pump(const Duration(milliseconds: 50));
      expect(session, findsOneWidget);
      expect(t.takeException(), isNull);
      reduceMotion(t, true);
      await t.pumpAndSettle();
      expect(session, findsNothing);
      expect(left(), hasLength(4));
    });

    testWidgets('an answer before the failure counts', (t) async {
      keep(Direction.listen);
      final phone = await open(t);
      await tapOn(t, text('I don’t know'));
      await phone.finished('failed');
      await t.pumpAndSettle();
      expect(text('Here it is'), findsOneWidget);
      expect(text('Let’s keep it for later'), findsNothing);
      expect(left().where((card) => card.progress.lapsed), hasLength(1));
    });

    testWidgets('an interruption is not a failure', (t) async {
      keep(Direction.listen);
      final phone = await open(t);
      await phone.finished('interrupted');
      await t.pumpAndSettle();
      expect(text('I don’t know'), findsOneWidget);
      await tapOn(t, find.bySemanticsLabel('Play again'));
      expect(phone.words, hasLength(2));
      await phone.started();
    });

    group('with the cloud voice only,', () {
      Future<FakePhoneVoice> openWith(
        WidgetTester t,
        MockClientHandler respond,
      ) async {
        FlutterSecureStorage.setMockInitialValues({'voice': 'google key-1'});
        keep(Direction.listen);
        final phone = FakePhoneVoice(voices: []);
        final speech = testSpeech(store, respond: respond);
        await speech.setCloudOn(true);
        return open(t, voice: phone, speech: speech);
      }

      testWidgets('a word is played', (t) async {
        final phone = await openWith(t, (_) async => voiceAnswer());
        expect(phone.played, hasLength(1));
        await phone.finished('spoken');
        await t.pumpAndSettle();
        expect(text('Let’s keep it for later'), findsNothing);

        await tapOn(t, text('I don’t know'));
        await tapOn(t, inSession(find.byType(SpeakButton)));
        expect(phone.played, hasLength(2));
        await phone.finished('spoken');
      });

      for (final (respond, reason, isForAll)
          in <(MockClientHandler, String, bool)>[
            ((_) => throw http.ClientException(''), 'No internet', true),
            ((_) async => http.Response('', 429), 'Gemini limit reached', true),
            ((_) async => http.Response('', 403), 'Voice key rejected', true),
            (
              (_) async => http.Response('', 404),
              'This voice model doesn’t work',
              true,
            ),
            (
              (_) async => http.Response('', 500),
              'Gemini did not answer',
              false,
            ),
          ]) {
        testWidgets('$reason: ${isForAll ? 'all go' : 'one goes'} away', (
          t,
        ) async {
          await openWith(t, respond);
          expect(text(reason), findsOneWidget);
          expect(
            text(isForAll ? '4 cards for later' : 'Let’s keep it for later'),
            findsOneWidget,
          );
          expect(left(), hasLength(4));
          expect(left().every((card) => !card.progress.lapsed), isTrue);
          expect(filled(t), (0, 4), reason: 'not an answer');
          await tapOn(t, text('Next'));
          if (isForAll) {
            expect(session, findsNothing);
          } else {
            expect(progress(1, 3), findsOneWidget);
            expect(filled(t), (0, 3), reason: 'only fewer in all');
          }
        });
      }

      testWidgets('cards with a recording stay', (t) async {
        FlutterSecureStorage.setMockInitialValues({'voice': 'google key-1'});
        keep(Direction.listen);
        final phone = FakePhoneVoice(voices: []);
        var isOnline = true;
        final speech = testSpeech(
          store,
          respond: (_) async => isOnline
              ? voiceAnswer()
              : throw http.ClientException('no network'),
        );
        await speech.setCloudOn(true);
        await t.pump();
        // Two of the four words.
        for (final card in left().take(2)) {
          speech.speak(card.item.term, itemId: card.item.id).ignore();
          await t.pump();
          await t.pump();
          await phone.finished('spoken');
        }
        isOnline = false;
        await open(t, voice: phone, speech: speech);
        var played = 0;
        while (text('2 cards for later').evaluate().isEmpty) {
          await phone.finished('spoken');
          await tapOn(t, text('I don’t know'));
          await tapOn(t, text('Next'));
          played++;
        }
        expect(played, lessThanOrEqualTo(3));
        expect(speech.postponedBecause, SpeechResult.noNetwork);
        await tapOn(t, text('Next'));
        // Only what can be heard is left, also after a mistake.
        while (session.evaluate().isNotEmpty) {
          expect(text('No internet'), findsNothing);
          await phone.finished('spoken');
          final word = store
              .terms()
              .entries
              .firstWhere((e) => phone.played.last.path.contains('/${e.key}-'))
              .value;
          final item = store.items(lesson).firstWhere((i) => i.term == word);
          await tapOn(t, text(item.translations['yy']!));
          await tapOn(t, text('Next'));
        }
        expect(speech.postponedBecause, SpeechResult.noNetwork);
      });

      testWidgets('without the key recordings go away too', (t) async {
        final phone = await openWith(t, (_) async => voiceAnswer());
        final speech = AppScope.of(t.element(session)).speech;
        await phone.finished('spoken');
        for (final card in left()) {
          speech.speak(card.item.term, itemId: card.item.id).ignore();
          await t.pump();
          await t.pump();
          await phone.finished('spoken');
        }
        FlutterSecureStorage.setMockInitialValues({});
        await speech.readCloudKey();
        await tapOn(t, text('I don’t know'));
        await tapOn(t, text('Next'));
        expect(text('No voice on the phone'), findsOneWidget);
        expect(text('4 cards for later'), findsOneWidget);
      });
    });
  });

  group('waiting for the cloud voice', () {
    late Completer<http.Response> answer;
    late Speech speech;

    Future<FakePhoneVoice> openWaiting(
      WidgetTester t,
      Direction direction, {
      double width = 393,
    }) async {
      FlutterSecureStorage.setMockInitialValues({'voice': 'google key-1'});
      keep(direction);
      answer = Completer();
      final phone = FakePhoneVoice(voices: []);
      speech = testSpeech(store, respond: (_) => answer.future);
      await speech.setCloudOn(true);
      await open(t, voice: phone, speech: speech, width: width);
      return phone;
    }

    Future<void> come(WidgetTester t, http.Response response) async {
      answer.complete(response);
      for (var i = 0; i < 4; i++) {
        await t.pump();
      }
    }

    final ring = inSession(find.byType(WaitRing));

    testWidgets('a ring and words, but not the word itself', (t) async {
      final semantics = t.ensureSemantics();
      final phone = await openWaiting(t, Direction.listen);
      await t.pump(const Duration(milliseconds: 300));
      expect(ring, findsOneWidget);
      final height = t.getSize(find.bySemanticsLabel('Loading the voice'));
      for (final item in store.items(lesson)) {
        expect(spokenTexts(t), isNot(contains(item.term)));
      }
      await come(t, voiceAnswer());
      await phone.started();
      await t.pump();
      expect(ring, findsNothing);
      expect(t.getSize(find.bySemanticsLabel('Play again')), height);
      expect(phone.played, hasLength(1));
      await phone.finished('spoken');
      semantics.dispose();
    });

    for (final width in [320.0, 393.0]) {
      testWidgets('the reason leaves the word open at $width', (t) async {
        await openWaiting(t, Direction.recognize, width: width);
        await t.tap(inSession(find.byType(SpeakButton)));
        await t.pump();
        await come(t, http.Response('', 429));
        final item = asked(t);
        final reason = t.getRect(text('Gemini limit reached'));
        final word = t.getRect(text(item.term));
        expect(reason.overlaps(word), isFalse);
        expect(reason.top, greaterThan(word.bottom));
        await t.pump(const Duration(seconds: 30));
      });
    }

    testWidgets('a second tap does not start the 4 seconds again', (t) async {
      await openWaiting(t, Direction.listen);
      await t.pump(const Duration(seconds: 2));
      await t.tap(find.bySemanticsLabel('Loading the voice'));
      await t.pump(const Duration(seconds: 2));
      await t.pump();
      await t.pump();
      expect(text('Gemini did not answer'), findsOneWidget);
      // The request ends by itself.
      await t.pump(const Duration(seconds: 30));
    });

    testWidgets('an answer counts, the late voice sounds after it', (t) async {
      final phone = await openWaiting(t, Direction.listen);
      await t.pump(const Duration(milliseconds: 300));
      await t.tap(text('I don’t know'));
      await t.pump();
      expect(ring, findsNothing);
      expect(text('Here it is'), findsOneWidget);
      expect(left().where((card) => card.progress.lapsed), hasLength(1));
      await come(t, voiceAnswer());
      expect(phone.played, hasLength(1));
      await phone.finished('spoken');
    });

    testWidgets('"Next" cancels the late voice', (t) async {
      final phone = await openWaiting(t, Direction.recognize);
      await t.tap(inSession(find.byType(SpeakButton)));
      await t.pump(const Duration(milliseconds: 300));
      expect(ring, findsOneWidget);
      await t.tap(text('I don’t know'));
      await t.pump();
      expect(ring, findsNothing);
      await t.pump(Motion.secondTap);
      await tapOn(t, text('Next'));
      await come(t, voiceAnswer());
      // Only the word of the new card, which sounds by itself.
      expect(phone.played.single.path, contains('/${asked(t).id}-'));
    });

    testWidgets('no reason if it fails after the answer', (t) async {
      await openWaiting(t, Direction.recognize);
      await t.tap(inSession(find.byType(SpeakButton)));
      await t.pump(const Duration(milliseconds: 300));
      await t.tap(text('I don’t know'));
      await come(t, http.Response('', 500));
      expect(find.byType(VoiceReason), findsNothing);
      // A new tap is an ordinary one.
      await t.tap(inSession(find.byType(SpeakButton)));
      for (var i = 0; i < 4; i++) {
        await t.pump();
      }
      expect(find.text('Gemini did not answer'), findsOneWidget);
      await t.pump(const Duration(seconds: 4));
      expect(find.text('Gemini did not answer'), findsNothing);
    });

    for (final (locale, scale) in [
      ('en', 1.0),
      ('ru', 1.0),
      ('ru', 1.5),
      ('ru', 3.1),
    ]) {
      testWidgets('fits, $locale, x$scale', (t) async {
        await openWaiting(t, Direction.listen, width: 320);
        t.platformDispatcher
          ..localesTestValue = [Locale(locale)]
          ..textScaleFactorTestValue = scale;
        await t.pump();
        final before = t.getSize(find.byType(IndexedStack).last);
        await t.pump(const Duration(milliseconds: 300));
        expect(ring, findsOneWidget);
        expect(t.getSize(find.byType(IndexedStack).last), before);
        // No word is split.
        final words = t.renderObject<RenderParagraph>(
          find.descendant(
            of: text(locale == 'ru' ? 'Загружаем голос' : 'Loading the voice'),
            matching: find.byType(RichText),
          ),
        );
        expect(
          words.getMinIntrinsicWidth(double.infinity),
          lessThanOrEqualTo(words.constraints.maxWidth),
        );
        expect(t.takeException(), isNull);
        await come(t, voiceAnswer());
        await t.pump(const Duration(seconds: 4));
        await t.pump();
      });
    }
  });

  testWidgets('"Next" stops the voice', (t) async {
    keep(Direction.recognize);
    final phone = await open(t);
    await tapOn(t, text('I don’t know'));
    await tapOn(t, inSession(find.byType(SpeakButton)));
    await phone.started();
    // The word of the question has given way to the answer.
    expect(phone.count('stop'), 1);
    await tapOn(t, text('Next'));
    expect(phone.count('stop'), 2);
  });

  for (final (how, close) in <(String, Future<void> Function(WidgetTester))>[
    ('the cross', (t) => t.tap(find.bySemanticsLabel('End session'))),
    ('the system "back"', (t) => t.binding.handlePopRoute()),
    ('a swipe', swipeBack),
  ]) {
    testWidgets('closing with $how keeps the answers', (t) async {
      keep(Direction.recognize);
      await open(t);
      await tapOn(t, text(asked(t).translations['yy']!));
      await tapOn(t, text('Next'));
      await close(t);
      await t.pumpAndSettle();
      expect(session, findsNothing);
      expect(find.bySemanticsLabel('3 cards'), findsOneWidget);
      await tapOn(t, find.widgetWithText(AppButton, 'Review'));
      expect(progress(1, 3), findsOneWidget);
    });
  }

  testWidgets('one lesson is reviewed from its screen', (t) async {
    store.setSetting(Setting.newPerDay, '5');
    store.createLesson('Lesson 2', const [
      ItemInput('ubu', translations: {'yy': 'five'}),
    ]);
    await pumpApp(t, store: store);
    await tapOn(t, find.text('Lessons').last);
    await tapOn(t, find.text('Lesson 2'));
    await tapOn(t, find.widgetWithText(AppButton, 'Review 3'));
    expect(progress(1, 3), findsOneWidget);
    for (var i = 0; i < 3; i++) {
      final options = store.items(lesson).map((item) => item.term);
      final isRecall = options.any((term) => text(term).evaluate().isNotEmpty);
      await tapOn(t, text(isRecall ? 'ubu' : 'five'));
      expect(text('Correct!'), findsOneWidget);
      await tapOn(t, text('Next'));
    }
    expect(session, findsNothing);
    expect(
      t.widget<AppButton>(find.widgetWithText(AppButton, 'Review')).onTap,
      isNull,
    );
    expect(left(), hasLength(2));
  });

  testWidgets('a screen reader goes to the result, then to the question', (
    t,
  ) async {
    final semantics = t.ensureSemantics();
    final focused = <Object?>[];
    t.binding.defaultBinaryMessenger.setMockDecodedMessageHandler<Object?>(
      SystemChannels.accessibility,
      (message) async {
        if (message case {'type': 'focus', 'nodeId': final id}) focused.add(id);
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
    keep(Direction.recall);
    await open(t);
    await tapOn(t, text('I don’t know'));
    expect(focused, [t.getSemantics(text('Here it is')).id]);
    await tapOn(t, text('Next'));
    expect(focused.last, t.getSemantics(text('How do you say this?')).id);
    expect(focused, hasLength(2));
    semantics.dispose();
  });

  testWidgets('the answer is read between the bar and "Next"', (t) async {
    final semantics = t.ensureSemantics();
    keep(Direction.recall);
    final phone = await open(t);
    await tapOn(t, text('I don’t know'));
    await hearAnswer(t, phone);
    final order = readingOrder(t);
    expect(order.take(2), ['End session', '1 of 4']);
    expect(order[2], startsWith('How do you say this?'));
    expect(order.indexOf('Here it is'), greaterThan(2));
    expect(order.last, 'Next');
    semantics.dispose();
  });

  group('no overflow with', () {
    const hints = ['yy', 'zz-Aaaa', 'phrase', 'word'];
    for (final (name, term) in [
      ('80 characters', longPhrase),
      ('40 letters', longWord),
    ]) {
      for (final (scale, brightness) in [
        (1.0, Brightness.light),
        (1.5, Brightness.dark),
        (3.0, Brightness.light),
      ]) {
        for (final direction in Direction.values) {
          testWidgets('$name, ${direction.name}, x$scale', (t) async {
            store = readyStore(hints: hints)
              ..createLesson(term, [
                for (var i = 0; i < 4; i++)
                  ItemInput(
                    '$i${term.substring(1)}',
                    translations: {
                      for (final code in hints) code: '$i${term.substring(1)}',
                    },
                    note: term,
                  ),
              ]);
            keep(direction);
            final phone = await open(
              t,
              width: 320,
              height: 640,
              textScale: scale,
              brightness: brightness,
            );
            // Without this the voice would fail while the test scrolls.
            if (direction == Direction.listen) await phone.started();
            await scrollTo(t, find.text('nothing'));
            await tapOn(t, text('I don’t know'));
            // The right option is on the screen at once, the panel may be below.
            final tag = t.getRect(
              inSession(
                find.byWidgetPredicate(
                  (widget) =>
                      widget is Semantics &&
                      widget.properties.label == 'Correct answer',
                ),
              ),
            );
            expect(tag.top, greaterThanOrEqualTo(84));
            final button = t.getRect(find.widgetWithText(AppButton, 'Next'));
            expect(tag.bottom, lessThan(button.top));
            await scrollTo(t, text('Here it is'));
            expect(text('Here it is'), findsOneWidget);
            await scrollTo(t, find.text('nothing'));
            await tapOn(t, text('Next'));
            expect(text('Here it is'), findsNothing);
            if (direction == Direction.listen) await phone.started();
          });
        }
      }
    }
  });

  group('a word too long for a place beside the blot goes under it:', () {
    Rect pink(WidgetTester t) => t.getRect(
      inSession(
        find.byWidgetPredicate(
          (widget) => widget is Blot && widget.who == Ink.pink,
        ),
      ),
    );

    for (final direction in [Direction.recognize, Direction.recall]) {
      for (final (word, isBelow) in [('abcd', false), ('abcdefgh', true)]) {
        testWidgets('${direction.name}, $word', (t) async {
          store = readyStore()
            ..createLesson('Lesson 1', [
              ItemInput(word, translations: {'yy': word.toUpperCase()}),
            ])
            ..createLesson('Lesson 2', words);
          keep(direction);
          for (final card in left()) {
            if (card.item.term == word) continue;
            store.answer(card, correct: true, canSpeak: true);
          }
          await open(t);
          final question = text(
            direction == Direction.recall ? word.toUpperCase() : word,
          );
          final place = t.getRect(question);
          expect(place.height, lessThan(2 * AppText.wordXl.fontSize!));
          expect(place.top >= pink(t).bottom, isBelow);
          expect(place.left >= pink(t).right, !isBelow);
        });
      }
    }
  });

  testWidgets('the blot of the answer stays clear of the options', (t) async {
    keep(Direction.recognize);
    await open(t, height: 568);
    await tapOn(t, text('I don’t know'));
    final options = t
        .widgetList(inSession(find.byType(IntrinsicHeight)))
        .map((widget) => t.getRect(find.byWidget(widget)).bottom);
    final blot = inSession(
      find.byWidgetPredicate(
        (widget) => widget is Blot && widget.who == Ink.blot,
      ),
    );
    expect(t.getRect(blot).top, greaterThan(options.last));
  });

  testWidgets('long options go in one column, short ones in two', (t) async {
    /// How many options start at different distances from the edge.
    int columns() => {
      for (final item in store.items(lesson))
        if (text(item.translations['yy']!).evaluate().isNotEmpty)
          t.getCenter(text(item.translations['yy']!)).dx.round(),
    }.length;

    keep(Direction.recognize);
    await open(t);
    expect(columns(), 2);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    store.updateItem(
      store.items(lesson).first.id,
      const ItemInput('aba', translations: {'yy': 'a much longer translation'}),
    );
    for (final item in store.items(lesson).skip(1)) {
      store.updateItem(
        item.id,
        ItemInput(
          item.term,
          translations: {'yy': '${item.translations['yy']} abcdefghijklmno'},
        ),
      );
    }
    await t.pumpAndSettle();
    await tapOn(t, find.widgetWithText(AppButton, 'Review'));
    expect(columns(), 1);
  });
}
