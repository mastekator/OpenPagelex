import 'dart:async';

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:openpagelex/data/models.dart';
import 'package:openpagelex/l10n/app_localizations.dart';
import 'package:openpagelex/screens/lesson.dart';
import 'package:openpagelex/screens/voice_download_card.dart';
import 'package:openpagelex/speech/speech.dart';
import 'package:openpagelex/theme/theme.dart';

import '../helpers.dart';
import '../speech/cut_recording_test.dart' show record, wavOf;
import '../speech/voice_download_test.dart' show wordsOf;

/// No look of the download card splits a word. All words are made up.
void main() {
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

  late DateTime now;
  late Speech speech;
  late AppLocalizations l10n;
  setUp(() => now = testNow());

  final card = find.byType(VoiceDownloadCard);

  /// Neither the bar nor the blot ever rests while a download runs.
  Future<void> settle(WidgetTester t) async {
    for (var i = 0; i < 12; i++) {
      await t.pump(const Duration(milliseconds: 50));
    }
  }

  /// Opens a lesson and brings its card to [look]. With [example] as the word or the title of the
  /// user in it.
  Future<void> open(
    WidgetTester t,
    String look, {
    required String locale,
    required double width,
    required double scale,
    int count = 200,
    String? example,
  }) async {
    FlutterSecureStorage.setMockInitialValues({'voice': 'google key-1'});
    l10n = lookupAppLocalizations(Locale(locale));
    final store = readyStore(now: () => now)
      ..setSetting(Setting.interfaceLanguage, locale);
    // Words with digits go one by one, the others in batches.
    final words = switch (look) {
      'part' => [example ?? 'aba 0', for (var i = 1; i < 10; i++) 'aba $i'],
      'done' => ['aba', 'ebe', 'ibi', 'aba 1'],
      _ => [for (var i = 1; i <= count; i++) 'aba $i'],
    };
    final lesson = store.createLesson(example ?? 'Lesson 1', [
      for (final word in words) ItemInput(word),
    ]);
    final other = store.createLesson('Lesson 2', const [ItemInput('ebe 1')]);
    final phone = FakePhoneVoice();

    http.Response good(int count) => voiceAnswer(
      count == 1
          ? null
          : wavOf(
              record([
                30,
                for (var i = 0; i < count; i++) ...[40, 50],
              ], rate: 1000),
              rate: 1000,
            ),
    );
    speech = testSpeech(
      store,
      now: () => now,
      respond: (request) async {
        // A check of the key has no words.
        if (!request.body.contains('"text"')) return http.Response('{}', 200);
        final sent = wordsOf(request);
        return switch (look) {
          'running' || 'other' => Completer<http.Response>().future,
          'waiting' || 'limit' => http.Response('', 429),
          'noNetwork' => throw http.ClientException('no network'),
          'wrongKey' => http.Response('', 403),
          'unfitModel' => http.Response('', 404),
          'noAnswer' => http.Response('', 500),
          'part' when words.indexOf(sent.first).isEven => http.Response(
            '',
            500,
          ),
          _ => good(sent.length),
        };
      },
    );
    await speech.setCloudOn(true);
    reduceMotion(t, true);
    await pumpApp(
      t,
      store: store,
      speech: speech,
      voice: phone,
      now: () => now,
      width: width,
      height: 3000,
      textScale: scale,
      home: LessonScreen(look == 'other' ? other : lesson),
    );
    if (look == 'noSpace') fillDisk();
    if (look != 'idle') speech.downloadLesson(lesson);
    await settle(t);
    if (look == 'waiting') {
      now = now.add(const Duration(seconds: 3));
      await t.pump(const Duration(seconds: 1));
    }
    if (look == 'limit') {
      now = now.add(const Duration(minutes: 1));
      await t.pump(const Duration(minutes: 1));
    }
    if (look == 'part' || look == 'done') {
      // Cutting works in an isolate, which needs real time.
      for (var i = 0; speech.download!.isRunning; i++) {
        expect(i, lessThan(5000), reason: 'it never ends');
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 1)),
        );
        await t.pump();
      }
    }
    await settle(t);
  }

  Future<void> close(WidgetTester t) async {
    speech.closeDownload();
    await t.pump(const Duration(minutes: 2));
  }

  List<RenderParagraph> texts(WidgetTester t) => t
      .renderObjectList<RenderParagraph>(
        find.descendant(of: card, matching: find.byType(RichText)),
      )
      .toList();

  /// What proves that the card has come to the look.
  Map<String, List<String>> marks(int count) => {
    'idle': [l10n.downloadAudio, l10n.countOf(0, count)],
    'other': [l10n.otherDownload, l10n.countOf(0, count)],
    'running': [l10n.downloadingAudio, '${l10n.countOf(0, count)}.'],
    'waiting': [l10n.waitingForGoogle, '${l10n.countOf(0, count)}.', ' 0:57.'],
    for (final reason in [
      'limit',
      'noNetwork',
      'wrongKey',
      'unfitModel',
      'noSpace',
    ])
      reason: [
        l10n.downloadStopped(reason),
        '${l10n.countOf(0, count)}.',
        l10n.continueDownload,
      ],
    'noAnswer': [
      l10n.downloadStopped('other'),
      '${l10n.countOf(0, count)}.',
      l10n.continueDownload,
    ],
    'part': [l10n.downloadPart, l10n.andMore(2), l10n.downloadRest],
    'done': [
      l10n.downloadDone,
      l10n.downloadDoneText,
      l10n.downloadedInBatches(3, 1, 1, 1),
    ],
  };

  const looks = [
    'idle',
    'other',
    'running',
    'waiting',
    'limit',
    'noNetwork',
    'wrongKey',
    'unfitModel',
    'noSpace',
    'noAnswer',
    'part',
    'done',
  ];

  for (final look in looks) {
    for (final locale in ['en', 'ru']) {
      for (final width in [320.0, 375.0]) {
        for (final scale in [1.0, 3.12]) {
          for (final count in [24, 200]) {
            // These have words of their own.
            if (count == 24 && (look == 'part' || look == 'done')) continue;
            testWidgets('$look: no word is split, $locale, $width pt, '
                'x$scale, words: $count', (t) async {
              await open(
                t,
                look,
                locale: locale,
                width: width,
                scale: scale,
                count: count,
              );
              final shown = texts(t);
              final all = shown.map((p) => p.text.toPlainText()).join('\n');
              for (final mark in marks(count)[look]!) {
                expect(all, contains(mark));
              }
              for (final p in shown) {
                final text = p.text.toPlainText();
                expect(
                  p.getMinIntrinsicWidth(double.infinity),
                  lessThanOrEqualTo(p.constraints.maxWidth),
                  reason: text,
                );
                expect(p.didExceedMaxLines, isFalse, reason: text);
                if (scale == 1) {
                  expect(p.textScaler.scale(10), 10, reason: text);
                }
              }
              expect(t.takeException(), isNull);
              await close(t);
            });
          }
        }
      }
    }
  }

  for (final look in ['other', 'part']) {
    for (final scale in [1.0, 3.12]) {
      testWidgets('$look: all 40 letters of the user are seen, x$scale', (
        t,
      ) async {
        await open(
          t,
          look,
          locale: 'ru',
          width: 320,
          scale: scale,
          example: longWord,
        );
        final p = texts(t)
            .firstWhere((p) => p.text.toPlainText().contains(longWord));
        expect(p.didExceedMaxLines, isFalse);
        expect(p.size.width, lessThanOrEqualTo(p.constraints.maxWidth));
        expect(
          p.textScaler.scale(AppText.sub.fontSize!),
          greaterThanOrEqualTo(AppText.minSize),
        );
        expect(t.takeException(), isNull);
        await close(t);
      });
    }
  }

  for (final locale in ['en', 'ru']) {
    testWidgets('the card is as high while it waits, $locale', (t) async {
      final heights = <double>{};
      for (final look in ['running', 'waiting']) {
        await open(t, look, locale: locale, width: 393, scale: 1);
        heights.add(t.getSize(card).height);
        await close(t);
        await t.pumpWidget(const SizedBox());
      }
      expect(heights, hasLength(1));
    });
  }
}
