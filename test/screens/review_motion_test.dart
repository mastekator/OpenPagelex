import 'package:flutter/cupertino.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openpagelex/data/models.dart';
import 'package:openpagelex/data/store.dart';
import 'package:openpagelex/ink/ink_body.dart';
import 'package:openpagelex/ink/ink_stage.dart';
import 'package:openpagelex/screens/review.dart';
import 'package:openpagelex/theme/theme.dart';
import 'package:openpagelex/widgets/app_button.dart';

import '../helpers.dart';

// Reviews with the motion on. All words are made up.
void main() {
  const words = [
    ItemInput('lumeta', translations: {'yy': 'one'}),
    ItemInput('sirope', translations: {'yy': 'two'}),
    ItemInput('dolanu', translations: {'yy': 'three'}),
    ItemInput('mirako', translations: {'yy': 'four'}),
  ];
  const frame = Duration(microseconds: 16667);
  late Store store;

  setUp(() => store = readyStore()..createLesson('Lesson 1', words));

  final session = find.byType(ReviewScreen);
  Finder text(String text) =>
      find.descendant(of: session, matching: find.text(text));
  final next = find.widgetWithText(AppButton, 'Next');
  final dontKnow = find.widgetWithText(AppButton, 'I don’t know');
  Finder blot(Ink who) => find.descendant(
    of: session,
    matching: find.byWidgetPredicate((w) => w is Blot && w.who == who),
  );

  void keep(Direction direction) {
    for (final card in store.today(canSpeak: true).cards) {
      if (card.direction != direction) {
        store.answer(card, correct: true, canSpeak: true);
      }
    }
  }

  InkBody body(WidgetTester t, [Ink who = Ink.blot]) =>
      t.state<InkStageState>(find.byType(InkStage)).body(who);

  Future<void> play(WidgetTester t, int ms) async {
    for (var past = Duration.zero; past.inMilliseconds < ms; past += frame) {
      await t.pump(frame);
    }
  }

  /// Where a blot is drawn on the phone screen.
  Offset drawn(WidgetTester t, [Ink who = Ink.blot]) =>
      t.getCenter(blot(who)) +
      Offset(body(t, who).x, body(t, who).y) *
          (t.getSize(blot(who)).width / 120);

  Future<FakePhoneVoice> open(
    WidgetTester t, {
    Direction direction = Direction.recognize,
    double width = 393,
    double height = 852,
    double textScale = 1,
  }) async {
    keep(direction);
    final phone = FakePhoneVoice();
    await pumpApp(
      t,
      store: store,
      voice: phone,
      width: width,
      height: height,
      textScale: textScale,
    );
    await scrollTo(t, find.widgetWithText(AppButton, 'Review'));
    reduceMotion(t, false);
    await t.pump();
    await t.tap(find.widgetWithText(AppButton, 'Review'));
    await play(t, 900);
    if (direction == Direction.listen) await phone.started();
    return phone;
  }

  /// The options, of which the first [right] or wrong one is taken.
  Finder option(WidgetTester t, {required bool right}) {
    final word = words.firstWhere((w) => text(w.term).evaluate().isNotEmpty);
    final other = words.firstWhere(
      (w) =>
          (w == word) == right &&
          text(w.translations['yy']!).evaluate().isNotEmpty,
    );
    return text(other.translations['yy']!);
  }

  double top(WidgetTester t, String title) => t.getTopLeft(text(title)).dy;

  /// Moves done by the clock of the screen: nothing of it is left after the end.
  double opacity(WidgetTester t) => t
      .widgetList<Opacity>(
        find.descendant(of: session, matching: find.byType(Opacity)),
      )
      .map((w) => w.opacity)
      .reduce((a, b) => a < b ? a : b);

  final answerPanel = find
      .ancestor(of: blot(Ink.blot), matching: find.byType(CustomPaint))
      .first;
  final leavingPanel = find.descendant(
    of: find
        .descendant(of: session, matching: find.byType(IgnorePointer))
        .first,
    matching: find.byType(CustomPaint),
  );

  /// Upper edge of a panel on the phone screen.
  double edge(WidgetTester t, Finder panel) {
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

  testWidgets('a mistake: through the puddle to the kind look', (t) async {
    await open(t);
    final from = drawn(t);
    await t.tap(option(t, right: false));
    await t.pump();
    await t.pump(frame);
    expect((drawn(t) - from).distance, lessThan(12), reason: 'no jump');
    await play(t, 350);
    expect(body(t).pose, InkPose.puddle);
    expect(body(t).now.melt, greaterThan(.7));
    await play(t, 1600);
    expect(body(t).pose, InkPose.bad);
    expect(body(t).busy, isFalse);
  });

  testWidgets('right: drops leave the blots and come back', (t) async {
    await open(t);
    await t.tap(option(t, right: true));
    await play(t, 150);
    for (final (who, count) in [(Ink.blot, 4), (Ink.pink, 2)]) {
      expect(body(t, who).drops.where((d) => d.home == null), hasLength(count));
    }
    await play(t, 2200);
    expect(body(t).pose, InkPose.good);
    expect(body(t).busy, isFalse);
  });

  testWidgets('"Next" in the middle of a mistake drops the rest', (t) async {
    await open(t);
    await t.tap(option(t, right: false));
    await play(t, 320);
    await t.tap(next);
    await play(t, 100);
    expect(text('Incorrect'), findsNothing);
    for (var i = 0; i < 30; i++) {
      await play(t, 50);
      expect(body(t).pose, InkPose.calm);
    }
    expect(body(t).busy, isFalse);
  });

  testWidgets('closing in the middle of a mistake: the look of Today', (
    t,
  ) async {
    await open(t);
    await t.tap(option(t, right: false));
    await play(t, 200);
    await t.tap(find.bySemanticsLabel('End session'));
    await play(t, 2500);
    expect(session, findsNothing);
    final today = t
        .widgetList<Blot>(find.byType(Blot))
        .firstWhere((blot) => blot.who == Ink.blot);
    expect(body(t).pose, today.pose);
    expect(body(t).busy, isFalse);
  });

  testWidgets('the background in the middle of a mistake: the final look', (
    t,
  ) async {
    await open(t);
    await t.tap(option(t, right: false));
    await play(t, 200);
    await t.pump(const Duration(seconds: 5));
    await t.pump();
    expect(body(t).pose, InkPose.bad);
    expect(body(t).now.melt, closeTo(InkPose.bad.melt, .02));
    expect(opacity(t), 1);
  });

  testWidgets('everything is in its place from the first frame', (t) async {
    await open(t);
    for (var i = 0; i < 3; i++) {
      await t.tap(i == 2 ? dontKnow : option(t, right: true));
      await t.pump();
      expect(next.hitTestable(), findsOneWidget);
      await t.pump(Motion.secondTap);
      await t.tap(next);
      await t.pump();
      expect(text(i == 2 ? '3 of 4' : '${i + 2} of 4'), findsOneWidget);
      expect(dontKnow.hitTestable(), findsOneWidget);
      await t.pump(Motion.secondTap);
    }
  });

  testWidgets('reduced motion in the middle: everything is in its place', (
    t,
  ) async {
    await open(t);
    await t.tap(option(t, right: false));
    await play(t, 80);
    final rising = top(t, 'Incorrect');
    reduceMotion(t, true);
    expect(await t.pumpAndSettle(), lessThan(20));
    final still = top(t, 'Incorrect');
    expect(still, lessThan(rising));

    reduceMotion(t, false);
    await t.pump();
    expect(top(t, 'Incorrect'), still);
    await t.pump(Motion.secondTap);
    await t.tap(next);
    await play(t, 80);
    expect(opacity(t), lessThan(1));
    reduceMotion(t, true);
    await t.pump();
    expect(opacity(t), 1);
    await t.pumpAndSettle();
    expect(body(t).busy, isFalse);
  });

  for (final (name, width, scale) in [
    ('393 pt', 393.0, 1.0),
    ('320 pt, large text', 320.0, 1.5),
  ]) {
    testWidgets('the layout is final from the first frame, $name', (t) async {
      store = readyStore()
        ..createLesson('Lesson 1', [
          for (var i = 0; i < 4; i++)
            ItemInput(
              '$i${longWord.substring(1)}',
              translations: {'yy': '$i${longPhrase.substring(1)}'},
            ),
        ]);
      await open(t, width: width, height: 640, textScale: scale);
      ScrollPosition position() => PrimaryScrollController.of(
        t.element(find.descendant(of: session, matching: next)),
      ).position;
      // It may be under the button.
      final answer = find.byWidgetPredicate(
        (w) => w is Blot && w.who == Ink.blot && w.tiltShare == Tilt.ask,
        skipOffstage: false,
      );
      List<double> layout() => [
        position().maxScrollExtent,
        t.getSize(answer).width,
        // On the page, which moves together with the panel.
        RenderAbstractViewport.of(t.renderObject(answer))
            .getOffsetToReveal(t.renderObject(answer), 0)
            .offset,
      ];
      await t.tap(dontKnow);
      await t.pump();
      await t.pump(frame);
      await t.pump(frame);
      final first = layout();
      await play(t, 2000);
      for (final (i, value) in layout().indexed) {
        expect(value, closeTo(first[i], .01));
      }
      expect(t.takeException(), isNull);
      await t.tap(next);
      await play(t, 1500);
      expect(t.takeException(), isNull);
    });
  }

  for (final isMoving in [false, true]) {
    testWidgets('a slow first frame is not a part of the movement, the blots '
        '${isMoving ? 'still move' : 'rest'}', (t) async {
      const slow = Duration(milliseconds: 100);
      List<double> shape(Ink who) {
        final now = body(t, who);
        return [now.x, now.y, ...now.ring];
      }

      await open(t);
      await play(t, isMoving ? 100 : 3000);
      await t.tap(dontKnow);
      await t.pump();
      final start = top(t, 'Here it is'), blue = shape(Ink.blot);
      await t.pump(slow);
      expect(top(t, 'Here it is'), start);
      expect(shape(Ink.blot), blue);
      await t.pump(frame);
      final way = start - top(t, 'Here it is');
      expect(shape(Ink.blot), isNot(blue));
      await play(t, isMoving ? 500 : 3000);
      final whole = start - top(t, 'Here it is');
      expect(whole, closeTo(Motion.riseFrom.dy, .5));
      expect(way, inExclusiveRange(0, whole / 3));

      await t.tap(next);
      await t.pump();
      final pink = shape(Ink.pink);
      expect(opacity(t), Motion.comeOpacity);
      await t.pump(slow);
      expect(opacity(t), Motion.comeOpacity);
      expect(shape(Ink.pink), pink);
      await t.pump(frame);
      expect(opacity(t), inExclusiveRange(Motion.comeOpacity, .6));
      expect(shape(Ink.pink), isNot(pink));
      await play(t, 1500);
      expect(opacity(t), 1);
    });
  }

  testWidgets(
    '"Next" right after the answer: the question comes to its place',
    (t) async {
      await open(t);
      await t.tap(dontKnow);
      await t.pump();
      await t.tap(next);
      await play(t, 1500);
      expect(opacity(t), 1);
      expect(t.renderObject(leavingPanel), paintsNothing);
    },
  );

  testWidgets('the old panel leaves from where it was', (t) async {
    final semantics = t.ensureSemantics();
    await open(t);
    await t.tap(dontKnow);
    await play(t, 1500);
    final from = edge(t, answerPanel);
    await t.tap(next);
    await t.pump();
    expect(edge(t, leavingPanel), closeTo(from, 1));
    expect(find.semantics.byLabel('Here it is').evaluate(), isEmpty);
    expect(dontKnow.hitTestable(), findsOneWidget);
    await play(t, 400);
    expect(t.renderObject(leavingPanel), paintsNothing);
    semantics.dispose();
  });

  testWidgets('a touch goes to the blot seen there', (t) async {
    await open(t);
    final seen = await expectTouchesAsSeen(
      t,
      find.descendant(of: session, matching: find.byType(Blot)),
    );
    expect(seen.keys, unorderedEquals([null, Ink.blot, Ink.pink]));
  });

  testWidgets('a touch goes to the blot under a question that does not fit', (
    t,
  ) async {
    const term = 'mirelo sato dolanu vire';
    store = readyStore()
      ..createLesson('Lesson 1', [
        const ItemInput(term, translations: {'yy': 'five'}),
        ...words.skip(1),
      ]);
    for (final card in store.today(canSpeak: true).cards) {
      if (card.item.term != term) {
        store.answer(card, correct: true, canSpeak: true);
      }
    }
    await open(t, width: 360, height: 640);
    final page = t
        .state<ScrollableState>(
          find.descendant(of: session, matching: find.byType(Scrollable)).first,
        )
        .position;
    expect(page.maxScrollExtent, greaterThan(0));
    page.jumpTo(page.maxScrollExtent);
    await play(t, 1500);
    final seen = await expectTouchesAsSeen(t, blot(Ink.blot));
    expect(seen.keys, contains(Ink.blot));
  });

  testWidgets('a touch of the blot over the panel', (t) async {
    await open(t);
    await t.tap(dontKnow);
    await play(t, 1500);
    expect(body(t).busy, isFalse);
    // The upper part stands out of the panel.
    await t.tapAt(t.getRect(blot(Ink.blot)).topCenter + const Offset(0, 12));
    await play(t, 40);
    expect(body(t).busy, isTrue);
    await play(t, 1500);
    expect(body(t).busy, isFalse);
  });

  testWidgets('no room for the blue blot: it comes out from behind the '
      'button', (t) async {
    await open(t, width: 320, textScale: 1.5);
    final button = t.getRect(find.widgetWithText(AppButton, 'I don’t know'));
    final from = drawn(t);
    expect(button.contains(from), isTrue);
    await t.tap(dontKnow);
    await t.pump();
    expect((drawn(t) - from).distance, lessThan(3));
    expect(body(t).scale, lessThan(.8));
    await play(t, 2500);
    expect(body(t).busy, isFalse);
  });

  testWidgets('it was scrolled away: it grows from below too', (t) async {
    await open(t, height: 430);
    final scroll = PrimaryScrollController.of(t.element(dontKnow));
    scroll.jumpTo(0);
    await play(t, 500);
    // Beyond the lower edge, so nothing draws it.
    expect(blot(Ink.blot), findsNothing);
    await t.tap(dontKnow);
    await t.pump();
    await t.pump(frame);
    expect(body(t).scale, lessThan(.6));
    await play(t, 2000);
    expect(body(t).busy, isFalse);
  });

  testWidgets('a long answer scrolled to the end leaves from there', (t) async {
    store = readyStore(hints: ['yy', 'zz-Aaaa', 'phrase', 'word'])
      ..createLesson('Lesson 1', [
        for (var i = 0; i < 4; i++)
          ItemInput(
            'word$i',
            translations: {
              'yy': 'one $i',
              for (final code in ['zz-Aaaa', 'phrase', 'word'])
                code: '$i $longPhrase',
            },
            note: longPhrase,
          ),
      ]);
    await open(t, height: 680);
    await t.tap(dontKnow);
    await play(t, 1500);
    final scroll = PrimaryScrollController.of(t.element(next));
    final opened = scroll.offset;
    scroll.jumpTo(scroll.position.maxScrollExtent);
    expect(scroll.offset, greaterThan(opened + 20));
    await play(t, 500);
    final from = drawn(t), panel = edge(t, answerPanel);
    await t.tap(next);
    await t.pump();
    expect(scroll.offset, 0);
    expect(edge(t, leavingPanel), closeTo(panel, 1));
    expect((drawn(t) - from).distance, lessThan(2));
    await play(t, 2000);
    expect(body(t).busy, isFalse);
  });

  for (final isSeen in [false, true]) {
    testWidgets(
      'the pink blot was ${isSeen ? 'seen: it flies' : 'scrolled '
                'away: it is in its place at once'}',
      (t) async {
        store = readyStore()
          ..createLesson('Lesson 1', [
            for (var i = 0; i < 4; i++)
              // A long word puts the blot over the question and not at its side.
              ItemInput(
                i.isEven ? '$i $longPhrase' : '$i$longWord',
                translations: {'yy': '$i $longPhrase'},
              ),
          ]);
        await open(t, height: 480);
        double width() => t.getSize(blot(Ink.pink)).width;
        while (true) {
          await t.tap(dontKnow);
          await play(t, 1500);
          final scroll = PrimaryScrollController.of(t.element(next));
          final place = t.getCenter(blot(Ink.pink)).dy + scroll.offset;
          // Its lower edge is just under the bar, or just behind it.
          scroll.jumpTo(place + width() / 2 - 84 + (isSeen ? -4 : 1));
          await play(t, 100);
          final from = drawn(t, Ink.pink), old = width();
          await t.tap(next);
          await t.pump();
          // The same layout keeps the same place, from which nothing flies.
          if (width() == old) {
            await play(t, 1500);
            continue;
          }
          if (isSeen) {
            expect((drawn(t, Ink.pink) - from).distance, lessThan(3));
          }
          for (var i = 0; i < 30 && !isSeen; i++) {
            final way = drawn(t, Ink.pink) - t.getCenter(blot(Ink.pink));
            // Only the hop of a new question.
            expect(way.distance, lessThan(16), reason: 'frame $i');
            await t.pump(frame);
          }
          await play(t, 2000);
          expect(body(t, Ink.pink).busy, isFalse);
          return;
        }
      },
    );
  }

  testWidgets('answered while the screen opens: nothing flies from Today', (
    t,
  ) async {
    keep(Direction.recognize);
    await pumpApp(t, store: store, width: 320, height: 852, textScale: 1.5);
    await scrollTo(t, find.widgetWithText(AppButton, 'Review'));
    reduceMotion(t, false);
    await t.pump();
    await t.tap(find.widgetWithText(AppButton, 'Review'));
    await play(t, 350);
    await t.tap(dontKnow);
    await t.pump();
    await t.pump(frame);
    // It comes out from behind the button.
    final button = t.getRect(find.widgetWithText(AppButton, 'Next'));
    expect(button.contains(drawn(t)), isTrue, reason: '${drawn(t)}');
    await play(t, 2000);
    expect(body(t).busy, isFalse);
  });

  testWidgets('a skipped word of a dictation: no old panel, no blinking of '
      'the keyboard', (t) async {
    final phone = FakePhoneVoice();
    await pumpApp(t, store: store, voice: phone, width: 393, height: 852);
    await tapOn(t, find.text('Lessons').last);
    await tapOn(t, find.text('Lesson 1'));
    await tapOn(t, find.widgetWithText(AppButton, 'Exercises'));
    reduceMotion(t, false);
    await t.pump();
    await t.tap(startOf('Dictation'));
    await play(t, 900);
    expect(t.testTextInput.isVisible, isTrue);
    t.testTextInput.log.clear();
    await phone.finished('failed');
    await t.pump();
    expect(text('1 of 3'), findsOneWidget);
    expect(opacity(t), lessThan(1), reason: 'the new question comes');
    expect(t.renderObject(leavingPanel), paintsNothing);
    await play(t, 1500);
    expect(
      t.testTextInput.log.map((call) => call.method),
      isNot(
        anyOf(contains('TextInput.hide'), contains('TextInput.clearClient')),
      ),
    );
    await phone.finished('spoken');
  });
}
