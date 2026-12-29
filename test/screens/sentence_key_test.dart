import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:openpagelex/data/models.dart';
import 'package:openpagelex/data/store.dart';
import 'package:openpagelex/screens/review.dart';
import 'package:openpagelex/speech/speech.dart';
import 'package:openpagelex/theme/theme.dart';
import 'package:openpagelex/widgets/app_button.dart';
import 'package:openpagelex/widgets/ink_cover.dart';
import 'package:openpagelex/widgets/mark_painter.dart';
import 'package:openpagelex/widgets/sentence_card.dart';
import 'package:openpagelex/widgets/speak_button.dart';
import 'package:openpagelex/widgets/voice_reason.dart';
import 'package:openpagelex/widgets/wait_ring.dart';

import '../helpers.dart';

/// The word in a sentence is a key that reads it aloud.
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
  Finder inSession(Finder finder) =>
      find.descendant(of: session, matching: finder);
  Finder text(String text) => inSession(find.text(text));
  final card = inSession(find.byType(SentenceCard));
  final say = inSession(find.byType(SpeakButton));
  final next = find.widgetWithText(AppButton, 'Next');
  late FakePhoneVoice phone;

  List<CustomPainter> painters(WidgetTester t) => [
    for (final paint in t.widgetList<CustomPaint>(
      find.descendant(of: card, matching: find.byType(CustomPaint)),
    ))
      ?paint.painter,
  ];
  WordKeyPainter key(WidgetTester t) =>
      painters(t).whereType<WordKeyPainter>().single;

  /// Which place is down, and how far.
  (int?, double) down(WidgetTester t) {
    final WordKeyPainter(:place, :sunk) = key(t);
    return (sunk == 0 ? null : place, sunk);
  }

  RenderParagraph sentence(WidgetTester t) => t.renderObject(
    find.descendant(of: card, matching: find.byType(RichText)).first,
  );

  /// The letters of the word on the screen: for each place its lines.
  List<List<Rect>> places(WidgetTester t) {
    final paragraph = sentence(t);
    return [
      for (final mark in key(t).marks)
        [
          for (final line in textLines(paragraph, mark.range))
            line.shift(paragraph.localToGlobal(Offset.zero)),
        ],
    ];
  }

  ScrollPosition page(WidgetTester t) => t
      .state<ScrollableState>(inSession(find.byType(Scrollable)).first)
      .position;

  /// Opens the question about [term], the only card for today.
  Future<void> ask(
    WidgetTester t, {
    String term = 'mirelo',
    String body = 'Ebe mirelo teku.',
    Direction direction = Direction.recognize,
    double width = 393,
    double height = 852,
    double scale = 1,
    FakePhoneVoice? voice,
    Speech Function(Store store)? speechOf,
    bool isPair = false,
  }) async {
    final store = newStore()..setUpLanguages(learning: 'xx', hints: ['yy']);
    // All words are made up.
    final lesson = store.createLesson('Lesson 1', [
      ItemInput(term, translations: const {'yy': 'гость'}),
      const ItemInput('ibi', translations: {'yy': 'река'}),
      const ItemInput('obo', translations: {'yy': 'дом'}),
      const ItemInput('ulu', translations: {'yy': 'лес'}),
    ]);
    store.addText(
      lesson,
      LessonText(
        title: '',
        body: isPair ? '$body Vasu ibi.' : body,
        translation: isPair ? 'Это гость. Это река.' : 'Это гость.',
        translationLanguage: 'yy',
        length: TextLength.short,
        used: 1,
        total: 4,
        sentences: [
          Sentence(
            line: 0,
            body: body,
            translation: 'Это гость.',
            words: [store.items(lesson).first],
          ),
          if (isPair)
            Sentence(
              line: 0,
              body: 'Vasu ibi.',
              translation: 'Это река.',
              words: [store.items(lesson)[1]],
            ),
        ],
      ),
    );
    for (final card in store.today(canSpeak: true).cards) {
      final isAsked =
          card.item.term == term || isPair && card.item.term == 'ibi';
      if (card.direction != direction || !isAsked) {
        store.answer(card, correct: true, canSpeak: true);
      }
    }
    phone = voice ?? FakePhoneVoice();
    final speech = speechOf?.call(store);
    await speech?.setCloudOn(true);
    await pumpApp(
      t,
      store: store,
      voice: phone,
      speech: speech,
      width: width,
      height: height,
      textScale: scale,
    );
    await t.tap(find.widgetWithText(AppButton, 'Review'));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    expect(card, findsOneWidget);
  }

  Future<void> answer(WidgetTester t, [String button = 'I don’t know']) async {
    await scrollTo(t, text(button).last);
    await t.tap(text(button).last.hitTestable());
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    await t.pump();
  }

  /// Taps the place [i] and hears the word.
  Future<void> hear(WidgetTester t, [int i = 0, int line = 0]) async {
    final before = phone.words.length;
    await t.tapAt(places(t)[i][line].center);
    await t.pump();
    expect(phone.words, hasLength(before + 1));
    expect(phone.quiet.last, false, reason: 'heard in the silent mode');
    expect(down(t), (i, 1));
    await phone.finished('spoken');
    await t.pump();
    expect(down(t).$1, isNull);
  }

  testWidgets('"Recognize": a tap reads the word before and after the answer '
      'and answers nothing', (t) async {
    await ask(t);
    expect(phone.quiet, [true]);
    await phone.finished('spoken');
    await hear(t);
    expect(next, findsNothing);
    await answer(t);
    expect(next, findsOneWidget);
    await hear(t);
    expect(phone.words, ['mirelo', 'mirelo', 'mirelo']);
    expect(next, findsOneWidget);
  });

  testWidgets('the word that sounds by itself or by the button leaves the key '
      'alone, a tap starts it again', (t) async {
    await ask(t);
    await phone.started();
    await t.pump();
    expect(down(t).$1, isNull);
    await t.tap(say);
    await t.pump();
    expect(down(t).$1, isNull);
    await t.tapAt(places(t)[0][0].center);
    await t.pump();
    expect(phone.quiet, [true, false, false]);
    await phone.finished('spoken');
    await t.pump();
  });

  testWidgets('"Recall": before the answer the ink is not a key', (t) async {
    await ask(t, direction: Direction.recall);
    expect(painters(t).whereType<WordKeyPainter>(), isEmpty);
    final box = t.getRect(card);
    for (var x = box.left + 4; x < box.right; x += 12) {
      await t.tapAt(Offset(x, sentence(t).localToGlobal(Offset.zero).dy + 14));
    }
    await t.pump();
    expect(phone.words, isEmpty);
    expect(next, findsNothing);

    await answer(t);
    if (phone.words.isEmpty) await t.pump(const Duration(seconds: 1));
    expect(phone.quiet, [true]);
    await phone.finished('spoken');
    await t.pump();
    await hear(t);
  });

  testWidgets('every place is a key, the rest of the text is not', (t) async {
    await ask(t, body: 'Mirelo sato lumeta dolanu, vasu teku mirelo!');
    await phone.finished('spoken');
    expect(places(t), hasLength(2));
    await hear(t);
    await hear(t, 1);
    final paragraph = sentence(t), all = paragraph.text.toPlainText();
    final before = phone.words.length;
    for (final word in ['lumeta', 'dolanu']) {
      final start = all.indexOf(word);
      final line = textLines(
        paragraph,
        TextRange(start: start, end: start + word.length),
      ).first;
      await t.tapAt(paragraph.localToGlobal(line.center));
      await t.pump();
      expect(down(t).$1, isNull, reason: word);
    }
    expect(phone.words, hasLength(before));
  });

  testWidgets('a phrase on two lines: both parts are one key', (t) async {
    const phrase = 'mirelo sato lumeta';
    var isFound = false;
    for (var count = 1; count < 8 && !isFound; count++) {
      await ask(t, term: phrase, body: '${'obo ' * count}$phrase teku.');
      await phone.finished('spoken');
      if (places(t).single.length == 2) {
        isFound = true;
        // The space at the end of the line is not in the key.
        final paragraph = sentence(t), range = key(t).marks.single.range;
        final first = WordKeyPainter.keysOf(paragraph, range).first;
        final all = paragraph.text.toPlainText(includeSemanticsLabels: false);
        final spaces = [
          for (var i = range.start; i < range.end; i++)
            if (all[i] == ' ')
              textLines(paragraph, TextRange(start: i, end: i + 1)).single,
        ].where((space) => space.top < first.bottom - 5);
        expect(first.right, spaces.last.left + Sizes.keySide);
        await hear(t);
        await hear(t, 0, 1);
      }
      await t.pumpWidget(const SizedBox());
    }
    expect(isFound, isTrue);
  });

  for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
    testWidgets('a word of two letters on ${platform.name}: the area is big '
        'enough and does not move with the key', (t) async {
      debugDefaultTargetPlatformOverride = platform;
      final least = platform == TargetPlatform.iOS ? 44.0 : 48.0;
      await ask(t, term: 'mu', body: 'Ebe sato mu teku.');
      await phone.finished('spoken');
      final center = places(t).single.single.center;
      expect(places(t).single.single.width, lessThan(least - 8));
      Future<bool> isKey(Offset by) async {
        final touch = await t.startGesture(center + by);
        await t.pump(const Duration(milliseconds: 120));
        final isDown = down(t).$1 != null;
        await touch.cancel();
        await t.pump();
        expect(down(t).$1, isNull);
        return isDown;
      }

      final half = least / 2;
      for (final side in const [
        Offset(1, 0),
        Offset(-1, 0),
        Offset(0, 1),
        Offset(0, -1),
        Offset(1, 1),
      ]) {
        expect(await isKey(side * (half - .5)), isTrue, reason: '$side');
        expect(await isKey(side * (half + .5)), isFalse, reason: '$side');
      }
      expect(phone.words, hasLength(1));

      // The key is down, and the upper edge of its area is still there.
      await t.tapAt(center);
      await t.pump();
      await t.tapAt(center - Offset(0, half - .5));
      await t.pump();
      expect(phone.words, hasLength(3));
      await phone.finished('spoken');
      await t.pump();
      debugDefaultTargetPlatformOverride = null;
    });
  }

  testWidgets('of two areas the nearest word is taken', (t) async {
    await ask(t, term: 'il', body: 'Ebe il il teku.');
    await phone.finished('spoken');
    final [[left], [right]] = places(t);
    expect(right.center.dx - left.center.dx, lessThan(44));
    for (final (i, x) in [
      (0, left.center.dx),
      (0, left.right + 1),
      (1, right.left - 1),
      (1, right.center.dx),
    ]) {
      await t.tapAt(Offset(x, left.center.dy));
      await t.pump();
      expect(down(t).$1, i, reason: '$x');
      await phone.finished('spoken');
      await t.pump();
    }
  });

  testWidgets('the ink over the translation keeps its touches', (t) async {
    await ask(t);
    await phone.finished('spoken');
    reduceMotion(t, false);
    await t.pump();
    final ink = inSession(find.byType(InkCover));
    await t.tapAt(t.getRect(ink).centerLeft + const Offset(20, 4));
    await t.pump();
    await t.pump(const Duration(milliseconds: 100));
    final paint = t.widget<CustomPaint>(
      find.descendant(of: ink, matching: find.byType(CustomPaint)),
    );
    expect(
      (paint.foregroundPainter! as InkCoverPainter).shake.value,
      greaterThan(0),
    );
    expect(phone.words, hasLength(1));
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('a scroll that begins on the word lifts the key and reads '
      'nothing', (t) async {
    await ask(t, height: 480);
    await phone.finished('spoken');
    expect(page(t).maxScrollExtent, greaterThan(30));
    final touch = await t.startGesture(places(t)[0][0].center);
    await t.pump(const Duration(milliseconds: 120));
    expect(down(t), (0, 1));
    for (var i = 0; i < 6; i++) {
      await touch.moveBy(const Offset(0, -10));
      await t.pump();
    }
    expect(down(t).$1, isNull);
    expect(page(t).pixels, greaterThan(0));
    await touch.up();
    await t.pumpAndSettle();
    expect(phone.words, hasLength(1));
  });

  testWidgets('the key goes down and up in 80 ms, a second tap lifts it for '
      '90 ms, and only the last reading lifts it for good', (t) async {
    await ask(t);
    await phone.finished('spoken');
    reduceMotion(t, false);
    await t.pump();
    final center = places(t)[0][0].center;
    Future<void> wait(int ms) => t.pump(Duration(milliseconds: ms));
    await t.tapAt(center);
    await t.pump();
    await wait(40);
    expect(down(t).$2, inExclusiveRange(0, 1));
    await wait(40);
    expect(down(t), (0, 1));
    await phone.started();
    await wait(300);
    expect(down(t), (0, 1));

    await t.tapAt(center);
    await t.pump();
    await wait(90);
    expect(down(t).$2, 0);
    // An animation ends in the frame after its last one.
    await wait(1);
    await t.pump();
    await wait(80);
    expect(down(t), (0, 1));
    expect(phone.words, hasLength(3));

    await phone.finished('spoken');
    await t.pump();
    await wait(80);
    expect(down(t).$1, isNull);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('the other place is pressed: only it is down', (t) async {
    await ask(t, body: 'Mirelo sato lumeta mirelo.');
    await phone.finished('spoken');
    await t.tapAt(places(t)[0][0].center);
    await t.pump();
    expect(down(t), (0, 1));
    await t.tapAt(places(t)[1][0].center);
    await t.pump();
    expect(down(t), (1, 1));
    await phone.finished('spoken');
    await t.pump();
    expect(down(t).$1, isNull);
  });

  testWidgets('"Next" and closing with a finger on the word', (t) async {
    await ask(t);
    await phone.finished('spoken');
    await answer(t);
    final touch = await t.startGesture(places(t)[0][0].center);
    await t.pump(const Duration(milliseconds: 120));
    expect(down(t), (0, 1));
    await t.tap(next);
    await t.pumpAndSettle();
    await touch.up();
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    if (phone.words.length > 1) await phone.finished('spoken');
    await t.pumpAndSettle();
    // The same card has come back without a sentence or with it: nothing is left down.
    if (card.evaluate().isNotEmpty) expect(down(t).$1, isNull);
    final again = await t.startGesture(t.getCenter(session));
    await t.pump(const Duration(milliseconds: 120));
    await t.pumpWidget(const SizedBox());
    await again.up();
    expect(t.takeException(), isNull);
  });

  testWidgets('"Next" while the word is read: the key of the next sentence is '
      'up and works', (t) async {
    await ask(t, isPair: true);
    await phone.finished('spoken');
    await answer(t, 'I don’t know');
    final first = sentence(t).text.toPlainText();
    await t.tapAt(places(t)[0][0].center);
    await t.pump();
    expect(down(t), (0, 1));
    final touch = await t.startGesture(places(t)[0][0].center);
    await t.pump(const Duration(milliseconds: 120));
    await t.tap(next);
    await t.pump();
    expect(sentence(t).text.toPlainText(), isNot(first));
    expect(down(t).$1, isNull);
    final before = phone.words.length;
    await touch.up();
    await t.pump();
    expect(
      phone.words,
      hasLength(before),
      reason: 'the finger was for the old',
    );
    await phone.finished('spoken');
    await t.pump();
    await hear(t);
  });

  testWidgets('the screen goes away with a finger on the word', (t) async {
    for (final isReduced in [true, false]) {
      await ask(t);
      await phone.finished('spoken');
      reduceMotion(t, isReduced);
      await t.pump();
      final touch = await t.startGesture(places(t)[0][0].center);
      await t.pump(const Duration(milliseconds: 120));
      await t.pumpWidget(const SizedBox());
      await touch.up();
      expect(t.takeException(), isNull);
    }
  });

  testWidgets('no voice: a flat mark that takes no touches, and the lines are '
      'the same', (t) async {
    const body = 'Sato lumeta vasu mirelo teku dolanu vire mirelo, kasomi.';
    List<Rect> letters() {
      final paragraph = sentence(t);
      return [
        for (
          var i = 0;
          i < paragraph.text.toPlainText(includeSemanticsLabels: false).length;
          i++
        )
          ...textLines(paragraph, TextRange(start: i, end: i + 1)),
      ];
    }

    await ask(t, body: body);
    await phone.finished('spoken');
    final withVoice = letters();
    final at = places(t)[0][0].center;
    await t.pumpWidget(const SizedBox());

    await ask(
      t,
      body: body,
      voice: FakePhoneVoice(voices: []),
    );
    expect(painters(t).whereType<WordKeyPainter>(), isEmpty);
    expect(
      painters(t).whereType<MarkPainter>().single.underline,
      lightColors.onMark,
    );
    expect(letters(), withVoice);
    await t.tapAt(at);
    await t.pump();
    expect(phone.words, isEmpty);
    expect(find.byType(VoiceReason), findsNothing);
  });

  testWidgets('the room beside the word: 6 on each side, and the lines are as '
      'high as without it', (t) async {
    await ask(t, body: 'Ebe (mirelo) teku.');
    await phone.finished('spoken');
    final paragraph = sentence(t);
    final all = paragraph.text.toPlainText(includeSemanticsLabels: false);
    Rect at(String char) {
      final i = all.indexOf(char);
      return textLines(paragraph, TextRange(start: i, end: i + 1)).single;
    }

    final word = textLines(paragraph, key(t).marks.single.range).single;
    expect(word.left - at('(').right, moreOrLessEquals(6, epsilon: .2));
    expect(at(')').left - word.right, moreOrLessEquals(6, epsilon: .2));
    expect(paragraph.size.height, moreOrLessEquals(20.4 * 1.45, epsilon: 1));
  });

  testWidgets('a screen reader: the whole sentence and no button', (t) async {
    final semantics = t.ensureSemantics();
    for (final direction in [Direction.recognize, Direction.recall]) {
      await ask(t, direction: direction);
      final isRecall = direction == Direction.recall;
      void expectSentence(String word) {
        final nodes = [
          for (final node in t.semantics.simulatedAccessibilityTraversal())
            if (node.label.contains('Ebe')) node,
        ];
        expect(nodes.single.label, contains('Ebe $word teku.'));
        expect(nodes.single.getSemanticsData().actions, 0);
      }

      expectSentence(isRecall ? 'missing word' : 'highlighted: mirelo');
      await answer(t);
      if (phone.words.isNotEmpty) await phone.finished('spoken');
      await t.pump();
      expectSentence('highlighted: mirelo');
      // Also while the word is down.
      await t.tapAt(places(t)[0][0].center);
      await t.pump();
      expectSentence('highlighted: mirelo');
      await phone.finished('spoken');
      await t.pump();
      await t.pumpWidget(const SizedBox());
    }
    semantics.dispose();
  });

  for (final (name, term, body, width, scale) in [
    ('40 letters', longWord, 'Ebe $longWord teku.', 320.0, 1.0),
    ('40 letters', longWord, 'Ebe $longWord teku.', 320.0, 3.1),
    ('80 characters', longPhrase, 'Ebe $longPhrase.', 320.0, 1.0),
    ('80 characters', longPhrase, 'Ebe $longPhrase.', 320.0, 3.1),
    ('Japanese', 'みれろ', 'さささささささささささみれろははは。', 320.0, 1.0),
    ('Japanese', 'みれろ', 'さささささささささささみれろははは。', 320.0, 3.1),
  ]) {
    testWidgets(
      '$name, x$scale at $width: every part is a key inside the card',
      (t) async {
        await ask(
          t,
          term: term,
          body: body,
          width: width,
          height: 2600,
          scale: scale,
        );
        await phone.finished('spoken');
        final box = t.getRect(card);
        final lines = places(t).single;
        for (final (i, line) in lines.indexed) {
          expect(line.left - Sizes.keySide, greaterThan(box.left));
          expect(line.right + Sizes.keySide, lessThan(box.right));
          await hear(t, 0, i);
        }
        expect(t.takeException(), isNull);
      },
    );
  }

  testWidgets('in Japanese a line may still end before and after the word', (
    t,
  ) async {
    var before = 0, after = 0;
    for (var count = 10; count < 20; count++) {
      await ask(
        t,
        term: 'みれろ',
        body: '${'さ' * count}みれろ${'は' * 8}。',
        width: 320,
      );
      await phone.finished('spoken');
      final paragraph = sentence(t), range = key(t).marks.single.range;
      final all = paragraph.text.toPlainText(includeSemanticsLabels: false);
      Rect at(int i) =>
          textLines(paragraph, TextRange(start: i, end: i + 1)).single;
      if (at(all.lastIndexOf('さ')).bottom < at(range.start).top + 5) before++;
      if (at(range.end - 1).bottom < at(all.indexOf('は')).top + 5) after++;
      await t.pumpWidget(const SizedBox());
    }
    expect(before, greaterThan(0));
    expect(after, greaterThan(0));
  });

  group('the button that is seen', () {
    late Completer<http.Response> response;
    late int requests;
    final ring = find.byType(WaitRing), reason = find.byType(VoiceReason);

    Future<void> askCloud(
      WidgetTester t, {
      double height = 852,
      Direction direction = Direction.recognize,
      String body = 'Ebe mirelo teku.',
    }) async {
      FlutterSecureStorage.setMockInitialValues({'voice': 'google key-1'});
      response = Completer();
      requests = 0;
      await ask(
        t,
        height: height,
        direction: direction,
        body: body,
        voice: FakePhoneVoice(voices: []),
        speechOf: (store) => testSpeech(
          store,
          respond: (_) {
            requests++;
            return response.future;
          },
        ),
      );
    }

    Future<void> come(WidgetTester t, http.Response answer) async {
      response.complete(answer);
      for (var i = 0; i < 5; i++) {
        await t.pump();
      }
    }

    testWidgets('a tap while the word that began by itself is waited for: one '
        'request, heard as asked for, down until the end', (t) async {
      await askCloud(t);
      expect((requests, t.any(ring)), (1, true));
      expect(down(t).$1, isNull);
      await t.tapAt(places(t)[0][0].center);
      await t.pump();
      expect(down(t), (0, 1));
      await come(t, voiceAnswer());
      expect(requests, 1);
      expect(phone.quiet, [false]);
      await phone.started();
      await t.pump();
      expect((down(t), t.any(ring)), ((0, 1), false));
      await phone.finished('spoken');
      await t.pump();
      expect(down(t).$1, isNull);
    });

    testWidgets('a failure: the key is up and the reason is at the button', (
      t,
    ) async {
      await askCloud(t);
      await t.tapAt(places(t)[0][0].center);
      await come(t, http.Response('', 429));
      expect(requests, 1);
      expect(down(t).$1, isNull);
      expect(find.descendant(of: say, matching: reason), findsOneWidget);
      await t.pump(const Duration(seconds: 4));
    });

    for (final direction in [Direction.recognize, Direction.recall]) {
      testWidgets('${direction.name}, after the answer: the ring is on the '
          'button on the screen', (t) async {
        await askCloud(t, direction: direction);
        await answer(t);
        await t.pump(const Duration(seconds: 6));
        await t.tapAt(places(t)[0][0].center);
        await t.pump();
        await t.pump(const Duration(milliseconds: 400));
        expect(down(t), (0, 1));
        expect(ring.hitTestable(), findsOneWidget);
        await t.pumpWidget(const SizedBox());
        await t.pump(const Duration(seconds: 60));
      });
    }

    testWidgets('the page is scrolled back to the question: the ring is over '
        'the sentence, not in the panel below', (t) async {
      await askCloud(
        t,
        height: 640,
        body: 'Sato mirelo lumeta sirope dolanu vire kasomi tule ramuka.',
      );
      await answer(t);
      await t.pump(const Duration(seconds: 6));
      expect(say, findsNWidgets(2));
      page(t).jumpTo(0);
      await t.pump();
      await t.tapAt(places(t)[0][0].center);
      await t.pump();
      await t.pump(const Duration(milliseconds: 400));
      expect(t.getRect(ring).bottom, lessThan(t.getRect(card).top + 1));
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 60));
    });
  });
}
