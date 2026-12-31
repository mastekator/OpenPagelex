import 'dart:async';
import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:openpagelex/data/languages.dart';
import 'package:openpagelex/data/models.dart';
import 'package:openpagelex/l10n/app_localizations.dart';
import 'package:openpagelex/screens/batches_question.dart';
import 'package:openpagelex/screens/lesson.dart';
import 'package:openpagelex/screens/settings.dart';
import 'package:openpagelex/screens/texts_consent.dart';
import 'package:openpagelex/screens/voice.dart';
import 'package:openpagelex/speech/voice_request.dart';
import 'package:openpagelex/theme/theme.dart';
import 'package:openpagelex/widgets/app_page.dart';
import 'package:openpagelex/widgets/contents_list.dart';
import 'package:openpagelex/widgets/measure_text.dart';

import '../helpers.dart';

/// The lists of what is sent and the texts of both consents. All words are made up.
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

  AppLocalizations l10nOf(String locale) =>
      lookupAppLocalizations(Locale(locale));

  RenderParagraph paragraph(WidgetTester t, String text) =>
      t.renderObject<RenderParagraph>(
        find.byWidgetPredicate(
          (w) => w is RichText && w.text.toPlainText() == text,
        ),
      );

  double sizeOf(RenderParagraph p) => p.textScaler.scale(17);

  void expectWhole(RenderParagraph p) => expect(
    p.getMinIntrinsicWidth(double.infinity),
    lessThanOrEqualTo(p.constraints.maxWidth),
    reason: p.text.toPlainText(),
  );

  /// Opens [place] with a lesson of [words]. All lines are built there.
  Future<void> open(
    WidgetTester t,
    String place, {
    required String locale,
    required double width,
    required double scale,
    List<String> words = const ['aba'],
  }) async {
    FlutterSecureStorage.setMockInitialValues({
      if (place == 'download') 'voice': 'google key-1',
    });
    final l10n = l10nOf(locale);
    final store = readyStore()..setSetting(Setting.interfaceLanguage, locale);
    final lesson = store.createLesson('Lesson 1', [
      for (final word in words) ItemInput(word),
    ]);
    final phone = FakePhoneVoice();
    final speech = testSpeech(
      store,
      now: testNow,
      respond: (_) async => http.Response('{}', 200),
    );
    if (place == 'download') await speech.setCloudOn(true);
    reduceMotion(t, true);
    await pumpApp(
      t,
      store: store,
      speech: speech,
      voice: phone,
      width: width,
      height: 8000,
      textScale: scale,
      home: switch (place) {
        'words' => const VoiceScreen(back: 'Back'),
        'download' => LessonScreen(lesson),
        'copy' => const SettingsScreen(),
        _ => const SizedBox(),
      },
    );
    switch (place) {
      case 'words':
        await tapOn(t, find.text('Google Gemini'));
        await t.enterText(find.byType(CupertinoTextField), 'made-up-key');
        await t.pumpAndSettle();
        await tapOn(t, find.text(l10n.checkAndContinue));
      case 'texts':
        unawaited(
          askAboutTexts(t.element(find.byType(SizedBox).first), back: 'Back'),
        );
      case 'batches':
        unawaited(askAboutBatches(t.element(find.byType(SizedBox).first)));
      case 'download':
        await tapOn(t, find.text(l10n.downloadAudio));
      case 'copy':
        await tapOn(t, find.text(l10n.saveCopy));
    }
    await t.pumpAndSettle();
  }

  /// Everything that has to keep its words whole, as it is drawn.
  List<String> textsOf(
    String place,
    AppLocalizations l10n,
    List<String> words,
  ) {
    final language = l10n.sentLanguage(
      testLanguages['xx'].nameIn(l10n.localeName),
    );
    final word = testLanguages['xx'].isolate(words[0]);
    return switch (place) {
      'words' => [
        l10n.geminiConsent,
        l10n.geminiConsentTap(voiceBatchSize),
        l10n.geminiConsentLesson,
        '${l10n.sentWhenHeard}: $word',
        l10n.sentWhenTapped(voiceBatchSize),
        language,
        l10n.sentInstructionShort,
        l10n.notSentNotes,
        l10n.notSentTappedText,
        l10n.notSentLesson,
        l10n.notSentProgress,
        l10n.sentOnce,
      ],
      'texts' => [
        l10n.textsConsent(FittingText.iconMark),
        l10n.textsConsentOnce,
        l10n.sentText,
        l10n.sentSpeakers,
        language,
        l10n.sentInstruction,
        l10n.notSentTextWords,
        l10n.notSentTitles,
        l10n.notSentProgress,
        l10n.textSentOnce,
      ],
      'batches' => [
        l10n.severalWordsText(voiceBatchSize),
        l10n.sentLessonWords(voiceBatchSize),
        language,
        l10n.sentInstructionShort,
        l10n.notSentNotes,
        l10n.notSentTappedText,
        l10n.notSentLessonProgress,
        l10n.severalWordsOnlyTexts,
      ],
      'download' => [
        words.length == 1
            ? '${l10n.sentWord}: $word'
            : l10n.sentWords(words.length, voiceBatchSize),
        language,
        l10n.sentInstructionShort,
        l10n.notSentNotes,
        l10n.notSentLessonProgress,
      ],
      _ => [
        l10n.inFileLessons,
        l10n.inFileProgress,
        l10n.inFileSettings,
        l10n.notInFileDrafts,
        l10n.notInFileKeys,
        l10n.notInFilePhotos,
      ],
    };
  }

  for (final (place, words) in [
    ('words', ['aba']),
    ('texts', ['aba']),
    ('batches', ['aba']),
    ('download', ['aba']),
    ('download', ['aba', 'ebe']),
    ('copy', ['aba']),
  ]) {
    for (final locale in ['en', 'ru']) {
      for (final width in [320.0, 393.0]) {
        for (final scale in [1.0, 3.12]) {
          testWidgets('$place, words: ${words.length}: no word is split, '
              '$locale, $width pt, x$scale', (t) async {
            await open(
              t,
              place,
              locale: locale,
              width: width,
              scale: scale,
              words: words,
            );
            for (final text in textsOf(place, l10nOf(locale), words)) {
              final p = paragraph(t, text);
              expectWhole(p);
              if (scale == 1) expect(sizeOf(p), 17, reason: text);
            }
          });
        }
      }
    }
  }

  for (final (name, word) in [('a word', longWord), ('a phrase', longPhrase)]) {
    for (final place in ['words', 'download']) {
      testWidgets('$place: $name as the example stays whole', (t) async {
        await open(
          t,
          place,
          locale: 'ru',
          width: 320,
          scale: 3.12,
          words: [word],
        );
        final p = paragraph(
          t,
          textsOf(place, l10nOf('ru'), [
            word,
          ]).firstWhere((text) => text.contains(word)),
        );
        expectWhole(p);
        expect(sizeOf(p), greaterThanOrEqualTo(AppText.minSize));
      });
    }
  }

  /// A list alone, on a page.
  Future<void> show(
    WidgetTester t,
    String line, {
    Example? example,
    double width = 320,
  }) => pumpApp(
    t,
    width: width,
    height: 8000,
    textScale: 3.12,
    home: AppPage(
      title: 'Page',
      children: [
        ContentsList('List', included: true, example: example, [line, 'Ebe']),
      ],
    ),
  );

  for (final width in [320.0, 393.0]) {
    testWidgets('names of languages are not split, $width pt', (t) async {
      final names = Languages.parse(
        File('assets/languages.json').readAsStringSync(),
      ).all.map((l) => l.nameIn('ru'));
      expect(names, isNotEmpty);
      for (final name in [...names, longWord]) {
        final line = l10nOf('ru').sentLanguage(name);
        await show(t, line, width: width);
        final p = paragraph(t, line);
        // A name with a hyphen may go on in the next line.
        if (!name.contains('-')) expectWhole(p);
        expect(p.didExceedMaxLines, isFalse);
      }
    });
  }

  testWidgets('the example keeps its language, direction and weight', (
    t,
  ) async {
    final language = testLanguages['zz-Aaaa'];
    await show(t, 'Word', example: (word: 'abababababab', language: language));
    final p = paragraph(t, 'Word: \u2067abababababab\u2069');
    expectWhole(p);
    expect(p.textDirection, TextDirection.ltr, reason: 'of the line');
    TextSpan? example;
    p.text.visitChildren((span) {
      if (span is TextSpan && (span.text ?? '').contains('abab')) {
        example = span;
      }
      return example == null;
    });
    expect(example!.locale, language.locale);
    expect(example!.style!.fontWeight, FontWeight.w600);
    expect(find.text('Ebe'), findsOneWidget, reason: 'only in the first line');
  });
}
