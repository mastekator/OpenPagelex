import 'dart:async';
import 'dart:io';

import 'package:flutter/semantics.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:openpagelex/data/models.dart';
import 'package:openpagelex/data/store.dart';
import 'package:openpagelex/screens/lesson.dart';
import 'package:openpagelex/speech/speech.dart';
import 'package:openpagelex/widgets/app_field.dart';
import 'package:openpagelex/widgets/speak_button.dart';
import 'package:openpagelex/widgets/wait_ring.dart';

import '../helpers.dart';
import '../speech/cut_recording_test.dart' show record, wavOf;

// All words are made up, all recordings are built here.
void main() {
  final better = wavOf(record([10, 50, 10], rate: 1000), rate: 1000);

  late Store store;
  late Directory folder;
  late FakePhoneVoice phone;
  late Speech speech;
  late MockClientHandler respond;
  var sent = 0;

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({'voice': 'google key-1'});
    folder = newFolder();
    phone = FakePhoneVoice();
    respond = (_) async => voiceAnswer(better);
  });

  /// The ring of waiting never rests.
  Future<void> settle(WidgetTester t) async {
    for (var i = 0; i < 12; i++) {
      await t.pump(const Duration(milliseconds: 50));
    }
  }

  /// Opens a lesson of [words]; the first [recorded] of them have a recording.
  Future<void> open(
    WidgetTester t, {
    List<String> words = const ['aba', 'ebe'],
    List<String> hints = const ['yy'],
    int recorded = 1,
    double width = 393,
    double height = 1000,
    double textScale = 1,
    Brightness brightness = Brightness.light,
  }) async {
    store = readyStore(hints: hints);
    final lesson = store.createLesson('Lesson 1', [
      for (final word in words)
        ItemInput(word, translations: const {'yy': 't'}),
    ]);
    speech = testSpeech(
      store,
      folder: folder,
      respond: (request) {
        sent++;
        return respond(request);
      },
    );
    await speech.setCloudOn(true);
    final good = respond;
    respond = (_) async => voiceAnswer();
    for (final item in store.items(lesson).take(recorded)) {
      unawaited(speech.speak(item.term, itemId: item.id));
      await t.pump();
      speech.stop();
    }
    respond = good;
    sent = 0;
    phone.calls.clear();
    reduceMotion(t, true);
    await pumpApp(
      t,
      store: store,
      speech: speech,
      voice: phone,
      width: width,
      height: height,
      textScale: textScale,
      brightness: brightness,
      home: LessonScreen(lesson),
    );
  }

  Finder text(String part) => find.textContaining(part, findRichText: true);
  final again = find.text('Record again');

  Future<void> tap(WidgetTester t, Finder finder) async {
    await t.ensureVisible(finder);
    await settle(t);
    await t.tap(finder.hitTestable());
    await settle(t);
  }

  /// The next answer waits to be completed by the test.
  Completer<http.Response> hold() {
    final answer = Completer<http.Response>();
    respond = (_) => answer.future;
    return answer;
  }

  /// What the screen reader is told by itself.
  List<String> news(WidgetTester t) => [
    for (final node in t.semantics.simulatedAccessibilityTraversal())
      if (node.getSemanticsData()
          case SemanticsData(:final label, :final flagsCollection)
          when flagsCollection.isLiveRegion)
        label,
  ];

  testWidgets('only for a saved word with a recording, as it is written now', (
    t,
  ) async {
    await open(t);
    await tap(t, find.text('ebe'));
    expect(again, findsNothing);
    // The first recording comes while the panel is open.
    unawaited(
      speech.speak('ebe', itemId: store.items(store.lessons().single.id)[1].id),
    );
    await settle(t);
    expect(again, findsOneWidget);
    speech.stop();
    await tap(t, find.text('Cancel'));

    await tap(t, find.text('aba'));
    expect(again, findsOneWidget);
    final term = find.byType(EditableText).first;
    await t.enterText(term, 'abaca');
    await settle(t);
    expect(again, findsNothing);
    await t.enterText(term, 'aba');
    await settle(t);
    expect(again, findsOneWidget);

    await speech.setCloudOn(false);
    await settle(t);
    expect(again, findsNothing);
  });

  for (final textScale in [1.0, 3.0]) {
    testWidgets('the return key goes past the buttons, x$textScale', (t) async {
      await open(t, hints: ['yy', 'zz-Aaaa', 'phrase']);
      await tap(t, find.text('aba'));
      expect(find.byType(SpeakButton).hitTestable(), findsOneWidget);
      expect(again, findsOneWidget);
      t.platformDispatcher.textScaleFactorTestValue = textScale;
      t.view
        ..physicalSize = const Size(320, 640)
        ..viewInsets = const FakeViewPadding(bottom: 300);
      await settle(t);

      bool focused(String label) => t
          .state<EditableTextState>(
            find.descendant(
              of: find.byWidgetPredicate(
                (w) => w is AppField && w.label.contains(label),
              ),
              matching: find.byType(EditableText),
            ),
          )
          .widget
          .focusNode
          .hasPrimaryFocus;
      await t.showKeyboard(find.byType(EditableText).first);
      await settle(t);
      for (final label in [
        'Xaxa',
        for (final code in ['yy', 'zz-Aaaa', 'phrase'])
          testLanguages[code].label,
      ]) {
        expect(focused(label), isTrue, reason: label);
        await t.testTextInput.receiveAction(TextInputAction.next);
        await settle(t);
        expect(t.testTextInput.isVisible, isTrue, reason: label);
      }
      expect(focused('Note'), isTrue);
    });
  }

  testWidgets('waits, then plays the new recording at once', (t) async {
    final semantics = t.ensureSemantics();
    await open(t);
    final answer = hold();
    await tap(t, find.text('aba'));
    expect(
      t.getSemantics(again),
      isSemantics(
        label:
            'Record again\nIf Google read it wrong. '
            'The new recording replaces the old one right away.',
        isButton: true,
        hasTapAction: true,
      ),
    );
    await tap(t, again);
    expect(again, findsNothing);
    expect(find.byType(WaitRing), findsOneWidget);
    expect(news(t), ['Recording again\nThe old recording plays until then']);
    expect(phone.played, isEmpty);

    answer.complete(voiceAnswer(better));
    await settle(t);
    expect(news(t), ['The new recording is ready']);
    expect(phone.played.single.readAsBytesSync(), better);
    expect(again, findsOneWidget);
    expect(sent, 1);
    speech.stop();
    semantics.dispose();
  });

  testWidgets('a closed panel does not stop it, the next one joins', (t) async {
    await open(t);
    final answer = hold();
    await tap(t, find.text('aba'));
    await tap(t, again);
    await tap(t, find.text('Cancel'));
    expect(text('Recording again'), findsNothing);
    await tap(t, find.text('aba'));
    expect(text('Recording again'), findsOneWidget);
    answer.complete(voiceAnswer(better));
    await settle(t);
    expect(text('The new recording is ready'), findsOneWidget);
    expect((phone.played.length, sent), (1, 1));
    speech.stop();
  });

  testWidgets('nothing sounds by itself after the panel is closed', (t) async {
    await open(t);
    final answer = hold();
    await tap(t, find.text('aba'));
    await tap(t, again);
    await tap(t, find.text('Cancel'));
    answer.complete(voiceAnswer(better));
    await settle(t);
    expect(phone.played, isEmpty);
    final file = folder.listSync().whereType<File>().singleWhere(
      (file) => file.path.endsWith('.wav'),
    );
    expect(file.readAsBytesSync(), better);
  });

  testWidgets('nor under a question, nor in the background', (t) async {
    await open(t);
    var answer = hold();
    await tap(t, find.text('aba'));
    await tap(t, again);
    await tap(t, find.text('Delete word'));
    answer.complete(voiceAnswer(better));
    await settle(t);
    expect(phone.played, isEmpty);
    await tap(t, find.text('Cancel').last);
    expect(text('The new recording is ready'), findsOneWidget);

    answer = hold();
    await tap(t, again);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    answer.complete(voiceAnswer(better));
    await settle(t);
    expect(phone.played, isEmpty);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await settle(t);
  });

  testWidgets('nor after the word is written differently', (t) async {
    await open(t);
    final answer = hold();
    await tap(t, find.text('aba'));
    await tap(t, again);
    await t.enterText(find.byType(EditableText).first, 'abaca');
    await settle(t);
    answer.complete(voiceAnswer(better));
    await settle(t);
    expect(phone.played, isEmpty);
    expect(text('The new recording is ready'), findsNothing);
  });

  for (final (name, handler, title) in <(String, MockClientHandler, String)>[
    (
      'no network',
      (_) => throw http.ClientException('no network'),
      'No internet.',
    ),
    ('429', (_) async => http.Response('', 429), 'Google limit reached.'),
    (
      'a wrong key',
      (_) async => http.Response('', 403),
      'Google rejected the key.',
    ),
    (
      'the model does not fit',
      (_) async => http.Response('', 404),
      'This voice model doesn’t work.',
    ),
    ('504', (_) async => http.Response('', 504), 'Google does not answer.'),
    ('no space', (_) async => voiceAnswer(), 'No space left on the phone.'),
  ]) {
    testWidgets('$name: the reason, and it can be repeated', (t) async {
      final semantics = t.ensureSemantics();
      respond = handler;
      await open(t);
      await tap(t, find.text('aba'));
      if (name == 'no space') {
        respond = (_) async => voiceAnswer(better);
        fillDisk();
      }
      await tap(t, again);
      expect(news(t), ['$title The old recording is still here.']);
      expect(phone.played, isEmpty);
      IOOverrides.global = null;
      respond = (_) async => voiceAnswer(better);
      // The same key works again.
      if (name == 'a wrong key') await speech.checkCloudKey('key-1');
      if (name == 'the model does not fit') {
        store.setSetting(Setting.voiceModel, 'made-up-tts');
      }
      await tap(t, again);
      expect(news(t), ['The new recording is ready']);
      speech.stop();
      semantics.dispose();
    });
  }

  for (final locale in ['en', 'ru']) {
    for (final scale in [1.0, 1.5, 3.1]) {
      for (final word in [longWord, longPhrase]) {
        testWidgets('fits: $locale, x$scale, ${word.length} letters', (
          t,
        ) async {
          t.platformDispatcher.localesTestValue = [Locale(locale)];
          String say(String en, String ru) => locale == 'en' ? en : ru;
          await open(
            t,
            words: [word],
            width: 320,
            height: 640,
            textScale: scale,
            brightness: locale == 'en' ? Brightness.light : Brightness.dark,
          );
          await tapOn(t, text(word));
          final button = find.text(say('Record again', 'Записать заново'));

          Future<void> expectSeen(String en, String ru) async {
            final found = text(say(en, ru));
            await t.ensureVisible(found);
            await settle(t);
            expect(found.hitTestable(), findsOneWidget);
          }

          respond = (_) async => http.Response('', 429);
          await tap(t, button);
          await expectSeen(
            'The old recording is still here',
            'Прежняя запись осталась',
          );
          final answer = hold();
          await tap(t, button);
          await expectSeen('Recording again', 'Записываем заново');
          answer.complete(voiceAnswer(better));
          await settle(t);
          await expectSeen('The new recording is ready', 'Новая запись готова');
          speech.stop();
        });
      }
    }
  }
}
