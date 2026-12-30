import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openpagelex/app_scope.dart';
import 'package:openpagelex/data/models.dart';
import 'package:openpagelex/data/store.dart';
import 'package:openpagelex/l10n/app_localizations.dart';
import 'package:openpagelex/screens/lesson.dart';
import 'package:openpagelex/screens/no_voice.dart';
import 'package:openpagelex/speech/speech.dart';
import 'package:openpagelex/widgets/app_button.dart';
import 'package:openpagelex/widgets/app_card.dart';
import 'package:openpagelex/widgets/app_field.dart';
import 'package:openpagelex/widgets/app_icon.dart';
import 'package:openpagelex/widgets/speak_button.dart';

import '../helpers.dart';

void main() {
  const aba = ItemInput('aba', translations: {'yy': 'one'});
  Store storeWith(List<ItemInput> words) =>
      readyStore()..createLesson('Lesson 1', words);

  Future<void> openLesson(
    WidgetTester t,
    FakePhoneVoice phone, {
    List<ItemInput> words = const [aba],
    double textScale = 1,
  }) async {
    await pumpApp(
      t,
      store: storeWith(words),
      voice: phone,
      textScale: textScale,
    );
    await tapOn(t, find.text('Lessons').last);
    await tapOn(t, find.text('Lesson 1'));
  }

  /// To the app from the settings of the phone.
  Future<void> comeBack(WidgetTester t) async {
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      t.binding.handleAppLifecycleStateChanged(state);
    }
    await t.pumpAndSettle();
  }

  Finder play(String word) => find.bySemanticsLabel('Play: $word');
  final term = find.byWidgetPredicate((w) => w is AppField && w.strong);

  testWidgets('a word of a lesson is read without opening it', (t) async {
    final semantics = t.ensureSemantics();
    final phone = FakePhoneVoice();
    await openLesson(t, phone);
    await scrollTo(t, play('aba'));
    expect(
      t.getSemantics(play('aba')),
      isSemantics(isButton: true, hasTapAction: true),
    );
    await tapOn(t, play('aba'));
    expect(phone.words, ['aba']);
    expect(term, findsNothing);
    await phone.finished('spoken');
    // The rest of the card still opens the word.
    await tapOn(t, find.text('aba'));
    expect(term, findsOneWidget);
    semantics.dispose();
  });

  testWidgets('the word editor reads what is typed now', (t) async {
    final phone = FakePhoneVoice();
    await openLesson(t, phone);
    await tapOn(t, find.text('aba'));
    final button = find
        .descendant(of: find.byType(Row), matching: find.byType(SpeakButton))
        .last;
    await t.enterText(term, ' ebe ');
    await t.pumpAndSettle();
    await t.tap(button);
    await t.pump();
    expect(phone.words, ['ebe']);
    await phone.finished('spoken');
    await t.enterText(term, ' ');
    await t.pumpAndSettle();
    expect(play(''), findsNothing);
    // Only the one of the lesson below is left.
    expect(find.byType(SpeakButton), findsOneWidget);
  });

  testWidgets('the cloud voice gets only saved words', (t) async {
    FlutterSecureStorage.setMockInitialValues({'voice': 'google key-1'});
    final sent = <Object?>[];
    // There is no voice for the learning language on the phone.
    final phone = FakePhoneVoice(voices: []);
    final store = storeWith([aba]);
    final speech = testSpeech(
      store,
      respond: (request) async {
        sent.add(request.body);
        return voiceAnswer();
      },
    );
    await speech.setCloudOn(true);
    await pumpApp(t, store: store, voice: phone, speech: speech);
    await tapOn(t, find.text('Lessons').last);
    await tapOn(t, find.text('Lesson 1'));
    await tapOn(t, play('aba'));
    expect((sent.length, phone.played.length), (1, 1));
    await phone.finished('spoken');

    await tapOn(t, find.text('aba'));
    expect(play('aba').hitTestable(), findsOneWidget);
    await t.enterText(term, 'ebe');
    await t.pumpAndSettle();
    expect(play('ebe'), findsNothing);
    await tapOn(t, find.text('Done'));
    await tapOn(t, play('ebe'));
    expect((sent.length, phone.played.length), (2, 2));
    await phone.finished('spoken');
  });

  testWidgets('words of a new lesson can be heard', (t) async {
    final phone = FakePhoneVoice();
    await pumpApp(t, voice: phone);
    await tapOn(t, find.text('Lessons').last);
    await tapOn(t, find.widgetWithText(AppButton, 'New lesson'));
    await tapOn(t, find.text('Enter words by hand'));
    await tapOn(t, find.text('Add a word'));
    await t.enterText(term, 'aba');
    await t.pumpAndSettle();
    await tapOn(t, find.text('Done'));
    await tapOn(t, play('aba'));
    expect(phone.words, ['aba']);
    expect(term, findsNothing);
    await phone.finished('spoken');
  });

  group('the word stops', () {
    for (final (how, leave) in <(String, Future<void> Function(WidgetTester))>[
      ('when the screen is closed', (t) => t.binding.handlePopRoute()),
      ('when a panel covers it', (t) => t.tap(find.text('aba'))),
      ('on another tab', (t) => t.tap(find.text('Today').last)),
    ]) {
      testWidgets(how, (t) async {
        final phone = FakePhoneVoice();
        await openLesson(t, phone);
        await tapOn(t, play('aba'));
        await phone.started();
        expect(phone.count('stop'), 0);
        await leave(t);
        await t.pumpAndSettle();
        expect(phone.count('stop'), 1);
      });
    }

    testWidgets('with its panel, but not if another screen said it', (t) async {
      final phone = FakePhoneVoice();
      await openLesson(t, phone);
      final speech = AppScope.of(t.element(find.byType(LessonScreen))).speech;
      for (final (owner, stops) in [(null, 1), ('another screen', 1)]) {
        await tapOn(t, find.text('aba'));
        if (owner == null) {
          await t.tap(play('aba').last);
        } else {
          speech.speak('ebe', owner: owner).ignore();
        }
        await t.pump();
        await phone.started();
        await tapOn(t, find.text('Cancel'));
        expect(phone.count('stop'), stops);
      }
      await phone.finished('spoken');
    });
  });

  testWidgets('nothing to press without a voice', (t) async {
    final phone = FakePhoneVoice(voices: []);
    await openLesson(t, phone);
    expect(find.byType(SpeakButton), findsNothing);
    await tapOn(t, find.text('aba'));
    expect(find.byType(SpeakButton), findsNothing);
  });

  testWidgets('nothing to press until the voice is known', (t) async {
    final gate = Completer<void>();
    await openLesson(t, FakePhoneVoice()..answer = gate.future);
    await scrollTo(t, find.text('aba'));
    expect(find.text('aba'), findsOneWidget);
    expect(find.byType(SpeakButton), findsNothing);
    gate.complete();
    await t.pumpAndSettle();
    expect(find.byType(SpeakButton), findsOneWidget);
  });

  testWidgets('the speech engine is turned off and on again', (t) async {
    final phone = FakePhoneVoice();
    await openLesson(t, phone);
    await scrollTo(t, find.text('aba'));
    expect(find.byType(SpeakButton), findsOneWidget);
    phone.answer = Future.error(PlatformException(code: 'no_engine'))..ignore();
    await comeBack(t);
    // The tip about audio is above the word now.
    await scrollTo(t, find.text('aba'));
    expect(find.text('aba').hitTestable(), findsOneWidget);
    expect(find.byType(SpeakButton), findsNothing);
    phone.answer = null;
    await comeBack(t);
    await scrollTo(t, find.text('aba'));
    expect(find.byType(SpeakButton), findsOneWidget);
  });

  group('the tip about audio', () {
    final tip = find.text('How to turn it on');
    Finder hide() => find.bySemanticsLabel('Hide this tip');
    late Store store;
    late FakePhoneVoice phone;

    /// Starts the app with the same data and opens the lesson called [title].
    Future<void> open(WidgetTester t, [String title = 'Lesson 1']) async {
      await t.pumpWidget(const SizedBox());
      await pumpApp(t, store: store, voice: phone);
      await tapOn(t, find.text('Lessons').last);
      await tapOn(t, find.text(title));
    }

    setUp(() {
      store = storeWith([aba])..createLesson('Lesson 2', [aba]);
      phone = FakePhoneVoice(voices: []);
    });

    testWidgets('is two buttons, and closing it is for good', (t) async {
      final semantics = t.ensureSemantics();
      await open(t);
      expect(t.getSemantics(tip).label, 'Audio is off\nHow to turn it on');
      for (final button in [tip, hide()]) {
        expect(
          t.getSemantics(button),
          isSemantics(isButton: true, hasTapAction: true),
        );
      }
      await tapOn(t, hide());
      expect(tip, findsNothing);
      expect(find.byType(NoVoiceScreen), findsNothing);
      for (final title in ['Lesson 1', 'Lesson 2']) {
        await open(t, title);
        expect(tip, findsNothing);
        await scrollTo(t, find.text('aba'));
        expect(find.text('aba'), findsOneWidget);
        expect(tip, findsNothing);
      }
      semantics.dispose();
    });

    testWidgets('opens the instructions once', (t) async {
      await open(t);
      await tapOn(t, tip);
      expect(find.byType(NoVoiceScreen), findsOneWidget);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(find.byType(NoVoiceScreen), findsNothing);
      expect(tip, findsNothing);
      await open(t, 'Lesson 2');
      expect(tip, findsNothing);
      await tapOn(t, find.text('Settings').last);
      await scrollTo(t, find.text('How to turn on audio'));
      expect(find.text('How to turn on audio'), findsOneWidget);
    });

    testWidgets('waits for the answer of the phone, leaves with a voice', (
      t,
    ) async {
      final gate = Completer<void>();
      phone.answer = gate.future;
      await open(t);
      expect(tip, findsNothing);
      gate.complete();
      await t.pumpAndSettle();
      expect(tip, findsOneWidget);

      phone.voices = [FakePhoneVoice.xaxa];
      await comeBack(t);
      expect(tip, findsNothing);
      expect(store.setting(Setting.noVoiceTipSeen), isNull);
    });

    testWidgets('is not in a lesson without words', (t) async {
      store.createLesson('Empty', []);
      await open(t, 'Empty');
      expect(tip, findsNothing);
    });

    for (final (locale, text, action) in [
      ('en', 'Audio is off', 'How to turn it on'),
      ('ru', 'Озвучка выключена', 'Как включить'),
    ]) {
      for (final scale in [1.0, 3.0]) {
        testWidgets('fits, $locale, text x$scale', (t) async {
          t.platformDispatcher.localesTestValue = [Locale(locale)];
          await pumpApp(
            t,
            store: store,
            voice: phone,
            home: LessonScreen(store.lessons().first.id),
            textScale: scale,
          );
          for (final line in [text, action]) {
            await scrollTo(t, find.text(line));
            expect(find.text(line).hitTestable(), findsOneWidget);
          }
          expect(
            find.byWidgetPredicate((w) => w is AppIcon && w.name == 'mute'),
            scale == 1 ? findsOneWidget : findsNothing,
          );
        });

        testWidgets('is below why there is nothing to review, $locale, '
            'text x$scale', (t) async {
          final l10n = lookupAppLocalizations(Locale(locale));
          t.platformDispatcher.localesTestValue = [Locale(locale)];
          final done = storeWith([
            ItemInput(longWord, translations: {'yy': longPhrase}),
            ItemInput(longPhrase, translations: {'yy': longWord}),
          ]);
          for (final card in done.today(canSpeak: false).cards) {
            done.answer(card, correct: true, canSpeak: false);
          }
          for (final (lesson, reason) in [
            (done, '${l10n.allDone}. ${l10n.tomorrow(4)}'),
            (store, l10n.oneMoreWordText),
          ]) {
            await t.pumpWidget(const SizedBox());
            await pumpApp(
              t,
              store: lesson,
              voice: phone,
              home: LessonScreen(lesson.lessons().first.id),
              height: 2600,
              textScale: scale,
            );
            final buttons = t.getRect(find.text(l10n.exercises));
            final why = t.getRect(find.text(reason));
            final tipLine = t.getRect(find.text(text));
            expect(why.top, greaterThan(buttons.bottom));
            expect(tipLine.top, greaterThan(why.bottom));
            for (final line in [reason, text, action]) {
              final rect = t.getRect(find.text(line));
              expect(rect.left, greaterThanOrEqualTo(16));
              expect(rect.right, lessThanOrEqualTo(304));
            }
          }
        });
      }
    }
  });

  group('how to turn on audio', () {
    const title = 'How to turn on audio';
    Future<Speech> open(
      WidgetTester t,
      FakePhoneVoice phone, {
      double textScale = 1,
    }) async {
      await pumpApp(t, voice: phone, textScale: textScale);
      await tapOn(t, find.text('Settings').last);
      await tapOn(t, find.text(title));
      return AppScope.of(t.element(find.byType(NoVoiceScreen))).speech;
    }

    testWidgets(
      'one name of the language, in the interface language',
      (t) async {
        t.platformDispatcher.localesTestValue = [const Locale('ru')];
        await pumpApp(
          t,
          voice: FakePhoneVoice(voices: []),
          home: const NoVoiceScreen(),
          height: 2000,
        );
        expect(
          find.textContaining('Изучаемый язык\u00a0— ксакский.'),
          findsOne,
        );
        expect(find.textContaining('затем ксакский'), findsOne);
        expect(find.textContaining('Xaxa'), findsNothing);
      },
      variant: const TargetPlatformVariant({
        TargetPlatform.android,
        TargetPlatform.iOS,
      }),
    );

    testWidgets('is offered only when there is surely no voice', (t) async {
      await pumpApp(t);
      await tapOn(t, find.text('Settings').last);
      expect(find.text(title), findsNothing);
    });

    testWidgets(
      'steps for this phone, and good news after coming back',
      (t) async {
        final phone = FakePhoneVoice(voices: []);
        await open(t, phone);
        final isIphone = defaultTargetPlatform == TargetPlatform.iOS;
        expect(
          find.textContaining('Speech Recognition and Synthesis'),
          isIphone ? findsNothing : findsOne,
        );
        expect(
          find.textContaining('Read & Speak'),
          isIphone ? findsOne : findsNothing,
        );
        expect(find.textContaining('then Xaxish'), findsOne);
        expect(find.textContaining('has no Xaxish voice'), findsOne);
        expect(find.textContaining('Xaxa'), findsNothing);
        final button = find.text(
          'Open text-to-speech settings',
          skipOffstage: false,
        );
        if (isIphone) {
          expect(button, findsNothing);
        } else {
          await tapOn(t, find.text('Open text-to-speech settings'));
          expect(phone.count('openSettings'), 1);
        }

        phone.voices = [FakePhoneVoice.xaxa];
        await comeBack(t);
        expect(find.text('Audio is on'), findsOne);
        expect(find.textContaining('then Xaxish'), findsNothing);
      },
      variant: const TargetPlatformVariant({
        TargetPlatform.android,
        TargetPlatform.iOS,
      }),
    );
  });

  for (final scale in [1.0, 3.0]) {
    for (final word in [longPhrase, longWord]) {
      testWidgets('no overflow: ${word.length} characters, text x$scale', (
        t,
      ) async {
        final phone = FakePhoneVoice();
        await openLesson(
          t,
          phone,
          words: [
            ItemInput(word, translations: {'yy': word}),
          ],
          textScale: scale,
        );
        await tapOn(t, play(word));
        expect(phone.words, [word]);
        await phone.finished('spoken');
        await tapOn(t, find.byType(AppCard));
        await t.ensureVisible(play(word).last);
        await t.pumpAndSettle();
        expect(play(word).hitTestable(), findsOneWidget);
      });
    }

    for (final locale in ['en', 'ru']) {
      testWidgets('the instructions fit, $locale, text x$scale', (t) async {
        t.platformDispatcher.localesTestValue = [Locale(locale)];
        for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
          debugDefaultTargetPlatformOverride = platform;
          final store = newStore()
            ..setUpLanguages(learning: 'phrase', hints: ['yy']);
          await t.pumpWidget(const SizedBox());
          await pumpApp(
            t,
            store: store,
            home: const NoVoiceScreen(),
            textScale: scale,
          );
          await t.drag(find.byType(NoVoiceScreen), const Offset(0, -5000));
          await t.pumpAndSettle();
        }
        debugDefaultTargetPlatformOverride = null;
      });
    }
  }
}
