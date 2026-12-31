import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart';
import 'package:http/testing.dart';
import 'package:openpagelex/ai/ai_keys.dart';
import 'package:openpagelex/data/models.dart';
import 'package:openpagelex/data/store.dart';
import 'package:openpagelex/screens/model.dart';
import 'package:openpagelex/screens/no_voice.dart';
import 'package:openpagelex/speech/speech.dart';
import 'package:openpagelex/widgets/app_button.dart';
import 'package:openpagelex/widgets/app_field.dart';
import 'package:openpagelex/widgets/app_page.dart';
import 'package:openpagelex/widgets/note.dart';
import 'package:openpagelex/widgets/row_group.dart';

import '../helpers.dart';

// All keys are made up.
const _key = 'made-up-key-4f7Q', _other = 'another-key-9kTe';
const _mask = '•••• 4f7Q', _otherMask = '•••• 9kTe';

/// A phone that can read keys but not write or delete them.
class _BrokenKeys extends AiKeys {
  const _BrokenKeys();

  @override
  Future<void> write(KeySlot slot, String key) => delete(slot);

  @override
  Future<void> delete(KeySlot slot) async => throw PlatformException(code: '');
}

/// Keys that are read only after [reading], if it is there.
class _SlowKeys extends AiKeys {
  Completer<void>? reading;

  @override
  Future<String?> read(KeySlot slot) async {
    await reading?.future;
    return super.read(slot);
  }
}

void main() {
  final input = find.byType(CupertinoTextField).hitTestable();
  Finder row(String title) => find.widgetWithText(AppRow, title);
  Finder button(String label) => find.widgetWithText(AppButton, label);
  final gemini = row('Google Gemini'), system = row('System');
  final consent = find.byWidgetPredicate(
    (w) => w is AppPage && w.title == 'Google Gemini voice',
  );

  late Store store;
  late Directory folder;
  late List<Request> sent;
  late MockClientHandler respond;
  late DateTime now;
  late FakePhoneVoice phone;
  late Speech speech;

  setUp(() {
    folder = newFolder();
    sent = [];
    respond = (_) async => Response('{}', 200);
    now = DateTime(2030, 1, 1, 14, 20);
  });

  Future<String?> saved(KeySlot slot) => const AiKeys().read(slot);
  bool isMarked() => File('${folder.path}/on').existsSync();

  /// The saved decision about several words at once.
  String? batches() {
    final file = File('${folder.path}/batches');
    return file.existsSync() ? file.readAsStringSync() : null;
  }

  bool isChosen(WidgetTester t, Finder row) => t.widget<AppRow>(row).selected!;
  String shown(WidgetTester t) =>
      t.widget<CupertinoTextField>(input).controller!.text;
  AppField field(WidgetTester t) =>
      t.widget<AppField>(find.byType(AppField).hitTestable());

  /// Opens [home] or the voice in the settings. With [on] Gemini has been turned on before.
  Future<void> open(
    WidgetTester t, {
    Map<String, String> stored = const {},
    bool on = false,
    bool voice = true,
    AiKeys keys = const AiKeys(),
    String word = 'aba',
    Widget? home,
    double textScale = 1,
    Brightness brightness = Brightness.light,
  }) async {
    FlutterSecureStorage.setMockInitialValues({
      if (on) 'voice': 'google $_key',
      ...stored,
    });
    if (on) File('${folder.path}/on').createSync();
    phone = FakePhoneVoice(voices: [if (voice) FakePhoneVoice.xaxa]);
    store = readyStore(now: () => now)..createLesson('L', [ItemInput(word)]);
    speech = testSpeech(
      store,
      folder: folder,
      now: () => now,
      respond: (request) {
        sent.add(request);
        return respond(request);
      },
    );
    await pumpApp(
      t,
      home: home,
      store: store,
      voice: phone,
      speech: speech,
      keys: keys,
      now: () => now,
      textScale: textScale,
      brightness: brightness,
    );
    if (home != null) return;
    await tapOn(
      t,
      find
          .byWidgetPredicate(
            (w) => w is Text && ['Settings', 'Настройки'].contains(w.data),
          )
          .last,
    );
    await tapOn(
      t,
      find.byWidgetPredicate(
        (w) => w is AppRow && ['Voice', 'Голос'].contains(w.title),
      ),
    );
  }

  /// Room for all rows: those below the screen are not built.
  Future<void> makeTall(WidgetTester t) async {
    t.view.physicalSize = const Size(320, 2000);
    await t.pumpAndSettle();
  }

  Future<void> enter(WidgetTester t, String key) async {
    await scrollTo(t, input);
    await t.enterText(input, key);
    await t.pumpAndSettle();
  }

  /// Up to the consent.
  Future<void> firstStep(WidgetTester t, [String key = _key]) async {
    await tapOn(t, gemini);
    await enter(t, key);
    await tapOn(t, button('Check and continue'));
  }

  /// Asks for the only word of the only lesson.
  Future<void> hear(WidgetTester t) async {
    final word = store.terms().entries.single;
    unawaited(speech.speak(word.value, itemId: word.key));
    await t.pump();
    if (phone.calls.last.method == 'speak' ||
        phone.calls.last.method == 'play') {
      await phone.finished('spoken');
    }
    await t.pumpAndSettle();
  }

  testWidgets('Russian phrases name the language in Russian', (t) async {
    t.platformDispatcher.localesTestValue = [const Locale('ru')];
    await open(t, voice: false);
    expect(
      find.text('На телефоне нет голоса. Язык\u00a0— ксакский'),
      findsOneWidget,
    );
    await tapOn(t, gemini);
    await enter(t, _key);
    await tapOn(t, button('Проверить и продолжить'));
    await scrollTo(t, find.text('Язык: ксакский'));
    expect(find.text('Язык: ксакский'), findsOneWidget);
  });

  group('turning on', () {
    testWidgets('takes a key and a consent', (t) async {
      await open(t, stored: {'google': _other});
      expect((isChosen(t, system), isChosen(t, gemini)), (true, false));
      expect(input, findsNothing, reason: 'there is no key yet');
      final lessons = find.textContaining(
        'only when you press “Download audio”',
      );
      expect(lessons, findsNothing);

      await tapOn(t, gemini);
      expect(shown(t), '', reason: 'the key for photos is not offered');
      expect(find.textContaining('per project, not per key'), findsOneWidget);
      expect(t.widget<AppButton>(button('Check and continue')).onTap, isNull);
      await enter(t, _key);
      await tapOn(t, button('Check and continue'));
      expect(consent, findsOneWidget);
      expect(
        find.text(
          'The words you listen to will go to Google without asking each time, '
          'usually one at a time.',
        ),
        findsOneWidget,
      );
      expect(
        find.text(
          'When you tap a word in a text, other words of the lesson without a '
          'recording go with it, up to 15 in all. That is one request, so the '
          'limit lasts longer.',
        ),
        findsOneWidget,
      );
      for (final line in [
        'only when you press “Download audio”',
        'The word or phrase you listen to: ${testLanguages['xx'].isolate('aba')}',
        'When you tap in a text: up to 15 words of the lesson at a time',
        'The text where you tapped the word',
      ]) {
        final shown = find.textContaining(line, findRichText: true);
        await scrollTo(t, shown);
        expect(shown, findsOneWidget);
      }
      expect((await saved(KeySlot.voice), isMarked()), (null, false));

      await tapOn(t, button('Turn on'));
      expect((isChosen(t, system), isChosen(t, gemini)), (false, true));
      expect((speech.sendsBatches, batches()), (true, 'yes'));
      await scrollTo(t, lessons);
      expect(lessons, findsOneWidget);
      await scrollTo(t, input);
      expect(shown(t), _mask);
      expect(await saved(KeySlot.voice), 'google $_key');
      expect(await saved(KeySlot.google), _other);
      expect(isMarked(), isTrue);
      expect(sent.map((r) => r.method), ['GET'], reason: 'no word was asked');

      await tapOn(t, find.text('Back').hitTestable());
      expect(t.widget<AppRow>(row('Voice')).value, 'Google Gemini');
    });

    testWidgets('leaving saves nothing', (t) async {
      await open(t);
      Future<void> isOff() async {
        expect(isChosen(t, system), isTrue);
        expect((await saved(KeySlot.voice), isMarked()), (null, false));
        expect(speech.hasCloudVoice, isFalse);
      }

      await firstStep(t);
      await tapOn(t, button('Cancel'));
      await isOff();

      await firstStep(t);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(shown(t), _mask, reason: 'back is the first step');
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      await isOff();
      await tapOn(t, gemini);
      expect(shown(t), '');
    });

    for (final (name, handler, error) in <(String, MockClientHandler, String?)>[
      (
        'rejected',
        (_) async => Response('', 403),
        'Google rejected this key. Paste it again.',
      ),
      (
        'no internet',
        (_) => throw const SocketException('Failed host lookup'),
        'No internet, the key is not checked. Try again later.',
      ),
      (
        'no answer',
        (_) async => Response('', 500),
        'Google did not answer, the key is not checked. Try again later.',
      ),
      ('the limit', (_) async => Response('', 429), null),
    ]) {
      testWidgets('the key: $name', (t) async {
        respond = handler;
        await open(t);
        await firstStep(t);
        expect(consent, error == null ? findsOneWidget : findsNothing);
        if (error != null) expect(field(t).error, error);
        expect((await saved(KeySlot.voice), isMarked()), (null, false));
        if (error == null) {
          await tapOn(t, button('Turn on'));
          expect(isChosen(t, gemini), isTrue);
        }
      });
    }

    testWidgets('an answer after leaving opens nothing', (t) async {
      final answer = Completer<Response>();
      respond = (_) => answer.future;
      await open(t);
      await tapOn(t, gemini);
      await enter(t, _key);
      await t.tap(button('Check and continue'));
      await t.pump();
      await t.binding.handlePopRoute();
      await t.pump(const Duration(milliseconds: 50));
      answer.complete(Response('{}', 200));
      await t.pumpAndSettle();
      expect(consent, findsNothing);
      expect(system.hitTestable(), findsOneWidget);
    });

    testWidgets('at once if there is a key with a consent', (t) async {
      // As after a reinstall on iPhone: nothing was sent before the tap.
      await open(t, stored: {'voice': 'google $_key'});
      expect(isChosen(t, system), isTrue);
      // The key outlives the app, the recordings do not.
      expect(find.textContaining('recordings Gemini has made'), findsNothing);
      await hear(t);
      expect(sent, isEmpty);
      await tapOn(t, gemini);
      expect((isChosen(t, gemini), isMarked()), (true, true));
      // This screen has not said that several words may go at once: the app will ask.
      expect((speech.sendsBatches, batches()), (null, null));
      await tapOn(t, system);
      expect((isChosen(t, system), isMarked()), (true, false));
      await hear(t);
      expect(sent, isEmpty);
    });

    testWidgets('the phone cannot save the key', (t) async {
      await open(t, keys: const _BrokenKeys());
      await firstStep(t);
      await tapOn(t, button('Turn on'));
      await scrollTo(t, find.textContaining('could not save the key'));
      expect(find.textContaining('could not save the key'), findsOneWidget);
      await scrollTo(t, button('Turn on'));
      expect(button('Turn on').hitTestable(), findsOneWidget);
      expect((speech.hasCloudVoice, isMarked()), (false, false));
    });

    testWidgets('the phone cannot save the choice', (t) async {
      await open(t);
      await firstStep(t);
      IOOverrides.global = _NoMark();
      addTearDown(() => IOOverrides.global = null);
      await tapOn(t, button('Turn on'));
      expect(find.text('Not enough space on the phone'), findsOneWidget);
      await tapOn(t, find.text('OK'));
      expect(isChosen(t, system), isTrue);
      expect(batches(), 'yes', reason: 'agreed to on that screen');
      await scrollTo(t, input);
      expect(shown(t), _mask);
      IOOverrides.global = null;
      await tapOn(t, gemini);
      expect(isChosen(t, gemini), isTrue);
    });

    testWidgets('the phone cannot save the consent to several words', (
      t,
    ) async {
      await open(t);
      await firstStep(t);
      IOOverrides.global = _NoMark('batches');
      addTearDown(() => IOOverrides.global = null);
      await tapOn(t, button('Turn on'));
      expect(find.text('Not enough space on the phone'), findsOneWidget);
      IOOverrides.global = null;
      await tapOn(t, find.text('OK'));
      expect(consent, findsNothing);
      expect((isChosen(t, system), isMarked()), (true, false));
      expect((speech.sendsBatches, batches()), (null, null));
      // The key stays, so there is no second consent, and the app will ask.
      await tapOn(t, gemini);
      expect((isChosen(t, gemini), isMarked()), (true, true));
      expect((speech.sendsBatches, batches()), (null, null));
      expect(sent.map((r) => r.method), ['GET']);
    });
  });

  group('several words at once', () {
    final several = row('Several words at once');
    const one =
        'Words go to Google one at a time, when you listen to them. All '
        'words of a lesson without a recording go only when you press '
        '“Download audio” and confirm it.';
    const others =
        'All other words go one at a time, when you listen to them. All '
        'words of a lesson without a recording go only when you press '
        '“Download audio” and confirm it.';

    void expectShown(WidgetTester t, {required bool isOn}) {
      final AppRow(:toggled, :subtitle) = t.widget<AppRow>(several);
      expect(toggled, isOn);
      expect(
        subtitle,
        isOn
            ? 'When you tap a word in a text, up to 15 words of the lesson go'
            : 'When you tap a word in a text, only that word goes',
      );
      expect(find.text(isOn ? others : one), findsOneWidget);
      expect(find.text(isOn ? one : others), findsNothing);
    }

    for (final saved in ['yes', 'no', null]) {
      testWidgets('the switch shows and changes the answer: $saved', (t) async {
        if (saved != null) {
          File('${folder.path}/batches').writeAsStringSync(saved);
        }
        await open(t, on: true);
        await makeTall(t);
        expect(
          t.getTopLeft(several).dy - t.getBottomLeft(row('Read texts')).dy,
          inInclusiveRange(0, 1),
          reason: 'right under the texts',
        );
        var isOn = saved == 'yes';
        expectShown(t, isOn: isOn);
        for (var i = 0; i < 2; i++) {
          await tapOn(t, several);
          isOn = !isOn;
          expectShown(t, isOn: isOn);
          expect((speech.sendsBatches, batches()), (isOn, isOn ? 'yes' : 'no'));
        }
        expect(sent, isEmpty);
        await tapOn(t, system);
        expect(several, findsNothing);
      });
    }

    for (final (saved, after) in [(null, null), ('yes', false)]) {
      testWidgets('no space to change the answer: $saved', (t) async {
        if (saved != null) {
          File('${folder.path}/batches').writeAsStringSync(saved);
        }
        await open(t, on: true);
        await makeTall(t);
        IOOverrides.global = _NoMark('batches');
        addTearDown(() => IOOverrides.global = null);
        await tapOn(t, several);
        expect(find.text('Not enough space on the phone'), findsOneWidget);
        await tapOn(t, button('OK'));
        // "Yes" is not in force without the file, "no" is until a restart.
        expect(speech.sendsBatches, after);
        expectShown(t, isOn: false);
      });
    }

    testWidgets('deleting the key takes the answer, a new consent gives it', (
      t,
    ) async {
      await open(t, on: true);
      speech.setSendsBatches(false);
      await tapOn(t, button('Delete key'));
      await tapOn(t, button('Delete'));
      expect((speech.sendsBatches, batches()), (null, null));
      await firstStep(t);
      expect(batches(), isNull);
      await tapOn(t, button('Turn on'));
      expect((speech.sendsBatches, batches()), (true, 'yes'));
    });
  });

  group('the key', () {
    testWidgets('deleting turns the voice off and keeps the other key', (
      t,
    ) async {
      await open(t, on: true, stored: {'google': _other});
      final recording = File('${folder.path}/note.wav')..createSync();
      await speech.setReadsTexts(false);
      expect(isChosen(t, gemini), isTrue);
      await scrollTo(t, input);
      expect(shown(t), _mask);
      await tapOn(t, button('Delete key'));
      expect(find.text('Delete the voice key?'), findsOneWidget);
      await tapOn(t, button('Cancel'));
      await scrollTo(t, gemini);
      expect(isChosen(t, gemini), isTrue);
      await tapOn(t, button('Delete key'));
      await tapOn(t, button('Delete'));
      await scrollTo(t, system);
      expect((isChosen(t, system), isMarked()), (true, false));
      expect(input, findsNothing);
      expect(await saved(KeySlot.voice), isNull);
      expect(await saved(KeySlot.google), _other);
      expect(speech.readsTexts, isNull);
      expect(File('${folder.path}/texts').existsSync(), isFalse);
      expect(recording.existsSync(), isTrue);
      await hear(t);
      expect(sent, isEmpty);
      // The consent is gone too.
      await firstStep(t);
      expect(consent, findsOneWidget);
    });

    testWidgets('the phone cannot delete it: the voice is off anyway', (
      t,
    ) async {
      await open(t, on: true, keys: const _BrokenKeys());
      await tapOn(t, button('Delete key'));
      await tapOn(t, button('Delete'));
      expect(field(t).error, contains('could not delete the key'));
      await scrollTo(t, system);
      expect((isChosen(t, system), isMarked()), (true, false));
      await hear(t);
      expect(sent, isEmpty);
    });

    testWidgets('a rejected new one leaves the old one', (t) async {
      await open(t, on: true);
      respond = (_) async => Response('', 403);
      await enter(t, _other);
      await tapOn(t, button('Check and save'));
      expect(field(t).error, contains('Google rejected this key'));
      expect(await saved(KeySlot.voice), 'google $_key');
      await scrollTo(t, gemini);
      expect(isChosen(t, gemini), isTrue);
    });

    testWidgets('a new one keeps the consent to texts', (t) async {
      await open(t, on: true);
      await const AiKeys().agreeToTexts('google');
      await speech.setReadsTexts(true);
      await enter(t, _other);
      await tapOn(t, button('Check and save'));
      expect(await saved(KeySlot.voice), 'google+texts $_other');
      expect(speech.readsTexts, isTrue);
    });

    testWidgets('a new one takes the failure of the old one away', (t) async {
      await open(t, on: true);
      respond = (request) async =>
          Response('{}', request.method == 'GET' ? 200 : 429);
      await hear(t);
      expect(find.byType(Note), findsOneWidget);
      await enter(t, _other);
      await tapOn(t, button('Check and save'));
      expect(await saved(KeySlot.voice), 'google $_other');
      expect(shown(t), _otherMask);
      expect(find.textContaining('limit reached'), findsNothing);
      expect(find.text('The key works'), findsOneWidget);
    });

    testWidgets('one that stopped working and works again', (t) async {
      await open(t, on: true);
      respond = (_) async => Response('', 401);
      await hear(t);
      expect(find.textContaining('The key stopped working'), findsOneWidget);
      await scrollTo(t, input);
      expect(field(t).error, 'Google rejected this key. Paste it again.');
      respond = (_) async => Response('{}', 200);
      await tapOn(t, button('Check key'));
      await scrollTo(t, input);
      expect(field(t).error, isNull);
      expect(find.text('The key works'), findsOneWidget);
      expect(find.textContaining('The key stopped working'), findsNothing);

      respond = (_) async => Response('', 401);
      await hear(t);
      expect(find.text('The key works'), findsNothing);
      await scrollTo(t, input);
      expect(field(t).error, 'Google rejected this key. Paste it again.');
    });
  });

  for (final hasRecording in [true, false]) {
    testWidgets('turned off, a recording: $hasRecording', (t) async {
      await open(t, on: true);
      respond = (_) async => hasRecording ? voiceAnswer() : Response('', 500);
      await hear(t);
      final kept = find.textContaining('recordings Gemini has made are kept');
      expect(kept, findsNothing);
      await tapOn(t, system);
      expect(isChosen(t, system), isTrue);
      expect(kept, hasRecording ? findsOneWidget : findsNothing);
    });
  }

  group('the last failure', () {
    String note(WidgetTester t) {
      final note = t.widget<Note>(find.byType(Note));
      return '${note.lead} ${note.text}';
    }

    for (final (MockClientHandler handler, text, next) in [
      (
        (_) async => Response('', 429),
        'Google limit reached, 2:20 PM.',
        ' Next try after 2:35 PM. Another model may have its own limit.',
      ),
      (
        (_) async => Response('', 404),
        'This voice model doesn’t work, 2:20 PM.',
        ' Choose another model.',
      ),
      ((_) => throw ClientException(''), 'No internet, 2:20 PM.', ''),
      ((_) async => Response('', 500), 'Gemini did not answer, 2:20 PM.', ''),
      ((_) async => Response('', 401), 'The key stopped working, 2:20 PM.', ''),
    ]) {
      for (final voice in [true, false]) {
        testWidgets('$text ${voice ? 'A' : 'No'} voice on the phone', (
          t,
        ) async {
          respond = handler;
          await open(t, on: true, voice: voice);
          expect(find.byType(Note), findsNothing);
          await hear(t);
          expect(
            note(t).replaceAll('\u202F', ' '),
            '$text ${voice ? 'Words without a recording are read by the system voice.' : 'Words without a recording can’t be played for now.'}$next',
          );
          await tapOn(t, system);
          expect(find.byType(Note), findsNothing);
          await tapOn(t, gemini);
          expect(find.byType(Note), findsOneWidget);

          await makeTall(t);
          final gap =
              t.getTopLeft(row('Model')).dy -
              t.getBottomLeft(find.byType(Note)).dy;
          expect(gap, inInclusiveRange(0, 16), reason: 'right below the note');

          if (text.contains('model')) {
            store.setSetting(Setting.voiceModel, 'made-up-tts');
            await t.pumpAndSettle();
            expect(find.byType(Note), findsNothing);
          }
          now = now.add(const Duration(minutes: 16));
          if (text.contains('key')) return;
          respond = (_) async => voiceAnswer();
          await hear(t);
          expect(find.byType(Note), findsNothing);
        });
      }
    }

    testWidgets('one of yesterday has a date, 24 hours are 24', (t) async {
      t.platformDispatcher
        ..localesTestValue = [const Locale('ru')]
        ..alwaysUse24HourFormatTestValue = true;
      now = DateTime(2030, 1, 1, 23, 50);
      respond = (_) async => Response('', 429);
      await open(t, on: true);
      await hear(t);
      expect(note(t), startsWith('Лимит Google исчерпан, 23:50.'));
      expect(
        note(t),
        endsWith(
          'Следующая попытка после 2 января 2030, 00:05. '
          'У другой модели может быть свой лимит.',
        ),
      );
      now = DateTime(2030, 1, 2, 9);
      t.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await t.pumpAndSettle();
      expect(
        note(t),
        startsWith('Лимит Google исчерпан, 1 января 2030, 23:50.'),
      );
      expect(note(t), contains(' Следующая попытка после 00:05. '));
    });
  });

  group('the model', () {
    const first = 'gemini-3.8-flash-lite-tts', flash = 'gemini-3.8-flash-tts';

    Response list(List<String> names) => Response(
      jsonEncode({
        'models': [
          for (final name in names) {'name': 'models/$name'},
        ],
      }),
      200,
    );
    String? value(WidgetTester t) => t.widget<AppRow>(row('Model')).value;
    List<String> names(WidgetTester t) => [
      for (final row in t.widgetList<AppRow>(
        find.descendant(
          of: find.byType(ModelScreen),
          matching: find.byType(AppRow),
        ),
      ))
        row.title,
    ];

    testWidgets('is there only with Gemini', (t) async {
      await open(t, on: true);
      expect(value(t), first);
      await tapOn(t, system);
      expect(row('Model'), findsNothing);
      await tapOn(t, gemini);
      expect(row('Model'), findsOneWidget);
    });

    testWidgets('is chosen from the list for the key of the voice', (t) async {
      respond = (_) async =>
          list([first, 'gemini-3.8-flash', flash, 'other-2-tts-preview']);
      await open(t, on: true, stored: {'google': _other});
      await makeTall(t);
      await tapOn(t, row('Model'));
      expect(find.text('Voice model'), findsWidgets);
      expect(names(t), [first, flash, 'other-2-tts-preview']);
      final rows = t.widgetList<AppRow>(find.byType(AppRow));
      expect(rows.first.value, 'Default');
      expect(
        find.text(
          'A new model reads only what has no recording yet. '
          'Finished recordings stay.',
        ),
        findsOneWidget,
      );
      expect(
        find.textContaining('This list comes from Google.'),
        findsOneWidget,
      );
      expect(sent.single.headers, {'x-goog-api-key': _key});

      await tapOn(t, row(flash));
      expect(find.byType(ModelScreen), findsNothing);
      expect(value(t), flash);
      expect(store.setting(Setting.voiceModel), flash);
      // The one for photos and texts is another choice.
      expect(store.setting(Setting.model), isNull);

      respond = (_) async => voiceAnswer();
      await hear(t);
      expect(sent.last.body, contains('"model":"$flash"'));
    });

    testWidgets('chosen before it stopped being the default, stays', (t) async {
      respond = (_) async => Response('', 500);
      await open(t, on: true);
      store.setSetting(Setting.voiceModel, flash);
      await makeTall(t);
      await tapOn(t, row('Model'));
      expect(names(t), [first, flash]);
      expect((isChosen(t, row(first)), isChosen(t, row(flash))), (false, true));
      // Only the default one is above, in "Recommended".
      final all = t.getTopLeft(find.text('All models')).dy;
      expect(t.getTopLeft(row(first)).dy, lessThan(all));
      expect(t.getTopLeft(row(flash)).dy, greaterThan(all));
      expect(t.widget<AppRow>(row(first)).value, 'Default');
      expect(t.widget<AppRow>(row(flash)).value, isNull);
    });

    for (final (name, handler, text) in <(String, MockClientHandler, String)>[
      (
        'no internet',
        (_) => throw const SocketException('Failed host lookup'),
        'No internet. You can still choose a model above.',
      ),
      (
        'a rejected key',
        (_) async => Response('', 403),
        'Google rejected the key. Check it in settings. '
            'You can still choose a model above.',
      ),
      (
        'no list',
        (_) async => Response('', 500),
        'The list did not arrive. Try again in a minute. '
            'You can still choose a model above.',
      ),
      (
        'removed',
        (_) async => list([first]),
        'made-up-tts is no longer offered. '
            'Google has removed it from its list. Choose another one.',
      ),
    ]) {
      testWidgets('the list: $name, the choice stays', (t) async {
        respond = handler;
        await open(t, on: true);
        store.setSetting(Setting.voiceModel, 'made-up-tts');
        await makeTall(t);
        await tapOn(t, row('Model'));
        final note = t.widget<Note>(find.byType(Note));
        expect('${note.lead} ${note.text}', text);
        expect(names(t), [first, 'made-up-tts']);
        expect(isChosen(t, row('made-up-tts')), isTrue);
        // The list says nothing about the words.
        expect(speech.cloudFailure, isNull);
        await tapOn(t, row(first));
        expect(value(t), first);
      });
    }

    for (final locale in ['en', 'ru']) {
      for (final brightness in Brightness.values) {
        for (final scale in [1.0, 3.0]) {
          testWidgets('fits: $locale, ${brightness.name}, x$scale', (t) async {
            t.platformDispatcher.localesTestValue = [Locale(locale)];
            respond = (_) async => Response('', 404);
            await open(
              t,
              on: true,
              voice: false,
              textScale: scale,
              brightness: brightness,
            );
            store.setSetting(Setting.voiceModel, longWord);
            await hear(t);
            final model = row(locale == 'en' ? 'Model' : 'Модель');
            await scrollTo(t, find.byType(Note));
            await scrollTo(t, model);
            expect(t.widget<AppRow>(model).value, longWord);
            respond = (_) async => list([first, longWord, '$longWord-tts']);
            await tapOn(t, model);
            for (final name in [first, longWord, '$longWord-tts']) {
              await scrollTo(t, row(name));
              expect(row(name).hitTestable(), findsOneWidget);
            }
          });
        }
      }
    }
  });

  group('no voice on the phone', () {
    testWidgets('leads to the instructions, and they to Gemini', (t) async {
      await open(t, voice: false);
      expect(find.textContaining('No '), findsWidgets);
      await tapOn(t, button('How to install a voice'));
      expect(find.byType(NoVoiceScreen), findsOneWidget);
      expect(find.textContaining('Dictation are off'), findsOneWidget);
      await tapOn(t, button('Turn on Gemini'));
      await enter(t, _key);
      await tapOn(t, button('Check and continue'));
      await tapOn(t, button('Cancel'));
      await scrollTo(t, find.textContaining('Dictation are off'));
      expect(find.textContaining('Dictation are off'), findsOneWidget);

      await tapOn(t, button('Turn on Gemini'));
      await enter(t, _key);
      await tapOn(t, button('Check and continue'));
      await tapOn(t, button('Turn on'));
      expect(find.text('Audio is on'), findsOneWidget);
      expect(find.textContaining('Dictation are off'), findsNothing);
      expect(button('Turn on Gemini'), findsNothing);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(isChosen(t, gemini), isTrue);
      await scrollTo(t, input);
      expect(shown(t), _mask);
    });

    testWidgets(
      'Gemini is on: the steps stay, the promise does not',
      (t) async {
        await open(t, on: true, voice: false, home: const NoVoiceScreen());
        Finder line(String text) =>
            find.textContaining(text, skipOffstage: false);
        expect(find.text('Audio is on'), findsOneWidget);
        expect(line('are off'), findsNothing);
        await scrollTo(t, find.text('Install a voice on the phone'));
        expect(find.text('Install a voice on the phone'), findsOneWidget);
        await t.drag(find.byType(NoVoiceScreen), const Offset(0, -3000));
        await t.pumpAndSettle();
        expect(line('turn on by itself'), findsNothing);
        expect(
          line('names are slightly different'),
          defaultTargetPlatform == TargetPlatform.iOS
              ? findsNothing
              : findsOneWidget,
        );
      },
      variant: const TargetPlatformVariant({
        TargetPlatform.android,
        TargetPlatform.iOS,
      }),
    );

    for (final (voice, texts, words) in [
      (
        true,
        'The system voice reads both words and texts.',
        'Words will be read by',
      ),
      (
        false,
        'The phone has nothing to read words and texts with. '
            'Google Gemini can do it.',
        'This phone has no voice',
      ),
    ]) {
      testWidgets('who reads without Gemini: voice on the phone $voice', (
        t,
      ) async {
        await open(t, on: true, voice: voice);
        final footnote = find.text(texts);
        await makeTall(t);
        expect(footnote, findsNothing, reason: 'the switch tells it');
        await tapOn(t, button('Delete key'));
        expect(find.textContaining(words), findsOneWidget);
        expect(find.textContaining('for texts too'), findsNothing);
        await tapOn(t, button('Delete'));
        expect(footnote, findsOneWidget);
      });
    }

    testWidgets('a voice of the phone is enough', (t) async {
      await open(t, home: const NoVoiceScreen());
      expect(find.text('Audio is on'), findsOneWidget);
      expect(find.byType(AppButton), findsNothing);
    });
  });

  group('texts', () {
    final texts = row('Read texts'),
        title = find.byWidgetPredicate(
          (w) => w is AppPage && w.title == 'Voice for texts',
        );
    final failed = find.textContaining('It could not be turned on.');
    const say = 'the “Play the text” button';
    bool isOn(WidgetTester t) => t.widget<AppRow>(texts).toggled!;
    String subtitle(WidgetTester t) => t.widget<AppRow>(texts).subtitle!;
    String? decision() {
      final file = File('${folder.path}/texts');
      return file.existsSync() ? file.readAsStringSync() : null;
    }

    testWidgets('the switch is there only with Gemini, off at first', (
      t,
    ) async {
      await open(t);
      expect(texts, findsNothing);
      await firstStep(t);
      await tapOn(t, button('Turn on'));
      await makeTall(t);
      expect(isOn(t), isFalse);
      expect(subtitle(t), 'Texts are read by the system voice now');
      expect(
        t.getTopLeft(texts).dy - t.getBottomLeft(row('Model')).dy,
        inInclusiveRange(0, 1),
        reason: 'right under the model',
      );
      await tapOn(t, system);
      expect(texts, findsNothing);
    });

    testWidgets('are turned on after a consent, and nothing is sent', (
      t,
    ) async {
      final semantics = t.ensureSemantics();
      await open(t, on: true);
      await tapOn(t, texts);
      expect(title, findsOneWidget);
      expect(speech.readsTexts, isNull);
      expect(
        find.bySemanticsLabel(
          'When you press $say on a text, the whole text will go to '
          'Google, without asking each time.',
        ),
        findsOneWidget,
      );
      await tapOn(t, button('Turn on'));
      expect(title, findsNothing);
      await scrollTo(t, texts);
      expect((isOn(t), decision()), (true, 'yes'));
      expect(await saved(KeySlot.voice), 'google+texts $_key');
      expect(
        t.getSemantics(texts),
        isSemantics(
          label:
              'Read texts\nA text goes to Google only when you press '
              '$say on it',
          hasToggledState: true,
          isToggled: true,
          hasTapAction: true,
        ),
      );
      expect(sent, isEmpty);

      // Off and on again: the consent is still there.
      await tapOn(t, texts);
      expect((isOn(t), decision()), (false, 'no'));
      await tapOn(t, texts);
      expect(title, findsNothing);
      expect((isOn(t), decision()), (true, 'yes'));
      expect(sent, isEmpty);

      // Words are read as before.
      respond = (_) async => voiceAnswer();
      await hear(t);
      expect(sent, hasLength(1));
      semantics.dispose();
    });

    testWidgets('the voice of the phone is remembered, back is not', (t) async {
      await open(t, on: true);
      await tapOn(t, texts);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect((isOn(t), decision()), (false, null));

      await tapOn(t, texts);
      expect(button('Cancel'), findsNothing);
      await tapOn(t, button('Use the phone’s voice'));
      expect((isOn(t), decision()), (false, 'no'));
      expect(await saved(KeySlot.voice), 'google $_key');

      await tapOn(t, texts);
      expect(title, findsOneWidget, reason: 'there has been no consent');
      expect(sent, isEmpty);
    });

    testWidgets('no voice on the phone: Cancel is not remembered', (t) async {
      await open(t, on: true, voice: false);
      await scrollTo(t, texts);
      expect(
        subtitle(t),
        'Texts have no voice now: there is none on this phone',
      );
      await tapOn(t, texts);
      expect(button('Use the phone’s voice'), findsNothing);
      await tapOn(t, button('Cancel'));
      expect((isOn(t), decision()), (false, null));
    });

    testWidgets('the phone cannot save the consent', (t) async {
      await open(t, on: true, keys: const _BrokenKeys());
      await tapOn(t, texts);
      await tapOn(t, button('Turn on'));
      expect(failed, findsOneWidget);
      expect((speech.readsTexts, decision()), (null, null));
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(isOn(t), isFalse);
    });

    testWidgets('the key has gone: they are not on', (t) async {
      await open(t, on: true);
      await tapOn(t, texts);
      FlutterSecureStorage.setMockInitialValues({});
      await tapOn(t, button('Turn on'));
      expect(failed, findsOneWidget);
      expect((speech.readsTexts, decision()), (null, null));
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(isChosen(t, system), isTrue);
      expect(texts, findsNothing);
      expect(input, findsNothing);
    });

    testWidgets('the screen closes only when the consent works', (t) async {
      final keys = _SlowKeys();
      await open(t, on: true, keys: keys);
      await tapOn(t, texts);
      await scrollTo(t, button('Turn on'));
      final reading = keys.reading = Completer();
      await t.tap(button('Turn on'));
      await t.pump(const Duration(seconds: 1));
      expect(title, findsOneWidget);
      expect(speech.readsTexts, isNull);
      // Too late to change one's mind.
      await t.binding.handlePopRoute();
      await t.pump(const Duration(seconds: 1));
      expect(title, findsOneWidget);
      reading.complete();
      await t.pumpAndSettle();
      expect(title, findsNothing);
      expect(speech.readsTexts, isTrue);
    });

    for (final (label, isClosed) in [
      ('Turn on', false),
      ('Use the phone’s voice', true),
    ]) {
      testWidgets('the phone cannot save the decision: $label', (t) async {
        await open(t, on: true);
        await tapOn(t, texts);
        IOOverrides.global = _NoMark();
        addTearDown(() => IOOverrides.global = null);
        await tapOn(t, button(label));
        expect(find.text('Not enough space on the phone'), findsOneWidget);
        IOOverrides.global = null;
        await tapOn(t, button('OK'));
        expect(title, isClosed ? findsNothing : findsOneWidget);
        expect((speech.readsTexts ?? false, decision()), (false, null));
      });
    }

    for (final voice in [true, false]) {
      final who = voice
          ? 'Words and texts without a recording are read by the system voice.'
          : 'Words and texts without a recording can’t be played for now.';
      testWidgets('the last failure, a voice on the phone: $voice', (t) async {
        Future<void> expectNote(int status, String text) async {
          respond = (_) async => Response('', status);
          await hear(t);
          final note = t.widget<Note>(find.byType(Note));
          expect('${note.lead} ${note.text}'.replaceAll('\u202F', ' '), text);
        }

        await open(
          t,
          voice: voice,
          on: true,
          stored: {'voice': 'google+texts $_key'},
        );
        await speech.setReadsTexts(true);
        await expectNote(
          404,
          'This voice model doesn’t work, 2:20 PM. $who Choose another model.',
        );
        store.setSetting(Setting.voiceModel, 'made-up-tts');
        await expectNote(
          429,
          'Google limit reached, 2:20 PM. It is shared by words and texts. '
          '$who Next try after 2:35 PM.',
        );
        now = now.add(const Duration(minutes: 16));
        await expectNote(401, 'The key stopped working, 2:36 PM. $who');
      });

      testWidgets('deleting the key takes the consent, a voice on the phone: '
          '$voice', (t) async {
        await open(
          t,
          voice: voice,
          on: true,
          stored: {'voice': 'google+texts $_key'},
        );
        // The consent goes even if the switch is off.
        await speech.setReadsTexts(false);
        await tapOn(t, button('Delete key'));
        expect(
          find.textContaining(
            voice
                ? 'Words and texts will be read by the system voice.'
                : 'This phone has no voice, so',
          ),
          findsOneWidget,
        );
        expect(
          find.textContaining('a key and your consent, for texts too.'),
          findsOneWidget,
        );
        await tapOn(t, button('Delete'));
        expect((speech.mayReadTexts, decision()), (false, null));

        await firstStep(t);
        await tapOn(t, button('Turn on'));
        await tapOn(t, texts);
        expect(title, findsOneWidget);
      });
    }

    for (final locale in ['en', 'ru']) {
      for (final scale in [1.0, 3.0]) {
        for (final brightness in Brightness.values) {
          for (final voice in [true, false]) {
            testWidgets('fit: $locale, x$scale, ${brightness.name}, '
                'a voice on the phone: $voice', (t) async {
              t.platformDispatcher.localesTestValue = [Locale(locale)];
              await open(
                t,
                on: true,
                voice: voice,
                textScale: scale,
                brightness: brightness,
              );
              final isEnglish = locale == 'en';
              final texts = row(isEnglish ? 'Read texts' : 'Читать тексты');
              await tapOn(t, texts);
              await tapOn(t, button(isEnglish ? 'Turn on' : 'Включить'));
              await scrollTo(t, texts);
              expect(t.widget<AppRow>(texts).toggled, isTrue);
              respond = (_) async => Response('', 429);
              await hear(t);
              await tapOn(t, button(isEnglish ? 'Delete key' : 'Удалить ключ'));
              expect(
                find.textContaining(
                  isEnglish ? 'for texts too' : 'для текстов тоже',
                ),
                findsOneWidget,
              );
            });
          }
        }
      }
    }
  });

  testWidgets('a screen reader hears the choice and the failure', (t) async {
    final semantics = t.ensureSemantics();
    respond = (_) => throw ClientException('');
    await open(t, on: true);
    await hear(t);
    expect(
      t.getSemantics(find.text('Google Gemini')),
      isSemantics(isButton: true, isSelected: true, hasTapAction: true),
    );
    expect(t.getSemantics(find.byType(Note)), isSemantics(isLiveRegion: true));
    semantics.dispose();
  });

  for (final locale in ['en', 'ru']) {
    for (final scale in [1.0, 3.0]) {
      for (final word in [longPhrase, longWord]) {
        testWidgets(
          'everything fits: $locale, text x$scale, ${word.length} characters',
          (t) async {
            t.platformDispatcher.localesTestValue = [Locale(locale)];
            Future<void> toTheEnd() async {
              await t.drag(findPage.hitTestable().last, const Offset(0, -9000));
              await t.pumpAndSettle();
            }

            Finder kind(AppButtonKind kind) =>
                find.byWidgetPredicate((w) => w is AppButton && w.kind == kind);
            respond = (request) async =>
                Response('{}', request.method == 'GET' ? 200 : 429);
            await open(
              t,
              voice: false,
              word: word,
              textScale: scale,
              brightness: scale == 1 ? Brightness.light : Brightness.dark,
            );
            await toTheEnd();
            await tapOn(t, gemini);
            await enter(t, _key);
            await toTheEnd();
            await tapOn(t, kind(AppButtonKind.primary));
            final example = find.textContaining(word, findRichText: true);
            await scrollTo(t, example);
            expect(example, findsOneWidget);
            await toTheEnd();
            await tapOn(t, kind(AppButtonKind.primary));
            await hear(t);
            await toTheEnd();
            expect(await saved(KeySlot.voice), 'google $_key');
            await tapOn(
              t,
              button(locale == 'en' ? 'Delete key' : 'Удалить ключ'),
            );
            final delete = button(locale == 'en' ? 'Delete' : 'Удалить');
            // The question scrolls when it is taller than the screen.
            await t.ensureVisible(delete);
            await t.tap(delete);
            await t.pumpAndSettle();
            expect(await saved(KeySlot.voice), isNull);
          },
        );
      }
    }
  }
}

/// No space for the choice of the voice.
base class _NoMark extends IOOverrides {
  _NoMark([this.name]);

  /// Of the only file without space. Null is any choice but the one about several words.
  final String? name;

  @override
  File createFile(String path) =>
      (name == null ? ['on', 'texts'] : [name]).contains(path.split('/').last)
      ? _FullFile()
      : super.createFile(path);
}

class _FullFile extends Fake implements File {
  @override
  String get path => '/on';

  @override
  bool existsSync() => false;

  @override
  void createSync({bool recursive = false, bool exclusive = false}) =>
      throw const FileSystemException('', '', OSError('', 28));

  @override
  void writeAsStringSync(
    String contents, {
    FileMode mode = FileMode.write,
    Encoding encoding = utf8,
    bool flush = false,
  }) => createSync();
}
