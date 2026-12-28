import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openpagelex/data/models.dart';
import 'package:openpagelex/data/store.dart';
import 'package:openpagelex/ink/ink_body.dart';
import 'package:openpagelex/ink/ink_hop.dart';
import 'package:openpagelex/ink/ink_level.dart';
import 'package:openpagelex/ink/ink_stage.dart';
import 'package:openpagelex/screens/review.dart';
import 'package:openpagelex/study/schedule.dart';
import 'package:openpagelex/study/word_level.dart';
import 'package:openpagelex/theme/theme.dart';
import 'package:openpagelex/widgets/app_button.dart';
import 'package:openpagelex/widgets/level_tag.dart';
import 'package:sqlite3/sqlite3.dart';

import '../helpers.dart';

/// The steps of the asked card and of the two other cards of its word.
typedef Steps = ({int asked, int? others});

/// The new level of a word right after an answer. All words are made up.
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

  // The first one is asked.
  const grid = [
    ItemInput('mirelo', translations: {'yy': 'one', 'zz-Aaaa': 'uno'}),
    ItemInput('ibi', translations: {'yy': 'two', 'zz-Aaaa': 'due'}),
    ItemInput('obo', translations: {'yy': 'three', 'zz-Aaaa': 'tre'}),
    ItemInput('ulu', translations: {'yy': 'four', 'zz-Aaaa': 'sei'}),
  ];
  final phrases = [
    for (final start in ['a', 'b', 'c', 'd'])
      ItemInput(
        '$start${longPhrase.substring(1)}',
        translations: {
          'yy': '$start ${longPhrase.substring(2)}',
          'zz-Aaaa': '$start-${longPhrase.substring(2)}',
        },
      ),
  ];
  final longWords = [
    for (final start in ['a', 'b', 'c', 'd'])
      ItemInput(
        '$start${longWord.substring(1)}',
        translations: {
          'yy': '$start$start${longWord.substring(2)}',
          'zz-Aaaa': '$start$start$start${longWord.substring(3)}',
        },
      ),
  ];

  // From one level to another, and the same answer without a new level.
  const rise = (asked: 1, others: 2), noRise = (asked: 2, others: 2);
  const fall = (asked: 4, others: 4), noFall = (asked: 4, others: 2);

  final session = find.byType(ReviewScreen);
  final tag = find.byType(LevelTag);
  final next = find.widgetWithText(AppButton, 'Next');
  Finder inSession(Finder finder) =>
      find.descendant(of: session, matching: finder);
  Finder text(String text) => inSession(find.text(text));
  Finder inTag(Finder finder) => find.descendant(of: tag, matching: finder);
  ScrollPosition page(WidgetTester t) => t
      .state<ScrollableState>(inSession(find.byType(Scrollable)).first)
      .position;
  LevelMark mark(WidgetTester t) => t.widget(inTag(find.byType(LevelMark)));

  /// The options from the first one to the last one.
  List<String> inOrder(WidgetTester t, List<String> options) {
    final places = {
      for (final option in options) option: t.getCenter(text(option).last),
    };
    return [...options]..sort((a, b) {
      final (one, two) = (places[a]!, places[b]!);
      return (one.dy - two.dy).abs() > 20
          ? one.dy.compareTo(two.dy)
          : one.dx.compareTo(two.dx);
    });
  }

  /// A store where only one question about the first of [words] is left for today.
  Store storeOf(
    List<ItemInput> words,
    Steps steps, {
    Direction direction = Direction.recognize,
    bool isTyped = false,
    bool hasSentence = false,
  }) {
    final db = sqlite3.openInMemory();
    final store = newStore(db: db)
      ..setUpLanguages(learning: 'xx', hints: const ['yy', 'zz-Aaaa']);
    final lesson = store.createLesson('Lesson 1', words);
    final asked = store.items(lesson).first;
    if (hasSentence) {
      final body = 'Sato ${asked.term} lumeta sirope dolanu vire kasomi tule.';
      const translation = 'The guest stands here for a long time.';
      store.addText(
        lesson,
        LessonText(
          title: '',
          body: body,
          translation: translation,
          translationLanguage: 'yy',
          length: TextLength.short,
          used: 1,
          total: 4,
          sentences: [
            Sentence(
              line: 0,
              body: body,
              translation: translation,
              words: [asked],
            ),
          ],
        ),
      );
    }
    for (final card in store.today(canSpeak: true).cards) {
      store.answer(card, correct: true, canSpeak: true);
    }
    final today = dayNumber(testNow());
    final streak = isTyped ? 4 : 0;
    if (steps.others case final others?) {
      db.execute(
        'UPDATE card SET step = ?, last_on = ?, introduced_on = ?, '
        'due_on = ? WHERE item_id = ?',
        [others, today - 9, today - 20, today + 5, asked.id],
      );
    }
    db.execute(
      'UPDATE card SET step = ?, streak = ?, last_on = ?, introduced_on = ?, '
      'due_on = ? WHERE item_id = ? AND direction = ?',
      [
        steps.asked,
        streak,
        today - 9,
        today - 20,
        today,
        asked.id,
        direction.name,
      ],
    );
    return store;
  }

  late FakePhoneVoice voice;

  /// Opens the question. With [place], when the option of the first word stands there.
  Future<void> open(
    WidgetTester t,
    Store store, {
    double width = 393,
    double height = 852,
    double scale = 1,
    int? place,
    List<String> options = const [],
  }) async {
    await t.pumpWidget(const SizedBox());
    voice = FakePhoneVoice();
    await pumpApp(
      t,
      store: store,
      voice: voice,
      width: width,
      height: height,
      textScale: scale,
    );
    final insets = width == 393
        ? const FakeViewPadding(top: 59, bottom: 34)
        : const FakeViewPadding(top: 20);
    t.view
      ..padding = insets
      ..viewPadding = insets;
    await tapOn(t, find.widgetWithText(AppButton, 'Review'));
    // The order is random.
    while (place != null &&
        inOrder(t, options).indexOf(options.first) != place) {
      await tapOn(t, find.bySemanticsLabel('End session'));
      await tapOn(t, find.widgetWithText(AppButton, 'Review'));
    }
    if (store.today(canSpeak: true).cards.first.direction == Direction.listen) {
      await voice.finished('spoken');
    }
  }

  /// Every text that is seen, except the tag, where it stands on the phone.
  List<(String, Rect)> seen(WidgetTester t) {
    final texts = <(String, Rect)>[];
    for (final element in inSession(find.byType(RichText)).evaluate()) {
      var isSeen = true;
      element.visitAncestorElements((parent) {
        final widget = parent.widget;
        if (widget is LevelTag ||
            widget is Opacity && widget.opacity == 0 ||
            widget is AnimatedOpacity && widget.opacity == 0) {
          isSeen = false;
        }
        return isSeen;
      });
      if (!isSeen) continue;
      final box = element.renderObject! as RenderParagraph;
      texts.add((
        box.text.toPlainText(),
        MatrixUtils.transformRect(
          box.getTransformTo(null),
          Offset.zero & box.size,
        ),
      ));
    }
    return texts;
  }

  List<String> optionsOf(List<ItemInput> words, Direction direction) => [
    for (final word in words)
      direction == Direction.recall ? word.term : word.translations['yy']!,
  ];

  /// Answers with the right option, or with the first of the wrong ones.
  Future<void> answer(
    WidgetTester t,
    List<String> options, {
    required bool right,
  }) async {
    final option = right
        ? options.first
        : inOrder(t, options).firstWhere((option) => option != options.first);
    await tapOn(t, text(option).last);
    await hearAnswer(t, voice);
  }

  /// Where the tag stands: on the card, in the title of the panel, over the button.
  String placeOf(WidgetTester t) {
    if (t.widget<LevelTag>(tag).isInTitle) return 'title';
    final button = t.getRect(next), rect = t.getRect(tag);
    return rect.left == button.left && rect.bottom < button.top
        ? 'footer'
        : 'card';
  }

  for (final (width, height, scale) in [
    (393.0, 852.0, 1.0),
    (320.0, 568.0, 1.0),
    (320.0, 640.0, 1.5),
    (320.0, 640.0, 3.0),
  ]) {
    for (final (name, words, hasSentence) in [
      ('words', grid, false),
      ('words in a sentence', grid, true),
      ('80 characters', phrases, false),
      ('40 letters', longWords, false),
    ]) {
      for (final direction in [
        Direction.recognize,
        Direction.recall,
        if (!hasSentence) Direction.listen,
      ]) {
        testWidgets('$width x $height, x$scale, $name, ${direction.name}: the '
            'tag is seen and moves nothing', (t) async {
          final options = optionsOf(words, direction);
          for (final isRight in [true, false]) {
            Future<void> show(Steps steps) async {
              await open(
                t,
                storeOf(
                  words,
                  steps,
                  direction: direction,
                  hasSentence: hasSentence,
                ),
                width: width,
                height: height,
                scale: scale,
                options: options,
                place: 1,
              );
              await answer(t, options, right: isRight);
            }

            await show(isRight ? noRise : noFall);
            expect(tag, findsNothing);
            // Not by the text: the order of the other options is random.
            List<double> tops() =>
                [for (final (_, rect) in seen(t)) rect.top]..sort();
            final (before, stood) = (tops(), page(t).pixels);

            await show(isRight ? rise : fall);
            final rect = t.getRect(tag), button = t.getRect(next);
            final place = placeOf(t);
            expect(rect.left, greaterThanOrEqualTo(Space.s16));
            expect(rect.right, lessThanOrEqualTo(width - Space.s16));
            expect(rect.top, greaterThan(t.view.padding.top + Sizes.navBar));
            expect(rect.bottom, lessThan(button.top));
            if (place == 'footer') {
              // Other texts go on under the button, and fade there. A very long option leaves no
              // room for the title: it is not built yet. The plate is lower than the mark on it.
              final title = text(isRight ? 'Correct!' : 'Incorrect');
              if (title.evaluate().isNotEmpty) {
                expect(
                  rect
                      .deflate((Sizes.level - Sizes.levelTag) / 2)
                      .overlaps(t.getRect(title.first)),
                  isFalse,
                );
              }
              continue;
            }
            // Only the words of a long option may differ in width, so in lines.
            if (words != longWords) {
              expect(page(t).pixels, moreOrLessEquals(stood));
              for (final (i, top) in tops().indexed) {
                expect(top, moreOrLessEquals(before[i], epsilon: .01));
              }
            }
            for (final (text, other) in seen(t)) {
              expect(rect.overlaps(other), isFalse, reason: '$place: $text');
            }
          }
        });
      }
    }
  }

  testWidgets('393 pt: on the card, in the title and over the button', (
    t,
  ) async {
    Future<String> show(
      List<ItemInput> words, {
      required bool right,
      int place = 1,
    }) async {
      final options = optionsOf(words, Direction.recognize);
      await open(
        t,
        storeOf(words, right ? rise : fall),
        options: options,
        place: place,
      );
      await answer(t, options, right: right);
      return placeOf(t);
    }

    expect(await show(grid, right: true), 'card');
    final card = t.getRect(tag);
    expect(card.right, 393 - Space.s16 - Sizes.levelSide);
    expect(await show(grid, right: false), 'card');
    expect(await show(phrases, right: true), 'title');
    expect(await show(phrases, right: false), 'footer');
    expect(find.text('Level: Growing'), findsOneWidget);
  });

  group('typed', () {
    for (final (width, scale) in [(393.0, 1.0), (320.0, 1.5), (320.0, 3.0)]) {
      for (final (name, word, typo) in [
        ('a word', grid.first, 'mirela'),
        (
          '80 characters',
          phrases.first,
          phrases.first.term.replaceFirst('words', 'wods'),
        ),
        ('40 letters', longWords.first, longWord.substring(1)),
      ]) {
        testWidgets('$width, x$scale, $name', (t) async {
          for (final (typed, steps, words) in [
            (word.term, rise, 'Growing'),
            (word.term, noRise, null),
            (typo, rise, 'Growing'),
            ('x', fall, 'Level: Growing'),
          ]) {
            await open(
              t,
              storeOf(
                [word],
                steps,
                direction: Direction.recall,
                isTyped: true,
              ),
              width: width,
              scale: scale,
            );
            await t.enterText(find.byType(EditableText), typed);
            await t.pumpAndSettle();
            await tapOn(t, find.widgetWithText(AppButton, 'Check'));
            await hearAnswer(t, voice);
            if (words == null) {
              expect(tag, findsNothing);
              continue;
            }
            // With a typo it is a right answer: the name alone.
            expect(inTag(find.text(words)), findsOneWidget);
            expect(t.getRect(tag).bottom, lessThan(t.getTopLeft(next).dy));
          }
        });
      }
    }
  });

  testWidgets('a level that is lower or came with a mistake is called calmly', (
    t,
  ) async {
    final options = optionsOf(grid, Direction.listen);
    // The first question by ear about a learned word.
    final db = sqlite3.openInMemory();
    var store = newStore(db: db)
      ..setUpLanguages(learning: 'xx', hints: const ['yy', 'zz-Aaaa']);
    store.createLesson('Lesson 1', grid);
    final today = dayNumber(testNow());
    db.execute(
      'UPDATE card SET step = 4, last_on = ?, introduced_on = ?, due_on = ? '
      "WHERE direction != 'listen'",
      [today - 9, today - 20, today + 5],
    );
    for (final card in store.today(canSpeak: true).cards) {
      if (card.item.term != grid.first.term) {
        store.answer(card, correct: true, canSpeak: true);
      }
    }
    await open(t, store);
    await answer(t, options, right: true);
    expect(inTag(find.text('Level: Started')), findsOneWidget);
    expect(mark(t).isCalm, isTrue);
    expect(mark(t).level, WordLevel.started);

    // The first answer ever.
    store = readyStore()..createLesson('Lesson 1', grid);
    await open(t, store);
    await tapOn(t, find.widgetWithText(AppButton, 'I don’t know'));
    await hearAnswer(t, voice);
    expect(inTag(find.text('Level: Started')), findsOneWidget);
    expect(mark(t).isCalm, isTrue);
  });

  testWidgets('a screen reader gets the level with the title', (t) async {
    final semantics = t.ensureSemantics();
    final options = optionsOf(grid, Direction.recognize);
    for (final (steps, right, label) in [
      (rise, true, 'Correct! Level of the word: Growing'),
      (noRise, true, 'Correct!'),
      (fall, false, 'Incorrect. Level of the word: Growing'),
      (noFall, false, 'Incorrect'),
    ]) {
      await open(t, storeOf(grid, steps));
      await answer(t, options, right: right);
      expect(find.semantics.byLabel(label), findsOne);
      expect(
        find.semantics.byLabel(RegExp('^(Level: )?Growing')),
        findsNothing,
      );
      final read = readingOrder(t);
      expect(read.skip(read.indexOf(label) + 1), contains(contains('one')));
    }
    semantics.dispose();
  });

  testWidgets('not after an answer that was not saved', (t) async {
    final db = sqlite3.openInMemory();
    final store = readyStore(db: db)..createLesson('Lesson 1', grid);
    await open(t, store);
    fillDatabase(db);
    await t.tap(find.widgetWithText(AppButton, 'I don’t know'));
    await t.pumpAndSettle();
    expect(find.text('Not enough space on the phone'), findsOneWidget);
    expect(tag, findsNothing);
    repair(db);
  });

  group('with motion', () {
    final options = optionsOf(grid, Direction.recognize);
    final air = find.byWidgetPredicate(
      (widget) => widget is CustomPaint && widget.painter is HopPainter,
    );

    /// The middle of the drop on the phone. Null when there is none.
    Offset? drop(WidgetTester t) {
      Offset? middle;
      if (air.evaluate().isEmpty) return null;
      final painter = t.widget<CustomPaint>(air).painter! as HopPainter;
      final recorder = TestRecordingCanvas();
      painter.paint(recorder, t.getSize(air));
      for (final RecordedInvocation(:invocation) in recorder.invocations) {
        if (invocation.memberName == #drawCircle) {
          middle = invocation.positionalArguments.first as Offset;
        }
      }
      return middle == null ? null : t.getTopLeft(air) + middle;
    }

    Future<void> play(WidgetTester t, int ms) async {
      for (var past = 0; past < ms; past += 10) {
        await t.pump(const Duration(milliseconds: 10));
      }
    }

    Future<void> start(
      WidgetTester t,
      Steps steps, {
      required bool right,
    }) async {
      await open(t, storeOf(grid, steps));
      reduceMotion(t, false);
      await t.pump();
      final option = right
          ? options.first
          : inOrder(t, options).firstWhere((option) => option != options.first);
      await t.tap(text(option).last);
      await t.pump();
    }

    testWidgets('the drop flies from the blot to the mark, then it grows', (
      t,
    ) async {
      await start(t, rise, right: true);
      await play(t, 200);
      expect(drop(t), isNull);
      expect(mark(t).level, WordLevel.started);
      final blot = inSession(
        find.byWidgetPredicate((w) => w is Blot && w.who == Ink.blot),
      );
      await play(t, 30);
      expect((drop(t)! - t.getCenter(blot)).distance, lessThan(12));
      await play(t, 200);
      expect(mark(t).level, WordLevel.started);
      await play(t, 190);
      final target = t.getCenter(inTag(find.byType(LevelMark)));
      expect((drop(t)! - target).distance, lessThan(12));
      await play(t, 40);
      expect(drop(t), isNull);
      expect(mark(t).level, WordLevel.growing);
      expect(mark(t).isCalm, isFalse);
    });

    testWidgets('no drop for a lower level', (t) async {
      await start(t, fall, right: false);
      await play(t, 280);
      expect(air, findsNothing);
      expect(mark(t).level, WordLevel.learned);
      await play(t, 50);
      expect(mark(t).level, WordLevel.growing);
      expect(mark(t).isCalm, isTrue);
    });

    testWidgets('"Next" and a double tap on the way leave no trace', (t) async {
      // The first answers ever: every one has a new level.
      await open(t, readyStore()..createLesson('Lesson 1', grid));
      Finder right() {
        for (final ItemInput(:term, :translations) in grid) {
          final pair = [text(term), text(translations['yy']!)];
          if (pair.any((f) => f.evaluate().isEmpty)) continue;
          return pair.reduce(
            (a, b) => t.getTopLeft(a).dy > t.getTopLeft(b).dy ? a : b,
          );
        }
        return find.byWidgetPredicate((_) => false);
      }

      while (right().evaluate().isEmpty) {
        await tapOn(t, find.bySemanticsLabel('End session'));
        await tapOn(t, find.widgetWithText(AppButton, 'Review'));
      }
      reduceMotion(t, false);
      await t.pump();
      final place = t.getCenter(right());
      await t.tapAt(place);
      await t.tapAt(place);
      await play(t, 400);
      expect(tag, findsOneWidget);
      expect(drop(t), isNotNull);
      await t.tap(next);
      await t.pump();
      expect(tag, findsNothing);
      expect(air, findsNothing);
      await play(t, 600);
      expect(tag, findsNothing);
      expect(find.byType(ReviewScreen), findsOneWidget);
      await hearAnswer(t, voice);
    });

    testWidgets('reduced motion: the new mark at once, also on the way', (
      t,
    ) async {
      await open(t, storeOf(grid, rise));
      await t.tap(text(options.first).last);
      await t.pump();
      await t.pump();
      expect(mark(t).level, WordLevel.growing);
      expect(drop(t), isNull);

      await start(t, rise, right: true);
      await play(t, 400);
      expect(drop(t), isNotNull);
      reduceMotion(t, true);
      await t.pump();
      expect(drop(t), isNull);
      expect(mark(t).level, WordLevel.growing);
      await t.pumpAndSettle();
    });
  });
}
