import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openpagelex/data/models.dart';
import 'package:openpagelex/data/store.dart';
import 'package:openpagelex/ink/ink_body.dart';
import 'package:openpagelex/ink/ink_flight.dart';
import 'package:openpagelex/ink/ink_stage.dart';
import 'package:openpagelex/screens/review.dart';
import 'package:openpagelex/theme/theme.dart';
import 'package:openpagelex/widgets/app_button.dart';
import 'package:openpagelex/widgets/ink_cover.dart';

import '../helpers.dart';

const _frame = Duration(milliseconds: 16);

/// The ink over the translation of a sentence, with all its movements.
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
  const words = [
    ItemInput('mirelo', translations: {'yy': 'гость'}),
    ItemInput('ibi', translations: {'yy': 'река'}),
    ItemInput('obo', translations: {'yy': 'дом'}),
    ItemInput('ulu', translations: {'yy': 'лес'}),
  ];
  const short = ('Ebe mirelo.', 'Это гость.');
  const long = (
    'Sato mirelo lumeta sirope dolanu vire kasomi tule ramuka nori vasu ibidola teku rano.',
    'Гость долго стоит перед тем старым домом, потому что ещё никого здесь не знает.',
  );
  final phrase = ('Ebe mirelo.', longPhrase), word = ('Ebe mirelo.', longWord);
  const rightToLeft = (
    'Ebe mirelo.',
    'كاسو دولان فير تول رموك نور فاس تيك رانو سيروب كاسو دولان فير.',
  );

  final session = find.byType(ReviewScreen);
  Finder inSession(Finder finder) =>
      find.descendant(of: session, matching: finder);
  Finder text(String text) => inSession(find.text(text));
  final cover = inSession(find.byType(InkCover));
  final next = find.widgetWithText(AppButton, 'Next');
  final dontKnow = find.widgetWithText(AppButton, 'I don’t know');
  final blot = inSession(
    find.byWidgetPredicate((w) => w is Blot && w.who == Ink.blot),
  );
  final air = inSession(
    find.byWidgetPredicate(
      (w) => w is CustomPaint && w.foregroundPainter is InkFlightPainter,
    ),
  );
  late FakePhoneVoice phone;

  InkBody blue(WidgetTester t) =>
      t.state<InkStageState>(find.byType(InkStage)).body(Ink.blot);
  ScrollPosition page(WidgetTester t) => t
      .state<ScrollableState>(inSession(find.byType(Scrollable)).first)
      .position;

  Future<void> play(WidgetTester t, int ms, [void Function()? each]) async {
    for (var past = 0; past < ms; past += _frame.inMilliseconds) {
      await t.pump(_frame);
      each?.call();
    }
  }

  /// Whether the letters are drawn.
  bool isOpen(WidgetTester t) =>
      t
          .widget<Opacity>(
            find.descendant(of: cover, matching: find.byType(Opacity)),
          )
          .opacity ==
      1;

  /// How far the ink is shaken by a touch.
  double shake(WidgetTester t) {
    final paint = t.widget<CustomPaint>(
      find.descendant(of: cover, matching: find.byType(CustomPaint)),
    );
    return (paint.foregroundPainter! as InkCoverPainter).shake.value;
  }

  void expectInk(WidgetTester t, {required bool flies}) {
    final canvas = TestRecordingCanvas();
    t.widget<CustomPaint>(air).foregroundPainter!.paint(canvas, Size.zero);
    expect(canvas.invocations, flies ? isNotEmpty : isEmpty);
  }

  /// Opens the question about the first word, the only card for today.
  Future<Store> ask(
    WidgetTester t, {
    Direction direction = Direction.recognize,
    (String, String) sentence = long,
    double width = 393,
    double height = 852,
    double scale = 1,
    bool isReduced = false,
  }) async {
    final language = sentence == rightToLeft ? 'zz-Aaaa' : 'yy';
    final store = newStore()
      ..setUpLanguages(learning: 'xx', hints: const ['yy', 'zz-Aaaa']);
    final lesson = store.createLesson('Lesson 1', words);
    final (body, translation) = sentence;
    store.addText(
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
    for (final card in store.today(canSpeak: true).cards) {
      if (card.direction != direction || card.item.term != 'mirelo') {
        store.answer(card, correct: true, canSpeak: true);
      }
    }
    phone = FakePhoneVoice();
    await pumpApp(
      t,
      store: store,
      voice: phone,
      width: width,
      height: height,
      textScale: scale,
    );
    await tapOn(t, find.widgetWithText(AppButton, 'Review'));
    reduceMotion(t, isReduced);
    await play(t, 1200);
    expect(cover, findsOneWidget);
    return store;
  }

  /// The blots never rest, and the word may still sound.
  Future<void> leave(WidgetTester t) async {
    await play(t, 400);
    if (phone.words.isNotEmpty) await phone.finished('spoken');
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 5));
  }

  for (final (direction, right, wrong) in [
    (Direction.recognize, 'гость', 'река'),
    (Direction.recall, 'mirelo', 'ibi'),
  ]) {
    for (final (button, title) in [
      (right, 'Correct!'),
      (wrong, 'Incorrect'),
      ('I don’t know', 'Here it is'),
    ]) {
      for (final (name, sentence) in [('short', short), ('long', long)]) {
        testWidgets('${direction.name}, $name, "$title": the ink flies to the '
            'blot, and only the page moves', (t) async {
          await ask(t, direction: direction, sentence: sentence);
          expect(isOpen(t), isFalse);
          expectInk(t, flies: false);
          final option = find
              .ancestor(of: text(wrong).last, matching: find.byType(Container))
              .first;
          double room() => t.getTopLeft(option).dy - t.getRect(cover).bottom;
          final before = room(), size = t.getSize(cover);

          await t.tap(text(button).last);
          await t.pump();
          expect(text(title), findsOneWidget);
          expect(isOpen(t), isTrue);
          expectInk(t, flies: true);
          expect((room(), t.getSize(cover)), (before, size));
          await play(t, 400);
          expectInk(t, flies: true);
          // Every drop is a push up, whatever the answer has made it do.
          var gulps = 0, speed = blue(t).jumpV;
          await play(t, 500, () {
            if (blue(t).jumpV < speed - 12) gulps++;
            speed = blue(t).jumpV;
          });
          expect(gulps, greaterThanOrEqualTo(2));
          expectInk(t, flies: false);
          expect((room(), t.getSize(cover)), (before, size));
          await play(t, 3000);
          expect(blue(t).busy, isFalse);
          expect(blue(t).pose, switch (title) {
            'Correct!' => InkPose.good,
            'Incorrect' => InkPose.bad,
            _ => InkPose.calm,
          });
          await leave(t);
        });
      }
    }
  }

  testWidgets('a tap, a long one and a second one: the ink shakes once, '
      'nothing opens', (t) async {
    final store = await ask(t);
    final semantics = t.ensureSemantics();
    final due = store.today(canSpeak: true).cards.length;
    final heard = phone.words.length;
    for (final hold in [Duration.zero, const Duration(seconds: 1)]) {
      final finger = await t.startGesture(t.getCenter(cover));
      await t.pump(hold);
      expect(shake(t) % 1, 0, reason: 'the touch is not over');
      await finger.up();
      await play(t, 160);
      final now = shake(t);
      expect(now, inExclusiveRange(.2, .6));
      await t.tap(cover);
      await play(t, 32);
      expect(shake(t), greaterThan(now), reason: 'does not begin again');
      expect(isOpen(t), isFalse);
      await play(t, 400);
      expect(shake(t), 1);
      await play(t, 400);
      expect(shake(t), 1);
    }
    expect(readingOrder(t).join(), isNot(contains(long.$2)));
    expect(phone.words, hasLength(heard));
    expect(store.today(canSpeak: true).cards, hasLength(due));
    expect(dontKnow, findsOneWidget);
    expectInk(t, flies: false);
    semantics.dispose();
    await leave(t);
  });

  testWidgets('without a touch the ink is still, and a scroll that begins on '
      'it does not shake it', (t) async {
    await ask(t, width: 320, height: 568);
    expect(shake(t), 0);
    final finger = await t.startGesture(t.getCenter(cover));
    for (var i = 0; i < 6; i++) {
      await finger.moveBy(const Offset(0, -10));
      await t.pump(_frame);
    }
    expect(page(t).pixels, greaterThan(20));
    await finger.up();
    await play(t, 500);
    expect(shake(t), 0);
    await leave(t);
  });

  testWidgets('a shake on its way does not hold the answer', (t) async {
    await ask(t);
    await t.tap(cover);
    await play(t, 100);
    await t.tap(text('река'));
    await t.pump();
    expect(isOpen(t), isTrue);
    expectInk(t, flies: true);
    await play(t, 1000);
    expectInk(t, flies: false);
    await leave(t);
  });

  testWidgets('the drops take no touches, and "Next" leaves none of them', (
    t,
  ) async {
    await ask(t);
    await t.tap(text('река'));
    await play(t, 320);
    expectInk(t, flies: true);
    expect(text('дом').hitTestable(), findsOneWidget);
    await t.tap(next);
    await t.pump();
    expect(text('What does this mean?'), findsOneWidget);
    expectInk(t, flies: false);
    final speed = blue(t).pose;
    await play(t, 1000, () => expectInk(t, flies: false));
    expect(blue(t).pose, speed);
    await leave(t);
  });

  for (final isLast in [true, false]) {
    testWidgets('the screen closes on the way of the drops: '
        '${isLast ? 'the last card' : 'the cross'}', (t) async {
      await ask(t);
      await t.tap(isLast ? text('гость') : text('река'));
      await play(t, 320);
      expectInk(t, flies: true);
      if (isLast) {
        await t.tap(next);
      } else {
        Navigator.of(t.element(session)).pop();
      }
      await play(t, 1500);
      expect(session, findsNothing);
      expect(t.takeException(), isNull);
      await leave(t);
    });
  }

  testWidgets(
    'reduced motion: no shake, and the translation is there at once',
    (t) async {
      await ask(t, isReduced: true);
      await t.tap(cover);
      await play(t, 100);
      expect(shake(t), 0);
      expect(isOpen(t), isFalse);
      await t.tap(text('гость'));
      await t.pump();
      expect(isOpen(t), isTrue);
      await play(t, 300, () => expectInk(t, flies: false));
      await leave(t);
    },
  );

  testWidgets('reduced motion turned on while the drops fly', (t) async {
    await ask(t);
    await t.tap(text('река'));
    await play(t, 250);
    expectInk(t, flies: true);
    reduceMotion(t, true);
    await t.pump();
    expectInk(t, flies: false);
    expect(isOpen(t), isTrue);
    await leave(t);
  });

  // The page may take the translation under the bar. Then there is nothing to fly.
  for (final (width, height) in [
    (320.0, 568.0),
    (375.0, 667.0),
    (393.0, 852.0),
  ]) {
    for (final scale in [1.0, 1.3]) {
      for (final (name, sentence) in [
        ('long', long),
        ('80 characters', phrase),
        ('40 letters', word),
        ('right to left', rightToLeft),
      ]) {
        testWidgets('$width, x$scale, $name: a seen translation has a seen '
            'blot', (t) async {
          for (final button in ['гость', 'река', 'I don’t know']) {
            await ask(
              t,
              sentence: sentence,
              width: width,
              height: height,
              scale: scale,
            );
            await scrollTo(t, text(button).first);
            await t.tap(text(button).first);
            await play(t, 160);
            final flies =
                (t.widget<CustomPaint>(air).foregroundPainter!
                        as InkFlightPainter)
                    .flight !=
                null;
            await play(t, 1000);
            final top = t.view.padding.top + Sizes.navBar;
            final isTextSeen = t.getRect(cover).bottom > top + Space.s4;
            final y = t.getCenter(blot).dy;
            final isBlotSeen = y > top && y < t.getRect(next).top;
            expect(flies, isTextSeen, reason: button);
            if (isTextSeen) expect(isBlotSeen, isTrue, reason: button);
            expectInk(t, flies: false);
            expect(t.takeException(), isNull);
            await leave(t);
          }
        });
      }
    }
  }
}
