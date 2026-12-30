import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:openpagelex/data/models.dart';
import 'package:openpagelex/data/store.dart';
import 'package:openpagelex/screens/review.dart';
import 'package:openpagelex/speech/sounds.dart';
import 'package:openpagelex/speech/speech.dart';
import 'package:openpagelex/theme/theme.dart';
import 'package:openpagelex/widgets/app_button.dart';
import 'package:openpagelex/widgets/speak_button.dart';
import 'package:openpagelex/widgets/voice_reason.dart';
import 'package:openpagelex/widgets/wait_ring.dart';
import 'package:sqlite3/sqlite3.dart' show Database, sqlite3;

import '../helpers.dart';

/// The word that is read by itself: after an answer to "How do you say this?" and as soon as "What
/// does this mean?" is asked.
void main() {
  // All words are made up.
  const words = [
    ItemInput('lumeta', translations: {'yy': 'one'}),
    ItemInput('sirope', translations: {'yy': 'two'}),
    ItemInput('ibidola', translations: {'yy': 'three'}),
    ItemInput('ramuka', translations: {'yy': 'four'}),
  ];
  late Database db;
  late Store store;

  setUp(() {
    db = sqlite3.openInMemory();
    store = readyStore(db: db)..createLesson('Lesson 1', words);
  });

  final session = find.byType(ReviewScreen);
  Finder text(String text) =>
      find.descendant(of: session, matching: find.text(text));
  final speaker = find.descendant(
    of: session,
    matching: find.byType(SpeakButton),
  );
  final reason = find.byType(VoiceReason);
  final ring = find.byType(WaitRing);

  /// Leaves for today only the cards that [isKept].
  void keep(bool Function(StudyCard) isKept) {
    for (final card in store.today(canSpeak: true).cards) {
      if (!isKept(card)) store.answer(card, correct: true, canSpeak: true);
    }
  }

  void keepOnly(Direction direction) =>
      keep((card) => card.direction == direction);

  Future<FakePhoneVoice> open(
    WidgetTester t, {
    FakePhoneVoice? voice,
    Speech? speech,
  }) async {
    final phone = voice ?? FakePhoneVoice();
    await pumpApp(
      t,
      store: store,
      voice: phone,
      speech: speech,
      width: 393,
      height: 852,
    );
    await tapOn(t, find.widgetWithText(AppButton, 'Review'));
    return phone;
  }

  /// Opens an exercise with all the words.
  Future<FakePhoneVoice> openExercise(WidgetTester t, String name) async {
    final phone = FakePhoneVoice();
    await pumpApp(t, store: store, voice: phone, width: 393, height: 852);
    await tapOn(t, find.text('Lessons').last);
    await tapOn(t, find.text('Lesson 1'));
    await tapOn(t, find.widgetWithText(AppButton, 'Exercises'));
    await tapOn(t, startOf(name));
    return phone;
  }

  /// The word whose translation is asked.
  String asked() => words
      .firstWhere(
        (word) => text(word.translations['yy']!).evaluate().isNotEmpty,
      )
      .term;

  /// Taps [button] and draws the first frame of the answer or of the next question.
  Future<void> tap(WidgetTester t, String button) async {
    await t.tap(text(button));
    await t.pump();
  }

  Future<void> type(WidgetTester t, String typed) async {
    await t.enterText(find.byType(CupertinoTextField), typed);
    await t.pump();
    await tap(t, 'Check');
  }

  /// Sounds and words the app asks for in the next [ms], with the time.
  Future<List<(String, int)>> listen(
    WidgetTester t,
    FakePhoneVoice phone, [
    int ms = 1500,
  ]) async {
    final heard = <(String, int)>[];
    var seen = phone.calls.length;
    for (var now = 10; now <= ms; now += 10) {
      await t.pump(const Duration(milliseconds: 10));
      for (final call in phone.calls.skip(seen)) {
        if (call.method == 'playSound') heard.add((phone.sounds.last, now));
        if (call.method == 'speak') heard.add(('${phone.words.last}', now));
      }
      seen = phone.calls.length;
    }
    return heard;
  }

  /// The sound [file], and [word] when it is over.
  List<(String, int)> soundThen(String file, String word) {
    final end = 20 + Sounds.lengths[SoundSet.drops]![file]! + 100;
    return [('drops/$file', 20), (word, (end / 10).ceil() * 10)];
  }

  group('the sound, then the right word:', () {
    testWidgets('a right answer', (t) async {
      keepOnly(Direction.recall);
      final phone = await open(t);
      final word = asked();
      await tap(t, word);
      expect(phone.words, isEmpty);
      expect(await listen(t, phone), soundThen('correct-1', word));
      expect(phone.quiet, [true]);
      await phone.finished('spoken');
      // Once, and the card stays.
      expect(await listen(t, phone), isEmpty);
      expect(text('Correct!'), findsOneWidget);
    });

    testWidgets('a mistake, and once more when the card is back', (t) async {
      final word = words.first.term;
      keep(
        (card) => card.direction == Direction.recall && card.item.term == word,
      );
      final phone = await open(t);
      final wrong = words
          .skip(1)
          .firstWhere((other) => text(other.term).evaluate().isNotEmpty);
      await tap(t, wrong.term);
      expect(await listen(t, phone), soundThen('mistake', word));
      await phone.finished('spoken');
      await tapOn(t, text('Next'));
      expect(phone.words, hasLength(1));
      await tap(t, word);
      expect(await listen(t, phone), soundThen('correct-1', word));
      await phone.finished('spoken');
    });

    testWidgets('"I don’t know"', (t) async {
      keepOnly(Direction.recall);
      final phone = await open(t);
      final word = asked();
      await tap(t, 'I don’t know');
      expect(await listen(t, phone), soundThen('skip', word));
      await phone.finished('spoken');
    });

    testWidgets('typed answers of "Spelling"', (t) async {
      final phone = await openExercise(t, 'Spelling');
      expect(await listen(t, phone), isEmpty);
      for (final file in ['correct-1', 'typo', 'mistake', 'skip']) {
        final word = asked();
        switch (file) {
          case 'correct-1':
            await type(t, word);
          case 'typo':
            await type(t, word.substring(1));
          case 'mistake':
            await type(t, 'qqqqqq');
          case 'skip':
            await tap(t, 'I don’t know');
        }
        expect(await listen(t, phone), soundThen(file, word));
        await phone.finished('spoken');
        await tapOn(t, find.text('Next'));
      }
      // Nothing cancels the sound of the result.
      expect(phone.sounds.last, 'drops/drops');
      expect(phone.words, hasLength(4));
    });
  });

  testWidgets('the sounds are off: the word comes in the same frame', (
    t,
  ) async {
    keepOnly(Direction.recall);
    store.setSetting(Setting.sounds, '0');
    final phone = await open(t);
    final word = asked();
    await tap(t, 'I don’t know');
    expect(phone.words, [word]);
    expect(await listen(t, phone), isEmpty);
    await phone.finished('spoken');
  });

  testWidgets('the word does not cancel the touch', (t) async {
    keepOnly(Direction.recall);
    store.setSetting(Setting.sounds, '0');
    final motor = FakeMotor();
    final phone = await open(t);
    final word = asked();
    await tap(t, word);
    expect(phone.words, [word]);
    expect(motor.touches, isEmpty);
    await t.pump(const Duration(milliseconds: 20));
    expect(motor.strengths, [.6]);
    expect(phone.count('stop'), 0, reason: 'the voice goes on');
    await phone.finished('spoken');
  });

  testWidgets('"Next" cancels the touch', (t) async {
    keepOnly(Direction.recall);
    final motor = FakeMotor();
    final phone = await open(t);
    await tap(t, asked());
    await t.pump(Motion.secondTap);
    expect(motor.strengths, [.6]);
    await tap(t, 'Next');
    await listen(t, phone);
    expect(motor.strengths, [.6], reason: 'the level has grown');
  });

  testWidgets('an answer that is not saved has no word', (t) async {
    keepOnly(Direction.recall);
    final phone = await open(t);
    fillDatabase(db);
    await tap(t, asked());
    expect(find.text('Not enough space on the phone'), findsOneWidget);
    expect(await listen(t, phone), isEmpty);
  });

  group('before the word starts,', () {
    Future<FakePhoneVoice> openAnswered(WidgetTester t) async {
      keepOnly(Direction.recall);
      final phone = await open(t);
      await tap(t, 'I don’t know');
      await t.pump(const Duration(milliseconds: 100));
      expect(phone.sounds, ['drops/skip']);
      expect(phone.words, isEmpty);
      return phone;
    }

    testWidgets('"Next" cancels it', (t) async {
      keepOnly(Direction.recall);
      final phone = await open(t);
      // The longest sound before the word.
      await tap(
        t,
        words
            .map((word) => word.term)
            .firstWhere(
              (term) => term != asked() && text(term).evaluate().isNotEmpty,
            ),
      );
      await t.pump(Motion.secondTap);
      expect(phone.sounds, ['drops/mistake']);
      await tap(t, 'Next');
      expect(await listen(t, phone), isEmpty);
      // Not for the following cards.
      final word = asked();
      await tap(t, word);
      expect(await listen(t, phone), soundThen('correct-1', word));
      await phone.finished('spoken');
    });

    for (final (how, leave) in <(String, Future<void> Function(WidgetTester))>[
      ('closing', (t) => t.tap(find.bySemanticsLabel('End session'))),
      ('the system "back"', (t) => t.binding.handlePopRoute()),
      (
        'the background',
        (t) async {
          for (final state in [
            AppLifecycleState.inactive,
            AppLifecycleState.hidden,
            AppLifecycleState.inactive,
            AppLifecycleState.resumed,
          ]) {
            t.binding.handleAppLifecycleStateChanged(state);
          }
        },
      ),
    ]) {
      testWidgets('$how cancels it', (t) async {
        final phone = await openAnswered(t);
        await leave(t);
        await t.pump();
        await listen(t, phone);
        expect(phone.words, isEmpty);
      });
    }

    testWidgets('a tap on the button starts it at once and only once', (
      t,
    ) async {
      final phone = await openAnswered(t);
      await t.tap(speaker);
      await t.pump();
      expect(phone.words, hasLength(1));
      await phone.finished('spoken');
      expect(await listen(t, phone), isEmpty);
    });
  });

  testWidgets('"Next" stops the word', (t) async {
    keepOnly(Direction.recall);
    final phone = await open(t);
    await tap(t, 'I don’t know');
    await listen(t, phone, 500);
    await phone.started();
    expect((phone.words.length, phone.count('stop')), (1, 0));
    await tap(t, 'Next');
    expect(phone.count('stop'), 1);
  });

  testWidgets('a quick "Next" to a heard word: it sounds once and alone', (
    t,
  ) async {
    keep(
      (card) =>
          card.direction == Direction.recall && card.item.term == 'lumeta' ||
          card.direction == Direction.listen && card.item.term == 'sirope',
    );
    final phone = await open(t);
    if (phone.words.isNotEmpty) {
      // It comes back after the other card.
      await phone.finished('spoken');
      await tapOn(t, text('I don’t know'));
      await tapOn(t, text('Next'));
    }
    final before = phone.words.length;
    await tap(t, 'lumeta');
    await t.pump(Motion.secondTap);
    expect(phone.words, hasLength(before));
    await tap(t, 'Next');
    await listen(t, phone);
    expect(phone.words.skip(before), ['sirope']);
    await phone.finished('spoken');
  });

  testWidgets('two taps on the last "Next" keep the sound of the result', (
    t,
  ) async {
    store = readyStore()..createLesson('Lesson 1', [words.first]);
    final phone = await openExercise(t, 'Spelling');
    await type(t, 'lumeta');
    await t.pump(Motion.secondTap);
    final next = t.getCenter(find.widgetWithText(AppButton, 'Next'));
    await t.tapAt(next);
    await t.tapAt(next);
    await t.pumpAndSettle();
    await listen(t, phone);
    expect(phone.sounds, ['drops/correct-1', 'drops/finish']);
    expect(phone.words, isEmpty);
  });

  group('with the cloud voice', () {
    late Completer<http.Response> answer;
    late int requests;
    late Speech speech;

    /// Answers the first card and waits until the word is asked for.
    Future<FakePhoneVoice> openAnswered(WidgetTester t) async {
      FlutterSecureStorage.setMockInitialValues({'voice': 'google key-1'});
      keepOnly(Direction.recall);
      answer = Completer();
      requests = 0;
      final phone = FakePhoneVoice(voices: []);
      speech = testSpeech(
        store,
        respond: (_) {
          requests++;
          return answer.future;
        },
      );
      await speech.setCloudOn(true);
      await open(t, voice: phone, speech: speech);
      await t.pump(const Duration(seconds: 1));
      await tap(t, 'I don’t know');
      await t.pump(const Duration(milliseconds: 200));
      expect(requests, 0, reason: 'the sound is not over');
      await t.pump(const Duration(milliseconds: 100));
      await t.pump(const Duration(milliseconds: 300));
      expect((requests, t.any(ring)), (1, true));
      return phone;
    }

    Future<void> come(WidgetTester t, http.Response response) async {
      answer.complete(response);
      for (var i = 0; i < 5; i++) {
        await t.pump();
      }
    }

    testWidgets('it is requested once, also after a tap', (t) async {
      final phone = await openAnswered(t);
      await t.tap(speaker);
      await come(t, voiceAnswer());
      expect((requests, phone.played.length), (1, 1));
      await phone.started();
      await t.pump();
      expect(ring, findsNothing);
      await phone.finished('spoken');
    });

    testWidgets('"Next" cancels the late voice', (t) async {
      final phone = await openAnswered(t);
      await tap(t, 'Next');
      await come(t, voiceAnswer());
      await t.pump(const Duration(seconds: 1));
      expect(phone.played, isEmpty);
    });

    testWidgets('a failure is silent, a tap tells the reason', (t) async {
      final phone = await openAnswered(t);
      final left = store.today(canSpeak: true).cards.length;
      await come(t, http.Response('', 429));
      expect(ring, findsNothing);
      expect(reason, findsNothing);
      expect(phone.played, isEmpty);
      expect(text('Here it is'), findsOneWidget);
      expect(speech.postponedBecause, isNull);
      expect(store.today(canSpeak: true).cards, hasLength(left));
      await t.tap(speaker);
      for (var i = 0; i < 5; i++) {
        await t.pump();
      }
      expect(find.text('Gemini limit reached'), findsOneWidget);
      await t.pump(const Duration(seconds: 4));
    });

    testWidgets('a tap while waiting: the reason is told', (t) async {
      await openAnswered(t);
      await t.tap(speaker);
      await come(t, http.Response('', 429));
      expect(requests, 1);
      expect(find.text('Gemini limit reached'), findsOneWidget);
      await t.pump(const Duration(seconds: 4));
    });
  });

  testWidgets('a screen reader is on: only the button reads the word', (
    t,
  ) async {
    keepOnly(Direction.recall);
    final phone = await open(t);
    t.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(accessibleNavigation: true);
    await t.pump();
    await tap(t, 'I don’t know');
    expect(await listen(t, phone), [('drops/skip', 20)]);
    await t.tap(speaker);
    await t.pump();
    expect(phone.words, hasLength(1));
    await phone.finished('spoken');
  });

  testWidgets('no voice: only the sound', (t) async {
    keepOnly(Direction.recall);
    final phone = await open(t, voice: FakePhoneVoice(voices: []));
    await tap(t, 'I don’t know');
    expect(await listen(t, phone), [('drops/skip', 20)]);
    expect(speaker, findsNothing);
  });

  group('no word by itself after', () {
    for (final direction in [Direction.recognize, Direction.listen]) {
      testWidgets(direction.name, (t) async {
        keepOnly(direction);
        final phone = await open(t);
        expect(phone.quiet, [direction == Direction.recognize]);
        await phone.finished('spoken');
        await tap(t, 'I don’t know');
        expect(await listen(t, phone), [('drops/skip', 20)]);
      });
    }

    testWidgets('a dictation', (t) async {
      final phone = await openExercise(t, 'Dictation');
      expect(phone.quiet, [false], reason: 'the word is the question');
      await phone.finished('spoken');
      await tap(t, 'I don’t know');
      expect(await listen(t, phone), [('drops/skip', 20)]);
    });
  });

  group('"What does this mean?":', () {
    /// The word that is asked.
    String shown() =>
        words.firstWhere((word) => text(word.term).evaluate().isNotEmpty).term;

    /// Words, sounds of answers and stops in the order the phone was told.
    List<String> order(FakePhoneVoice phone) => [
      for (final call in phone.calls)
        if (['speak', 'play', 'stop', 'playSound'].contains(call.method))
          call.method,
    ];

    testWidgets('the word sounds once while its card is shown', (t) async {
      keepOnly(Direction.recognize);
      final phone = await open(t);
      expect(
        [phone.words, phone.quiet],
        [
          [shown()],
          [true],
        ],
      );
      await phone.finished('spoken');
      t.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
      await t.pumpAndSettle();
      await t.drag(session, const Offset(0, -200));
      await t.pumpAndSettle();
      hideApp(t);
      await t.pump();
      expect(await listen(t, phone), isEmpty);
      expect(phone.words, hasLength(1));
    });

    testWidgets('the sounds are off: it still sounds', (t) async {
      keepOnly(Direction.recognize);
      store.setSetting(Setting.sounds, '0');
      final phone = await open(t);
      expect(phone.words, [shown()]);
    });

    for (final isKnown in [true, false]) {
      testWidgets('${isKnown ? 'an answer' : '"I don’t know"'} stops it, '
          'then comes the sound', (t) async {
        keepOnly(Direction.recognize);
        final phone = await open(t);
        final word = words.firstWhere((word) => word.term == shown());
        await tap(t, isKnown ? word.translations['yy']! : 'I don’t know');
        await listen(t, phone);
        expect(order(phone), ['speak', 'stop', 'playSound']);
      });
    }

    testWidgets('an answer does not stop the word of a tap', (t) async {
      keepOnly(Direction.recognize);
      final phone = await open(t);
      await t.tap(speaker);
      await t.pump();
      await phone.started();
      await tap(t, 'I don’t know');
      await listen(t, phone);
      expect(order(phone), ['speak', 'speak', 'playSound']);
      expect(phone.quiet, [true, false]);
      await phone.finished('spoken');
    });

    testWidgets('quick answers: only the word of the card on the screen', (
      t,
    ) async {
      keepOnly(Direction.recognize);
      final phone = await open(t);
      final asked = [shown()];
      for (var i = 0; i < 3; i++) {
        await tap(t, 'I don’t know');
        await t.pump(Motion.secondTap);
        await tap(t, 'Next');
        await t.pump(Motion.secondTap);
        asked.add(shown());
      }
      await listen(t, phone);
      expect(phone.words, asked);
      // Every word has given way to the sound of the answer.
      expect(order(phone), [
        for (var i = 0; i < 3; i++) ...['speak', 'stop', 'playSound'],
        'speak',
      ]);
    });

    testWidgets('it sounds again when the card is back after a mistake', (
      t,
    ) async {
      keep(
        (card) =>
            card.direction == Direction.recognize && card.item.term == 'lumeta',
      );
      final phone = await open(t);
      await tap(t, 'I don’t know');
      await t.pump(Motion.secondTap);
      await tapOn(t, text('Next'));
      expect(phone.words, ['lumeta', 'lumeta']);
    });

    for (final (how, leave) in <(String, Future<void> Function(WidgetTester))>[
      ('closing', (t) => t.tap(find.bySemanticsLabel('End session'))),
      ('the background', (t) async => hideApp(t)),
    ]) {
      testWidgets('$how stops it', (t) async {
        keepOnly(Direction.recognize);
        final phone = await open(t);
        await leave(t);
        await listen(t, phone);
        expect(order(phone), ['speak', 'stop']);
      });
    }

    testWidgets('a screen reader is on: only the button reads the word', (
      t,
    ) async {
      keepOnly(Direction.recognize);
      final phone = FakePhoneVoice();
      await pumpApp(t, store: store, voice: phone, width: 393, height: 852);
      t.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(accessibleNavigation: true);
      await t.pump();
      await tapOn(t, find.widgetWithText(AppButton, 'Review'));
      expect(await listen(t, phone), isEmpty);
      await t.tap(speaker);
      await t.pump();
      expect(
        [phone.words, phone.quiet],
        [
          [shown()],
          [false],
        ],
      );
      await phone.finished('spoken');
    });

    group('with the cloud voice', () {
      late Completer<http.Response> answer;
      late int requests;
      late Speech speech;

      Future<FakePhoneVoice> openWaiting(
        WidgetTester t, {
        bool hasPhoneVoice = false,
      }) async {
        FlutterSecureStorage.setMockInitialValues({'voice': 'google key-1'});
        keepOnly(Direction.recognize);
        answer = Completer();
        requests = 0;
        final phone = FakePhoneVoice(
          voices: [if (hasPhoneVoice) FakePhoneVoice.xaxa],
        );
        speech = testSpeech(
          store,
          respond: (_) {
            requests++;
            return answer.future;
          },
        );
        await speech.setCloudOn(true);
        await open(t, voice: phone, speech: speech);
        await t.pump(const Duration(milliseconds: 300));
        // Not the words of the next cards.
        expect((requests, t.any(ring)), (1, true));
        return phone;
      }

      Future<void> come(WidgetTester t, http.Response response) async {
        answer.complete(response);
        for (var i = 0; i < 5; i++) {
          await t.pump();
        }
      }

      testWidgets('it is played once and quietly', (t) async {
        final phone = await openWaiting(t);
        await come(t, voiceAnswer());
        expect(
          [phone.played.length, phone.quiet],
          [
            1,
            [true],
          ],
        );
        await t.pump();
        expect(ring, findsNothing);
        await phone.finished('spoken');
        expect(requests, 1);
      });

      for (final (how, leave)
          in <(String, Future<void> Function(WidgetTester))>[
            ('an answer', (t) => tap(t, 'I don’t know')),
            ('the background', (t) async => hideApp(t)),
          ]) {
        testWidgets('$how: the late voice is only saved', (t) async {
          final phone = await openWaiting(t);
          final word = shown();
          await leave(t);
          await come(t, voiceAnswer());
          await listen(t, phone);
          expect([phone.played, requests], [isEmpty, 1]);
          final id = store
              .terms()
              .entries
              .firstWhere((entry) => entry.value == word)
              .key;
          expect(speech.hasRecording(id, word), isTrue);
        });
      }

      for (final (name, response) in [
        ('the limit', http.Response('', 429)),
        ('a wrong key', http.Response('', 403)),
        ('no answer', null),
      ]) {
        testWidgets('$name: the phone reads quietly, without a message', (
          t,
        ) async {
          final phone = await openWaiting(t, hasPhoneVoice: true);
          if (response == null) {
            await t.pump(const Duration(seconds: 4));
            await t.pump();
          } else {
            await come(t, response);
          }
          expect(
            [phone.words, phone.quiet],
            [
              [shown()],
              [true],
            ],
          );
          expect((t.any(ring), t.any(reason)), (false, false));
          await phone.finished('spoken');
          await t.pump(const Duration(seconds: 30));
        });
      }

      testWidgets('no network and no voice: silence, a tap tells the reason', (
        t,
      ) async {
        final phone = await openWaiting(t);
        answer.completeError(http.ClientException(''));
        for (var i = 0; i < 5; i++) {
          await t.pump();
        }
        expect((t.any(ring), t.any(reason)), (false, false));
        await t.tap(speaker);
        for (var i = 0; i < 5; i++) {
          await t.pump();
        }
        expect(find.text('No internet'), findsOneWidget);
        expect(phone.quiet, isEmpty);
        await t.pump(const Duration(seconds: 4));
      });
    });
  });
}
