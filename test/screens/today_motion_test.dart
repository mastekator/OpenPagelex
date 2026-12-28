import 'dart:async';
import 'dart:math';

import 'package:flutter/cupertino.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openpagelex/app.dart';
import 'package:openpagelex/data/models.dart';
import 'package:openpagelex/data/store.dart';
import 'package:openpagelex/ink/ink_body.dart';
import 'package:openpagelex/ink/ink_painter.dart';
import 'package:openpagelex/ink/ink_stage.dart';
import 'package:openpagelex/screens/exercises.dart';
import 'package:openpagelex/screens/review.dart';
import 'package:openpagelex/widgets/app_button.dart';
import 'package:sqlite3/sqlite3.dart';

import '../helpers.dart';

// Today with the motion on. All words are made up.
void main() {
  const frame = Duration(microseconds: 16667);
  final review = find.widgetWithText(AppButton, 'Review');
  final session = find.byType(ReviewScreen);
  final texts = find.byType(BlotText, skipOffstage: false);
  Finder blot([Ink who = Ink.blot]) => find.descendant(
    of: find.byType(HomeTabs, skipOffstage: false),
    matching: find.byWidgetPredicate(
      (w) => w is Blot && w.who == who,
      skipOffstage: false,
    ),
    skipOffstage: false,
  );
  final sub = find.textContaining('Tomorrow');
  late Store store;
  late ValueNotifier<Widget> content;

  List<ItemInput> words(int count, [String prefix = 'w']) => [
    for (var i = 0; i < count; i++)
      ItemInput('$prefix$i', translations: {'yy': 'to $prefix$i'}),
  ];

  setUp(() => store = readyStore()..createLesson('Lesson 1', words(4)));

  void answer(int count) {
    for (final card in store.today(canSpeak: true).cards.take(count)) {
      store.answer(card, correct: true, canSpeak: true);
    }
  }

  double left() => store.overview(canSpeak: true).minLeft;

  InkBody body(WidgetTester t, [Ink who = Ink.blot]) =>
      t.state<InkStageState>(find.byType(InkStage)).body(who);

  Future<void> play(WidgetTester t, int ms) async {
    for (var past = Duration.zero; past.inMilliseconds < ms; past += frame) {
      await t.pump(frame);
    }
  }

  /// The place of a blot as it is painted on the phone screen, without its ring.
  Rect seen(WidgetTester t, [Ink who = Ink.blot]) {
    final paint = find.descendant(
      of: blot(who).first,
      matching: find.byType(CustomPaint, skipOffstage: false),
      skipOffstage: false,
    );
    final body = (t.widget<CustomPaint>(paint).painter! as InkPainter).body;
    final place = t.getRect(blot(who).first);
    return Rect.fromCenter(
      center: place.center + Offset(body.x, body.y) * (place.width / 120),
      width: place.width * body.scale,
      height: place.width * body.scale,
    );
  }

  void expectSeen(Rect rect, Rect other) {
    expect((rect.center - other.center).distance, lessThan(1.5));
    expect(rect.width, closeTo(other.width, 1.5));
  }

  void expectTexts(WidgetTester t, {required bool shown}) {
    expect(texts, findsWidgets);
    for (final element in texts.evaluate()) {
      expect(
        element.renderObject,
        shown ? isNot(paintsNothing) : paintsNothing,
      );
    }
  }

  void expectFinal(WidgetTester t) {
    expect(body(t).text, 1);
    expect(body(t).busy, isFalse);
    expectTexts(t, shown: true);
    for (final who in Ink.values) {
      expectSeen(seen(t, who), t.getRect(blot(who)));
    }
  }

  /// Where a text in the list of lessons is painted, which is not where touches find it.
  double paintedTop(WidgetTester t, Finder text) {
    final moved = find.ancestor(
      of: text,
      matching: find.byElementPredicate(
        (e) => '${e.widget.runtimeType}' == '_InList',
      ),
    );
    final recorded = _PaintedAt();
    final box = t.renderObject<RenderBox>(moved);
    box.paint(recorded, Offset.zero);
    return t.getTopLeft(text).dy + recorded.child.dy;
  }

  /// Starts the app: the first frame of [home] has been drawn after that.
  Future<void> start(
    WidgetTester t, {
    Widget home = const Home(),
    FakePhoneVoice? voice,
    double width = 393,
    double height = 852,
    double textScale = 1,
  }) async {
    content = ValueNotifier(const SizedBox());
    addTearDown(content.dispose);
    await pumpApp(
      t,
      store: store,
      voice: voice,
      width: width,
      height: height,
      textScale: textScale,
      home: ValueListenableBuilder(
        valueListenable: content,
        builder: (_, child, _) => child,
      ),
    );
    content.value = home;
    await t.pump();
  }

  /// Opens a review with [tap], answers [count] cards and starts to close it.
  Future<void> reviewSome(WidgetTester t, int count, {Finder? tap}) async {
    await t.tap(tap ?? review);
    await play(t, 700);
    expect(session, findsOneWidget);
    answer(count);
    await t.pump();
    await t.binding.handlePopRoute();
    await t.pump();
  }

  Future<void> untilClosed(WidgetTester t) async {
    for (var i = 0; session.evaluate().isNotEmpty; i++) {
      expect(i, lessThan(60));
      await t.pump(frame);
    }
    // Only now the page behind it knows.
    await t.pump();
  }

  group('the start of the app:', () {
    for (final (name, count) in [('cards', 0), ('few', 10), ('done', 12)]) {
      testWidgets('$name: gathers from drops once', (t) async {
        answer(count);
        await start(t);
        final layout = [
          for (final e in texts.evaluate()) t.getRect(find.byWidget(e.widget)),
        ];
        expect(body(t).drops, hasLength(7));
        expect(body(t).scale, .3);
        expect(body(t, Ink.pink).scale, 0);
        expectTexts(t, shown: false);
        await play(t, 2600);
        expectFinal(t);
        expect(body(t).pose.joyful, count == 12);
        expect([
          for (final e in texts.evaluate()) t.getRect(find.byWidget(e.widget)),
        ], layout);
      });
    }

    testWidgets('the number is hidden and read aloud at once', (t) async {
      final semantics = t.ensureSemantics();
      await start(t);
      expect(body(t).text, 0);
      expect(find.bySemanticsLabel('12 cards'), findsOneWidget);
      semantics.dispose();
    });

    for (final (name, tap) in [
      ('the button', review),
      ('a lesson', find.text('Lesson 1')),
    ]) {
      testWidgets('$name works from the first frame and ends it', (t) async {
        await start(t);
        await t.tap(tap);
        await t.pump();
        await t.pump(frame);
        expectSeen(seen(t), t.getRect(blot()));
        expectTexts(t, shown: true);
        await play(t, 700);
        expect(session, findsOneWidget);
        await t.binding.handlePopRoute();
        await untilClosed(t);
        await t.pump(frame);
        expectFinal(t);
      });
    }

    final cases = <String, Future<void> Function(WidgetTester)>{
      'after the first run': (t) async {
        store = newStore();
        await start(t);
        store
          ..setUpLanguages(learning: 'xx', hints: ['yy'])
          ..createLesson('Lesson 1', words(4));
        await t.pump();
      },
      'after an empty screen': (t) async {
        store = readyStore();
        await start(t);
        store.createLesson('Lesson 1', words(4));
        await t.pump();
      },
      'after "One more word"': (t) async {
        store = readyStore();
        final id = store.createLesson('Lesson 1', words(1));
        await start(t);
        expect(texts, findsNothing);
        store.addItems(id, words(4, 'v'));
        await t.pump();
      },
      'when the voice is known on another tab': (t) async {
        final gate = Completer<void>();
        await start(t, voice: FakePhoneVoice()..answer = gate.future);
        await t.tap(find.text('Lessons').last);
        await t.pump();
        gate.complete();
        await play(t, 100);
        await t.tap(find.text('Today').last);
        await t.pump();
      },
      'after another tab': (t) async {
        await start(t);
        await play(t, 100);
        await t.tap(find.text('Lessons').last);
        await play(t, 400);
        await t.tap(find.text('Today').last);
        await t.pump();
      },
      'after the background': (t) async {
        await start(t);
        await play(t, 100);
        for (final state in [
          AppLifecycleState.inactive,
          AppLifecycleState.hidden,
          AppLifecycleState.paused,
          AppLifecycleState.hidden,
          AppLifecycleState.inactive,
        ]) {
          t.binding.handleAppLifecycleStateChanged(state);
        }
        await t.pump(const Duration(seconds: 1));
        t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        await t.pump();
      },
      'after the data was replaced': (t) async {
        await start(t);
        await play(t, 2600);
        content.value = const HomeTabs(epoch: 1);
        await t.pump();
      },
    };
    for (final MapEntry(key: name, value: open) in cases.entries) {
      testWidgets('none $name', (t) async {
        await open(t);
        await t.pump(frame);
        expect(body(t).drops, isEmpty);
        expectTexts(t, shown: true);
        // From an empty screen the blot flies to its new place.
        if (!name.startsWith(RegExp('after (an|")'))) {
          expectSeen(seen(t), t.getRect(blot()));
        }
        await play(t, 600);
        expect(body(t).drops, isEmpty);
      });
    }

    testWidgets('waits for the voice', (t) async {
      final gate = Completer<void>();
      await start(t, voice: FakePhoneVoice()..answer = gate.future);
      await play(t, 500);
      expect(blot(), findsNothing);
      gate.complete();
      for (var i = 0; blot().evaluate().isEmpty; i++) {
        expect(i, lessThan(10));
        await t.pump(frame);
      }
      expect(body(t).drops, hasLength(7));
      await play(t, 2600);
      expectFinal(t);
    });
  });

  group('after a review:', () {
    for (final (name, before, count) in [
      ('inside', 0, 2),
      ('out of the blot', 0, 6),
      ('few', 6, 4),
      ('done', 8, 4),
    ]) {
      testWidgets('$name: stands as before, then drains', (t) async {
        answer(before);
        await start(t);
        await play(t, 2600);
        final looks = {for (final who in Ink.values) who: seen(t, who)};
        final share = left();
        await reviewSome(t, count);
        expect(left(), lessThan(share));
        while (session.evaluate().isNotEmpty) {
          for (final who in Ink.values) {
            expectSeen(seen(t, who), looks[who]!);
          }
          expectTexts(t, shown: false);
          await t.pump(frame);
        }
        // The first frame without the review.
        for (final who in Ink.values) {
          expectSeen(seen(t, who), looks[who]!);
        }
        expectTexts(t, shown: false);
        final number = t.getRect(texts.first);
        final isInside = t.getRect(blot()).overlaps(number.deflate(1));
        var drops = 0;
        for (var ms = 0; ms < 2600; ms += 16) {
          await t.pump(frame);
          final now = body(t);
          drops = max(drops, now.drops.length);
          expect(t.getRect(texts.first), number);
          if (now.text > .1 && !isInside) {
            final low = seen(t).center.dy + now.edge(pi) * blotUnit(t);
            expect(low, lessThan(number.top + 4), reason: 'at $ms ms');
          }
          if (now.text == 0) expect(ms, lessThan(700));
        }
        expect(drops, greaterThanOrEqualTo(2));
        expectFinal(t);
      });
    }

    testWidgets('from one lesson on Today: the same', (t) async {
      await start(t);
      await play(t, 2600);
      await reviewSome(t, 6, tap: find.text('Lesson 1'));
      await untilClosed(t);
      expect(body(t).scale, greaterThan(1.1));
      expect(body(t).text, 0);
      await play(t, 2600);
      expectFinal(t);
    });

    testWidgets('no answers: no scene and the number stays', (t) async {
      await start(t);
      await play(t, 2600);
      await reviewSome(t, 0);
      while (session.evaluate().isNotEmpty) {
        expectTexts(t, shown: true);
        await t.pump(frame);
      }
      expectFinal(t);
      await play(t, 300);
      expect(body(t).drops, isEmpty);
    });

    testWidgets('a new day: no scene', (t) async {
      answer(6);
      await start(t);
      await play(t, 2600);
      await t.tap(review);
      await play(t, 700);
      store.createLesson('Lesson 2', words(4, 'v'));
      await t.binding.handlePopRoute();
      await t.pump();
      await untilClosed(t);
      await t.pump(frame);
      expectFinal(t);
    });

    testWidgets('begun in a lesson: the final look at once', (t) async {
      await start(t);
      await play(t, 2600);
      await t.tap(find.text('Lessons').last);
      await play(t, 100);
      await t.tap(find.text('Lesson 1').last);
      await play(t, 700);
      await reviewSome(
        t,
        6,
        tap: find.widgetWithText(AppButton, 'Review 12').hitTestable(),
      );
      await untilClosed(t);
      await t.tap(find.text('Today').last);
      await t.pump();
      await t.pump(frame);
      expect(body(t).drops, isEmpty);
      expectSeen(seen(t), t.getRect(blot()));
      expectTexts(t, shown: true);
    });

    testWidgets('left in the middle: the final look on return', (t) async {
      await start(t);
      await play(t, 2600);
      await reviewSome(t, 6);
      await untilClosed(t);
      await play(t, 200);
      expect(body(t).text, 0);
      await t.tap(find.text('Settings').last);
      await play(t, 400);
      await t.tap(find.text('Today').last);
      await t.pump();
      await t.pump(frame);
      expectFinal(t);
    });

    testWidgets('a new review while the last one closes: its own scene', (
      t,
    ) async {
      await start(t);
      await play(t, 2600);
      await reviewSome(t, 2);
      await play(t, 200);
      expect(session, findsOneWidget);
      await t.tap(review);
      await play(t, 700);
      expect(session, findsOneWidget);
      answer(4);
      await t.pump();
      await t.binding.handlePopRoute();
      await t.pump();
      expectTexts(t, shown: false);
      await untilClosed(t);
      expect(body(t).scale, greaterThan(1.1));
      await play(t, 2600);
      expectFinal(t);
    });

    testWidgets('a new review in the middle is not spoiled by it', (t) async {
      await start(t);
      await play(t, 2600);
      await reviewSome(t, 6);
      await untilClosed(t);
      await play(t, 200);
      await reviewSome(t, 0);
      expect(body(t).scale, closeTo(1, .05));
      await untilClosed(t);
      await t.pump(frame);
      expectFinal(t);
    });
  });

  group('more cards:', () {
    final more = find.textContaining('more new cards');
    final list = find.text('Review one lesson');

    void finish() {
      store.setSetting(Setting.newPerDay, '4');
      answer(4);
    }

    for (final (name, width, height, scale) in [
      ('usual', 393.0, 852.0, 1.0),
      ('large text', 393.0, 1400.0, 1.5),
    ]) {
      testWidgets('drops from the button fill the blot once, $name', (t) async {
        finish();
        await start(t, width: width, height: height, textScale: scale);
        await play(t, 2600);
        final looks = {for (final who in Ink.values) who: seen(t, who)};
        final button = t.getCenter(find.byType(AppButton));
        final title = t.getTopLeft(find.text('Practice before class')).dy;
        await t.tap(more);
        await t.pump();
        for (final who in Ink.values) {
          expectSeen(seen(t, who), looks[who]!);
        }
        expectTexts(t, shown: false);
        expect(review.hitTestable(), findsOneWidget);
        // Five drops stand in a row around the place of the button.
        final drops = [
          for (final d in body(t).drops)
            if (d.isWaiting)
              t.getCenter(blot()) + Offset(d.x, d.y) * blotUnit(t),
        ];
        expect(drops, hasLength(5));
        expect((drops[2] - button).distance, lessThan(1.5));
        expect(paintedTop(t, list), closeTo(title, 1));

        var size = 0.0;
        for (var ms = 0; ms < 2600; ms += 16) {
          await t.pump(frame);
          final now = body(t);
          if (ms < 400) expect(now.text, 0, reason: 'at $ms ms');
          if (now.scale > size) size = now.scale;
          if (ms > 1300) expect(now.text, 1, reason: 'at $ms ms');
        }
        expect(size, lessThan(1.2));
        expect(paintedTop(t, list), closeTo(t.getTopLeft(list).dy, .1));
        expectFinal(t);
        // Nothing plays again when the page is built once more.
        store.setSetting(Setting.sounds, '0');
        await t.pump();
        await t.pump(frame);
        expectFinal(t);
      });
    }

    testWidgets('a scrolled page goes to its top, the list is in place', (
      t,
    ) async {
      finish();
      await start(t, width: 320, height: 568, textScale: 1.5);
      await play(t, 2600);
      final scroll = t.state<ScrollableState>(find.byType(Scrollable).first);
      while (more.hitTestable().evaluate().isEmpty) {
        scroll.position.jumpTo(scroll.position.pixels + 60);
        await t.pump();
      }
      expect(scroll.position.pixels, greaterThan(0));
      await play(t, 200);
      await t.tap(more);
      await t.pump();
      expect(scroll.position.pixels, 0);
      await play(t, 2600);
      expectFinal(t);
      while (list.evaluate().isEmpty) {
        scroll.position.jumpTo(scroll.position.pixels + 60);
        await t.pump();
      }
      expect(paintedTop(t, list), closeTo(t.getTopLeft(list).dy, .1));
    });

    testWidgets('reduced motion: everything is there at once', (t) async {
      reduceMotion(t, true);
      finish();
      await start(t, width: 393, height: 852);
      await t.pumpAndSettle();
      await t.tap(more);
      await t.pump();
      expectTexts(t, shown: true);
      expect(paintedTop(t, list), closeTo(t.getTopLeft(list).dy, .1));
      expect(
        t
            .widget<FadeTransition>(
              find
                  .ancestor(
                    of: find.text('4 of them are new'),
                    matching: find.byType(FadeTransition),
                  )
                  .first,
            )
            .opacity
            .value,
        1,
      );
      await t.pumpAndSettle();
      expectSeen(seen(t), t.getRect(blot()));
    });

    testWidgets('reviewed at once: the review has its own scene', (t) async {
      finish();
      await start(t, width: 393, height: 852);
      await play(t, 2600);
      await t.tap(more);
      await t.pump();
      await reviewSome(t, 2);
      await untilClosed(t);
      await play(t, 2600);
      expect(left(), .5);
      expectFinal(t);
    });

    testWidgets('a review that ends after midnight: no scene', (t) async {
      var now = testNow();
      store = readyStore(now: () => now)..createLesson('Lesson 1', words(4));
      finish();
      await start(t, width: 393, height: 852);
      await play(t, 2600);
      await t.tap(more);
      await t.pump();
      await play(t, 2600);
      await t.tap(review);
      await play(t, 700);
      answer(2);
      now = now.add(const Duration(days: 1));
      await t.binding.handlePopRoute();
      await untilClosed(t);
      expect(left(), 1);
      expect(body(t).drops, isEmpty);
      expect(body(t).text, 1);
    });
  });

  /// The launch is over, and what was heard and felt is forgotten.
  Future<void> untilSettled(
    WidgetTester t,
    FakePhoneVoice phone,
    FakeMotor motor,
  ) async {
    await play(t, 2600);
    phone.calls.clear();
    motor.touches.clear();
  }

  group('the sound and the vibration of the gathering blot:', () {
    const launch = [.25, .25, .3, .3, .65], more = [.25, .32, .4, .48, .6];
    final moreCards = find.textContaining('more new cards');
    late FakePhoneVoice phone;
    late FakeMotor motor;

    setUp(() {
      phone = FakePhoneVoice();
      motor = FakeMotor();
    });

    void finish() {
      store.setSetting(Setting.newPerDay, '4');
      answer(4);
    }

    /// Until the first of [count] drops has joined the blot. Nothing is heard or felt before.
    Future<void> untilFirstDrop(WidgetTester t, int count) async {
      // Before them are those that were around a joyful blot.
      final drops = body(t).drops.reversed.take(count).toList();
      expect(drops, hasLength(count));
      for (var i = 0; drops.every(body(t).drops.contains); i++) {
        expect(i, lessThan(60));
        expect(phone.sounds, isEmpty);
        expect(motor.touches, isEmpty);
        await t.pump(frame);
      }
      // The timers of this frame.
      await t.pump(Duration.zero);
    }

    void expectSilence() {
      expect(phone.sounds, isEmpty);
      expect(motor.touches, isEmpty);
    }

    for (final isDone in [false, true]) {
      testWidgets('launch${isDone ? ', all done for today' : ''}: once, from '
          'the first drop', (t) async {
        if (isDone) finish();
        await start(t, voice: phone);
        await untilFirstDrop(t, 7);
        expect(phone.sounds, ['drops/gather']);
        expect(motor.strengths, launch.take(1));
        await play(t, 320);
        expect(motor.strengths, launch);
        await play(t, 2600);
        store.setSetting(Setting.newPerDay, '30');
        await play(t, 1000);
        expect(phone.sounds, ['drops/gather']);
        expect(motor.strengths, launch);
        expect(phone.count('hushSound'), 0);
      });
    }

    for (final (name, width, height, scale) in [
      ('usual', 393.0, 852.0, 1.0),
      ('large text', 393.0, 1400.0, 1.5),
      ('the largest text', 320.0, 2600.0, 3.12),
    ]) {
      testWidgets('more cards, $name: once, from the first drop', (t) async {
        finish();
        await start(
          t,
          voice: phone,
          width: width,
          height: height,
          textScale: scale,
        );
        await untilSettled(t, phone, motor);
        await t.tap(moreCards);
        await t.pump();
        await untilFirstDrop(t, 5);
        expect(phone.sounds, ['drops/gather']);
        expect(motor.strengths, more.take(1));
        await play(t, 320);
        expect(motor.strengths, more);
        await play(t, 2600);
        expect(phone.sounds, ['drops/gather']);
        expect(motor.strengths, more);
      });
    }

    testWidgets('no space for more cards: none', (t) async {
      final db = sqlite3.openInMemory();
      store = readyStore(db: db)..createLesson('Lesson 1', words(4));
      finish();
      await start(t, voice: phone);
      await untilSettled(t, phone, motor);
      fillDatabase(db);
      await t.tap(moreCards);
      await play(t, 1000);
      expectSilence();
    });

    testWidgets('reduced motion: none at launch, one touch for more cards', (
      t,
    ) async {
      reduceMotion(t, true);
      finish();
      await start(t, voice: phone);
      await play(t, 1000);
      expectSilence();
      await t.tap(moreCards);
      await t.pump();
      await t.pump(Duration.zero);
      expect(phone.sounds, ['drops/gather']);
      expect(motor.strengths, [.6]);
      await play(t, 1000);
      expect(phone.sounds, hasLength(1));
      expect(motor.touches, hasLength(1));
    });

    for (final (setting, sounds, touches) in [
      (Setting.sounds, <String>[], launch),
      (Setting.vibration, ['drops/gather'], <double>[]),
    ]) {
      testWidgets('only ${setting.name} are off', (t) async {
        store.setSetting(setting, '0');
        await start(t, voice: phone);
        await play(t, 1000);
        expect(phone.sounds, sounds);
        expect(motor.strengths, touches);
      });
    }

    testWidgets('a review begun meanwhile: it fades out, no more touches', (
      t,
    ) async {
      await start(t, voice: phone);
      await untilFirstDrop(t, 7);
      await play(t, 80);
      final felt = motor.touches.length;
      expect(felt, inInclusiveRange(1, 3));
      await t.tap(review);
      await play(t, 1000);
      expect(session, findsOneWidget);
      expect(phone.count('hushSound'), 1);
      expect(phone.sounds, ['drops/gather']);
      expect(motor.touches, hasLength(felt));
      // The review waits for the voice until it is closed.
      await t.binding.handlePopRoute();
      await play(t, 700);
    });

    for (final isTab in [true, false]) {
      testWidgets('${isTab ? 'another tab' : 'a review'} opened before the '
          'first drop: none, also after the return', (t) async {
        await start(t, voice: phone);
        await play(t, 100);
        await t.tap(isTab ? find.text('Settings').last : review);
        await play(t, 1000);
        expectSilence();
        if (isTab) {
          await t.tap(find.text('Today').last);
        } else {
          await t.binding.handlePopRoute();
        }
        await play(t, 2600);
        expectSilence();
        expectFinal(t);
      });
    }

    testWidgets('the background before the first drop: none, also after the '
        'return', (t) async {
      await start(t, voice: phone);
      await play(t, 100);
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
      ]) {
        t.binding.handleAppLifecycleStateChanged(state);
      }
      await t.binding.delayed(const Duration(seconds: 2));
      expectSilence();
      for (final state in [
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        t.binding.handleAppLifecycleStateChanged(state);
      }
      await play(t, 2600);
      expectSilence();
      expectFinal(t);
    });

    testWidgets('the first start and Today without lessons: none', (t) async {
      store = readyStore();
      await start(t, voice: phone);
      await play(t, 1000);
      expectSilence();
      store = newStore();
      await start(t, voice: phone);
      await play(t, 1000);
      expectSilence();
    });
  });

  group('the sound and the vibration after a review:', () {
    /// Goes on for longer than any sound waits.
    Future<List<String>> heard(WidgetTester t, FakePhoneVoice phone) async {
      await play(t, 1000);
      return phone.sounds;
    }

    for (final (count, isStill, sounds, touches) in [
      (0, false, <String>[], <double>[]),
      (6, false, ['drops/drops'], [.5, .4, .32, .25]),
      (6, true, ['drops/drops'], [.5]),
      (12, false, ['drops/drops', 'drops/finish'], [.6, .75, 1]),
      (12, true, ['drops/finish'], [1]),
    ]) {
      testWidgets('$count of 12 cards${isStill ? ', reduced motion' : ''}', (
        t,
      ) async {
        final phone = FakePhoneVoice();
        final motor = FakeMotor();
        await start(t, voice: phone);
        reduceMotion(t, isStill);
        await untilSettled(t, phone, motor);
        await reviewSome(t, count);
        while (session.evaluate().isNotEmpty) {
          expect(phone.sounds, isEmpty, reason: 'not before the scene');
          expect(motor.touches, isEmpty, reason: 'not before the scene');
          await t.pump(frame);
        }
        expect(await heard(t, phone), sounds);
        // The line has no touch of its own.
        expect(
          find.textContaining('grew today'),
          count == 12 ? findsOneWidget : findsNothing,
        );
        // A new build of the page is not a new scene.
        store.setSetting(Setting.newPerDay, '30');
        expect(await heard(t, phone), sounds);
        expect(motor.strengths, touches);
      });
    }

    testWidgets('none when the review was begun in a lesson', (t) async {
      final phone = FakePhoneVoice();
      final motor = FakeMotor();
      await start(t, voice: phone);
      await untilSettled(t, phone, motor);
      await t.tap(find.text('Lessons').last);
      await play(t, 100);
      await t.tap(find.text('Lesson 1').last);
      await play(t, 700);
      await reviewSome(
        t,
        6,
        tap: find.widgetWithText(AppButton, 'Review 12').hitTestable(),
      );
      await untilClosed(t);
      await t.tap(find.text('Today').last);
      expect(await heard(t, phone), isEmpty);
      expect(motor.touches, isEmpty);
    });

    for (final isClosed in [false, true]) {
      testWidgets('none when the user left for a tab '
          '${isClosed ? 'before the sound' : 'before the scene'}', (t) async {
        final phone = FakePhoneVoice();
        final motor = FakeMotor();
        await start(t, voice: phone);
        await untilSettled(t, phone, motor);
        await reviewSome(t, 6);
        if (isClosed) await untilClosed(t);
        await play(t, 250);
        expect(session, isClosed ? findsNothing : findsOneWidget);
        await t.tap(find.text('Settings').last);
        await t.pump();
        await untilClosed(t);
        expect(await heard(t, phone), isEmpty);
        expect(motor.touches, isEmpty);
      });
    }

    testWidgets('none when exercises have opened over the tabs', (t) async {
      final phone = FakePhoneVoice();
      final motor = FakeMotor();
      await start(t, voice: phone);
      await untilSettled(t, phone, motor);
      await reviewSome(t, 12);
      await play(t, 250);
      expect(session, findsOneWidget);
      await t.tap(find.text('Lesson 1'));
      await t.pump();
      await untilClosed(t);
      expect(await heard(t, phone), isEmpty);
      expect(motor.touches, isEmpty);
      expect(find.byType(ExercisesScreen), findsOneWidget);
    });
  });

  for (final (name, count) in [('start', null), ('review', 6), ('done', 12)]) {
    testWidgets('reduced motion in the middle, $name: the end', (t) async {
      await start(t);
      if (count != null) {
        await play(t, 2600);
        await reviewSome(t, count);
        await untilClosed(t);
      }
      await play(t, 200);
      expect(body(t).text, 0);
      reduceMotion(t, true);
      await t.pumpAndSettle();
      expectTexts(t, shown: true);
      expectSeen(seen(t), t.getRect(blot()));
      reduceMotion(t, false);
      await t.pump();
      await play(t, 600);
      expectFinal(t);
    });

    testWidgets('scrolled away in the middle, $name: the texts are there, '
        'and nothing plays again', (t) async {
      store.createLesson(longPhrase, words(1, 'v'));
      for (var i = 0; i < 20; i++) {
        store.createLesson('Lesson $i', words(1, 'u$i'));
      }
      final all = store.today(canSpeak: true).cards.length;
      await start(t, width: 320, height: 568, textScale: 1.5);
      final scroll = t.state<ScrollableState>(find.byType(Scrollable).first);
      if (count != null) {
        await play(t, 2600);
        await t.ensureVisible(review);
        await play(t, 100);
        await reviewSome(t, count == 12 ? all : count);
        scroll.position.jumpTo(0);
        await untilClosed(t);
      }
      await play(t, 100);
      expect(body(t).text, 0);
      if (count == 12) {
        // The blots are above the edge, the texts under them are not.
        scroll.position.jumpTo(
          t.getRect(find.text('All done for today')).top + 2,
        );
        await t.pump();
        await t.pump(frame);
        await t.pump(frame);
        for (final text in [find.text('All done for today'), sub]) {
          expect(
            t.renderObject(
              find.ancestor(of: text, matching: find.byType(BlotText)),
            ),
            isNot(paintsNothing),
          );
        }
      }
      expect(t.takeException(), isNull);
      scroll.position.jumpTo(scroll.position.maxScrollExtent);
      await play(t, 400);
      expect(blot(), findsNothing);
      scroll.position.jumpTo(0);
      await t.pump();
      await t.pump(frame);
      expect(body(t).text, 1);
      expect(body(t).drops.where((d) => d.home == null), isEmpty);
      expectSeen(seen(t), t.getRect(blot()));
    });
  }

  testWidgets('a touch goes through the number to the blot', (t) async {
    await start(t);
    await play(t, 2600);
    expect(body(t).busy, isFalse);
    await t.tapAt(t.getCenter(texts.first));
    await t.pump(frame);
    expect(body(t).busy, isTrue);
  });

  for (final width in [320.0, 393.0]) {
    for (final (name, count) in [('all', 0), ('75%', 3)]) {
      testWidgets(
        'a touch goes to the blot seen there, $name left, $width pt',
        (t) async {
          answer(count);
          await start(t, width: width);
          await play(t, 2600);
          expect(left(), 1 - count / 12);
          final seen = await expectTouchesAsSeen(
            t,
            find.descendant(
              of: find.byType(HomeTabs),
              matching: find.byType(Blot),
            ),
          );
          expect(seen.keys, unorderedEquals([null, ...Ink.values]));

          for (final who in [Ink.pink, Ink.amber]) {
            await t.tapAt(t.getCenter(blot(who)));
            await t.pump(frame);
            expect(Ink.values.where((w) => body(t, w).busy), [who]);
            await play(t, 1500);
          }
          await t.tapAt(t.getRect(blot()).topLeft + const Offset(4, 4));
          await t.pump(frame);
          expect(Ink.values.where((w) => body(t, w).busy), isEmpty);
        },
      );
    }
  }

  testWidgets('a touch goes to the blot seen there, no lessons', (t) async {
    store = readyStore();
    await start(t);
    await play(t, 2600);
    final seen = await expectTouchesAsSeen(
      t,
      find.descendant(of: find.byType(HomeTabs), matching: find.byType(Blot)),
    );
    expect(seen.keys, unorderedEquals([null, Ink.blot, Ink.pink]));
  });
}

double blotUnit(WidgetTester t) =>
    t
        .getSize(find.byWidgetPredicate((w) => w is Blot && w.who == Ink.blot))
        .width /
    120;

/// Keeps where a render object paints its child and draws nothing.
class _PaintedAt extends Fake implements PaintingContext {
  late Offset child;

  @override
  void paintChild(RenderObject child, Offset offset) => this.child = offset;
}
