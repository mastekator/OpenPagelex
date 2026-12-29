import 'package:flutter/cupertino.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openpagelex/data/models.dart';
import 'package:openpagelex/screens/review.dart';
import 'package:openpagelex/theme/theme.dart';
import 'package:openpagelex/widgets/app_button.dart';
import 'package:openpagelex/widgets/speak_button.dart';

import '../helpers.dart';

/// The learned word in the panel of the answer. Apart from the other tests of the review: a loaded
/// font stays until the file ends.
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

  final session = find.byType(ReviewScreen);
  Finder text(String text) =>
      find.descendant(of: session, matching: find.text(text));
  final answer = find.byElementPredicate(
    (element) => '${element.widget.runtimeType}' == '_AnswerWord',
    skipOffstage: false,
  );
  final say = find.byType(SpeakButton, skipOffstage: false);
  final sayAtWord = find.descendant(
    of: answer,
    matching: say,
    skipOffstage: false,
  );

  /// Answers the only card with [typed], or with "I don't know". With a [place] the right option
  /// stands there in a column, and the panel is short.
  Future<FakePhoneVoice> open(
    WidgetTester t,
    String term, {
    required double width,
    required double scale,
    double height = 640,
    int? place,
    bool isBold = false,
    bool hasVoice = true,
    String learning = 'xx',
    String? typed,
  }) async {
    final isShort = place != null;
    const others = [
      'sirope dolanu mirako vasu',
      'ibi dolanu mirako vasu',
      'obo dolanu mirako vasu',
    ];
    final store = newStore()
      ..setUpLanguages(learning: learning, hints: ['yy'])
      ..createLesson('Lesson 1', [
        ItemInput(term, translations: {'yy': 'one'}),
        if (isShort)
          for (final (i, other) in others.indexed)
            ItemInput(other, translations: {'yy': '$i'}),
      ]);
    for (final card in store.today(canSpeak: true).cards) {
      if (card.direction != (isShort ? Direction.recall : Direction.listen) ||
          isShort && card.item.term != term) {
        store.answer(card, correct: true, canSpeak: true);
      }
    }
    final voice = FakePhoneVoice(
      voices: [
        if (hasVoice) {...FakePhoneVoice.xaxa, 'language': learning},
      ],
    );
    await pumpApp(
      t,
      store: store,
      voice: voice,
      width: width,
      height: height,
      textScale: scale,
    );
    t.platformDispatcher.accessibilityFeaturesTestValue =
        FakeAccessibilityFeatures(reduceMotion: true, boldText: isBold);
    await t.pumpAndSettle();
    if (isShort) {
      await tapOn(t, find.widgetWithText(AppButton, 'Review'));
      double top(String option) =>
          t.getTopLeft(find.text(option, skipOffstage: false).first).dy;
      // The order is random.
      while (others.where((other) => top(other) < top(term)).length != place) {
        await tapOn(t, find.bySemanticsLabel('End session'));
        await tapOn(t, find.widgetWithText(AppButton, 'Review'));
      }
    } else {
      await tapOn(t, find.text('Lessons').last);
      await tapOn(t, find.text('Lesson 1'));
      await tapOn(t, find.widgetWithText(AppButton, 'Exercises'));
      await tapOn(t, startOf('Spelling'));
    }
    if (typed == null) {
      await tapOn(t, text('I don’t know'));
    } else {
      await t.enterText(find.byType(CupertinoTextField), typed);
      await t.pump();
      await tapOn(t, find.widgetWithText(AppButton, 'Check'));
    }
    await hearAnswer(t, voice);
    return voice;
  }

  RenderParagraph wordOf(WidgetTester t) => t.renderObject<RenderParagraph>(
    find
        .descendant(
          of: answer,
          matching: find.byType(RichText, skipOffstage: false),
          skipOffstage: false,
        )
        .first,
  );

  double sizeOf(RenderParagraph word) =>
      word.textScaler.scale(word.text.style!.fontSize!);

  bool isWhole(RenderParagraph paragraph) =>
      RegExp(r'\S+').allMatches(paragraph.text.toPlainText()).every((word) {
        final boxes = paragraph.getBoxesForSelection(
          TextSelection(baseOffset: word.start, extentOffset: word.end),
        );
        return {for (final box in boxes) box.top.round()}.length == 1;
      });

  Rect rectOf(RenderBox box) => box.localToGlobal(Offset.zero) & box.size;

  /// The button is under the word, at the edge where the word starts, and says it.
  Future<void> expectUnder(
    WidgetTester t,
    FakePhoneVoice voice,
    String term, {
    bool isRtl = false,
  }) async {
    final word = rectOf(wordOf(t)), button = t.getRect(sayAtWord);
    expect(button.top, greaterThanOrEqualTo(word.bottom));
    expect(
      isRtl ? button.right : button.left,
      moreOrLessEquals(isRtl ? word.right : word.left),
    );
    expect(button.width, moreOrLessEquals(Sizes.touch));
    expect(button.height, moreOrLessEquals(Sizes.touch));
    expect(
      find.bySemanticsLabel('Play: $term', skipOffstage: false),
      findsWidgets,
    );
    final spoken = voice.words.length;
    await tapOn(t, sayAtWord);
    expect(voice.words, hasLength(spoken + 1));
    expect(voice.words.last, contains(term));
    await voice.finished('spoken');
    await t.pumpAndSettle();
  }

  /// How large the word is: as before, as wide as the panel, or as its translation.
  void expectSize(WidgetTester t, String term, double scale, String size) {
    final word = wordOf(t);
    final full = AppText.word(term).fontSize! * scale;
    final least = AppText.sub.fontSize! * scale;
    final actual = sizeOf(word);
    expect(isWhole(word), size != 'least');
    switch (size) {
      case 'full':
        expect(actual, moreOrLessEquals(full));
      case 'least':
        expect(actual, moreOrLessEquals(least));
      case _:
        expect(actual, inExclusiveRange(least, full));
        final width = t.view.physicalSize.width - 2 * Space.s16;
        expect(word.size.width, inInclusiveRange(width - 4, width));
    }
  }

  const long = 'mirelosatodolanu';
  const phrase = 'ora fisherman lum';
  for (final (width, scale, term, size, isUnder) in [
    (320.0, 1.0, 'lumeta0', 'full', false),
    (320.0, 1.0, long, 'full', false),
    (320.0, 1.0, longWord, 'least', true),
    (320.0, 1.0, longPhrase, 'full', false),
    (320.0, 2.0, 'lumeta0', 'full', true),
    (320.0, 3.12, 'lumeta0', 'fit', true),
    (320.0, 3.12, phrase, 'fit', true),
    (320.0, 3.12, long, 'least', true),
    (320.0, 3.12, longWord, 'least', true),
    (320.0, 3.12, longPhrase, 'full', false),
    (393.0, 1.0, phrase, 'full', false),
    (393.0, 2.0, 'lumeta0', 'full', false),
    (393.0, 2.0, long, 'fit', true),
    (393.0, 3.12, 'lumeta0', 'fit', true),
    (402.0, 3.12, phrase, 'fit', true),
  ]) {
    testWidgets('$width, x$scale, "$term": $size size, the button is '
        '${isUnder ? 'under' : 'next to'} it', (t) async {
      final voice = await open(t, term, width: width, scale: scale);
      expectSize(t, term, scale, size);
      if (isUnder) {
        await expectUnder(t, voice, term);
      } else {
        final word = rectOf(wordOf(t)), button = t.getRect(sayAtWord);
        expect(button.left, moreOrLessEquals(word.right));
        expect(button.center.dy, moreOrLessEquals(word.center.dy, epsilon: 1));
      }
    });
  }

  testWidgets('bold text of the system is measured too', (t) async {
    final voice = await open(
      t,
      'lumeta0',
      width: 320,
      scale: 3.12,
      isBold: true,
    );
    expectSize(t, 'lumeta0', 3.12, 'fit');
    await expectUnder(t, voice, 'lumeta0');
  });

  testWidgets('without a voice the word fits the panel', (t) async {
    await open(t, 'lumeta0', width: 320, scale: 3.12, hasVoice: false);
    expect(say, findsNothing);
    expectSize(t, 'lumeta0', 3.12, 'fit');
  });

  testWidgets('a space shown as ⎵ joins the words', (t) async {
    final voice = await open(
      t,
      'ora lum',
      width: 320,
      scale: 3.12,
      typed: 'oralum',
    );
    expect(
      wordOf(t).text.toPlainText(includeSemanticsLabels: false),
      'ora⎵lum',
    );
    expect(isWhole(wordOf(t)), isTrue);
    await expectUnder(t, voice, 'ora lum');
  });

  testWidgets('from right to left the button is at the right edge', (t) async {
    final voice = await open(
      t,
      'lumeta0',
      width: 320,
      scale: 2,
      learning: 'zz-Aaaa',
    );
    await expectUnder(t, voice, 'lumeta0', isRtl: true);
  });

  for (final (width, scale, term, size) in [
    (320.0, 1.0, longWord, 'least'),
    (320.0, 2.0, 'lumeta0', 'full'),
    (393.0, 3.12, 'lumeta0', 'fit'),
  ]) {
    testWidgets('$width, x$scale, "$term", the question is out of sight: '
        'the button is seen at once', (t) async {
      var atTitle = 0, atWord = 0;
      for (var height = 480.0; height <= 1000; height += 40) {
        final voice = await open(
          t,
          term,
          width: width,
          height: height,
          scale: scale,
          // All of them in turn, the same every time.
          place: height ~/ 40 % 4,
        );
        // On a high screen the question may stay.
        if (answer.evaluate().isNotEmpty) {
          expectSize(t, term, scale, size);
          if (sayAtWord.evaluate().isEmpty) {
            atTitle++;
          } else {
            atWord++;
            expect(
              t.getRect(say).bottom,
              lessThan(t.getRect(find.widgetWithText(AppButton, 'Next')).top),
            );
            expect(say.hitTestable(), findsOneWidget);
            await expectUnder(t, voice, term);
          }
        }
        await t.pumpWidget(const SizedBox());
      }
      expect(atTitle, greaterThan(0));
      expect(atWord, greaterThan(0));
    });
  }
}
