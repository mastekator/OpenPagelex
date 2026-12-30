import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:openpagelex/ai/ai_client.dart' show wordsInstruction;
import 'package:openpagelex/data/draft_photos.dart';
import 'package:openpagelex/data/models.dart';
import 'package:openpagelex/data/prepare_photo.dart' show wholePhoto;
import 'package:openpagelex/data/store.dart';
import 'package:openpagelex/l10n/app_localizations.dart';
import 'package:openpagelex/screens/ai_settings.dart';
import 'package:openpagelex/screens/check.dart';
import 'package:openpagelex/screens/lesson.dart';
import 'package:openpagelex/screens/lesson_manual.dart';
import 'package:openpagelex/screens/lessons.dart';
import 'package:openpagelex/screens/model.dart';
import 'package:openpagelex/screens/photos.dart';
import 'package:openpagelex/screens/send_photos.dart';
import 'package:openpagelex/widgets/app_button.dart';
import 'package:sqlite3/sqlite3.dart';

import '../helpers.dart';

Map<String, Object?> word(String term, {String? text, String? doubt}) => {
  'term': term,
  'translations': [
    for (final lang in ['Yoyish', 'Zuzish'])
      {'lang': lang, 'text': text ?? 'one'},
  ],
  'note': '',
  'doubt': doubt,
};

/// The answer of a provider. A [cut] one has ended in the middle.
http.Response answer(
  List<Object> words, {
  String title = 'Rain',
  bool cut = false,
}) => http.Response.bytes(
  utf8.encode(
    jsonEncode({
      'choices': [
        {
          'finish_reason': cut ? 'length' : 'stop',
          'message': {
            'content': jsonEncode({'title': title, 'items': words}),
          },
        },
      ],
    }),
  ),
  200,
);

void main() {
  late Store store;
  late DraftPhotos photos;
  late int draft;
  late List<http.Request> sent;
  late Future<http.Response> Function() respond;
  late DateTime now;

  /// What the phone was told about its screen.
  late List<Object?> screen;

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({'google': 'key-1'});
    sent = [];
    screen = [];
    now = testNow();
    respond = () async => answer([word('aba'), word('ebe')]);
  });

  /// Opens a draft with [count] ready photos on the screen of photos.
  Future<void> open(
    WidgetTester t, {
    int count = 2,
    String? lesson,
    bool noticeSeen = true,
    double textScale = 1,
    Brightness brightness = Brightness.light,
    Store? into,
  }) async {
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('openpagelex/screen'),
      (call) async {
        screen.add(call.arguments);
        return null;
      },
    );
    store = into ?? readyStore(hints: ['yy', 'zz-Aaaa']);
    if (noticeSeen) store.setSetting(Setting.aiNoticeSeen, '1');
    final picker = FakePicker();
    photos = testPhotos(store, picker: picker);
    picker.pictures.addAll([for (var i = 0; i < count; i++) testPicture()]);
    final lessonId = lesson == null
        ? null
        : store.createLesson(lesson, const []);
    final id = await t.runAsync(
      () => photos.pick(.gallery, lessonId: lessonId),
    );
    draft = id!;
    await pumpApp(
      t,
      store: store,
      photos: photos,
      textScale: textScale,
      brightness: brightness,
      now: () => now,
      respond: (request) {
        sent.add(request);
        return respond();
      },
    );
    await tapOn(t, find.text('Lessons').last);
    await scrollTo(t, find.textContaining('not sent yet'));
    await t.tap(find.textContaining('not sent yet'));
    await settlePhotos(t);
    expect(find.byType(PhotosScreen), findsOneWidget);
  }

  Future<void> openSend(WidgetTester t) => tapOn(t, find.text('Next'));

  /// Taps "Send" and waits a little: the bar never stops.
  Future<void> send(WidgetTester t) async {
    await scrollTo(t, find.text('Send'));
    await t.tap(find.text('Send'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
  }

  Future<void> back(WidgetTester t) async {
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
  }

  void expectPhotosKept({int count = 2}) {
    expect(photos.of(draft), hasLength(count));
    expect(store.drafts().single.wordCount, 0);
  }

  group('"Next" is inactive', () {
    AppButton next(WidgetTester t) =>
        t.widget(find.widgetWithText(AppButton, 'Next'));

    testWidgets('without photos', (t) async {
      await open(t, count: 1);
      expect(next(t).onTap, isNotNull);
      await tapOn(t, find.bySemanticsLabel('Delete photo 1'));
      expect(next(t).onTap, isNull);
    });

    testWidgets('while a photo is being cropped or is not ready', (t) async {
      await open(t);
      unawaited(photos.crop(photos.of(draft).first, wholePhoto));
      await t.pump();
      expect(next(t).onTap, isNull);
      await settlePhotos(t);
      expect(next(t).onTap, isNotNull);
      photos.of(draft).last.file.deleteSync();
      photos.delete(photos.of(draft).first);
      await t.pump();
      expect(next(t).onTap, isNull);
    });
  });

  testWidgets('shows everything, sends exactly that after a tap', (t) async {
    await open(t);
    await openSend(t);
    expect(
      find.textContaining('Google Gemini, model gemini-helium'),
      findsOneWidget,
    );
    expect(find.text('2 photos'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(SendPhotosScreen),
        matching: find.byType(Image),
      ),
      findsNWidgets(2),
    );
    expect(
      find.text(
        '${testLanguages['xx'].label} → ${testLanguages['yy'].label}, '
        '${testLanguages['zz-Aaaa'].label}',
      ),
      findsOneWidget,
    );
    final instruction = wordsInstruction('Xaxish', ['Yoyish', 'Zuzish']);
    expect(find.text(instruction), findsNothing);
    await tapOn(t, find.text('Show in full'));
    expect(find.text(instruction), findsOneWidget);
    expect(sent, isEmpty);

    await send(t);
    await t.pumpAndSettle();
    final body = jsonDecode(sent.single.body) as Map<String, Object?>;
    expect(sent.single.url.host, 'generativelanguage.googleapis.com');
    expect(body['model'], 'gemini-helium');
    expect(body['messages'], [
      {'role': 'system', 'content': instruction},
      {
        'role': 'user',
        'content': [
          for (final photo in photos.of(draft))
            {
              'type': 'image_url',
              'image_url': {
                'url':
                    'data:image/jpeg;base64,'
                    '${base64Encode(photo.file.readAsBytesSync())}',
              },
            },
        ],
      },
    ]);
  });

  testWidgets('the words are kept in the draft and open from the list', (
    t,
  ) async {
    await open(t);
    await openSend(t);
    await send(t);
    await t.pumpAndSettle();
    expect(find.byType(CheckScreen), findsOneWidget);
    expect(find.text('Rain'), findsOneWidget);
    expect(find.text('2 words'), findsOneWidget);
    expect(find.text('aba'), findsOneWidget);
    expect(find.textContaining('Not everything'), findsNothing);
    expect(screen, [true, false]);

    await tapOn(t, find.text('Close'));
    await tapOn(t, find.text('Keep as a draft'));
    expect(find.byType(PhotosScreen), findsNothing);
    expect(find.byType(SendPhotosScreen), findsNothing);
    expect(photos.of(draft), hasLength(2));
    // The list calls the draft as the AI did.
    expect(find.text('Rain'), findsOneWidget);
    await tapOn(t, find.text('2 words, not checked yet'));
    expect(find.byType(CheckScreen), findsOneWidget);
    expect(sent, hasLength(1));
  });

  testWidgets('saving opens the new lesson, the photos are deleted', (t) async {
    await open(t);
    await openSend(t);
    await send(t);
    await t.pumpAndSettle();
    expect(store.lessons(), isEmpty);
    await tapOn(t, find.text('Save 2 words'));
    expect(find.byType(CheckScreen), findsNothing);
    expect(find.byType(LessonScreen), findsOneWidget);
    expect(store.lessons().single.title, 'Rain');
    expect(store.lessons().single.itemCount, 2);
    expect(store.drafts(), isEmpty);
    expect(photos.of(draft), isEmpty);
    await back(t);
    expect(find.text('Not started yet\u00a0· 2\u00a0words'), findsOneWidget);
  });

  testWidgets('without its words the draft opens with the photos', (t) async {
    respond = () async => answer([word('aba')]);
    await open(t);
    await openSend(t);
    await send(t);
    await t.pumpAndSettle();
    await tapOn(t, find.text('aba'));
    await tapOn(t, find.text('Remove from the list'));
    await tapOn(t, find.text('Remove'));
    expect(find.text('No words'), findsOneWidget);
    await back(t);
    expect(find.text('The photos will stay in the draft.'), findsOneWidget);
    expect(find.textContaining('send the photos again'), findsNothing);
    await tapOn(t, find.text('Keep as a draft'));
    await t.tap(find.text('Rain'));
    await settlePhotos(t);
    expect(find.byType(PhotosScreen), findsOneWidget);
    expect(photos.of(draft), hasLength(2));
  });

  testWidgets('a cut answer keeps its words and says so', (t) async {
    respond = () async => answer([word('aba')], cut: true);
    await open(t, lesson: 'Lesson 1');
    await openSend(t);
    await send(t);
    await t.pumpAndSettle();
    expect(find.textContaining('Not everything'), findsOneWidget);
    // The lesson has its name already.
    expect(find.text('Lesson 1'), findsOneWidget);
    expect(find.text('Rain'), findsNothing);
  });

  testWidgets('a double tap makes one request', (t) async {
    final wait = Completer<http.Response>();
    respond = () => wait.future;
    await open(t);
    await openSend(t);
    await t.tap(find.text('Send'));
    await t.tap(find.text('Send'));
    await t.pump(const Duration(seconds: 1));
    expect(sent, hasLength(1));
    wait.complete(answer([word('aba')]));
    await t.pump();
    await t.pump(const Duration(milliseconds: 100));
    // Not under the words that are opening either.
    expect(find.text('Send'), findsNothing);
    await t.pumpAndSettle();
    expect(find.byType(CheckScreen), findsOneWidget);
  });

  group('the first notice', () {
    final notice = find.text('Before your first photo');
    final aboutGoogle = find.textContaining('On the free plan, Google');

    testWidgets('is shown until it is accepted', (t) async {
      await open(t, noticeSeen: false);
      await openSend(t);
      expect(notice, findsOneWidget);
      expect(aboutGoogle, findsOneWidget);
      await back(t);
      expect(find.byType(SendPhotosScreen), findsNothing);
      expect(find.byType(PhotosScreen), findsOneWidget);

      await openSend(t);
      await tapOn(t, find.text('OK'));
      expect(notice, findsNothing);
      expect(find.text('Send'), findsOneWidget);
      await tapOn(t, find.text('Cancel'));
      await openSend(t);
      expect(notice, findsNothing);
      expect(sent, isEmpty);
    });

    testWidgets('warns about the free plan only for Google', (t) async {
      FlutterSecureStorage.setMockInitialValues({'openai': 'key-1'});
      final store = readyStore(hints: ['yy'])
        ..setSetting(Setting.provider, 'openai');
      await open(t, noticeSeen: false, into: store);
      await openSend(t);
      expect(notice, findsOneWidget);
      expect(aboutGoogle, findsNothing);
    });
  });

  for (final (how, leave) in <(String, Future<void> Function(WidgetTester))>[
    ('"Cancel"', (t) => t.tap(find.text('Cancel'))),
    ('the system "back"', (t) => t.binding.handlePopRoute()),
  ]) {
    testWidgets('$how stops the request, a late answer is dropped', (t) async {
      final wait = Completer<http.Response>();
      respond = () => wait.future;
      await open(t);
      await openSend(t);
      await send(t);
      expect(find.text('Finding words in 2 photos'), findsOneWidget);
      expect(screen, [true]);
      await leave(t);
      await t.pump();
      expect(screen, [true, false]);
      // The screen is still closing.
      wait.complete(answer([word('aba')]));
      await t.pump();
      expect(find.text('Send'), findsNothing);
      await t.pumpAndSettle();
      expect(find.byType(SendPhotosScreen), findsNothing);
      expect(find.byType(PhotosScreen), findsOneWidget);
      expectPhotosKept();
    });
  }

  for (final (name, fail, title)
      in <(String, http.Response Function(), String)>[
        (
          'no network',
          () => throw const SocketException('Failed host lookup'),
          'No internet connection',
        ),
        ('401', () => http.Response('', 401), 'The key was not accepted'),
        ('429', () => http.Response('', 429), 'Provider limit reached'),
        ('500', () => http.Response('', 500), 'The provider did not answer'),
        (
          'nonsense',
          () => http.Response('hello', 200),
          'The provider did not answer',
        ),
      ]) {
    testWidgets('$name: the reason, and everything is shown again', (t) async {
      respond = () async => fail();
      await open(t);
      await openSend(t);
      await send(t);
      await t.pumpAndSettle();
      expect(find.text(title), findsOneWidget);
      expect(
        find.textContaining('Your photos are saved in the draft.'),
        findsOneWidget,
      );
      expect(screen, [true, false]);
      expectPhotosKept();

      respond = () async => answer([word('aba')]);
      await tapOn(t, find.text('Try again'));
      expect(find.text('What the AI will get'), findsWidgets);
      expect(sent, hasLength(1));
      await send(t);
      await t.pumpAndSettle();
      expect(find.byType(CheckScreen), findsOneWidget);
    });
  }

  group('a lost connection:', () {
    late Completer<http.Response> wait;

    /// Sends the photos and loses the connection after [time].
    Future<void> lose(
      WidgetTester t,
      Duration time, {
      bool hide = false,
      String button = 'Send',
    }) async {
      wait = Completer();
      respond = () => wait.future;
      await scrollTo(t, find.text(button));
      await t.tap(find.text(button));
      await t.pump(const Duration(milliseconds: 400));
      if (hide) hideApp(t);
      now = now.add(time);
      wait.completeError(http.ClientException('secret details'));
      await t.pumpAndSettle();
    }

    testWidgets('the advice is about the last request only', (t) async {
      const hidden =
          'The app was in the background, and the phone may have closed the '
          'connection. Try again and keep the app open while the AI answers. ';
      const open_ =
          'The answer from Google Gemini did not arrive. Try again. If it '
          'happens again, try another network or turn off your VPN. ';
      const kept = 'Your photos are saved in the draft.';
      await open(t);
      await openSend(t);
      for (final (i, (hide, time, text)) in [
        (
          true,
          const Duration(minutes: 2, seconds: 14),
          '${hidden}Lost after 2\u00a0min 14\u00a0s. $kept',
        ),
        (
          false,
          const Duration(seconds: 45),
          '${open_}Lost after 45\u00a0s. $kept',
        ),
        // A refused connection.
        (false, Duration.zero, '${open_}Lost after 1\u00a0s. $kept'),
      ].indexed) {
        await lose(t, time, hide: hide);
        expect(find.text('The connection was lost'), findsOneWidget);
        expect(find.text(text), findsOneWidget);
        // Too late to be the reason.
        hideApp(t);
        await t.pumpAndSettle();
        expect(find.text(text), findsOneWidget);
        expect(find.textContaining('secret'), findsNothing);
        expectPhotosKept();

        await tapOn(t, find.text('Try again'));
        expect(find.text('What the AI will get'), findsWidgets);
        expect(sent, hasLength(i + 1));
      }
    });

    for (final locale in const [Locale('en'), Locale('ru')]) {
      for (final hide in [false, true]) {
        testWidgets('all is in reach, $locale, x3.12, hidden: $hide', (
          t,
        ) async {
          final l10n = lookupAppLocalizations(locale);
          await open(t, count: 4, textScale: 3.12);
          await openSend(t);
          await scrollTo(t, find.text('Send'));
          t.platformDispatcher.localesTestValue = [locale];
          await t.pumpAndSettle();
          await lose(
            t,
            const Duration(minutes: 9, seconds: 59),
            hide: hide,
            button: l10n.send,
          );
          for (final text in [
            l10n.connectionLost,
            hide
                ? l10n.connectionLostHidden
                : l10n.connectionLostText('Google Gemini'),
            l10n.lostAfter(9, 59),
            l10n.photosKept,
          ]) {
            await t.ensureVisible(find.textContaining(text));
          }
          await t.ensureVisible(find.text(l10n.tryAgain));
          await t.pumpAndSettle();
          expect(find.text(l10n.tryAgain).hitTestable(), findsOneWidget);
          expect(t.takeException(), isNull);
        });
      }
    }
  });

  group('another model:', () {
    for (final (status, title, text) in [
      (
        404,
        'This model doesn’t work here',
        'made-up-1 can’t handle these photos or is no longer available. '
            'Choose another one. Your photos are saved in the draft.',
      ),
      (
        429,
        'Provider limit reached',
        'This happens on the free plan. Try again later or choose another '
            'model: it may have its own limit. Your photos are saved in the '
            'draft.',
      ),
    ]) {
      testWidgets('after $status it is chosen at once', (t) async {
        respond = () async => http.Response('secret details', status);
        await open(
          t,
          into: readyStore(hints: ['yy', 'zz-Aaaa'])
            ..setSetting(Setting.model, 'made-up-1'),
        );
        await openSend(t);
        await send(t);
        await t.pumpAndSettle();
        expect(find.text(title), findsOneWidget);
        expect(find.text(text), findsOneWidget);
        expect(find.textContaining('secret'), findsNothing);
        expect(find.text('Enter by hand'), findsOneWidget);
        expect(
          find.text('Try again'),
          status == 429 ? findsOneWidget : findsNothing,
        );

        // Nothing or the same model is chosen: the message stays.
        await tapOn(t, find.text('Choose a model'));
        expect(find.byType(ModelScreen), findsOneWidget);
        await back(t);
        expect(find.text(text), findsOneWidget);
        await tapOn(t, find.text('Choose a model'));
        await tapOn(t, find.text('made-up-1'));
        expect(find.byType(ModelScreen), findsNothing);
        expect(find.text(text), findsOneWidget);

        await tapOn(t, find.text('Choose a model'));
        await tapOn(t, find.text('gemini-3.8-flash'));
        expect(find.text('What the AI will get'), findsWidgets);
        expect(find.textContaining('model gemini-3.8-flash'), findsOneWidget);
        expect(sent.where((request) => request.method == 'POST'), hasLength(1));
        expectPhotosKept();

        respond = () async => answer([word('aba')]);
        await send(t);
        await t.pumpAndSettle();
        expect(
          jsonDecode(sent.last.body),
          containsPair('model', 'gemini-3.8-flash'),
        );
        expect(find.byType(CheckScreen), findsOneWidget);
      });
    }

    for (final locale in const [Locale('en'), Locale('ru')]) {
      for (final scale in [1.0, 1.35]) {
        testWidgets('the reason is seen without scrolling, $locale, x$scale', (
          t,
        ) async {
          final l10n = lookupAppLocalizations(locale);
          await open(t, count: 4, textScale: scale);
          await openSend(t);
          t.platformDispatcher.localesTestValue = [locale];
          await t.pumpAndSettle();
          respond = () async => http.Response('', 429);
          await scrollTo(t, find.text(l10n.send));
          await tapOn(t, find.text(l10n.send));
          expect(
            t.getRect(find.text(l10n.limitReached)).bottom,
            lessThan(t.getRect(find.byType(SingleChildScrollView).last).bottom),
          );
        });
      }
    }

    for (final locale in const [Locale('en'), Locale('ru')]) {
      for (final brightness in Brightness.values) {
        for (final scale in [1.0, 3.12]) {
          testWidgets('all is in reach, $locale, x$scale, ${brightness.name}', (
            t,
          ) async {
            final l10n = lookupAppLocalizations(locale);
            await open(
              t,
              count: 4,
              textScale: scale,
              brightness: brightness,
              into: readyStore(hints: ['yy', 'zz-Aaaa'])
                ..setSetting(Setting.model, longWord),
            );
            await openSend(t);
            await scrollTo(t, find.text('Send'));
            t.platformDispatcher.localesTestValue = [locale];
            await t.pumpAndSettle();
            for (final (status, title, actions) in [
              (429, l10n.limitReached, [l10n.chooseModel, l10n.byHand]),
              (404, l10n.unfitModel, [l10n.chooseModel, l10n.byHand]),
            ]) {
              respond = () async => http.Response('', status);
              await scrollTo(t, find.text(l10n.send));
              await tapOn(t, find.text(l10n.send));
              // The buttons below do not scroll and must leave room to read.
              expect(
                t.getSize(find.byType(SingleChildScrollView).last).height,
                greaterThan(250),
              );
              for (final text in [title, l10n.photosKept]) {
                await t.ensureVisible(find.textContaining(text));
              }
              for (final action in [
                ...actions,
                if (status == 429) l10n.tryAgain,
              ]) {
                await t.ensureVisible(find.text(action));
                await t.pumpAndSettle();
                expect(find.text(action).hitTestable(), findsOneWidget);
              }
              if (status == 429) await tapOn(t, find.text(l10n.tryAgain));
            }
            expect(t.takeException(), isNull);
          });
        }
      }
    }
  });

  testWidgets('120 words of 4 photos may take almost 5 minutes', (t) async {
    final wait = Completer<http.Response>();
    respond = () => wait.future;
    await open(t, count: 4);
    await openSend(t);
    await send(t);
    expect(
      find.text(
        'This can take a few minutes. If you leave, the photos stay in the '
        'draft.',
      ),
      findsOneWidget,
    );
    await t.pump(const Duration(seconds: 298));
    expect(find.text('Finding words in 4 photos'), findsOneWidget);
    wait.complete(answer([for (var i = 0; i < 120; i++) word('aba$i')]));
    await t.pumpAndSettle();
    expect(find.byType(CheckScreen), findsOneWidget);
    expect(find.text('120 words'), findsOneWidget);
    expect(sent, hasLength(1));
  });

  group('the time is over:', () {
    testWidgets('several photos, fewer can be sent', (t) async {
      respond = () => Completer<http.Response>().future;
      await open(t);
      await openSend(t);
      await send(t);
      await t.pump(const Duration(minutes: 5));
      await t.pumpAndSettle();
      expect(find.text('The AI ran out of time'), findsOneWidget);
      expect(
        find.text(
          'Send fewer photos at a time. Your photos are saved in the draft.',
        ),
        findsOneWidget,
      );
      expect(screen, [true, false]);

      await tapOn(t, find.text('Try again'));
      expect(find.text('What the AI will get'), findsWidgets);
      expect(sent, hasLength(1));

      respond = () async => http.Response('', 504);
      await send(t);
      await t.pumpAndSettle();
      await tapOn(t, find.text('Back to photos'));
      expect(find.byType(PhotosScreen), findsOneWidget);
      expect(find.byType(SendPhotosScreen), findsNothing);
      expectPhotosKept();
      expect(sent, hasLength(2));
    });

    testWidgets('one photo, there is nothing to send less of', (t) async {
      final wait = Completer<http.Response>();
      respond = () => wait.future;
      await open(t, count: 1);
      await openSend(t);
      await send(t);
      expect(find.textContaining('This can take a minute.'), findsOneWidget);
      wait.complete(http.Response('', 504));
      await t.pumpAndSettle();
      expect(find.text('The AI ran out of time'), findsOneWidget);
      expect(
        find.text('Try again later. Your photos are saved in the draft.'),
        findsOneWidget,
      );
      expect(find.text('Back to photos'), findsNothing);
      expect(find.text('Try again'), findsOneWidget);
      expectPhotosKept(count: 1);
    });

    for (final locale in const [Locale('en'), Locale('ru')]) {
      testWidgets('no overflow at x3.12, $locale', (t) async {
        final l10n = lookupAppLocalizations(locale);
        final wait = Completer<http.Response>();
        respond = () => wait.future;
        await open(t, count: 4, textScale: 3.12);
        await openSend(t);
        await scrollTo(t, find.text('Send'));
        t.platformDispatcher.localesTestValue = [locale];
        await t.pumpAndSettle();
        await t.tap(find.text(l10n.send));
        await t.pump();
        await t.pump(const Duration(milliseconds: 400));
        expect(find.text(l10n.findingWordsText(4)), findsOneWidget);
        wait.complete(http.Response('', 504));
        await t.pumpAndSettle();
        expect(find.text(l10n.timedOut), findsOneWidget);
        await t.ensureVisible(find.textContaining(l10n.sendFewerPhotos));
        expect(find.text(l10n.tryAgain).hitTestable(), findsOneWidget);
        await tapOn(t, find.text(l10n.toPhotos));
        expect(find.byType(PhotosScreen), findsOneWidget);
        expect(t.takeException(), isNull);
      });
    }
  });

  for (final how in ['Close', 'back', 'a swipe']) {
    testWidgets('$how after a failure leads to the lessons', (t) async {
      respond = () async => http.Response('', 500);
      await open(t);
      await openSend(t);
      await send(t);
      await t.pumpAndSettle();
      await switch (how) {
        'back' => back(t),
        'a swipe' => swipeBack(t),
        _ => tapOn(t, find.text(how)),
      };
      expect(find.byType(PhotosScreen), findsNothing);
      expect(find.text('2 photos, not sent yet'), findsOneWidget);
    });
  }

  group('no words:', () {
    for (final cut in [false, true]) {
      testWidgets('nothing is saved, the photos are a tap away, cut: $cut', (
        t,
      ) async {
        respond = () async => answer([], cut: cut);
        await open(t);
        await openSend(t);
        await send(t);
        await t.pumpAndSettle();
        expect(find.text('No words found'), findsOneWidget);
        expect(
          find.text(
            'Check that these are the right pages and the text is large '
            'enough. You can crop out the rest. Your photos are saved in the '
            'draft.',
          ),
          findsOneWidget,
        );
        await tapOn(t, find.text('Back to photos'));
        expect(find.byType(PhotosScreen), findsOneWidget);
        expect(find.byType(SendPhotosScreen), findsNothing);
        expectPhotosKept();
      });
    }

    for (final locale in const [Locale('en'), Locale('ru')]) {
      testWidgets('no overflow at x3.12, $locale', (t) async {
        final l10n = lookupAppLocalizations(locale);
        respond = () async => answer([]);
        await open(t, count: 4, textScale: 3.12);
        await openSend(t);
        await scrollTo(t, find.text('Send'));
        t.platformDispatcher.localesTestValue = [locale];
        await t.pumpAndSettle();
        await scrollTo(t, find.text(l10n.wordsTask));
        await scrollTo(t, find.text(l10n.send));
        await tapOn(t, find.text(l10n.send));
        expect(find.text(l10n.noWords), findsOneWidget);
        await t.ensureVisible(find.textContaining(l10n.noWordsText));
        await t.ensureVisible(find.text(l10n.byHand));
        await t.pumpAndSettle();
        expect(find.text(l10n.byHand).hitTestable(), findsOneWidget);
        await t.ensureVisible(find.text(l10n.toPhotos));
        await tapOn(t, find.text(l10n.toPhotos));
        expect(find.byType(PhotosScreen), findsOneWidget);
        expect(t.takeException(), isNull);
      });
    }

    testWidgets('a new lesson by hand', (t) async {
      respond = () async => answer([]);
      await open(t);
      await openSend(t);
      await send(t);
      await t.pumpAndSettle();
      await tapOn(t, find.text('Enter by hand'));
      expect(find.byType(ManualLessonScreen), findsOneWidget);
      await tapOn(t, find.text('Cancel'));
      expect(find.text('No words found'), findsOneWidget);

      await tapOn(t, find.text('Enter by hand'));
      await t.enterText(find.byType(EditableText), 'Lesson 6');
      await t.pump();
      await tapOn(t, find.text('Cancel'));
      expect(store.drafts(), hasLength(2));
      await tapOn(t, find.text('Delete draft'));
      expect(store.drafts().single.id, draft);
      expectPhotosKept();

      await tapOn(t, find.text('Enter by hand'));
      await t.enterText(find.byType(EditableText), 'Lesson 7');
      await tapOn(t, find.text('Add a word'));
      await t.enterText(find.byType(EditableText).at(1), 'aba');
      await t.pump();
      await tapOn(t, find.text('Done'));
      await tapOn(t, find.text('Save 1 word'));
      expect(find.byType(SendPhotosScreen), findsNothing);
      expect(find.byType(LessonScreen), findsOneWidget);
      expect(find.text('Lesson 7'), findsWidgets);
      expectPhotosKept();
      await tapOn(t, find.bySemanticsLabel('Lessons').first);
      expect(find.byType(LessonScreen), findsNothing);
      expect(find.byType(LessonsScreen), findsOneWidget);
      expectPhotosKept();
    });

    testWidgets('a word for the lesson of the draft', (t) async {
      respond = () async => http.Response('', 429);
      await open(t, lesson: 'Lesson 1');
      await openSend(t);
      await send(t);
      await t.pumpAndSettle();
      await tapOn(t, find.text('Enter by hand'));
      await t.enterText(find.byType(EditableText).first, 'aba');
      await t.pump();
      await tapOn(t, find.text('Done'));
      expect(find.byType(SendPhotosScreen), findsNothing);
      expect(store.lessons().single.itemCount, 1);
      expectPhotosKept();
    });
  });

  group('the key:', () {
    testWidgets('without one the user can add it and go on', (t) async {
      FlutterSecureStorage.setMockInitialValues({});
      await open(t);
      await openSend(t);
      expect(find.text('An AI key is needed'), findsOneWidget);
      expect(find.text('Send'), findsNothing);
      await tapOn(t, find.text('Add a key'));
      expect(find.byType(AiSettingsScreen), findsOneWidget);
      await back(t);
      expect(find.text('An AI key is needed'), findsOneWidget);
      await tapOn(t, find.text('Add a key'));
      FlutterSecureStorage.setMockInitialValues({'google': 'key-1'});
      await back(t);
      expect(find.text('Send'), findsOneWidget);
      expect(sent, isEmpty);
    });

    testWidgets('after the settings the new provider is shown and used', (
      t,
    ) async {
      FlutterSecureStorage.setMockInitialValues({
        'google': 'key-1',
        'openai': 'key-2',
      });
      respond = () async => http.Response('', 401);
      await open(t);
      await openSend(t);
      await send(t);
      await t.pumpAndSettle();
      expect(find.textContaining('Google Gemini rejected'), findsOneWidget);
      await tapOn(t, find.text('Open AI settings'));
      store.setSetting(Setting.provider, 'openai');
      await t.pumpAndSettle();
      await back(t);
      expect(find.textContaining('OpenAI, model gpt-6.2-sol'), findsOneWidget);
      await send(t);
      await t.pumpAndSettle();
      expect(sent.last.url.host, 'api.openai.com');
      expect(sent.last.headers['authorization'], 'Bearer key-2');
    });
  });

  group('the end of the wait is felt', () {
    late FakeMotor motor;
    late Completer<http.Response> wait;
    setUp(() {
      motor = FakeMotor();
      respond = () => (wait = Completer()).future;
    });
    void pass(int ms) => now = now.add(Duration(milliseconds: ms));

    Future<void> sendAll(WidgetTester t) async {
      await open(t);
      // The time does not count before "Send".
      await openSend(t);
      pass(60000);
      await send(t);
    }

    Future<void> end(WidgetTester t, http.Response response) async {
      wait.complete(response);
      await t.pumpAndSettle();
    }

    testWidgets('once, over the screen of the result', (t) async {
      await sendAll(t);
      pass(3000);
      wait.complete(answer([word('aba')]));
      for (var i = 0; i < 1000 && motor.touches.isEmpty; i++) {
        await t.pump(const Duration(milliseconds: 1));
      }
      expect(find.byType(CheckScreen), findsOneWidget);
      await t.pumpAndSettle();
      expect(motor.strengths, [.8]);
    });

    testWidgets('with motion too: opening the result does not cancel it', (
      t,
    ) async {
      await sendAll(t);
      reduceMotion(t, false);
      await t.pump();
      pass(3000);
      wait.complete(answer([word('aba')]));
      for (var i = 0; i < 20; i++) {
        await t.pump(const Duration(milliseconds: 50));
      }
      expect(find.byType(CheckScreen), findsOneWidget);
      expect(motor.strengths, [.8]);
      reduceMotion(t, true);
      await t.pumpAndSettle();
    });

    testWidgets('when it has failed', (t) async {
      await sendAll(t);
      pass(3000);
      await end(t, http.Response('', 500));
      expect(find.text('The provider did not answer'), findsOneWidget);
      expect(motor.strengths, [.8]);
    });

    testWidgets('not in less than 3 seconds', (t) async {
      await sendAll(t);
      pass(2999);
      await end(t, answer([word('aba')]));
      expect(find.byType(CheckScreen), findsOneWidget);
      expect(motor.touches, isEmpty);
    });

    testWidgets('not when it is cancelled', (t) async {
      await sendAll(t);
      pass(3000);
      await t.tap(find.text('Cancel'));
      await t.pump();
      await end(t, answer([word('aba')]));
      expect(find.byType(PhotosScreen), findsOneWidget);
      expect(motor.touches, isEmpty);
    });

    for (final (name, response) in [
      ('a result', answer([word('aba')])),
      ('a failure', http.Response('', 500)),
    ]) {
      testWidgets('not in the background nor after it: $name', (t) async {
        await sendAll(t);
        pass(3000);
        for (final state in [
          AppLifecycleState.inactive,
          AppLifecycleState.hidden,
          AppLifecycleState.paused,
        ]) {
          t.binding.handleAppLifecycleStateChanged(state);
        }
        wait.complete(response);
        await t.pump();
        for (final state in [
          AppLifecycleState.hidden,
          AppLifecycleState.inactive,
          AppLifecycleState.resumed,
        ]) {
          t.binding.handleAppLifecycleStateChanged(state);
        }
        await t.pumpAndSettle();
        expect(find.text('Finding words in 2 photos'), findsNothing);
        expect(motor.touches, isEmpty);
      });

      testWidgets('not under another screen: $name', (t) async {
        await sendAll(t);
        pass(3000);
        Navigator.of(t.element(find.byType(SendPhotosScreen))).push(
          PageRouteBuilder<void>(
            pageBuilder: (_, _, _) => const SizedBox.expand(),
          ),
        );
        await t.pump();
        await t.pump(const Duration(seconds: 1));
        await end(t, response);
        expect(motor.touches, isEmpty);
      });
    }

    testWidgets('not when the same answer is saved again', (t) async {
      final db = sqlite3.openInMemory();
      final full = Store(db, now: () => DateTime(2030))
        ..setUpLanguages(learning: 'xx', hints: ['yy', 'zz-Aaaa']);
      addTearDown(full.dispose);
      await open(t, into: full);
      await openSend(t);
      final pages = db.select('PRAGMA page_count').single.values.single;
      db.execute('PRAGMA max_page_count = $pages');
      await send(t);
      pass(3000);
      await end(
        t,
        answer([
          for (var i = 0; i < 500; i++) word('aba $i', text: longPhrase),
        ]),
      );
      expect(find.text('Not enough space on the phone'), findsOneWidget);
      expect(motor.strengths, [.8], reason: 'the end of the wait');
      pass(3000);
      await tapOn(t, find.text('Try again'));
      db.execute('PRAGMA max_page_count = 100000');
      await tapOn(t, find.text('Try again'));
      expect(find.byType(CheckScreen), findsOneWidget);
      expect(motor.strengths, [.8]);
    });
  });

  testWidgets('a full phone: the same answer is saved without a request', (
    t,
  ) async {
    final db = sqlite3.openInMemory();
    final full = Store(db, now: () => DateTime(2030))
      ..setUpLanguages(learning: 'xx', hints: ['yy', 'zz-Aaaa']);
    addTearDown(full.dispose);
    respond = () async => answer([
      for (var i = 0; i < 500; i++) word('aba $i', text: longPhrase),
    ]);
    await open(t, into: full);
    await openSend(t);
    final pages = db.select('PRAGMA page_count').single.values.single;
    db.execute('PRAGMA max_page_count = $pages');
    await send(t);
    await t.pumpAndSettle();
    expect(find.text('Not enough space on the phone'), findsOneWidget);
    expect(find.textContaining('not saved yet'), findsOneWidget);
    expectPhotosKept();

    await tapOn(t, find.text('Try again'));
    expect(find.text('Not enough space on the phone'), findsOneWidget);
    db.execute('PRAGMA max_page_count = 100000');
    await tapOn(t, find.text('Try again'));
    expect(find.byType(CheckScreen), findsOneWidget);
    expect(store.drafts().single.wordCount, 500);
    expect(sent, hasLength(1));
  });

  group('a draft with words and without photos', () {
    Future<void> openList(WidgetTester t) async {
      store = readyStore();
      draft = store.createDraft();
      store.saveDraftWords(
        draft,
        const WordsAnswer(
          title: '',
          isComplete: true,
          words: [
            FoundWord(
              'aba',
              translations: {'yy': 'one'},
              note: '',
              otherTranslations: {},
              doubt: null,
            ),
          ],
        ),
      );
      await pumpApp(t, store: store);
      await tapOn(t, find.text('Lessons').last);
    }

    testWidgets('is in the list and opens', (t) async {
      await openList(t);
      await tapOn(t, find.text('1 word, not checked yet'));
      expect(find.byType(CheckScreen), findsOneWidget);
      expect(find.text('aba'), findsOneWidget);
    });

    testWidgets('is deleted with a swipe', (t) async {
      await openList(t);
      await t.drag(find.text('Draft'), const Offset(-300, 0));
      await t.pumpAndSettle();
      expect(find.textContaining('Its photos'), findsNothing);
      await tapOn(t, find.text('Delete'));
      expect(store.canChangeLearningLanguage, isTrue);
    });

    testWidgets('is deleted with a screen reader', (t) async {
      final semantics = t.ensureSemantics();
      await openList(t);
      final row = t.getSemantics(find.text('Draft')).getSemanticsData();
      expect(row.label, contains('1 word, not checked yet'));
      expect(row.flagsCollection.isButton, isTrue);
      t.semantics.customAction(
        find.semantics.byPredicate(
          (node) =>
              node.mergeAllDescendantsIntoThisNode &&
              node.getSemanticsData().label.contains('1 word, not checked yet'),
        ),
        const CustomSemanticsAction(label: 'Delete'),
      );
      await t.pumpAndSettle();
      expect(find.text('Delete the draft?'), findsOneWidget);
      await tapOn(t, find.text('Delete'));
      expect(store.drafts(), isEmpty);
      expect(find.text('No lessons yet'), findsOneWidget);
      semantics.dispose();
    });
  });

  test('the number of photos stays with its word in Russian', () {
    final l10n = lookupAppLocalizations(const Locale('ru'));
    expect(l10n.findingWords(3), endsWith('3\u00a0фото'));
  });

  for (final brightness in Brightness.values) {
    for (final long in [longPhrase, longWord]) {
      testWidgets(
        'no overflow: ${long.length} characters, ${brightness.name}',
        (t) async {
          final store = newStore()
            ..setUpLanguages(
              learning: 'xx',
              hints: ['yy', 'zz-Aaaa', 'phrase', 'word'],
            )
            ..setSetting(Setting.model, long);
          respond = () async => http.Response('', 429);
          await open(
            t,
            count: 4,
            textScale: 3,
            brightness: brightness,
            noticeSeen: false,
            into: store,
          );
          await openSend(t);
          await t.ensureVisible(find.text('OK'));
          await t.pumpAndSettle();
          await tapOn(t, find.text('OK'));
          await tapOn(t, find.text('Show in full'));
          await send(t);
          await t.pumpAndSettle();
          expect(find.text('Provider limit reached'), findsOneWidget);
          await tapOn(t, find.text('Try again'));

          final wait = Completer<http.Response>();
          respond = () => wait.future;
          await send(t);
          expect(find.text('Finding words in 4 photos'), findsOneWidget);
          wait.complete(
            answer(
              [for (var i = 0; i < 52; i++) word('$long$i', text: long)],
              title: long,
              cut: true,
            ),
          );
          await t.pumpAndSettle();
          expect(find.byType(CheckScreen), findsOneWidget);
          await tapOn(t, find.text('Close'));
          await t.ensureVisible(find.text('Keep as a draft'));
          await t.pumpAndSettle();
          await tapOn(t, find.text('Keep as a draft'));
          await scrollTo(t, find.text('52 words, not checked yet'));
          expect(find.text('52 words, not checked yet'), findsOneWidget);
          expect(find.byType(LessonScreen), findsNothing);
          expect(t.takeException(), isNull);
        },
      );
    }
  }
}
