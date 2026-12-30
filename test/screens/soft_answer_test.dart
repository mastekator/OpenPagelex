import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:openpagelex/data/models.dart';
import 'package:openpagelex/data/store.dart';
import 'package:openpagelex/screens/review.dart';
import 'package:openpagelex/theme/theme.dart';
import 'package:openpagelex/widgets/app_button.dart';
import 'package:openpagelex/widgets/soft_edge.dart';

import '../helpers.dart';

const frame = Duration(milliseconds: 16);

// The edge and the color of the options with the motion on. All words are made up.
void main() {
  const short = ['one', 'two', 'three', 'four'];
  late Store store;

  final session = find.byType(ReviewScreen);
  Finder text(String text) =>
      find.descendant(of: session, matching: find.text(text));

  Future<void> frames(WidgetTester t, int count) async {
    for (var i = 0; i < count; i++) {
      await t.pump(frame);
    }
  }

  /// One question, whose right answer is the first of [options].
  Future<FakePhoneVoice> open(
    WidgetTester t, {
    List<String> options = short,
    double width = 393,
    double height = 852,
    double textScale = 1,
    Brightness brightness = Brightness.light,
  }) async {
    store = readyStore();
    store.createLesson('Lesson 1', [
      for (final (i, option) in options.indexed)
        ItemInput('mirelo$i', translations: {'yy': option}),
    ]);
    for (final card in store.today(canSpeak: true).cards) {
      if (card.direction != Direction.recognize ||
          card.item.term != 'mirelo0') {
        store.answer(card, correct: true, canSpeak: true);
      }
    }
    final phone = FakePhoneVoice();
    await pumpApp(
      t,
      store: store,
      voice: phone,
      width: width,
      height: height,
      textScale: textScale,
      brightness: brightness,
    );
    await scrollTo(t, find.widgetWithText(AppButton, 'Review'));
    reduceMotion(t, false);
    await t.pump();
    await t.tap(find.widgetWithText(AppButton, 'Review'));
    await frames(t, 60);
    return phone;
  }

  Finder optionOf(String option) =>
      find.ancestor(of: text(option), matching: find.byType(SoftEdge)).first;
  SoftEdgeState edgeOf(WidgetTester t, String option) =>
      t.state<SoftEdgeState>(optionOf(option));

  /// Reads colors of the screen.
  Future<Color Function(Offset)> look(WidgetTester t) async {
    late int width;
    late ByteData data;
    await t.runAsync(() async {
      final layer = t.binding.renderViews.single.debugLayer! as OffsetLayer;
      final image = await layer.toImage(Offset.zero & t.view.physicalSize);
      width = image.width;
      data = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
      image.dispose();
    });
    return (Offset at) {
      final i = (at.dy.floor() * width + at.dx.floor()) * 4;
      return Color.fromARGB(
        255,
        data.getUint8(i),
        data.getUint8(i + 1),
        data.getUint8(i + 2),
      );
    };
  }

  /// Whether there is a [color] close to [place]. A letter may be right in it.
  bool has(Color Function(Offset) at, Offset place, Color color) => [
    for (var x = -12.0; x <= 12; x += 2)
      for (var y = -12.0; y <= 12; y += 2) at(place + Offset(x, y)),
  ].contains(color);

  for (final brightness in Brightness.values) {
    testWidgets('$brightness: the color spreads from the finger '
        'and from the middle', (t) async {
      // High enough for the panel: the options stay where they are.
      await open(t, height: 1200, brightness: brightness);
      final c = AppTheme.of(t.element(session));
      final wrong = t.getRect(optionOf('two'));
      final right = t.getRect(optionOf('one'));
      final touch = wrong.bottomRight - const Offset(30, 30);
      final finger = await t.startGesture(touch);
      await frames(t, 8);
      await finger.up();
      await t.pump();
      expect(edgeOf(t, 'two').isMoving, isTrue);

      await frames(t, 8);
      var at = await look(t);
      expect(at(touch), c.bad);
      expect(at(wrong.topLeft + const Offset(20, 40)), c.surf);
      expect(has(at, right.center, c.good), isTrue);
      expect(at(right.topLeft + const Offset(10, 50)), c.surf);
      // Nothing outside of the plate.
      expect(at(wrong.bottomRight + const Offset(-1, -1)), isNot(c.bad));

      await frames(t, 120);
      expect(edgeOf(t, 'one').isMoving, isFalse);
      expect(edgeOf(t, 'two').isMoving, isFalse);
      at = await look(t);
      // The marks have made both rows a little higher.
      for (final (rect, color) in [
        (t.getRect(optionOf('two')), c.bad),
        (t.getRect(optionOf('one')), c.good),
      ]) {
        for (final corner in [
          rect.topLeft + const Offset(16, 16),
          rect.topRight + const Offset(-16, 16),
          rect.bottomLeft + const Offset(16, -20),
          rect.bottomRight + const Offset(-16, -20),
        ]) {
          expect(at(corner), color);
        }
      }
    });
  }

  testWidgets('the answer does not wait for the color', (t) async {
    final phone = await open(t);
    expect(store.today(canSpeak: true).cards, hasLength(1));
    await t.tap(text('one'));
    // Before the first frame with the color.
    expect(store.today(canSpeak: true).cards, isEmpty);
    await t.pump();
    expect(find.text('Next'), findsOneWidget);
    await frames(t, 20);
    // It has its own time, in step with the blots.
    expect(phone.sounds, isNotEmpty);
    expect(edgeOf(t, 'one').isMoving, isTrue);
    await frames(t, 60);
  });

  testWidgets('a tap of a screen reader: from the middle', (t) async {
    final handle = t.ensureSemantics();
    await open(t, height: 1200);
    final c = AppTheme.of(t.element(session));
    final wrong = t.getRect(optionOf('two'));
    // This touch goes away and is not the place of the answer.
    final finger = await t.startGesture(wrong.topLeft + const Offset(20, 40));
    await frames(t, 4);
    await finger.moveBy(const Offset(0, 30));
    await finger.up();
    await frames(t, 60);
    expect(text('Next'), findsNothing);
    t.semantics.performAction(
      find.semantics.byLabel('two'),
      SemanticsAction.tap,
    );
    await t.pump();
    await frames(t, 8);
    final at = await look(t);
    expect(has(at, wrong.center, c.bad), isTrue);
    expect(at(wrong.topLeft + const Offset(20, 40)), c.surf);
    await frames(t, 60);
    handle.dispose();
  });

  testWidgets('a finger that goes away: the edge comes back, no answer', (
    t,
  ) async {
    await open(t);
    final label = t.getTopLeft(text('two'));
    final size = t.getSize(optionOf('two'));
    final finger = await t.startGesture(t.getCenter(text('two')));
    await frames(t, 30);
    expect(
      t.getTopLeft(text('two')).dy,
      moreOrLessEquals(label.dy + 2, epsilon: .1),
    );
    expect(t.getSize(optionOf('two')), size);
    await finger.moveBy(const Offset(25, 0));
    await t.pump();
    expect(edgeOf(t, 'two').isMoving, isTrue);
    await frames(t, 100);
    expect(edgeOf(t, 'two').isMoving, isFalse);
    expect(t.getTopLeft(text('two')), label);
    await finger.up();
    await frames(t, 5);
    expect(find.text('Next'), findsNothing);
  });

  testWidgets('a pulled list: the edge comes back, no answer', (t) async {
    await open(t, height: 480);
    await scrollTo(t, text('three'));
    final finger = await t.startGesture(t.getCenter(text('three')));
    await frames(t, 10);
    for (var i = 0; i < 6; i++) {
      await finger.moveBy(const Offset(0, 8));
      await t.pump(frame);
    }
    await frames(t, 100);
    expect(edgeOf(t, 'three').isMoving, isFalse);
    await finger.up();
    await frames(t, 5);
    expect(find.text('Next'), findsNothing);
  });

  testWidgets('reduced motion: sinks by 2 and takes the color at once', (
    t,
  ) async {
    await open(t);
    reduceMotion(t, true);
    await t.pump();
    final c = AppTheme.of(t.element(session));
    final label = t.getTopLeft(text('two'));
    final rect = t.getRect(optionOf('two'));
    final finger = await t.startGesture(t.getCenter(text('two')));
    await t.pump(const Duration(milliseconds: 120));
    expect(t.getTopLeft(text('two')), label + const Offset(0, 2));
    await finger.up();
    await t.pump();
    expect(edgeOf(t, 'two').isMoving, isFalse);
    final at = await look(t);
    expect(at(rect.topLeft + const Offset(16, 30)), c.bad);
  });

  testWidgets('reduced motion on the way: the whole color at once', (t) async {
    await open(t);
    final c = AppTheme.of(t.element(session));
    final rect = t.getRect(optionOf('two'));
    await t.tapAt(rect.bottomRight - const Offset(30, 30));
    await frames(t, 4);
    reduceMotion(t, true);
    await t.pump();
    expect(edgeOf(t, 'two').isMoving, isFalse);
    expect((await look(t))(rect.topLeft + const Offset(16, 30)), c.bad);
  });

  testWidgets('"Next" on the way: the same card starts anew', (t) async {
    await open(t);
    final c = AppTheme.of(t.element(session));
    await t.tap(text('two'));
    await frames(t, 20);
    final edge = edgeOf(t, 'two');
    expect(edge.isMoving, isTrue);
    await t.tap(find.text('Next'));
    await t.pump();
    // The only card of the session comes again.
    expect(text('mirelo0'), findsOneWidget);
    expect(edge.mounted, isFalse);
    for (final option in short) {
      expect(edgeOf(t, option).isMoving, isFalse);
    }
    await frames(t, 60);
    final at = await look(t);
    for (final option in short) {
      expect(at(t.getCenter(optionOf(option)) - const Offset(0, 22)), c.surf);
    }
  });

  for (final (width, scale) in [(320.0, 1.0), (393.0, 1.0), (320.0, 3.0)]) {
    for (final options in [
      short,
      [longWord, longPhrase, 'three', 'four'],
    ]) {
      testWidgets('$width, x$scale, ${options.first}: labels stay while the '
          'color spreads', (t) async {
        await open(t, options: options, width: width, textScale: scale);
        final other = options[1];
        await t.ensureVisible(text(other));
        await t.pump();
        final before = [
          for (final option in options) t.getSize(optionOf(option)).width,
        ];
        final finger = await t.startGesture(t.getCenter(text(other)));
        await frames(t, 10);
        expect([
          for (final option in options) t.getSize(optionOf(option)).width,
        ], before);
        await finger.up();
        await t.pump();
        List<Offset> places() => [
          for (final option in options.take(2)) ...[
            t.getTopLeft(text(option).first) - t.getTopLeft(optionOf(option)),
            t.getSize(optionOf(option)).bottomRight(Offset.zero),
          ],
        ];
        final first = places();
        for (var i = 0; i < 60; i++) {
          await t.pump(frame);
          for (final (j, place) in places().indexed) {
            expect((place - first[j]).distance, lessThan(.01));
          }
        }
        expect(edgeOf(t, other).isMoving, isFalse);
        expect(t.takeException(), isNull);
      });
    }
  }

  testWidgets('the button that plays the word is soft; while it waits it '
      'sinks by 2', (t) async {
    FlutterSecureStorage.setMockInitialValues({'voice': 'google key-1'});
    store = readyStore()
      ..createLesson('Lesson 1', [
        for (final (i, option) in short.indexed)
          ItemInput('mirelo$i', translations: {'yy': option}),
      ]);
    for (final card in store.today(canSpeak: true).cards) {
      if (card.direction != Direction.listen) {
        store.answer(card, correct: true, canSpeak: true);
      }
    }
    final answer = Completer<http.Response>();
    final phone = FakePhoneVoice(voices: []);
    final speech = testSpeech(store, respond: (_) => answer.future);
    await speech.setCloudOn(true);
    await pumpApp(
      t,
      store: store,
      voice: phone,
      speech: speech,
      width: 393,
      height: 852,
    );
    reduceMotion(t, false);
    await t.pump();
    await t.tap(find.widgetWithText(AppButton, 'Review'));
    await frames(t, 60);
    final button = find.descendant(
      of: session,
      matching: find.byWidgetPredicate((w) => w is IndexedStack),
    );
    final edge = t.state<SoftEdgeState>(
      find.ancestor(of: button, matching: find.byType(SoftEdge)),
    );
    final place = t.getTopLeft(button);
    final waiting = await t.startGesture(t.getCenter(button));
    await frames(t, 10);
    expect(edge.isMoving, isFalse);
    expect(t.getTopLeft(button), place + const Offset(0, 2));
    await waiting.cancel();

    answer.complete(voiceAnswer());
    await frames(t, 4);
    await phone.started();
    await phone.finished('spoken');
    await frames(t, 2);
    expect(t.getTopLeft(button), place);
    final finger = await t.startGesture(t.getCenter(button));
    await frames(t, 3);
    expect(edge.isMoving, isTrue);
    expect(t.getTopLeft(button).dy, inExclusiveRange(place.dy, place.dy + 2));
    await finger.up();
    await frames(t, 100);
    expect(edge.isMoving, isFalse);
    expect(t.getTopLeft(button), place);
    await t.pump(const Duration(seconds: 30));
  });
}
