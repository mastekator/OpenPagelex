import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:openpagelex/data/models.dart';
import 'package:openpagelex/data/store.dart';
import 'package:openpagelex/widgets/speak_button.dart';
import 'package:openpagelex/widgets/voice_reason.dart';
import 'package:openpagelex/widgets/wait_ring.dart';

import 'helpers.dart';

// All words are made up.
void main() {
  final button = find.byType(SpeakButton);
  final reason = find.byType(VoiceReason);
  final ring = find.byType(WaitRing);
  late Store store;

  /// A page with a button at [place].
  Future<FakePhoneVoice> open(
    WidgetTester t, {
    MockClientHandler? respond,
    bool voice = false,
    Alignment place = Alignment.center,
    bool isReasonBelow = false,
    String word = 'aba',
    double textScale = 1,
    String locale = 'en',
    VoidCallback? onBelow,
  }) async {
    t.platformDispatcher.localesTestValue = [Locale(locale)];
    FlutterSecureStorage.setMockInitialValues({'voice': 'google key-1'});
    store = readyStore()..createLesson('Lesson 1', [ItemInput(word)]);
    final phone = FakePhoneVoice(voices: [if (voice) FakePhoneVoice.xaxa]);
    final speech = testSpeech(store, respond: respond);
    if (respond != null) await speech.setCloudOn(true);
    await pumpApp(
      t,
      store: store,
      voice: phone,
      speech: speech,
      textScale: textScale,
      home: Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onBelow,
            ),
          ),
          SafeArea(
            child: Align(
              alignment: place,
              child: Builder(
                builder: (context) => SpeakButton(
                  word,
                  itemId: store.terms().keys.single,
                  reasonUnder: isReasonBelow ? context : null,
                ),
              ),
            ),
          ),
        ],
      ),
    );
    return phone;
  }

  Future<void> press(WidgetTester t) async {
    await t.tap(button);
    for (var i = 0; i < 5; i++) {
      await t.pump();
    }
  }

  Future<http.Response> offline(http.Request _) async =>
      throw http.ClientException('');

  for (final (name, MockClientHandler respond, text) in [
    ('no network', offline, 'No internet'),
    ('429', (_) async => http.Response('', 429), 'Gemini limit reached'),
    ('403', (_) async => http.Response('', 403), 'Voice key rejected'),
    ('500', (_) async => http.Response('', 500), 'Gemini did not answer'),
  ]) {
    testWidgets('$name: the reason stays for 4 seconds', (t) async {
      await open(t, respond: respond);
      await press(t);
      expect(find.text(text), findsOneWidget);
      await t.pump(const Duration(milliseconds: 3900));
      expect(find.text(text), findsOneWidget);
      await t.pump(const Duration(milliseconds: 100));
      expect(find.text(text), findsNothing);
    });
  }

  testWidgets('the voice of the phone fails: not a word about Gemini', (
    t,
  ) async {
    final phone = await open(t, respond: offline, voice: true);
    await press(t);
    expect(reason, findsNothing);
    await phone.finished('failed');
    await t.pump();
    await t.pump();
    expect(find.text('Couldn’t play it'), findsOneWidget);
    await t.pump(const Duration(seconds: 4));
  });

  testWidgets('only a word the user asked for has a reason', (t) async {
    await open(t, respond: offline);
    for (final isAsked in [false, true, false]) {
      t.state<SpeakButtonState>(button).speak(isAsked: isAsked).ignore();
      for (var i = 0; i < 5; i++) {
        await t.pump();
      }
      expect(reason, isAsked ? findsOneWidget : findsNothing);
    }
  });

  for (final (ms, isWaiting) in [(100, false), (400, true)]) {
    testWidgets('a tap $ms ms after the word has begun by itself: one request, '
        'and it is heard in the silent mode', (t) async {
      final answer = Completer<http.Response>();
      var requests = 0;
      final phone = await open(
        t,
        respond: (_) {
          requests++;
          return answer.future;
        },
      );
      t.state<SpeakButtonState>(button).speak(isAsked: false).ignore();
      await t.pump(Duration(milliseconds: ms));
      expect(ring, isWaiting ? findsOneWidget : findsNothing);
      await press(t);
      expect(phone.quiet, isEmpty);
      answer.complete(voiceAnswer());
      for (var i = 0; i < 5; i++) {
        await t.pump();
      }
      expect(
        [requests, phone.quiet],
        [
          1,
          [false],
        ],
      );
      await phone.finished('spoken');
      await t.pump();
      expect(reason, findsNothing);
    });
  }

  testWidgets('an interrupted word has no reason', (t) async {
    final phone = await open(t, voice: true);
    await press(t);
    await phone.finished('interrupted');
    await t.pump();
    await t.pump();
    expect(reason, findsNothing);
  });

  testWidgets('a touch ends the reason and does its own work', (t) async {
    var taps = 0;
    await open(t, respond: offline, onBelow: () => taps++);
    await press(t);
    // Right through the bubble.
    await t.tapAt(t.getCenter(find.text('No internet')));
    await t.pump();
    expect((reason.evaluate().length, taps), (0, 1));
    await press(t);
    await press(t);
    expect(reason, findsOneWidget);
    await t.pump(const Duration(seconds: 4));
    expect(reason, findsNothing);
  });

  testWidgets('a screen reader hears the waiting and the reason', (t) async {
    final semantics = t.ensureSemantics();
    final answer = Completer<http.Response>();
    await open(t, respond: (_) => answer.future);
    await press(t);
    expect(find.bySemanticsLabel('Play: aba'), findsOneWidget);
    await t.pump(const Duration(milliseconds: 300));
    expect(find.bySemanticsLabel('Loading the voice: aba'), findsOneWidget);
    answer.complete(http.Response('', 500));
    for (var i = 0; i < 5; i++) {
      await t.pump();
    }
    expect(find.bySemanticsLabel('Play: aba'), findsOneWidget);
    expect(
      t.getSemantics(find.text('Gemini did not answer')),
      isSemantics(label: 'Gemini did not answer', isLiveRegion: true),
    );
    await t.pump(const Duration(seconds: 4));
    semantics.dispose();
  });

  testWidgets('the ring takes no room, also with reduced motion', (t) async {
    await open(t, respond: (_) => Completer<http.Response>().future);
    reduceMotion(t, false);
    await t.pump();
    final size = t.getSize(button);
    await press(t);
    await t.pump(const Duration(milliseconds: 299));
    expect(ring, findsNothing);
    await t.pump(const Duration(milliseconds: 1));
    expect(ring, findsOneWidget);
    expect(t.getSize(button), size);
    // In the middle of the waiting.
    reduceMotion(t, true);
    await t.pump();
    expect(ring, findsOneWidget);
    expect(t.getSize(button), size);
    await t.pump(const Duration(milliseconds: 4800));
    await t.pump();
    await t.pump();
    expect(ring, findsNothing);
    expect(reason, findsOneWidget);
    // The request ends by itself.
    await t.pump(const Duration(seconds: 30));
  });

  for (final (place, isReasonBelow, isBelow) in [
    (Alignment.center, false, false),
    (Alignment.center, true, true),
    (Alignment.topRight, false, true),
    (Alignment.bottomLeft, true, false),
  ]) {
    for (final (locale, scale) in [('en', 1.0), ('ru', 1.5), ('ru', 3.0)]) {
      testWidgets('the reason fits at $place, below: $isReasonBelow, '
          '$locale, x$scale', (t) async {
        await open(
          t,
          respond: (_) async => http.Response('', 429),
          place: place,
          isReasonBelow: isReasonBelow,
          word: longWord,
          locale: locale,
          textScale: scale,
        );
        await press(t);
        final text = find.textContaining('Gemini');
        final bubble = t.getRect(text);
        expect(bubble.left, greaterThanOrEqualTo(16));
        expect(bubble.right, lessThanOrEqualTo(320));
        expect(bubble.top, greaterThanOrEqualTo(40));
        expect(bubble.bottom, lessThanOrEqualTo(610));
        expect(bubble.center.dy > t.getCenter(button).dy, isBelow);
        expect(t.takeException(), isNull);
        await t.pump(const Duration(seconds: 4));
      });
    }
  }
}
