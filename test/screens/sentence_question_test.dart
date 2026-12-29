import 'dart:math';

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openpagelex/data/models.dart';
import 'package:openpagelex/data/store.dart';
import 'package:openpagelex/ink/ink_body.dart';
import 'package:openpagelex/ink/ink_stage.dart';
import 'package:openpagelex/screens/review.dart';
import 'package:openpagelex/theme/theme.dart';
import 'package:openpagelex/widgets/app_button.dart';
import 'package:openpagelex/widgets/app_field.dart';
import 'package:openpagelex/widgets/app_icon.dart';
import 'package:openpagelex/widgets/ink_cover.dart';
import 'package:openpagelex/widgets/mark_painter.dart';
import 'package:openpagelex/widgets/sentence_card.dart';
import 'package:openpagelex/widgets/speak_button.dart';
import 'package:sqlite3/sqlite3.dart' show sqlite3;

import '../helpers.dart';

/// A question with a sentence. Apart from the other tests of the review: a loaded font stays until
/// the file ends.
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

  // All words are made up. The first one is asked.
  const grid = [
    ItemInput('mirelo', translations: {'yy': 'гость', 'zz-Aaaa': 'guest'}),
    ItemInput('ibi', translations: {'yy': 'река', 'zz-Aaaa': 'river'}),
    ItemInput('obo', translations: {'yy': 'дом', 'zz-Aaaa': 'house'}),
    ItemInput('ulu', translations: {'yy': 'лес', 'zz-Aaaa': 'wood'}),
  ];
  const oneLine = [
    ItemInput(
      'mirelo',
      translations: {'yy': 'путешественник', 'zz-Aaaa': 'traveller'},
    ),
    ItemInput('ibi', translations: {'yy': 'река', 'zz-Aaaa': 'river'}),
    ItemInput('obo', translations: {'yy': 'дом', 'zz-Aaaa': 'house'}),
    ItemInput(
      'ulu',
      translations: {'yy': 'тот, кто ждёт у старых ворот', 'zz-Aaaa': 'guard'},
    ),
  ];
  const twoLines = [
    ItemInput(
      'mirelo',
      translations: {
        'yy': 'человек, который недавно приехал в город',
        'zz-Aaaa': 'a person who has just come to live here',
      },
    ),
    ItemInput(
      'ibi',
      translations: {
        'yy': 'бежать за автобусом, который уже уехал',
        'zz-Aaaa': 'to run after a bus',
      },
    ),
    ItemInput(
      'obo',
      translations: {
        'yy': 'сушить мокрую одежду на заднем дворе',
        'zz-Aaaa': 'to dry clothes',
      },
    ),
    ItemInput(
      'ulu',
      translations: {
        'yy': 'переходить мост, держа в руке зонт',
        'zz-Aaaa': 'to cross a bridge',
      },
    ),
  ];
  // 85 characters, three lines on a usual phone.
  const long =
      'Sato mirelo lumeta sirope dolanu vire kasomi tule ramuka nori vasu ibidola teku rano.';
  const longTranslation =
      'Гость долго стоит перед тем старым домом, потому что ещё никого здесь не знает.';

  final session = find.byType(ReviewScreen);
  final next = find.widgetWithText(AppButton, 'Next');
  Finder inSession(Finder finder) =>
      find.descendant(of: session, matching: finder);
  Finder text(String text) => inSession(find.text(text));
  final card = inSession(find.byType(SentenceCard));
  final translation = inSession(find.byType(InkCover));
  final say = inSession(find.byType(SpeakButton));
  RenderParagraph sentence(WidgetTester t) => t.renderObject(
    find.descendant(of: card, matching: find.byType(RichText)).first,
  );
  ScrollPosition page(WidgetTester t) => t
      .state<ScrollableState>(inSession(find.byType(Scrollable)).first)
      .position;
  double barOf(WidgetTester t) => t.view.padding.top + Sizes.navBar;

  /// Adds a text of one sentence where the first word is marked.
  void addSentence(
    Store store,
    int lesson,
    String body, {
    String translation = longTranslation,
    String language = 'yy',
  }) => store.addText(
    lesson,
    LessonText(
      title: '',
      body: body,
      translation: translation,
      translationLanguage: language,
      length: TextLength.short,
      used: 1,
      total: 4,
      sentences: [
        Sentence(
          line: 0,
          body: body,
          translation: translation,
          words: [store.items(lesson).first],
        ),
      ],
    ),
  );

  /// A store where only the question about the first of [words] is left for today.
  Store storeOf(
    List<ItemInput> words, {
    String body = long,
    String translation = longTranslation,
    String language = 'yy',
    String learning = 'xx',
    List<String> hints = const ['yy', 'zz-Aaaa'],
    Direction direction = Direction.recognize,
    bool isTyped = false,
  }) {
    final db = sqlite3.openInMemory();
    final store = newStore(db: db)
      ..setUpLanguages(learning: learning, hints: hints);
    final lesson = store.createLesson('Lesson 1', words);
    addSentence(
      store,
      lesson,
      body,
      translation: translation,
      language: language,
    );
    for (final card in store.today(canSpeak: true).cards) {
      if (card.direction != direction || card.item.term != words.first.term) {
        store.answer(card, correct: true, canSpeak: true);
      }
    }
    if (isTyped) db.execute('UPDATE card SET streak = 4');
    return store;
  }

  late FakePhoneVoice phone;

  Future<FakePhoneVoice> open(
    WidgetTester t,
    Store store, {
    double width = 393,
    double height = 852,
    double scale = 1,
  }) async {
    final voice = phone = FakePhoneVoice();
    await pumpApp(
      t,
      store: store,
      voice: voice,
      width: width,
      height: height,
      textScale: scale,
      respond: (_) => throw StateError('A review asked the AI'),
    );
    // A phone with a home button has only a status bar.
    final insets = width == 393
        ? const FakeViewPadding(top: 59, bottom: 34)
        : const FakeViewPadding(top: 20);
    t.view
      ..padding = insets
      ..viewPadding = insets;
    await tapOn(t, find.widgetWithText(AppButton, 'Review'));
    return voice;
  }

  Finder optionOf(ItemInput word) => find
      .ancestor(
        of: text(word.translations['yy']!).first,
        matching: find.byType(Container),
      )
      .first;

  /// The top of every option on the page, wherever it is scrolled.
  List<double> tops(WidgetTester t, List<ItemInput> words) => [
    for (final word in words) t.getRect(optionOf(word)).top + page(t).pixels,
  ];

  /// Whether the panel plays the word itself.
  bool isSayInPanel(WidgetTester t) => say.evaluate().any(
    (button) =>
        t.getTopLeft(find.byWidget(button.widget)).dy > t.getRect(card).bottom,
  );

  double cueOpacity(WidgetTester t, String cue) => t
      .widget<AnimatedOpacity>(
        find
            .ancestor(of: text(cue), matching: find.byType(AnimatedOpacity))
            .first,
      )
      .opacity;

  testWidgets('the word is highlighted in all its places and played alone', (
    t,
  ) async {
    // The first letter has a separate accent: it is one character of two units.
    const body = 'E\u0301sa mirelo, mirelo!';
    final voice = await open(t, storeOf(grid, body: body));
    expect(text('What does the highlighted word mean?'), findsOneWidget);
    final painter = t
        .widgetList<CustomPaint>(
          find.descendant(of: card, matching: find.byType(CustomPaint)),
        )
        .map((paint) => paint.painter)
        .whereType<MarkPainter>()
        .single;
    expect(
      [for (final mark in painter.marks) mark.range.textInside(body)],
      ['mirelo', 'mirelo'],
    );
    expect(painter.underline, lightColors.onMark);
    // By itself, then after a tap.
    expect(
      [voice.words, voice.quiet],
      [
        ['mirelo'],
        [true],
      ],
    );
    await voice.finished('spoken');
    await t.tap(say);
    await t.pump();
    expect(
      [voice.words, voice.quiet],
      [
        ['mirelo', 'mirelo'],
        [true, false],
      ],
    );
    await voice.finished('spoken');
    await t.pumpAndSettle();
  });

  testWidgets('a phrase is called so', (t) async {
    const words = [
      ItemInput('mirelo sato', translations: {'yy': 'гость'}),
      ItemInput('ibi', translations: {'yy': 'река'}),
    ];
    await open(t, storeOf(words, body: 'Ebe mirelo sato.', hints: ['yy']));
    expect(text('What does the highlighted phrase mean?'), findsOneWidget);
  });

  testWidgets('a screen reader: languages, "highlighted", no translation '
      'until the answer', (t) async {
    final semantics = t.ensureSemantics();
    const body = 'E\u0301sa mirelo!';
    await open(t, storeOf(grid, body: body));
    expect(readingOrder(t).join(), isNot(contains(longTranslation)));
    final node = t.semantics.simulatedAccessibilityTraversal().firstWhere(
      (node) => node.label.contains('mirelo!'),
    );
    expect(node.label, contains('highlighted: mirelo!'));
    expect(node.label, startsWith('What does the highlighted word mean?'));
    final spoken = {
      for (final attribute
          in node.attributedLabel.attributes.whereType<LocaleStringAttribute>())
        attribute.range.textInside(node.label): attribute.locale
            .toLanguageTag(),
    };
    expect(spoken, {
      'E\u0301sa ': 'xx',
      'highlighted: ': 'en',
      'mirelo': 'xx',
      '!': 'xx',
    });

    await tapOn(t, text('I don’t know'));
    final order = [
      for (final label in readingOrder(t))
        label.replaceAll(RegExp('[\u2066-\u2069]'), ''),
    ];
    expect(order.skip(order.indexOf('Here it is')), [
      'Here it is',
      'This word will come back in this session.',
      'mirelo',
      if (order.where((label) => label == 'Play: mirelo').length > 1)
        'Play: mirelo',
      'Yoyo',
      'гость',
      'Zuzu',
      'guest',
      'Sentence translation: $longTranslation',
      'Next',
    ]);
    semantics.dispose();
  });

  for (final (name, words) in [
    ('a grid', grid),
    ('one line', oneLine),
    ('two lines', twoLines),
  ]) {
    for (final (answer, title) in [
      (0, 'Correct!'),
      (1, 'Incorrect'),
      (null, 'Here it is'),
    ]) {
      testWidgets('$name, "$title": the sentence, its translation and the '
          'title are seen', (t) async {
        await open(t, storeOf(words));
        final before = tops(t, words);
        await t.tap(
          answer == null
              ? text('I don’t know')
              : text(words[answer].translations['yy']!),
        );
        await t.pumpAndSettle();
        expect(tops(t, words), [
          for (final top in before) moreOrLessEquals(top, epsilon: .01),
        ]);
        final bar = barOf(t), button = t.getRect(next).top;
        expect(t.getRect(card).top + Sizes.sentenceTop, greaterThan(bar - .01));
        expect(t.getRect(translation).bottom, lessThan(button));
        expect(t.getRect(text(title)).bottom, lessThanOrEqualTo(button - 16));
        if (words != twoLines) {
          expect(page(t).pixels, page(t).maxScrollExtent, reason: 'all fits');
        }
        // Always one button in sight.
        expect(
          say.evaluate().where((button) {
            final rect = t.getRect(find.byWidget(button.widget));
            return rect.top >= bar;
          }),
          hasLength(1),
        );
      });
    }
  }

  for (final (width, height, words, isFull) in [
    (375.0, 667.0, grid, false),
    (375.0, 667.0, twoLines, true),
    (320.0, 568.0, grid, true),
    (320.0, 568.0, twoLines, true),
  ]) {
    testWidgets('$width x $height, ${words == grid ? 'grid' : 'column'}: '
        '${isFull ? 'the panel has everything' : 'the sentence is seen'}', (
      t,
    ) async {
      // The test font is wider than a real one: here are as many lines as a real phone has.
      await open(
        t,
        storeOf(words, translation: longTranslation.substring(0, 54)),
        width: width,
        height: height,
      );
      if (width == 375) {
        final line = AppText.sentence.fontSize! * AppText.sentence.height!;
        expect((sentence(t).size.height / line).round(), 4);
        expect(t.getSize(translation).height, closeTo(41, 1));
      }
      await t.tap(text('I don’t know'));
      await t.pumpAndSettle();
      final top = t.getRect(card).top + Sizes.sentenceTop;
      expect(top, isFull ? lessThan(barOf(t)) : greaterThan(barOf(t) - .01));
      expect(isSayInPanel(t), isTrue);
      final title = t.getCenter(text('Here it is')).dy;
      final button = t.getCenter(say.last).dy;
      // In a column the line of the word may be out of sight: the order is random.
      if (words == grid) {
        expect((button - title).abs(), isFull ? greaterThan(20) : lessThan(12));
      }
      expect(
        t
            .getRect(
              inSession(
                find.byWidgetPredicate(
                  (widget) => widget is Blot && widget.who == Ink.blot,
                ),
              ),
            )
            .top,
        greaterThan(
          [for (final word in words) t.getRect(optionOf(word)).bottom]
              .reduce(max),
        ),
        reason: 'the blot stays clear of the options',
      );
    });
  }

  testWidgets('375 x 667, a grid: the text fades up to the title, "More" leads '
      'to the end', (t) async {
    await open(t, storeOf(grid), width: 375, height: 667);
    await t.tap(text('I don’t know'));
    await t.pumpAndSettle();
    expect(moreTag(), findsOneWidget);
    final fade = t.getRect(fadeOverButton);
    expect(fade.bottom, closeTo(t.getRect(next).top - 8, .01));
    expect(fade.height, inInclusiveRange(8, 36));
    expect(
      fade.top,
      greaterThanOrEqualTo(t.getRect(text('Here it is')).bottom - .01),
    );
    await t.tap(moreTag());
    await t.pumpAndSettle();
    expect(moreTag(), findsNothing);
    expect(page(t).pixels, page(t).maxScrollExtent);
    expect(
      t.getRect(text('This word will come back in this session.')).bottom,
      lessThanOrEqualTo(t.getRect(next).top - 8),
    );
  });

  for (final (width, height, scale, top, words) in [
    (375.0, 667.0, 1.3, 20.0, grid),
    // Four options of two lines leave no room for the status bar as well.
    (320.0, 568.0, 1.0, 0.0, twoLines),
    (320.0, 568.0, 1.0, 20.0, [...twoLines.take(2), grid[2], grid[3]]),
  ]) {
    testWidgets('$width x $height, x$scale, $top over it, the first is right: '
        'the word can be played without scrolling', (t) async {
      final semantics = t.ensureSemantics();
      final store = storeOf(words);
      bool isFirst() {
        final first = t.getTopLeft(optionOf(words.first));
        return words.every((word) {
          final place = t.getTopLeft(optionOf(word));
          return place.dy >= first.dy - 1 && place.dx >= first.dx - 1;
        });
      }

      final voice = await open(
        t,
        store,
        width: width,
        height: height,
        scale: scale,
      );
      final insets = FakeViewPadding(top: top);
      t.view
        ..padding = insets
        ..viewPadding = insets;
      await t.pumpAndSettle();
      while (!isFirst()) {
        await tapOn(t, find.bySemanticsLabel('End session'));
        await tapOn(t, find.widgetWithText(AppButton, 'Review'));
      }
      await t.tap(text(words.first.translations['yy']!));
      await t.pumpAndSettle();
      final title = t.getRect(text('Correct!'));
      expect(t.getCenter(say.last).dy, closeTo(title.center.dy, 12));
      // The picture in it, not its touch area.
      expect(
        t
            .getRect(
              find.descendant(of: say.last, matching: find.byType(AppIcon)),
            )
            .bottom,
        lessThan(t.getRect(next).top),
      );
      expect(
        readingOrder(t)
            .skipWhile((label) => label != 'Correct!')
            .where((label) => label == 'Play: mirelo'),
        hasLength(1),
      );
      final from = page(t).pixels;
      final before = voice.words.length;
      await t.tap(say.last);
      await t.pump();
      expect(voice.words.skip(before), ['mirelo']);
      await voice.finished('spoken');
      await t.pumpAndSettle();
      expect(page(t).pixels, from);
      semantics.dispose();
    });
  }

  testWidgets('no room for the blot under a grid: it is behind the button', (
    t,
  ) async {
    final blot = inSession(
      find.byWidgetPredicate(
        (widget) => widget is Blot && widget.who == Ink.blot,
      ),
    );
    for (final (height, size) in [(852.0, Sizes.answerBlot), (600.0, 50.0)]) {
      await open(t, storeOf(grid), height: height);
      expect(t.getSize(blot).width, size);
      await t.pumpWidget(const SizedBox());
    }
  });

  testWidgets('the button stays in the panel when the page is scrolled back, '
      'the row is seen again', (t) async {
    await open(t, storeOf(twoLines));
    double opacity() => cueOpacity(t, 'What does the highlighted word mean?');
    expect(opacity(), 1);
    expect(isSayInPanel(t), isFalse);
    await t.tap(text('I don’t know'));
    await t.pumpAndSettle();
    expect(opacity(), 0);
    expect(isSayInPanel(t), isTrue);
    page(t).jumpTo(0);
    await t.pumpAndSettle();
    expect(opacity(), 1);
    expect(isSayInPanel(t), isTrue);
  });

  testWidgets('the tail of the card fades together with the row', (t) async {
    await open(t, storeOf(twoLines));
    reduceMotion(t, false);
    await t.pumpAndSettle();
    final tail = inSession(
      find.byWidgetPredicate(
        (widget) =>
            widget is CustomPaint && widget.painter is SentenceTailPainter,
      ),
    );
    double opacityOver(Finder finder) => t
        .widget<FadeTransition>(
          find
              .ancestor(of: finder, matching: find.byType(FadeTransition))
              .first,
        )
        .opacity
        .value;
    final row = text('What does the highlighted word mean?');
    expect(opacityOver(tail), 1);
    await t.tap(text('I don’t know'));
    final seen = <double>{};
    for (var i = 0; i < 100; i++) {
      await t.pump(const Duration(milliseconds: 16));
      expect(opacityOver(tail), opacityOver(row));
      seen.add(opacityOver(tail));
    }
    expect(seen.length, greaterThan(4), reason: 'it is not cut at once');
    expect(opacityOver(tail), 0);
    page(t).jumpTo(0);
    await t.pumpAndSettle();
    expect(opacityOver(tail), 1);
  });

  testWidgets('a screen reader: a button that is not seen is left out only if '
      'the panel has another one', (t) async {
    final semantics = t.ensureSemantics();
    const question = 'What does the highlighted word mean?';
    List<SemanticsNode> buttons() => [
      for (final node in t.semantics.simulatedAccessibilityTraversal())
        if (node.label == 'Play: mirelo') node,
    ];
    void expectButtons(int count) {
      expect(buttons(), hasLength(count));
      for (final node in buttons()) {
        expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
      }
    }

    // Before the answer there is no other button.
    await open(t, storeOf(twoLines), width: 320, height: 568);
    page(t).jumpTo(page(t).maxScrollExtent);
    await t.pumpAndSettle();
    expect(cueOpacity(t, question), 0);
    expectButtons(1);
    await t.pumpWidget(const SizedBox());

    // On a usual phone the row is still partly on the page after the answer.
    await open(t, storeOf(twoLines));
    await t.tap(text('I don’t know'));
    await t.pumpAndSettle();
    expect(cueOpacity(t, question), 0);
    expect(isSayInPanel(t), isTrue);
    expectButtons(1);
    expect(
      readingOrder(t).join(),
      allOf(contains(question), contains('highlighted: mirelo')),
    );
    page(t).jumpTo(0);
    await t.pumpAndSettle();
    // Both are seen.
    expect(cueOpacity(t, question), 1);
    expectButtons(2);
    await t.pumpWidget(const SizedBox());

    // One column: only there the question fades.
    final longTerms = [
      twoLines.first,
      for (final word in twoLines.skip(1))
        ItemInput(
          '${word.term} sirope dolanu vire kasomi tule',
          translations: word.translations,
        ),
    ];
    // "Recall" has its only button in the panel, "Listen" in the question.
    for (final (direction, words, question, width, height) in [
      (Direction.recall, longTerms, 'How do you say this?', 320.0, 568.0),
      (Direction.listen, twoLines, 'What does this word mean?', 375.0, 740.0),
    ]) {
      final voice = await open(
        t,
        // The text does not have the word, so the question has no sentence.
        storeOf(words, direction: direction, body: 'Ebe.'),
        width: width,
        height: height,
      );
      if (direction == Direction.listen) await voice.finished('spoken');
      await t.pumpAndSettle();
      await t.tap(text('I don’t know'));
      await t.pumpAndSettle();
      if (direction == Direction.recall) await voice.finished('spoken');
      page(t).jumpTo(page(t).maxScrollExtent);
      await t.pumpAndSettle();
      expect(cueOpacity(t, question), 0, reason: question);
      expectButtons(1);
      await t.pumpWidget(const SizedBox());
    }
    semantics.dispose();
  });

  testWidgets('short: nothing moves and there is one button', (t) async {
    await open(t, storeOf(grid, body: 'Ebe mirelo.', translation: 'Гость.'));
    await t.tap(text('I don’t know'));
    await t.pumpAndSettle();
    expect(page(t).pixels, 0);
    expect(say, findsOneWidget);
    expect(isSayInPanel(t), isFalse);
    // The last line of the grid.
    expect(
      t.getTopLeft(text('This word will come back in this session.')).dy,
      greaterThan(t.getRect(text('guest').last).bottom - 1),
    );
  });

  testWidgets('no translation if its language was removed', (t) async {
    final store = storeOf(grid, language: 'zz-Aaaa')
      ..removeHintLanguage('zz-Aaaa');
    await open(t, store);
    expect(card, findsOneWidget);
    expect(translation, findsNothing);
    await tapOn(t, text('I don’t know'));
    expect(find.textContaining('Sentence translation'), findsNothing);
  });

  for (final (scale, isInCard) in [(1.3, true), (1.35, false)]) {
    testWidgets('x$scale: the translation is in the '
        '${isInCard ? 'card' : 'panel'}', (t) async {
      await open(t, storeOf(grid), scale: scale);
      expect(translation, isInCard ? findsOneWidget : findsNothing);
      await tapOn(t, text('I don’t know'));
      final line = inSession(find.textContaining('Sentence translation:'));
      final isSeen = !t.any(
        find.ancestor(
          of: line,
          matching: find.byWidgetPredicate(
            (widget) => widget is Opacity && widget.opacity == 0,
          ),
        ),
      );
      expect(isSeen, !isInCard);
    });
  }

  testWidgets('the ink leaves after the answer, at once with reduced motion', (
    t,
  ) async {
    double shown() => t
        .widget<FadeTransition>(
          find.descendant(
            of: translation,
            matching: find.byType(FadeTransition),
          ),
        )
        .opacity
        .value;
    for (final isReduced in [false, true]) {
      await open(t, storeOf(grid));
      reduceMotion(t, isReduced);
      await t.pump();
      expect(shown(), 0);
      await t.tap(translation);
      await t.pump(const Duration(seconds: 1));
      expect(shown(), 0, reason: 'a tap does not open it');
      await t.tap(text('I don’t know'));
      await t.pump();
      expect(shown(), isReduced ? 1 : 0);
      await t.pump();
      await t.pump(const Duration(milliseconds: 520));
      expect(shown(), 1);
      await t.pump(const Duration(seconds: 2));
      await t.pumpWidget(const SizedBox());
    }
  });

  testWidgets('a mistake brings the word back without a sentence; a restart '
      'keeps the question', (t) async {
    final store = storeOf(grid);
    await open(t, store);
    final body = sentence(t).text.toPlainText(includeSemanticsLabels: false);
    await t.pumpWidget(const SizedBox());
    await open(t, store);
    expect(sentence(t).text.toPlainText(includeSemanticsLabels: false), body);
    await tapOn(t, text('река'));
    await tapOn(t, next);
    expect(card, findsNothing);
    expect(text('What does this mean?'), findsOneWidget);
    expect(text('mirelo'), findsOneWidget);
  });

  testWidgets('a session with a sentence sends nothing to the AI', (t) async {
    // Without a key a request would stop before the network.
    FlutterSecureStorage.setMockInitialValues({'google': 'key-1'});
    addTearDown(() => FlutterSecureStorage.setMockInitialValues({}));
    var requests = 0;
    await pumpApp(
      t,
      store: storeOf(grid),
      voice: FakePhoneVoice(),
      respond: (_) {
        requests++;
        throw StateError('A review asked the AI');
      },
    );
    await tapOn(t, find.widgetWithText(AppButton, 'Review'));
    expect(card, findsOneWidget);
    await tapOn(t, text('река'));
    await tapOn(t, next);
    await tapOn(t, text('гость'));
    await tapOn(t, next);
    expect(session, findsNothing);
    expect(requests, 0);
  });

  testWidgets('"Listen" and an exercise have no sentence', (t) async {
    final voice = await open(t, storeOf(grid, direction: Direction.listen));
    await voice.finished('spoken');
    expect(text('What does this word mean?'), findsOneWidget);
    expect(card, findsNothing);
    await t.pumpWidget(const SizedBox());

    // The cards of "Spelling" are those of "Recall", and there is a sentence for them.
    final store = storeOf(grid, direction: Direction.recall);
    expect(
      store.sentenceFor(store.today(canSpeak: true).cards.single),
      isNotNull,
    );
    await pumpApp(t, store: store);
    await tapOn(t, find.text('Lessons').last);
    await tapOn(t, find.text('Lesson 1'));
    await tapOn(t, find.widgetWithText(AppButton, 'Exercises'));
    await tapOn(t, startOf('Spelling'));
    expect(session, findsOneWidget);
    expect(card, findsNothing);
    expect(inSession(find.textContaining('Type it in')), findsOneWidget);
  });

  group('"Recall": the word is missing', () {
    /// Options in one column, in one line each and in two.
    List<ItemInput> column(String tail) => [
      grid.first,
      for (final word in grid.skip(1))
        ItemInput('${word.term} $tail', translations: word.translations),
    ];
    final columnOneLine = column('sirope dolanu vire teku');
    final columnTwoLines = column('sirope dolanu vire teku kasomi tule ramuka');
    final field = inSession(find.byType(AppField));
    final check = find.widgetWithText(AppButton, 'Check');

    Store recall(
      List<ItemInput> words, {
      String body = long,
      String translation = longTranslation,
      String language = 'yy',
      bool isTyped = false,
    }) => storeOf(
      words,
      body: body,
      translation: translation,
      language: language,
      direction: Direction.recall,
      isTyped: isTyped,
    );

    /// The room for ink in the sentence, one in a line at most.
    List<Rect> gaps(WidgetTester t) {
      final paragraph = sentence(t);
      final all = paragraph.text.toPlainText(includeSemanticsLabels: false);
      return [
        for (final (i, char) in all.split('').indexed)
          // Before it there is one without any room.
          if (char == '\u3012' && i > 0 && all[i - 1] == '\u2060')
            ...textLines(paragraph, TextRange(start: i, end: i + 1)),
      ];
    }

    /// The options, without the word in the sentence and in the panel.
    Finder option(ItemInput word) => find
        .ancestor(of: text(word.term).last, matching: find.byType(Container))
        .first;

    String label(WidgetTester t) => t.semantics
        .simulatedAccessibilityTraversal()
        .map(
          (node) =>
              node.label.replaceAll(RegExp('[\u2066-\u2069\u202A-\u202E]'), ''),
        )
        .firstWhere((label) => label.contains('Ebe'));

    /// The answer sounds by itself.
    Future<void> answer(WidgetTester t, Finder button) async {
      await scrollTo(t, button);
      await t.tap(button.hitTestable());
      await t.pumpAndSettle();
      await hearAnswer(t, phone);
    }

    Future<void> typeIn(WidgetTester t, String typed) async {
      await t.enterText(find.byType(EditableText), typed);
      await t.pump();
      await answer(t, check);
    }

    testWidgets('the ink has one width for any word and covers all places', (
      t,
    ) async {
      final widths = <double>{};
      for (final term in ['mu', 'mirelo', longWord]) {
        await open(
          t,
          recall([
            ItemInput(term, translations: grid.first.translations),
            ...grid.skip(1),
          ], body: 'Ebe $term, $term!'),
        );
        expect(text('What’s missing?'), findsOneWidget);
        expect(gaps(t), hasLength(2));
        widths.addAll([for (final gap in gaps(t)) gap.width]);
        expect(
          sentence(t).text.toPlainText(includeSemanticsLabels: false),
          'Ebe \u3012\u2060\u3012, \u3012\u2060\u3012!',
        );
        await t.pumpWidget(const SizedBox());
      }
      // 3.5 of the text size and the room on both sides.
      expect(widths, everyElement(moreOrLessEquals(20.4 * 3.7, epsilon: .1)));
    });

    testWidgets('a line never ends between the ink and a point', (t) async {
      for (final (before, after) in [('', '.'), ('', '…'), ('(', ')')]) {
        for (var width = 320.0; width < 480; width += 7) {
          await open(
            t,
            recall(grid, body: 'Sato lumeta vasu ${before}mirelo$after Teku.'),
            width: width,
          );
          final paragraph = sentence(t);
          final all = paragraph.text.toPlainText(includeSemanticsLabels: false);
          final place = all.lastIndexOf('\u3012');
          double top(int i) => paragraph
              .getBoxesForSelection(
                TextSelection(baseOffset: i, extentOffset: i + 1),
              )
              .first
              .top;
          final gap = gaps(t).single;
          for (final i in [place + 1, if (before != '') place - 3]) {
            expect(
              (top(i) - gap.bottom).abs(),
              lessThan(AppText.sentence.fontSize! * 1.45),
              reason: '$before$after at $width',
            );
          }
          await t.pumpWidget(const SizedBox());
        }
      }
    });

    for (final width in [320.0, 393.0]) {
      for (final scale in [1.0, 2.2, 3.1]) {
        testWidgets('$width, x$scale: at the start of a line the ink is at its '
            'very edge, and the point after it is on the card', (t) async {
          const arabic = [
            ItemInput('ملوتي', translations: {'yy': 'гость'}),
            ItemInput('سيروب', translations: {'yy': 'река'}),
          ];
          for (final isArabic in [false, true]) {
            var wrapped = 0;
            for (var count = 0; count < 9; count++) {
              await open(
                t,
                storeOf(
                  isArabic ? arabic : grid,
                  body: isArabic
                      ? '${'كاسو ' * count}ملوتي، دولان.'
                      : '${'sato ' * count}mirelo, vire.',
                  learning: isArabic ? 'zz-Aaaa' : 'xx',
                  hints: ['yy'],
                  direction: Direction.recall,
                ),
                width: width,
                scale: scale,
              );
              final paragraph = sentence(t);
              final place = paragraph.text
                  .toPlainText(includeSemanticsLabels: false)
                  .lastIndexOf('\u3012');
              Rect at(int i) =>
                  textLines(paragraph, TextRange(start: i, end: i + 1)).single;
              final gap = at(place), point = at(place + 1);
              final right = paragraph.size.width;
              final reason = '$count: $gap $point ${paragraph.size}';
              // The last letter before the ink, a space and the lead.
              if (count == 0 ||
                  at(place - 4).bottom < gap.bottom - 20 * scale) {
                if (count > 0) wrapped++;
                expect(
                  isArabic ? gap.right : gap.left,
                  moreOrLessEquals(isArabic ? right : 0, epsilon: .5),
                  reason: reason,
                );
              }
              for (final rect in [gap, point]) {
                expect(rect.left, greaterThan(-.5), reason: reason);
                expect(rect.right, lessThan(right + .5), reason: reason);
              }
              await t.pumpWidget(const SizedBox());
            }
            expect(wrapped, greaterThan(0));
          }
        });
      }
    }

    testWidgets('between letters without spaces a line may end at the ink', (
      t,
    ) async {
      final lines = <int>{};
      for (var count = 8; count < 16; count++) {
        await open(
          t,
          recall([
            const ItemInput('みれろ', translations: {'yy': 'гость'}),
            ...grid.skip(1),
          ], body: '${'さ' * count}みれろ${'は' * 6}'),
          width: 320,
        );
        final gap = gaps(t).single;
        lines.add((gap.bottom / (20.4 * 1.45)).floor());
        expect(gap.right, lessThan(320 - 64 + .1));
        await t.pumpWidget(const SizedBox());
      }
      expect(lines, {0, 1});
    });

    testWidgets('a screen reader hears the whole sentence, and nothing tells '
        'the word before the answer', (t) async {
      final semantics = t.ensureSemantics();
      for (final isTyped in [false, true]) {
        await open(
          t,
          recall(grid, body: 'Ebe mirelo, mirelo teku.', isTyped: isTyped),
        );
        expect(
          label(t),
          '${isTyped ? 'Type what’s missing' : 'What’s missing?'}\n'
          'гость\nguest\n'
          'Ebe missing word, missing word teku.',
        );
        expect(say, findsNothing);
        final spoken = readingOrder(t).join('\n');
        expect(spoken, isNot(contains(longTranslation)));
        // Only among the options.
        expect('mirelo'.allMatches(spoken), hasLength(isTyped ? 0 : 1));
        final node = t.semantics.simulatedAccessibilityTraversal().firstWhere(
          (node) => node.label.contains('Ebe'),
        );
        expect({
          for (final attribute
              in node.attributedLabel.attributes
                  .whereType<LocaleStringAttribute>())
            attribute.range.textInside(node.label): attribute.locale
                .toLanguageTag(),
        }, containsPair('missing word', 'en'));

        await answer(t, text('I don’t know'));
        expect(
          label(t),
          contains('Ebe highlighted: mirelo, highlighted: mirelo teku.'),
        );
        expect(
          readingOrder(t).where((label) => label == 'Play: mirelo'),
          hasLength(1),
        );
        await t.pumpWidget(const SizedBox());
      }
      semantics.dispose();
    });

    testWidgets('the word comes in the place of the ink, at once with reduced '
        'motion', (t) async {
      Color under() => t
          .widgetList<CustomPaint>(
            find.descendant(of: card, matching: find.byType(CustomPaint)),
          )
          .map((paint) => paint.painter)
          .whereType<MarkPainter>()
          .single
          .marks
          .single
          .color;
      for (final isReduced in [false, true]) {
        await open(t, recall(grid));
        reduceMotion(t, isReduced);
        await t.pump();
        await t.tap(text('I don’t know'));
        await t.pump();
        expect(under(), isReduced ? lightColors.mark : lightColors.blot);
        await t.pump();
        await t.pump(const Duration(milliseconds: 440));
        expect(under(), lightColors.mark);
        await hearAnswer(t, phone);
        await t.pumpWidget(const SizedBox());
      }
    });

    testWidgets('the answer sounds by itself', (t) async {
      await open(t, recall(grid));
      expect(phone.words, isEmpty);
      await answer(t, text('I don’t know'));
      expect(phone.words, ['mirelo']);
    });

    for (final (name, words) in [
      ('a grid', grid),
      ('one line', columnOneLine),
      ('two lines', columnTwoLines),
    ]) {
      for (final (picked, title) in [
        (0, 'Correct!'),
        (1, 'Incorrect'),
        (null, 'Here it is'),
      ]) {
        testWidgets('$name, "$title": the sentence, its translation, the '
            'title and the button are seen', (t) async {
          await open(t, recall(words));
          List<double> tops() => [
            for (final word in words)
              t.getRect(option(word)).top + page(t).pixels,
          ];
          final before = tops(), height = t.getSize(card).height;
          await answer(
            t,
            picked == null
                ? text('I don’t know')
                : text(words[picked].term).last,
          );
          expect(t.getSize(card).height, moreOrLessEquals(height));
          expect(tops().skip(1), [
            for (final top in before.skip(1))
              moreOrLessEquals(top, epsilon: .01),
          ]);
          final bar = barOf(t), button = t.getRect(next).top;
          expect(
            t.getRect(card).top + Sizes.sentenceTop,
            greaterThan(bar - .01),
          );
          expect(t.getRect(translation).bottom, lessThan(button));
          expect(t.getRect(text(title)).bottom, lessThanOrEqualTo(button - 16));
          final rect = t.getRect(say);
          expect(rect.top, greaterThan(bar));
          expect(rect.bottom, lessThan(button));
          // Under a column the panel shows the translations only if the row has gone.
          final isGone = cueOpacity(t, 'What’s missing?') == 0;
          expect(
            find.ancestor(
              of: text('гость').last,
              matching: find.byWidgetPredicate(
                (widget) => widget is Opacity && widget.opacity == 0,
              ),
            ),
            words == grid || isGone ? findsNothing : findsOneWidget,
          );
        });
      }
    }

    for (final (width, height) in [(375.0, 667.0), (320.0, 568.0)]) {
      for (final (words, name) in [
        (grid, 'grid'),
        (columnTwoLines, 'column'),
      ]) {
        testWidgets('$width x $height, $name: the translations are kept until '
            'the answer, then the panel has them', (t) async {
          // The right answer in the first row stays in sight and hides the button (OPL-126).
          do {
            await t.pumpWidget(const SizedBox());
            await open(t, recall(words), width: width, height: height);
          } while (words
              .skip(1)
              .every(
                (word) =>
                    t.getRect(option(words.first)).top <=
                    t.getRect(option(word)).top,
              ));
          page(t).jumpTo(page(t).maxScrollExtent);
          await t.pumpAndSettle();
          expect(cueOpacity(t, 'What’s missing?'), 1);
          await answer(t, text('I don’t know'));
          expect(cueOpacity(t, 'What’s missing?'), 0);
          expect(say, findsOneWidget);
          expect(t.getRect(say).bottom, lessThanOrEqualTo(t.getRect(next).top));
          // One in the question and one in the panel, not a hidden copy too.
          expect(text('гость'), findsNWidgets(2));
          expect(
            find.ancestor(
              of: text('гость').last,
              matching: find.byWidgetPredicate(
                (widget) => widget is Opacity && widget.opacity == 0,
              ),
            ),
            findsNothing,
          );
          expect(
            find
                .bySemanticsLabel('This word will come back in this session.')
                .evaluate()
                .length,
            1,
          );
        });
      }
    }

    testWidgets('a shorter or a longer word: the card is not lower', (t) async {
      for (final (term, body) in [
        // Two lines with the ink and one with the word.
        ('mu', 'Sato mu, mu lumeta mu.'),
        (longWord, 'Sato $longWord, $longWord.'),
      ]) {
        await open(
          t,
          recall([
            ItemInput(term, translations: grid.first.translations),
            ...grid.skip(1),
          ], body: body),
        );
        final height = t.getSize(card).height;
        final lines = sentence(t).size.height;
        await answer(t, text('I don’t know'));
        final isShorter = term == 'mu';
        expect(
          sentence(t).size.height,
          isShorter ? lessThan(lines) : greaterThan(lines),
        );
        expect(
          t.getSize(card).height,
          isShorter ? moreOrLessEquals(height) : greaterThan(height),
        );
        await t.pumpWidget(const SizedBox());
      }
    });

    testWidgets('no translation if its language was removed', (t) async {
      final store = recall(grid, language: 'zz-Aaaa')
        ..removeHintLanguage('zz-Aaaa');
      await open(t, store);
      expect(gaps(t), hasLength(1));
      expect(translation, findsNothing);
      await answer(t, text('I don’t know'));
      expect(find.textContaining('Sentence translation'), findsNothing);
    });

    for (final (typed, title) in [
      ('mirelo', 'Correct!'),
      ('mirel', 'Correct, with a typo'),
      ('ibi', 'Incorrect'),
      (null, 'Here it is'),
    ]) {
      testWidgets('typed, "$title": the translation comes without ink', (
        t,
      ) async {
        await open(t, recall(grid, isTyped: true));
        expect(text('Type what’s missing'), findsOneWidget);
        expect(gaps(t), hasLength(1));
        expect(field, findsOneWidget);
        expect(text(longTranslation), findsNothing);
        if (typed != null) {
          await typeIn(t, typed);
        } else {
          await answer(t, text('I don’t know'));
        }
        expect(text(title), findsOneWidget);
        expect(gaps(t), isEmpty);
        expect(translation, findsNothing);
        expect(text(longTranslation), findsOneWidget);
        expect(say, findsOneWidget);
      });
    }

    testWidgets('typed: another right word leaves the ink', (t) async {
      final words = [
        grid.first,
        ItemInput('ibi', translations: grid.first.translations),
        ...grid.skip(2),
      ];
      await open(t, recall(words, isTyped: true));
      await typeIn(t, 'ibi');
      expect(inSession(find.textContaining('also correct')), findsOneWidget);
      expect(gaps(t), hasLength(1));
      await typeIn(t, 'mirelo');
      expect(text('Correct!'), findsOneWidget);
    });

    testWidgets('typed: with the keyboard the sentence, the field and the '
        'buttons can be reached', (t) async {
      await open(t, recall(grid, isTyped: true), width: 320, height: 568);
      t.view.viewInsets = const FakeViewPadding(bottom: 216);
      await t.pumpAndSettle();
      final bar = barOf(t), button = t.getRect(check).top;
      expect(t.getRect(check).bottom, lessThanOrEqualTo(568 - 216));
      page(t).jumpTo(page(t).maxScrollExtent);
      await t.pumpAndSettle();
      expect(cueOpacity(t, 'Type what’s missing'), 1);
      expect(t.getRect(find.byType(EditableText)).bottom, lessThan(button));
      // Every line of the sentence can be between the bar and the buttons.
      final line = AppText.sentence.fontSize! * AppText.sentence.height!;
      page(t).jumpTo(0);
      await t.pumpAndSettle();
      final sentenceTop = t.getRect(card).top + Sizes.sentenceTop;
      expect(sentenceTop + line - page(t).maxScrollExtent, lessThan(button));
      expect(
        t.getRect(card).bottom - page(t).maxScrollExtent,
        lessThan(button),
      );
      expect(button - bar, greaterThan(2 * line));
    });

    for (final (scale, isInCard) in [(1.3, true), (1.5, false), (3.1, false)]) {
      for (final isTyped in [false, true]) {
        testWidgets('x$scale, ${isTyped ? 'typed' : 'options'}: the '
            'translation is in the ${isInCard ? 'card' : 'panel'}', (t) async {
          await open(t, recall(grid, isTyped: isTyped), scale: scale);
          expect(
            text(longTranslation),
            findsNWidgets(isInCard && !isTyped ? 1 : 0),
          );
          await answer(t, text('I don’t know'));
          expect(
            find.descendant(of: card, matching: find.text(longTranslation)),
            findsNWidgets(isInCard ? 1 : 0),
          );
          final line = inSession(find.textContaining('Sentence translation:'));
          if (isTyped) expect(line, findsNWidgets(isInCard ? 0 : 1));
          if (!isInCard) {
            expect(
              find.ancestor(
                of: line,
                matching: find.byWidgetPredicate(
                  (widget) => widget is Opacity && widget.opacity == 0,
                ),
              ),
              findsNothing,
            );
          }
        });
      }
    }

    testWidgets('a long translation is smaller, not split', (t) async {
      final word = longWord.substring(0, 28);
      await open(
        t,
        recall([
          ItemInput('mirelo', translations: {'yy': word}),
          ...grid.skip(1),
        ]),
        width: 320,
      );
      final paragraph = t.renderObject<RenderParagraph>(
        find.descendant(of: text(word), matching: find.byType(RichText)),
      );
      expect(
        textLines(paragraph, TextRange(start: 0, end: word.length)),
        hasLength(1),
      );
    });
  });

  group('extreme data', () {
    // The word is within 90 characters with the longest texts around it.
    final phrase = 'Mirelo${longPhrase.substring(6)}';
    final cases = <String, Store Function(Direction, bool)>{
      'long': (direction, isTyped) =>
          storeOf(twoLines, direction: direction, isTyped: isTyped),
      '80 characters': (direction, isTyped) => storeOf(
        [
          ItemInput(
            phrase,
            translations: {'yy': longPhrase, 'zz-Aaaa': longWord},
            note: longPhrase,
          ),
          ...grid.skip(1),
        ],
        body: 'Ebe $phrase.',
        translation: '$longWord $longPhrase',
        direction: direction,
        isTyped: isTyped,
      ),
      '40 letters': (direction, isTyped) => storeOf(
        [
          ItemInput(longWord, translations: {'yy': longWord}),
          ...grid.skip(1),
        ],
        body: 'Ebe $longWord, $longWord.',
        translation: longWord,
        direction: direction,
        isTyped: isTyped,
      ),
      'right to left': (direction, isTyped) => storeOf(
        const [
          ItemInput('ملوتي', translations: {'yy': 'гость'}),
          ItemInput('سيروب', translations: {'yy': 'река'}),
        ],
        body: 'كاسو ملوتي دولان فير تول رموك نور فاس ملوتي.',
        translation: 'كاسو دولان فير تول رموك نور فاس تيك رانو سيروب.',
        learning: 'zz-Aaaa',
        hints: ['yy'],
        direction: direction,
        isTyped: isTyped,
      ),
      'no spaces': (direction, isTyped) => storeOf(
        const [
          ItemInput('みれろ', translations: {'yy': 'гость'}),
          ItemInput('いび', translations: {'yy': 'река'}),
        ],
        body: 'さとはみれろをるめたしろぺのどらぬにびれかそみつれらむかのりばす。',
        hints: ['yy'],
        direction: direction,
        isTyped: isTyped,
      ),
    };
    for (final MapEntry(key: name, value: create) in cases.entries) {
      for (final (direction, isTyped) in [
        (Direction.recognize, false),
        (Direction.recall, false),
        (Direction.recall, true),
      ]) {
        for (final (width, scale) in [
          (320.0, 1.0),
          (320.0, 1.3),
          (320.0, 1.5),
          (320.0, 3.1),
          (393.0, 3.1),
        ]) {
          testWidgets('$name, ${direction.name}${isTyped ? ' typed' : ''}, '
              '$width, x$scale: no overflow', (t) async {
            await open(
              t,
              create(direction, isTyped),
              width: width,
              height: 640,
              scale: scale,
            );
            expect(card, findsOneWidget);
            expect(t.takeException(), isNull);
            await tapOn(t, text('I don’t know'));
            await hearAnswer(t, phone);
            page(t).jumpTo(page(t).maxScrollExtent);
            await t.pumpAndSettle();
            expect(t.takeException(), isNull);
            expect(text('Here it is'), findsOneWidget);
          });
        }
      }
    }
  });
}
