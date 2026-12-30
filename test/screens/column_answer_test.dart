import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openpagelex/data/models.dart';
import 'package:openpagelex/ink/ink_body.dart';
import 'package:openpagelex/ink/ink_stage.dart';
import 'package:openpagelex/screens/review.dart';
import 'package:openpagelex/theme/theme.dart';
import 'package:openpagelex/widgets/app_button.dart';
import 'package:openpagelex/widgets/speak_button.dart';
import 'package:openpagelex/widgets/voice_reason.dart';

import '../helpers.dart';

/// The answer under options in one column. Apart from the other tests of the review: a loaded font
/// stays until the file ends.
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
  const oneLine = [
    ItemInput(
      'mirelosatodolanu',
      translations: {'yy': 'путешественник', 'zz-Aaaa': 'one who walks'},
    ),
    ItemInput('ibi', translations: {'yy': 'река', 'zz-Aaaa': 'river'}),
    ItemInput('obo', translations: {'yy': 'дом', 'zz-Aaaa': 'house'}),
    ItemInput('ulu', translations: {'yy': 'лес', 'zz-Aaaa': 'wood'}),
  ];
  const twoLines = [
    ItemInput(
      'mirelo sato dolanu vire kasomi tule',
      translations: {
        'yy': 'ждать под крышей, пока не кончится дождь',
        'zz-Aaaa': 'to wait under the roof until the rain is over',
      },
    ),
    ItemInput(
      'lumeta sirope dolanu mirako vasu',
      translations: {
        'yy': 'бежать за автобусом, который уже уехал',
        'zz-Aaaa': 'to run after a bus',
      },
    ),
    ItemInput(
      'ramuka ibidola sirope lumeta nori',
      translations: {
        'yy': 'сушить мокрую одежду на заднем дворе',
        'zz-Aaaa': 'to dry clothes',
      },
    ),
    ItemInput(
      'vasu nori mirako ramuka tule sato',
      translations: {
        'yy': 'переходить мост, держа в руке зонт',
        'zz-Aaaa': 'to cross a bridge',
      },
    ),
  ];

  final session = find.byType(ReviewScreen);
  final next = find.widgetWithText(AppButton, 'Next');
  Finder inSession(Finder finder) =>
      find.descendant(of: session, matching: finder);
  Finder text(String text) => inSession(find.text(text));
  String optionOf(ItemInput word, Direction direction) =>
      direction == Direction.recall ? word.term : word.translations['yy']!;
  Finder row(String option) => find
      .ancestor(of: text(option).first, matching: find.byType(Container))
      .first;
  ScrollPosition page(WidgetTester t) => t
      .state<ScrollableState>(inSession(find.byType(Scrollable)).first)
      .position;
  final blot = inSession(
    find.byWidgetPredicate(
      (widget) => widget is Blot && widget.who == Ink.blot,
    ),
  );

  /// Whether nothing makes it transparent.
  bool isDrawn(Element element) {
    var isDrawn = true;
    element.visitAncestorElements((parent) {
      final widget = parent.widget;
      if (widget is Opacity && widget.opacity == 0) isDrawn = false;
      return isDrawn;
    });
    return isDrawn;
  }

  /// The places where [words] are seen, wherever the page is scrolled.
  List<Rect> seen(WidgetTester t, String words) => [
    for (final element in text(words).evaluate())
      if (isDrawn(element)) t.getRect(find.byWidget(element.widget)),
  ];

  /// Opens the question about the first of [words], whose option stands at [place].
  Future<FakePhoneVoice> open(
    WidgetTester t,
    List<ItemInput> words,
    Direction direction, {
    int? place,
    double width = 393,
    double height = 852,
    double scale = 1,
    List<String> hints = const ['yy', 'zz-Aaaa'],
  }) async {
    final store = readyStore(hints: hints)..createLesson('Lesson 1', words);
    for (final card in store.today(canSpeak: true).cards) {
      if (card.direction != direction || card.item.term != words.first.term) {
        store.answer(card, correct: true, canSpeak: true);
      }
    }
    final voice = FakePhoneVoice();
    await pumpApp(
      t,
      store: store,
      voice: voice,
      width: width,
      height: height,
      textScale: scale,
    );
    if (width == 393) {
      const insets = FakeViewPadding(top: 59, bottom: 34);
      t.view
        ..padding = insets
        ..viewPadding = insets;
    }
    await tapOn(t, find.widgetWithText(AppButton, 'Review'));
    double top(ItemInput word) =>
        t.getTopLeft(row(optionOf(word, direction))).dy;
    // The order is random.
    while (place != null &&
        words.where((word) => top(word) < top(words.first)).length != place) {
      await tapOn(t, find.bySemanticsLabel('End session'));
      await tapOn(t, find.widgetWithText(AppButton, 'Review'));
    }
    if (direction == Direction.listen) await voice.finished('spoken');
    return voice;
  }

  /// The rows as they stand on the page, wherever it is scrolled.
  List<Rect> rows(WidgetTester t, List<ItemInput> words, Direction direction) =>
      [
        for (final word in words)
          t
              .getRect(row(optionOf(word, direction)))
              .shift(Offset(0, page(t).pixels)),
      ];

  for (final direction in Direction.values) {
    for (final words in [oneLine, twoLines]) {
      for (var place = 0; place < 4; place++) {
        final lines = words == oneLine ? 'one line' : 'two lines';
        testWidgets('${direction.name}, $lines, the right one is ${place + 1}: '
            'the whole answer is seen at once', (t) async {
          for (final (answer, title) in [
            (words[0], 'Correct!'),
            (words[1], 'Incorrect'),
            (null, 'Here it is'),
          ]) {
            final voice = await open(t, words, direction, place: place);
            final before = rows(t, words, direction);
            await t.tap(
              text(
                answer == null ? 'I don’t know' : optionOf(answer, direction),
              ),
            );
            await t.pumpAndSettle();

            expect(page(t).pixels, page(t).maxScrollExtent);
            for (final (i, row) in rows(t, words, direction).indexed) {
              expect(row, rectMoreOrLessEquals(before[i], epsilon: .01));
            }
            final bar = t.view.padding.top + Sizes.navBar;
            final button = t.getRect(next).top;
            final asked = words.first;
            for (final part in [
              title,
              asked.term,
              ...asked.translations.values,
              if (answer != asked) 'We’ll ask again',
            ]) {
              expect(
                seen(
                  t,
                  part,
                ).where((rect) => rect.top >= bar && rect.bottom <= button),
                hasLength(1),
                reason: '"$part" is seen once',
              );
            }
            expect(
              t.getRect(blot).top,
              greaterThan(
                rows(t, words, direction)
                    .map((row) => row.bottom - page(t).pixels)
                    .reduce((a, b) => a > b ? a : b),
              ),
            );
            await hearAnswer(t, voice);
            await t.pumpWidget(const SizedBox());
          }
        });
      }
    }
  }

  final extreme = [
    ItemInput(
      'Mirelo${longPhrase.substring(6)}',
      translations: {'yy': longPhrase, 'zz-Aaaa': longWord, 'phrase': 'short'},
      note: 'Rare$longPhrase',
    ),
    ItemInput(longWord, translations: {'yy': longWord}),
    ...oneLine.skip(1).take(2),
  ];
  for (final (width, height) in [
    (393.0, 852.0),
    (375.0, 667.0),
    (360.0, 800.0),
    (320.0, 568.0),
  ]) {
    for (final scale in [1.0, 1.35, 3.1]) {
      for (final direction in Direction.values) {
        testWidgets('$width x $height, x$scale, ${direction.name}: '
            'a long answer can be read to the end', (t) async {
          final hints = ['yy', 'zz-Aaaa', 'phrase'];
          for (final words in [twoLines, extreme]) {
            final voice = await open(
              t,
              words,
              direction,
              width: width,
              height: height,
              scale: scale,
              hints: hints,
            );
            await tapOn(t, text('I don’t know'));
            await hearAnswer(t, voice);
            final bar = t.view.padding.top + Sizes.navBar;
            final asked = words.first;
            final hasWord =
                seen(
                  t,
                  direction == Direction.recall
                      ? asked.translations['yy']!
                      : asked.term,
                ).first.top >=
                bar - .01;
            page(t).jumpTo(page(t).maxScrollExtent);
            await t.pump();
            final panel = t.getRect(text('Here it is')).top;
            final button = t.getRect(next).top;
            final inPanel = [
              if (!hasWord) ...[asked.term, ...asked.translations.values],
              if (hasWord && direction != Direction.recall)
                ...asked.translations.values.skip(1),
              if (asked.note.isNotEmpty) 'Note: ${asked.note}',
            ];
            for (final part in inPanel) {
              expect(
                seen(
                  t,
                  part,
                ).where((rect) => rect.top >= panel && rect.bottom <= button),
                hasLength(1),
                reason: '"$part"',
              );
            }
            expect(t.takeException(), isNull);
            await t.pumpWidget(const SizedBox());
          }
        });
      }
    }
  }

  for (final direction in Direction.values) {
    for (final height in [852.0, 480.0]) {
      testWidgets('a screen reader gets everything in the same order, '
          '${direction.name}, $height', (t) async {
        final semantics = t.ensureSemantics();
        const words = [
          ItemInput(
            'mirelosatodolanu',
            translations: {'yy': 'путешественник', 'zz-Aaaa': 'one who walks'},
            note: 'rare',
          ),
          ...[
            ItemInput('ibi', translations: {'yy': 'река'}),
            ItemInput('obo', translations: {'yy': 'дом'}),
          ],
        ];
        final voice = await open(t, words, direction, height: height);
        if (direction == Direction.listen) {
          expect(readingOrder(t).join(), isNot(contains(words.first.term)));
        }
        await tapOn(t, text('I don’t know'));
        await hearAnswer(t, voice);
        final isFull = height == 480;
        final nodes = t.semantics.simulatedAccessibilityTraversal().toList();
        final from = nodes.indexWhere((node) => node.label == 'Here it is');
        final read = nodes.skip(from).toList();
        expect(
          [
            for (final node in read)
              node.label.replaceAll(RegExp('[\u2066-\u2069]'), ''),
          ],
          [
            'Here it is',
            'This word will come back in this session.',
            'mirelosatodolanu',
            if (isFull || direction == Direction.recall)
              'Play: mirelosatodolanu',
            'Yoyo',
            'путешественник',
            'Zuzu',
            'one who walks',
            'Note: rare',
            'Next',
          ],
        );
        for (final (label, language) in [
          ('mirelosatodolanu', 'xx'),
          ('путешественник', 'yy'),
          ('one who walks', 'zz-Aaaa'),
        ]) {
          final node = read.firstWhere((node) => node.label == label);
          expect(
            node.attributedLabel.attributes
                .whereType<LocaleStringAttribute>()
                .single
                .locale
                .toLanguageTag(),
            language,
          );
          expect(node.rect.isEmpty, isFalse);
        }
        // In "Listen" the card has it now, as in "Recognize".
        expect(
          readingOrder(t).where((label) => label.startsWith('Play: ')),
          hasLength(isFull && direction != Direction.recall ? 2 : 1),
        );
        semantics.dispose();
      });
    }
  }

  for (final (height, isUp) in [(560.0, false), (480.0, true)]) {
    testWidgets('the voice goes on when the panel becomes full, its button '
        '${isUp ? 'comes back to the title' : 'is at the word'}', (t) async {
      final voice = await open(
        t,
        oneLine,
        Direction.recall,
        // The first one leaves the least room.
        place: isUp ? 0 : 3,
        height: height,
      );
      // It may be under the button.
      Finder low(Finder finder) =>
          find.descendant(of: session, matching: finder, skipOffstage: false);
      final say = low(find.byType(SpeakButton, skipOffstage: false));
      final title = low(find.text('Here it is', skipOffstage: false));
      await t.tap(text('I don’t know'));
      await t.pump();
      final button = t.state(say);
      expect(t.getCenter(say).dy, closeTo(t.getCenter(title).dy, 8));
      await t.pump();
      await t.pump();
      expect(t.state(say), same(button));
      await t.pump();
      expect(t.state(say), same(button));
      final term = low(find.text(oneLine.first.term, skipOffstage: false))
          .evaluate()
          .last;
      expect(
        t.getCenter(say).dy,
        closeTo(t.getCenter(isUp ? title : find.byWidget(term.widget)).dy, 8),
      );
      await hearAnswer(t, voice);
    });
  }

  /// The last line of the answer in sight, over the button.
  void expectEnd(WidgetTester t) {
    expect(moreTag(), findsNothing);
    expect(page(t).extentAfter, lessThan(1));
    final last = t.getRect(inSession(find.textContaining('Note: ')).last);
    expect(last.bottom, lessThanOrEqualTo(t.getRect(next).top - 8));
  }

  List<ItemInput> noted(List<ItemInput> words, [String note = 'rare']) => [
    ItemInput(
      words.first.term,
      translations: words.first.translations,
      note: note,
    ),
    ...words.skip(1),
  ];
  for (final (width, height, scale) in [
    (320.0, 568.0, 1.0),
    (375.0, 667.0, 1.0),
    (393.0, 852.0, 1.5),
    (320.0, 568.0, 3.1),
  ]) {
    for (final direction in Direction.values) {
      testWidgets('$width x $height, x$scale, ${direction.name}: "More" leads '
          'to the end', (t) async {
        for (final words in [noted(twoLines), extreme]) {
          for (final isTapped in [true, false]) {
            final voice = await open(
              t,
              words,
              direction,
              width: width,
              height: height,
              scale: scale,
            );
            await t.tap(text('I don’t know'));
            await t.pumpAndSettle();
            await hearAnswer(t, voice);
            expect(moreTag(), findsOneWidget);
            final button = t.getRect(next).top;
            final tag = t.getRect(
              find
                  .descendant(of: moreTag(), matching: find.byType(Container))
                  .last,
            );
            expect(tag.width, lessThanOrEqualTo(84));
            expect(text('More'), scale > 1 ? findsNothing : findsOneWidget);
            expect(tag.bottom, closeTo(button - 12, .01));
            expect(tag.right, width - 16);
            final fade = t.getRect(fadeOverButton);
            expect(fade.bottom, closeTo(button - 8, .01));
            final title = t
                .getRect(find.text('Here it is', skipOffstage: false))
                .bottom;
            final room = fade.bottom - title;
            expect(
              fade.height,
              closeTo(room < 0 ? 36 : room.clamp(8, 36), .01),
            );
            if (isTapped) {
              // Its touch area is larger than what is seen.
              await t.tapAt(Offset(tag.center.dx, button - 8 - 40));
            } else {
              await t.drag(
                inSession(find.byType(Scrollable)).first,
                const Offset(0, -9000),
              );
            }
            await t.pumpAndSettle();
            expectEnd(t);
            // Back again there is something below.
            page(t).jumpTo(page(t).maxScrollExtent - 50);
            await t.pumpAndSettle();
            expect(moreTag(), findsOneWidget);
            expect(t.takeException(), isNull);
            await t.pumpWidget(const SizedBox());
          }
        }
      });
    }
  }

  for (final (width, height, scale) in [
    (375.0, 667.0, 1.3),
    (320.0, 568.0, 1.0),
  ]) {
    testWidgets('$width x $height, x$scale, the first is right: the title is '
        'under the button and fades with the text', (t) async {
      await open(
        t,
        noted(twoLines),
        Direction.recognize,
        place: 0,
        width: width,
        height: height,
        scale: scale,
      );
      // The status bar takes its part of the page.
      const insets = FakeViewPadding(top: 20);
      t.view
        ..padding = insets
        ..viewPadding = insets;
      await t.pumpAndSettle();
      await t.tap(text(optionOf(twoLines.first, Direction.recognize)));
      await t.pumpAndSettle();
      final fade = t.getRect(fadeOverButton);
      expect(t.getRect(text('Correct!')).bottom, greaterThan(fade.bottom));
      expect(fade.height, 36);
    });
  }

  testWidgets('the button of the word is never under "More"', (t) async {
    var atTitle = 0, atWord = 0;
    for (final words in [
      noted(oneLine),
      noted(twoLines),
      noted([
        const ItemInput(
          'mirelosatodolanukasomitule',
          translations: {'yy': 'гость', 'zz-Aaaa': 'guest'},
        ),
        ...oneLine.skip(1),
      ]),
    ]) {
      for (var height = 480.0; height < 700; height += 20) {
        for (final scale in [1.0, 1.5]) {
          final voice = await open(
            t,
            words,
            Direction.recall,
            // All of them in turn, the same every time.
            place: height ~/ 20 % 4,
            width: 320,
            height: height,
            scale: scale,
          );
          await t.tap(text('I don’t know'));
          await t.pumpAndSettle();
          await hearAnswer(t, voice);
          final say = find.byType(SpeakButton, skipOffstage: false);
          expect(say, findsOneWidget);
          if (moreTag().evaluate().isNotEmpty) {
            final rect = t.getRect(say);
            (rect.center.dy -
                            t
                                .getCenter(
                                  find.text('Here it is', skipOffstage: false),
                                )
                                .dy)
                        .abs() <
                    12
                ? atTitle++
                : atWord++;
            final from = page(t).pixels;
            for (final spot in [
              rect.center,
              rect.bottomRight - const Offset(1, 1),
              rect.bottomLeft + const Offset(1, -1),
            ]) {
              // Under "Next" nothing can be touched.
              if (spot.dy > t.getRect(next).top - 8) continue;
              final spoken = voice.words.length;
              await t.tapAt(spot);
              await t.pump();
              expect(voice.words, hasLength(spoken + 1), reason: '$spot');
              await voice.finished('spoken');
              await t.pumpAndSettle();
              expect(page(t).pixels, from);
            }
          }
          await t.pumpWidget(const SizedBox());
        }
      }
    }
    expect(atTitle, greaterThan(0));
    expect(atWord, greaterThan(0));
  });

  testWidgets(
    '"We’ll ask again" is the last if the button is at the title, but '
    'not in "Recall"',
    (t) async {
      for (final direction in [Direction.recognize, Direction.recall]) {
        final voice = await open(
          t,
          noted(oneLine),
          direction,
          place: 0,
          width: 320,
          height: 480,
        );
        await t.tap(text('I don’t know'));
        await t.pumpAndSettle();
        await hearAnswer(t, voice);
        final title = t.getCenter(text('Here it is')).dy;
        expect(
          t.getCenter(inSession(find.byType(SpeakButton)).last).dy,
          closeTo(title, 12),
        );
        page(t).jumpTo(page(t).maxScrollExtent);
        await t.pumpAndSettle();
        final again = t.getRect(text('We’ll ask again')).top;
        final note = t.getRect(text('Note: rare')).top;
        expect(
          again,
          direction == Direction.recall ? lessThan(note) : greaterThan(note),
        );
        await t.pumpWidget(const SizedBox());
      }
    },
  );

  testWidgets('a screen reader does not find "More"', (t) async {
    final semantics = t.ensureSemantics();
    await open(
      t,
      noted(twoLines),
      Direction.recognize,
      width: 320,
      height: 568,
    );
    await t.tap(text('I don’t know'));
    await t.pumpAndSettle();
    expect(moreTag(), findsOneWidget);
    expect(readingOrder(t).join('|'), isNot(contains('More')));
    expect(readingOrder(t).last, 'Next');
    semantics.dispose();
  });

  testWidgets('360 x 800, two lines, right: the soft edge of the bar does not '
      'cut the label', (t) async {
    final label = text('What does this mean?');
    double opacity() => t
        .widget<AnimatedOpacity>(
          find
              .ancestor(of: label, matching: find.byType(AnimatedOpacity))
              .first,
        )
        .opacity;
    for (var place = 0; place < 4; place++) {
      await open(
        t,
        twoLines,
        Direction.recognize,
        place: place,
        width: 360,
        height: 800,
      );
      const insets = FakeViewPadding(top: 24, bottom: 24);
      t.view
        ..padding = insets
        ..viewPadding = insets;
      await t.pumpAndSettle();
      const bar = 24 + Sizes.navBar;
      await t.tap(text(twoLines.first.translations['yy']!));
      await t.pumpAndSettle();
      final top = t.getRect(label).top;
      expect(opacity(), top < bar + 4 ? 0 : 1, reason: 'at $top');
      final limit = page(t).pixels + top - bar - 4;
      for (final (offset, isSeen) in [
        (limit + .5, false),
        (limit - .5, true),
      ]) {
        page(t).jumpTo(offset);
        await t.pumpAndSettle();
        expect(opacity(), isSeen ? 1 : 0);
      }
      await t.pumpWidget(const SizedBox());
    }
  });

  group('the blot before the answer', () {
    double end(WidgetTester t) => t.getRect(row('дом')).bottom + page(t).pixels;

    testWidgets('no room: it is behind the button and takes none', (t) async {
      final words = [...twoLines.take(3), oneLine[2]];
      await open(t, words, Direction.recognize, width: 320, height: 568);
      final button = t.getRect(find.widgetWithText(AppButton, 'I don’t know'));
      expect(t.getSize(blot), const Size.square(50));
      expect(button.expandToInclude(t.getRect(blot)), button);
      final last = [
        for (final word in words)
          t.getRect(row(word.translations['yy']!)).bottom,
      ].reduce((a, b) => a > b ? a : b);
      page(t).jumpTo(page(t).maxScrollExtent);
      await t.pump();
      // The room under a list, without a blot.
      expect(last - page(t).pixels, closeTo(button.top - 8 - Space.s20, .01));
      expect(button.expandToInclude(t.getRect(blot)), button);
    });

    testWidgets('there is room: it looks out as before', (t) async {
      await open(t, oneLine, Direction.recognize);
      expect(page(t).maxScrollExtent, 0);
      expect(t.getSize(blot), const Size.square(Sizes.answerBlot));
      expect(t.getRect(blot).top, greaterThan(end(t)));
    });

    testWidgets('every question decides anew', (t) async {
      // Only the options with the first one have no room.
      final store = readyStore(hints: const ['yy'])
        ..createLesson('Lesson 1', [
          ItemInput('mirelo', translations: {'yy': '$longPhrase $longPhrase'}),
          for (final word in ['ibi', 'obo', 'ulu', 'eke', 'aga', 'udu'])
            ItemInput(word, translations: {'yy': 'тот, кто живёт у $word'}),
        ]);
      for (final card in store.today(canSpeak: true).cards) {
        if (card.direction != Direction.recognize) {
          store.answer(card, correct: true, canSpeak: true);
        }
      }
      await pumpApp(
        t,
        store: store,
        voice: FakePhoneVoice(),
        width: 375,
        height: 667,
      );
      // A real phone of this size: four options of two lines fit.
      const insets = FakeViewPadding(top: 20);
      t.view
        ..padding = insets
        ..viewPadding = insets;
      await tapOn(t, find.widgetWithText(AppButton, 'Review'));
      // From no room to enough of it. The word comes back after "I don't know".
      var was = 0.0;
      while (true) {
        final width = t.getSize(blot).width;
        if (width != 50) {
          expect(width, Sizes.answerBlot);
          expect(page(t).maxScrollExtent, 0);
          if (was == 50) break;
        }
        was = width;
        for (final button in [text('I don’t know'), next]) {
          await t.tap(button);
          await t.pumpAndSettle();
          await t.pump(Motion.secondTap);
        }
      }
    });

    testWidgets('a grid without a sentence keeps it, and has no "More"', (
      t,
    ) async {
      final words = [
        ItemInput(
          'mirelo',
          translations: const {'yy': 'гость'},
          note: longPhrase,
        ),
        const ItemInput('ibi', translations: {'yy': 'река'}),
        const ItemInput('obo', translations: {'yy': 'дом'}),
        const ItemInput('ulu', translations: {'yy': 'лес'}),
      ];
      await open(t, words, Direction.recognize, width: 360, height: 430);
      expect(page(t).maxScrollExtent, greaterThan(0));
      page(t).jumpTo(page(t).maxScrollExtent);
      await t.pump();
      expect(t.getSize(blot), const Size.square(Sizes.answerBlot));
      await t.tap(text('I don’t know'));
      await t.pumpAndSettle();
      page(t).jumpTo(0);
      await t.pumpAndSettle();
      expect(inSession(find.text('More')), findsNothing);
      expect(fadeOverButton, findsNothing);
    });
  });

  for (final direction in Direction.values) {
    testWidgets('why the word is not heard is seen, ${direction.name}', (
      t,
    ) async {
      final voice = await open(t, twoLines, direction);
      await t.tap(text('I don’t know'));
      await t.pumpAndSettle();
      await hearAnswer(t, voice);
      await t.tap(inSession(find.byType(SpeakButton)).hitTestable());
      await t.pump();
      await voice.finished('failed');
      await t.pump();
      expect(find.byType(VoiceReason), findsOneWidget);
      final reason = t.getRect(
        find
            .descendant(
              of: find.byType(CustomMultiChildLayout).last,
              matching: find.byType(Container),
            )
            .last,
      );
      expect(
        const Rect.fromLTRB(0, 59, 393, 852).expandToInclude(reason),
        const Rect.fromLTRB(0, 59, 393, 852),
      );
      for (final translation in twoLines.first.translations.values) {
        for (final rect in seen(t, translation)) {
          expect(reason.overlaps(rect), isFalse, reason: translation);
        }
      }
      await t.pump(const Duration(seconds: 5));
    });
  }

  group('with motion', () {
    const frame = Duration(microseconds: 16667);
    Future<void> play(WidgetTester t, int ms) async {
      for (var past = Duration.zero; past.inMilliseconds < ms; past += frame) {
        await t.pump(frame);
      }
    }

    /// Two lines on a lower phone: the page has to move.
    Future<void> openLow(WidgetTester t) async {
      await open(t, twoLines, Direction.recognize, height: 780);
      reduceMotion(t, false);
      await t.pump();
      expect(page(t).pixels, 0);
    }

    testWidgets('the page goes with the panel and the rows together', (
      t,
    ) async {
      await openLow(t);
      final before = rows(t, twoLines, Direction.recognize);
      await t.tap(text('I don’t know'));
      await t.pump();
      final way = <double>[];
      for (var i = 0; i < 60; i++) {
        await t.pump(frame);
        way.add(page(t).pixels);
        expect(rows(t, twoLines, Direction.recognize), [
          for (final row in before) rectMoreOrLessEquals(row, epsilon: .01),
        ]);
      }
      expect(way.last, greaterThan(20));
      expect(way.toSet().length, greaterThan(10), reason: 'no jump');
      expect([...way]..sort(), way);
      expect(way[27], closeTo(way.last, .01), reason: 'over in 420 ms');
      await play(t, 1500);
      expect(t.takeException(), isNull);
    });

    testWidgets('a tap does not stop it, a drag does', (t) async {
      await openLow(t);
      await t.tap(text('I don’t know'));
      await play(t, 60);
      await t.tap(row(twoLines.first.translations['yy']!));
      await play(t, 1500);
      final end = page(t).pixels;
      expect(end, greaterThan(20));
      await t.pumpWidget(const SizedBox());

      await openLow(t);
      await t.tap(text('I don’t know'));
      await play(t, 60);
      await t.drag(
        inSession(find.byType(Scrollable)).first,
        const Offset(0, 300),
      );
      await play(t, 1500);
      expect(page(t).pixels, lessThan(end - 5));
    });

    testWidgets('393 x 852, two lines: "More" is not in any frame', (t) async {
      for (final direction in Direction.values) {
        final voice = await open(t, twoLines, direction);
        reduceMotion(t, false);
        await t.pump();
        await t.tap(text('I don’t know'));
        for (var i = 0; i < 90; i++) {
          await t.pump(frame);
          final tag = inSession(find.text('More'));
          if (tag.evaluate().isNotEmpty) {
            expect(isDrawn(tag.evaluate().single), isFalse, reason: '$i');
          }
        }
        reduceMotion(t, true);
        await hearAnswer(t, voice);
        await t.pumpWidget(const SizedBox());
      }
    });

    testWidgets('"More" comes when the page stands, and the page goes to the '
        'end smoothly, at once with reduced motion', (t) async {
      for (final isReduced in [false, true]) {
        await open(
          t,
          noted(twoLines),
          Direction.recognize,
          width: 320,
          height: 568,
        );
        reduceMotion(t, isReduced);
        await t.pump();
        await t.tap(text('I don’t know'));
        if (!isReduced) {
          await play(t, 300);
          expect(inSession(find.text('More')), findsNothing);
        }
        await play(t, 1200);
        expect(moreTag(), findsOneWidget);
        final from = page(t).pixels, end = page(t).maxScrollExtent;
        await t.tap(moreTag());
        await t.pump();
        if (isReduced) {
          expect(page(t).pixels, end);
        } else {
          await t.pump(frame);
          await t.pump(frame);
          expect(page(t).pixels, allOf(greaterThan(from), lessThan(end)));
        }
        await play(t, 600);
        expectEnd(t);
        await t.pumpWidget(const SizedBox());
      }
    });

    testWidgets('the user takes the page on the way: "More" comes too', (
      t,
    ) async {
      await open(
        t,
        noted(twoLines),
        Direction.recognize,
        width: 320,
        height: 568,
      );
      reduceMotion(t, false);
      await t.pump();
      await t.tap(text('I don’t know'));
      await play(t, 60);
      final finger = await t.startGesture(const Offset(160, 300));
      await finger.moveBy(const Offset(0, -30));
      await finger.moveBy(const Offset(0, 10));
      await play(t, 1500);
      expect(moreTag(), findsOneWidget);
      await finger.up();
      await play(t, 300);
      expect(moreTag(), findsOneWidget);
    });

    testWidgets('"Next" on the way: the question is at the top, the panel '
        'leaves from where it was', (t) async {
      await openLow(t);
      await t.tap(text('I don’t know'));
      await play(t, 320);
      expect(page(t).pixels, greaterThan(0));
      double edge(Finder panel) {
        var top = double.nan;
        expect(
          t.renderObject(panel),
          paints..something((method, arguments) {
            if (method != #drawPath) return false;
            top = (arguments.first as Path).getBounds().top;
            return true;
          }),
        );
        return t.getTopLeft(panel).dy + top;
      }

      final from = edge(
        find.ancestor(of: blot, matching: find.byType(CustomPaint)).first,
      );
      await t.tap(next);
      await t.pump();
      expect(page(t).pixels, 0);
      expect(
        edge(
          find.descendant(
            of: inSession(find.byType(IgnorePointer)).first,
            matching: find.byType(CustomPaint),
          ),
        ),
        closeTo(from, 1),
      );
      await play(t, 1500);
      expect(page(t).pixels, 0);
      expect(t.takeException(), isNull);
    });

    testWidgets('reduced motion on the way: everything is in its place', (
      t,
    ) async {
      final ends = <double>[];
      for (final isReduced in [false, true]) {
        await openLow(t);
        await t.tap(text('I don’t know'));
        await play(t, 60);
        final way = page(t).pixels;
        if (isReduced) reduceMotion(t, true);
        await play(t, 1500);
        ends.add(page(t).pixels);
        expect(ends.last, greaterThan(way + 1));
        await t.pumpWidget(const SizedBox());
      }
      expect(ends.last, closeTo(ends.first, .01));
      expect(t.takeException(), isNull);
    });

    testWidgets('the label fades before the bar cuts it', (t) async {
      await openLow(t);
      final semantics = t.ensureSemantics();
      final label = text('What does this mean?');
      double opacity() => t
          .widget<FadeTransition>(
            find
                .ancestor(of: label, matching: find.byType(FadeTransition))
                .first,
          )
          .opacity
          .value;
      expect(opacity(), 1);
      await t.tap(text('I don’t know'));
      await play(t, 800);
      expect(opacity(), 0);
      expect(readingOrder(t).join(), contains('What does this mean?'));
      page(t).jumpTo(0);
      await play(t, 300);
      expect(opacity(), 1);
      semantics.dispose();
    });
  });
}
