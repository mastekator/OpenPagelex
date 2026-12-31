import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:openpagelex/ai/ai_client.dart' show textInstruction;
import 'package:openpagelex/data/models.dart';
import 'package:openpagelex/data/store.dart';
import 'package:openpagelex/l10n/app_localizations.dart';
import 'package:openpagelex/screens/lesson.dart';
import 'package:openpagelex/screens/lesson_text.dart';
import 'package:openpagelex/screens/model.dart';
import 'package:openpagelex/screens/new_text.dart';
import 'package:openpagelex/theme/theme.dart';
import 'package:openpagelex/widgets/app_button.dart';
import 'package:openpagelex/widgets/app_card.dart';
import 'package:openpagelex/widgets/choice_card.dart';
import 'package:openpagelex/widgets/dialogs.dart';
import 'package:openpagelex/widgets/mark_painter.dart';
import 'package:openpagelex/widgets/number_drop.dart';
import 'package:openpagelex/widgets/talk_drop.dart';
import 'package:sqlite3/sqlite3.dart';

import '../helpers.dart';

/// The answer of a provider, in the usual form and in that of a background one. Every line of
/// [text] is a paragraph of one sentence, the first one has the numbers of its [words].
http.Response answer(
  String text, {
  String title = 'Ebe',
  String translation = 'It rains.',
  List<int> words = const [],
  bool cut = false,
}) => seriesAnswer(
  [(title: title, text: text, translation: translation)],
  words: words,
  cut: cut,
);

/// The same for a series. Only the first sentence of every part has [words].
///
/// With the [names] of a woman and a man it is a dialogue, where they talk in turn, he first.
http.Response seriesAnswer(
  List<({String title, String text, String translation})> parts, {
  List<int> words = const [],
  bool cut = false,
  (String, String)? names,
}) {
  final content = jsonEncode({
    if (names case (final woman, final man))
      'names': {'woman': woman, 'man': man},
    'parts': [
      for (final (:title, :text, :translation) in parts)
        {
          'title': title,
          'lines': [
            for (final (i, line) in text.trim().split('\n').indexed)
              {
                if (names != null) 'speaker': i.isEven ? 'man' : 'woman',
                'sentences': [
                  {
                    'text': line,
                    'translation': translation,
                    'words': i == 0 ? words : <int>[],
                  },
                ],
              },
          ],
        },
    ],
  });
  return http.Response.bytes(
    utf8.encode(
      jsonEncode({
        'choices': [
          {
            'finish_reason': cut ? 'length' : 'stop',
            'message': {'content': content},
          },
        ],
        'id': 'record-1',
        'status': cut ? 'incomplete' : 'completed',
        'steps': [
          {
            'type': 'model_output',
            'content': [
              {'type': 'text', 'text': content},
            ],
          },
        ],
      }),
    ),
    200,
  );
}

const words = [
  ItemInput('aba', translations: {'yy': 'one', 'zz-Aaaa': 'secret'}),
  ItemInput('ebe obo', translations: {'yy': 'two'}, note: 'hidden note'),
  ItemInput('ibi', translations: {'zz-Aaaa': 'three'}),
];

const saved = LessonText(
  title: 'Old title',
  body: 'Aba nor ebe obo.',
  translation: 'The old translation.',
  translationLanguage: 'yy',
  length: TextLength.medium,
  used: 2,
  total: 3,
);

void main() {
  late Store store;
  late List<http.Request> sent;
  late Future<http.Response> Function() respond;
  late FakePhoneVoice phone;

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({'google': 'key-1'});
    sent = [];
    respond = () async => answer('Aba, ebe obo! Nor aba.');
  });

  int lessonId() => store.lessons().single.id;
  List<LessonText> texts() => store.texts(lessonId());

  /// Opens the texts of a lesson with [items] and [text].
  Future<void> open(
    WidgetTester t, {
    Store? into,
    List<ItemInput> items = words,
    LessonText? text,
    double textScale = 1,
    Brightness brightness = Brightness.light,
    List<Map<String, Object?>> voices = const [FakePhoneVoice.xaxa],
    Future<http.Response> Function(http.Request)? cloud,
    DateTime Function() now = testNow,
  }) async {
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('openpagelex/screen'),
      (call) async => null,
    );
    store = into ?? readyStore(hints: ['yy', 'zz-Aaaa']);
    final id = store.createLesson('Lesson 1', items);
    if (text != null) store.addText(id, text);
    phone = FakePhoneVoice(voices: voices, startsAtOnce: true);
    final speech = testSpeech(store, respond: cloud);
    if (cloud != null) {
      await speech.setCloudOn(true);
      speech.setSendsBatches(false);
    }
    await pumpApp(
      t,
      store: store,
      voice: phone,
      speech: speech,
      textScale: textScale,
      brightness: brightness,
      now: now,
      respond: (request) async {
        // The record of a background answer, see background_answer_test.dart.
        if (request.method == 'DELETE') return http.Response('{}', 200);
        sent.add(request);
        return respond();
      },
    );
    await tapOn(t, find.text('Lessons').last);
    await tapOn(t, find.text('Lesson 1'));
    await tapOn(t, find.textContaining('Texts · '));
  }

  Future<void> openSend(WidgetTester t) async {
    await tapOn(t, find.text('New text'));
    await tapOn(t, find.text('Next'));
  }

  /// Taps "Send" and waits a little: the bar never stops.
  Future<void> send(WidgetTester t) async {
    await scrollTo(t, find.text('Send'));
    await t.tap(find.text('Send'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
  }

  Future<void> write(WidgetTester t) async {
    await openSend(t);
    await send(t);
    await t.pumpAndSettle();
    expect(find.byType(LessonTextScreen), findsOneWidget);
  }

  Future<void> back(WidgetTester t) async {
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
  }

  /// Every marked word on the open text, with its recognizer.
  List<(String, TapGestureRecognizer)> marks(WidgetTester t) {
    final found = <(String, TapGestureRecognizer)>[];
    for (final text in t.widgetList<RichText>(
      find.descendant(
        of: find.byType(LessonTextScreen),
        matching: find.byType(RichText),
      ),
    )) {
      text.text.visitChildren((span) {
        if (span case TextSpan(
          :final text?,
          :final TapGestureRecognizer recognizer,
        )) {
          found.add((text, recognizer));
        }
        return true;
      });
    }
    return found;
  }

  Future<void> tapWord(WidgetTester t, String word) async {
    marks(t).firstWhere((mark) => mark.$1 == word).$2.onTap!();
    await t.pumpAndSettle();
  }

  /// The middle of the [nth] line of [word] on the screen.
  Offset spotOf(WidgetTester t, String word, {int nth = 0}) {
    final text = t.renderObject<RenderParagraph>(
      find.descendant(
        of: find.byType(LessonTextScreen),
        matching: find.byWidgetPredicate((widget) {
          var hasWord = false;
          if (widget is RichText && widget.text.toPlainText().contains(word)) {
            widget.text.visitChildren((span) {
              hasWord |= span is TextSpan && span.recognizer != null;
              return !hasWord;
            });
          }
          return hasWord;
        }),
      ),
    );
    final start = text.text.toPlainText().indexOf(word);
    final boxes = text.getBoxesForSelection(
      TextSelection(baseOffset: start, extentOffset: start + word.length),
    );
    return text.localToGlobal(boxes[nth].toRect().center);
  }

  /// The words with the look of the chosen one.
  List<String> chosen(WidgetTester t) {
    final color = AppTheme.of(t.element(find.byType(LessonTextScreen))).onLink;
    final found = <String>[];
    for (final text in t.widgetList<RichText>(
      find.descendant(
        of: find.byType(LessonTextScreen),
        matching: find.byType(RichText),
      ),
    )) {
      text.text.visitChildren((span) {
        if (span case TextSpan(:final text?, recognizer: != null, :final style)
            when style?.color == color) {
          found.add(text);
        }
        return true;
      });
    }
    return found;
  }

  final leaveQuestion = find.text('Save the text?');

  testWidgets('from an empty list to a saved text', (t) async {
    await open(t);
    expect(find.text('Texts · 0'), findsOneWidget);
    await write(t);
    expect(find.text('Ebe'), findsWidgets);
    expect(find.text('2 of 3 words used'), findsOneWidget);
    expect([for (final (word, _) in marks(t)) word], ['Aba', 'ebe obo', 'aba']);
    expect(find.text('It rains.'), findsNothing);
    await tapOn(t, find.text('Translation'));
    await scrollTo(t, find.text('It rains.'));
    expect(find.text('It rains.'), findsOneWidget);
    await tapOn(t, find.text('Hide translation'));
    expect(find.text('It rains.'), findsNothing);
    expect(texts(), isEmpty);

    await tapOn(t, find.text('Save to lesson'));
    expect(find.text('Save to lesson'), findsNothing);
    expect(find.text('Delete'), findsOneWidget);
    await back(t);
    expect(leaveQuestion, findsNothing);
    expect(find.byType(NewTextScreen), findsNothing);
    expect(find.text('Texts · 1'), findsOneWidget);
    expect(find.text('Story, short, 2 of 3 words'), findsOneWidget);
    final text = texts().single;
    expect((text.title, text.body), ('Ebe', 'Aba, ebe obo! Nor aba.'));
    expect((text.translation, text.translationLanguage), ('It rains.', 'yy'));
    expect(sent, hasLength(1));
    await tapOn(t, find.text('Back').hitTestable());
  });

  testWidgets('shows everything, sends exactly that after a tap', (t) async {
    await open(t);
    await tapOn(t, find.text('New text'));
    await tapOn(t, find.text('Medium'));
    await tapOn(t, find.text('Next'));
    final page = find.byType(SendWordsScreen);
    Finder shown(String text) =>
        find.descendant(of: page, matching: find.text(text));
    // One word has no main translation, and that can be seen.
    expect(shown('3 words'), findsOneWidget);
    for (final text in ['aba', 'one', 'ebe obo', 'two', 'ibi']) {
      expect(shown(text), findsOneWidget, reason: text);
    }
    expect(shown('no translation'), findsOneWidget);
    for (final text in ['secret', 'three', 'hidden note']) {
      expect(find.textContaining(text), findsNothing);
    }
    await scrollTo(t, find.text('Story, medium'));
    expect(find.text('Story, medium'), findsOneWidget);
    final languages =
        '${testLanguages['xx'].label} → ${testLanguages['yy'].label}';
    await scrollTo(t, find.text(languages));
    expect(find.text(languages), findsOneWidget);
    final instruction = textInstruction('Xaxish', 'Yoyish', TextLength.medium);
    await tapOn(t, find.text('Show in full'));
    expect(find.text(instruction), findsOneWidget);
    expect(sent, isEmpty);

    await send(t);
    await t.pumpAndSettle();
    final body = jsonDecode(sent.single.body) as Map<String, Object?>;
    expect(body['system_instruction'], instruction);
    expect(
      body['input'],
      '[{"number":1,"word":"aba","translation":"one"},'
      '{"number":2,"word":"ebe obo","translation":"two"},'
      '{"number":3,"word":"ibi"}]',
    );
    // The notice before the first photo is still to come.
    expect(store.setting(Setting.aiNoticeSeen), isNull);
    expect(find.text('Before your first photo'), findsNothing);
  });

  group('words that are already in saved texts', () {
    /// The instruction and the words of the last request.
    List<Object?> lastSent() {
      final body = jsonDecode(sent.last.body) as Map<String, Object?>;
      return [body['system_instruction'], jsonDecode(body['input']! as String)];
    }

    Map<String, Object> aba(int number) => {
      'number': number,
      'word': 'aba',
      'translation': 'one',
    };
    Map<String, Object> ebe(int number) => {
      'number': number,
      'word': 'ebe obo',
      'translation': 'two',
    };
    Map<String, Object> ibi(int number) => {'number': number, 'word': 'ibi'};
    final twoLists = textInstruction(
      'Xaxish',
      'Yoyish',
      TextLength.short,
      twoLists: true,
    );
    final oneList = textInstruction('Xaxish', 'Yoyish', TextLength.short);

    testWidgets('are shown and sent apart, without the texts', (t) async {
      await open(t, text: saved);
      respond = () async => answer('Ibi nor aba.');
      await openSend(t);
      expect(find.text('3 words'), findsNothing);
      final tops = [
        for (final text in [
          'Not in texts yet: 1',
          'ibi',
          'Already in texts: 2',
          'aba',
          'ebe obo',
        ])
          t.getTopLeft(find.text(text, skipOffstage: false)).dy,
      ];
      expect(tops, [...tops]..sort());
      await scrollTo(t, find.textContaining('from the first list'));
      expect(find.textContaining('from the first list'), findsOneWidget);
      await tapOn(t, find.text('Show in full'));
      expect(find.text(twoLists), findsOneWidget);
      await send(t);
      await t.pumpAndSettle();
      expect(lastSent(), [
        twoLists,
        {
          'main': [ibi(1)],
          'other': [aba(2), ebe(3)],
        },
      ]);
      for (final text in [saved.title, saved.body, saved.translation]) {
        expect(sent.single.body, isNot(contains(text)));
      }
      // Words of both lists are counted.
      expect(find.text('2 of 3 words used'), findsOneWidget);
    });

    testWidgets('are new again after the text is deleted', (t) async {
      await open(t, text: saved);
      await tapOn(t, find.text('Old title'));
      await tapOn(t, find.text('Delete'));
      await tapOn(t, find.text('Delete').last);
      await openSend(t);
      expect(find.text('3 words'), findsOneWidget);
      expect(find.textContaining('in texts'), findsNothing);
      await send(t);
      await t.pumpAndSettle();
      expect(lastSent(), [
        oneList,
        [aba(1), ebe(2), ibi(3)],
      ]);
    });

    testWidgets('"Rewrite" does not count the text that is not saved', (
      t,
    ) async {
      await open(t, text: saved);
      respond = () async => answer('Ibi.');
      await write(t);
      await tapOn(t, find.text('Rewrite'));
      expect(find.text('Not in texts yet: 1'), findsOneWidget);
      await send(t);
      await t.pumpAndSettle();
      expect(sent, hasLength(2));
      expect(lastSent().last, {
        'main': [ibi(1)],
        'other': [aba(2), ebe(3)],
      });
    });

    testWidgets('if these are all the words, the rarer come first', (t) async {
      await open(t, text: saved);
      respond = () async => answer('Ibi, aba.');
      await write(t);
      await tapOn(t, find.text('Save to lesson'));
      await back(t);
      await openSend(t);
      expect(find.text('Less often in texts: 2'), findsOneWidget);
      expect(
        find.text('More often in texts: 1', skipOffstage: false),
        findsOneWidget,
      );
      await send(t);
      await t.pumpAndSettle();
      expect(lastSent(), [
        twoLists,
        {
          'main': [ebe(1), ibi(2)],
          'other': [aba(3)],
        },
      ]);
    });

    for (final long in [longPhrase, longWord]) {
      testWidgets('no overflow: ${long.length} characters', (t) async {
        await open(
          t,
          textScale: 3,
          items: [
            for (var i = 0; i < 12; i++)
              ItemInput('$long$i', translations: {'yy': long}),
          ],
          text: LessonText(
            title: 'Old title',
            body: [for (var i = 0; i < 6; i++) '$long$i.'].join(' '),
            translation: long,
            translationLanguage: 'yy',
            length: TextLength.short,
            used: 6,
            total: 12,
          ),
        );
        await openSend(t);
        await tapOn(t, find.text('Show all 6'));
        await tapOn(t, find.text('Show all 6'));
        await scrollTo(t, find.text('Already in texts: 6'));
        expect(find.text('Already in texts: 6'), findsOneWidget);
        await tapOn(t, find.text('Show in full'));
        await scrollTo(t, find.text('Send'));
      });
    }
  });

  testWidgets('a long list opens as a whole', (t) async {
    await open(
      t,
      items: [
        for (var i = 1; i <= 17; i++)
          ItemInput('aba$i', translations: {'yy': 'one$i'}),
      ],
    );
    await openSend(t);
    expect(find.text('17 words with translations'), findsOneWidget);
    expect(find.text('aba5', skipOffstage: false), findsOneWidget);
    expect(find.text('aba6', skipOffstage: false), findsNothing);
    await tapOn(t, find.text('Show all 17'));
    await scrollTo(t, find.text('aba17'));
    expect(find.text('one17'), findsOneWidget);
  });

  testWidgets('a lesson without words cannot have a new text', (t) async {
    await open(t, items: const [], text: saved);
    final button = t.widget<AppButton>(
      find.widgetWithText(AppButton, 'New text'),
    );
    expect(button.onTap, isNull);
    await tapOn(t, find.text('Old title'));
    expect(marks(t), isEmpty);
    expect(find.text('2 of 3 words used'), findsOneWidget);
  });

  group('a saved text', () {
    testWidgets('is read without the network, its words have a panel', (
      t,
    ) async {
      final semantics = t.ensureSemantics();
      respond = () => throw StateError('no request is expected');
      await open(t, text: saved);
      await tapOn(t, find.text('Old title'));
      expect(find.semantics.byLabel('Aba'), findsOne);
      await tapWord(t, 'ebe obo');
      expect(find.text('ebe obo'), findsOneWidget);
      expect(find.text('two'), findsOneWidget);
      expect(phone.words, ['ebe obo']);
      await phone.finished('spoken');
      await tapOn(t, find.bySemanticsLabel('Play: ebe obo'));
      expect(phone.words, ['ebe obo', 'ebe obo']);
      await tapOn(t, find.bySemanticsLabel('Close').last);
      expect(find.text('two'), findsNothing);
      expect(find.byType(LessonTextScreen), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('a word can be tapped in the text itself', (t) async {
      await open(t, text: saved);
      await tapOn(t, find.text('Old title'));
      final body = find.textContaining('Aba nor', findRichText: true).last;
      await t.tapAt(t.getTopLeft(body) + const Offset(10, 15));
      await t.pumpAndSettle();
      expect(find.text('one'), findsOneWidget);
    });

    group('of 200 words', () {
      final long = LessonText(
        title: 'Long',
        body: '${'nor ' * 199}aba',
        translation: 'it rains ' * 100,
        translationLanguage: 'yy',
        length: TextLength.medium,
        used: 1,
        total: 1,
      );
      final body = find.textContaining('nor nor', findRichText: true);
      final translation = find.textContaining('it rains');
      ScrollPosition position(WidgetTester t) =>
          Scrollable.of(t.element(body.last)).position;
      double footerTop(WidgetTester t) =>
          t.getTopLeft(find.byType(ButtonPair)).dy - 8;

      for (final reduced in [true, false]) {
        testWidgets(
          'the page moves to the translation, reduced motion: $reduced',
          (t) async {
            await open(t, items: const [ItemInput('aba')], text: long);
            await tapOn(t, find.text('Long'));
            reduceMotion(t, reduced);
            await t.pumpAndSettle();
            await t.tap(find.text('Translation'));
            for (var i = 0; i < 3; i++) {
              await t.pump();
            }
            await t.pump(const Duration(milliseconds: 100));
            final offset = position(t).pixels;
            await t.pumpAndSettle();
            expect(position(t).pixels, reduced ? offset : greaterThan(offset));
            expect(
              t.getTopLeft(translation).dy,
              closeTo((40 + 44 + footerTop(t)) / 2, 1),
            );

            final before = position(t).pixels;
            await t.tap(find.text('Hide translation'));
            await t.pumpAndSettle();
            position(t).jumpTo(position(t).maxScrollExtent);
            await t.pumpAndSettle();
            final end = position(t).pixels;
            await t.tap(find.text('Translation'));
            await t.pumpAndSettle();
            final top = t.getTopLeft(translation).dy;
            expect(top, lessThan(footerTop(t) - 2 * 17 * 1.38 + 1));
            expect(before, isPositive);
            expect(end, isPositive);
          },
        );
      }

      testWidgets('a word in the last line stands above its panel', (t) async {
        final into = newStore()
          ..setUpLanguages(
            learning: 'xx',
            hints: ['yy', 'zz-Aaaa', 'phrase', 'word'],
          );
        await open(
          t,
          into: into,
          items: [
            ItemInput(
              'aba',
              translations: {for (final code in into.hintLanguages) code: code},
            ),
          ],
          text: long,
        );
        await tapOn(t, find.text('Long'));
        position(t).jumpTo(position(t).maxScrollExtent);
        await t.pumpAndSettle();
        final end = position(t).pixels;
        final textBottom = t.getBottomLeft(body.last).dy;
        await tapWord(t, 'aba');
        final panel = t.getTopLeft(find.byType(AppSheet)).dy;
        expect(panel, lessThan(textBottom));
        // The line is higher than its mark.
        expect(t.getBottomLeft(body.last).dy, closeTo(panel - 12, 8));
        await back(t);
        expect(position(t).pixels, closeTo(end, .01));
        expect(position(t).maxScrollExtent, closeTo(end, .01));
      });
    });

    group('while a panel is open:', () {
      final panel = find.byType(AppSheet);
      double panelTop(WidgetTester t) => t.getTopLeft(panel).dy;

      /// 60 lines between the words, and two words close to each other in the end.
      final tall = LessonText(
        title: 'Tall',
        body: 'Aba${' nor' * 240} ibi nor ebe obo.',
        translation: 'It rains.',
        translationLanguage: 'yy',
        length: TextLength.medium,
        used: 3,
        total: 3,
      );
      ScrollPosition position(WidgetTester t) => Scrollable.of(
        t.element(find.textContaining('nor nor', findRichText: true).last),
      ).position;

      Future<void> openTall(WidgetTester t, {bool reduced = false}) async {
        // The panel of these words hides the end of the text.
        final into = newStore()
          ..setUpLanguages(
            learning: 'xx',
            hints: ['yy', 'zz-Aaaa', 'phrase', 'word'],
          );
        await open(
          t,
          into: into,
          items: [
            for (final (term, translation) in [
              ('aba', 'one'),
              ('ebe obo', 'two'),
              ('ibi', 'three'),
            ])
              ItemInput(
                term,
                translations: {
                  for (final code in into.hintLanguages) code: code,
                  'yy': translation,
                },
              ),
          ],
          text: tall,
        );
        await tapOn(t, find.text('Tall'));
        reduceMotion(t, reduced);
        await t.pumpAndSettle();
      }

      for (final reduced in [true, false]) {
        testWidgets('one tap for the next word, reduced motion: $reduced', (
          t,
        ) async {
          final semantics = t.ensureSemantics();
          await open(t, text: saved);
          await tapOn(t, find.text('Old title'));
          reduceMotion(t, reduced);
          await t.pumpAndSettle();
          await t.tapAt(spotOf(t, 'Aba'));
          await t.pumpAndSettle();
          expect(chosen(t), ['Aba']);
          final opened = t.element(panel);
          final route = ModalRoute.of(opened);
          expect(phone.words, ['aba']);
          final stops = phone.count('stop');

          await t.tapAt(spotOf(t, 'ebe obo'));
          await t.pump();
          expect(chosen(t), ['ebe obo']);
          expect(find.text('two'), findsOneWidget);
          expect(find.text('one'), findsNothing);
          expect(ModalRoute.of(t.element(panel)), route);
          expect(route!.animation!.isCompleted, isTrue);
          await t.pumpAndSettle();
          expect(phone.words, ['aba', 'ebe obo']);
          await phone.finished('spoken');

          // The same word only sounds again.
          await t.tapAt(spotOf(t, 'ebe obo'));
          await t.pumpAndSettle();
          expect(find.text('two'), findsOneWidget);
          expect(phone.words, ['aba', 'ebe obo', 'ebe obo']);
          expect(phone.count('stop'), stops);
          semantics.dispose();
        });

        testWidgets('its height follows the word, reduced motion: $reduced', (
          t,
        ) async {
          await open(
            t,
            items: const [
              ItemInput('aba', translations: {'yy': 'one'}),
              ItemInput(
                'ebe obo',
                translations: {'yy': 'two', 'zz-Aaaa': 'another'},
              ),
            ],
            text: saved,
          );
          await tapOn(t, find.text('Old title'));
          reduceMotion(t, reduced);
          await t.pumpAndSettle();
          // What is seen of the panel: its contents have the final height at once.
          double height() => t
              .getSize(
                find.ancestor(
                  of: panel,
                  matching: find.byWidgetPredicate(
                    (widget) =>
                        widget is Container && widget.decoration != null,
                  ),
                ),
              )
              .height;
          await t.tapAt(spotOf(t, 'Aba'));
          await t.pumpAndSettle();
          final low = height();
          await t.tapAt(spotOf(t, 'ebe obo'));
          await t.pump();
          await t.pump(const Duration(milliseconds: 50));
          final between = height();
          await t.pumpAndSettle();
          final high = height();
          expect(high, greaterThan(low));
          expect(
            between,
            reduced ? high : allOf(greaterThan(low), lessThan(high)),
          );
        });
      }

      for (final textScale in [1.0, 2.0]) {
        testWidgets('a tap between two lines chooses, text x$textScale', (
          t,
        ) async {
          const phrase = 'ebe obo ebe obo';
          await open(
            t,
            textScale: textScale,
            items: const [
              ItemInput('aba', translations: {'yy': 'one'}),
              ItemInput(phrase, translations: {'yy': 'two'}),
            ],
            text: const LessonText(
              title: 'Old title',
              body: 'Aba nor $phrase.',
              translation: 'It rains.',
              translationLanguage: 'yy',
              length: TextLength.short,
              used: 2,
              total: 2,
            ),
          );
          await tapOn(t, find.text('Old title'));
          await t.tapAt(spotOf(t, 'Aba'));
          await t.pumpAndSettle();
          // Large text: the panel covers the second line.
          await t.dragFrom(const Offset(160, 350), const Offset(0, -120));
          await t.pumpAndSettle();
          final first = spotOf(t, phrase);
          final second = spotOf(t, phrase, nth: 1);
          expect(second.dy, greaterThan(first.dy));
          expect(second.dy, lessThan(panelTop(t)));
          // Above the mark of the second line.
          final between = (first.dy + second.dy) / 2 + 2;
          await t.tapAt(Offset(second.dx, between));
          await t.pumpAndSettle();
          expect(find.text('two'), findsOneWidget);
          expect(chosen(t), [phrase]);
          // Plain text is still past the words.
          await t.tapAt(spotOf(t, 'nor'));
          await t.pumpAndSettle();
          expect(panel, findsNothing);
        });
      }

      testWidgets('quick taps leave the last word', (t) async {
        await open(t, text: saved);
        await tapOn(t, find.text('Old title'));
        reduceMotion(t, false);
        await t.pumpAndSettle();
        await t.tapAt(spotOf(t, 'Aba'));
        await t.pump();
        for (final word in ['ebe obo', 'Aba', 'ebe obo']) {
          await t.tapAt(spotOf(t, word));
          await t.pump(const Duration(milliseconds: 20));
        }
        await t.pumpAndSettle();
        expect(panel, findsOneWidget);
        expect(find.text('two'), findsOneWidget);
        expect(chosen(t), ['ebe obo']);
      });

      testWidgets('a tap while the panel leaves opens the next one', (t) async {
        await openTall(t);
        position(t).jumpTo(position(t).maxScrollExtent);
        await t.pumpAndSettle();
        final end = position(t).pixels;
        await t.tapAt(spotOf(t, 'ebe obo'));
        await t.pumpAndSettle();
        await t.binding.handlePopRoute();
        await t.pump();
        await t.pump(const Duration(milliseconds: 100));
        expect(panel, findsOneWidget);
        await t.tapAt(spotOf(t, 'ibi'));
        await t.pumpAndSettle();
        expect(panel, findsOneWidget);
        expect(find.text('three'), findsOneWidget);
        expect(chosen(t), ['ibi']);
        expect(spotOf(t, 'ibi').dy, lessThan(panelTop(t)));
        await back(t);
        expect(panel, findsNothing);
        expect(chosen(t), isEmpty);
        expect(position(t).maxScrollExtent, closeTo(end, .01));
      });

      final closes = <(String, Future<void> Function(WidgetTester))>[
        ('a tap on the title', (t) => t.tapAt(const Offset(160, 110))),
        // The other buttons are under the panel.
        (
          'a tap on "Save to lesson"',
          (t) => t.tapAt(t.getCenter(find.text('Save to lesson'))),
        ),
        ('a tap on "Texts"', (t) => t.tapAt(const Offset(40, 62))),
        (
          'the cross',
          (t) => t.tap(
            find.descendant(
              of: panel,
              matching: find.bySemanticsLabel('Close'),
            ),
          ),
        ),
        ('a swipe down', (t) => t.fling(panel, const Offset(0, 80), 800)),
        ('"back"', (t) => t.binding.handlePopRoute()),
      ];
      for (final (how, close) in closes) {
        testWidgets('$how closes only the panel', (t) async {
          await open(t);
          await write(t);
          await t.tapAt(spotOf(t, 'Aba'));
          await t.pumpAndSettle();
          expect(panel, findsOneWidget);
          await close(t);
          await t.pumpAndSettle();
          expect(panel, findsNothing);
          expect(chosen(t), isEmpty);
          expect(find.byType(LessonTextScreen), findsOneWidget);
          expect(leaveQuestion, findsNothing);
          expect(texts(), isEmpty);
        });
      }

      testWidgets('the text scrolls to its end and back', (t) async {
        await openTall(t);
        final end = position(t).maxScrollExtent;
        await t.tapAt(spotOf(t, 'Aba'));
        await t.pumpAndSettle();
        await t.flingFrom(const Offset(160, 350), const Offset(0, -200), 900);
        final dragged = position(t).pixels;
        expect(dragged, greaterThan(100));
        await t.pumpAndSettle();
        // By itself, after the finger is up.
        expect(position(t).pixels, greaterThan(dragged + 20));
        expect(find.text('one'), findsOneWidget);

        expect(position(t).maxScrollExtent, greaterThan(end));
        position(t).jumpTo(position(t).maxScrollExtent);
        await t.pumpAndSettle();
        expect(spotOf(t, 'ebe obo').dy, lessThan(panelTop(t)));
        await t.tapAt(spotOf(t, 'ebe obo'));
        await t.pumpAndSettle();
        expect(find.text('two'), findsOneWidget);
        await back(t);
        expect(position(t).pixels, closeTo(end, .01));
        expect(position(t).maxScrollExtent, closeTo(end, .01));
      });

      testWidgets('a word is chosen while the text moves for the last one', (
        t,
      ) async {
        await openTall(t);
        // The last line is right above the buttons.
        position(t).jumpTo(position(t).maxScrollExtent - 25);
        await t.pumpAndSettle();
        await t.tapAt(spotOf(t, 'ebe obo'));
        // The panel, the room under the text, the start of the motion.
        for (var i = 0; i < 4; i++) {
          await t.pump();
        }
        await t.pump(const Duration(milliseconds: 60));
        expect(position(t).isScrollingNotifier.value, isTrue);
        await t.tapAt(spotOf(t, 'ibi'));
        await t.pumpAndSettle();
        expect(find.text('three'), findsOneWidget);
        expect(chosen(t), ['ibi']);
        expect(spotOf(t, 'ibi').dy, lessThan(panelTop(t)));
      });

      testWidgets('a tap past the words only stops the moving text', (t) async {
        await openTall(t);
        await t.tapAt(spotOf(t, 'Aba'));
        await t.pumpAndSettle();
        await t.flingFrom(const Offset(160, 350), const Offset(0, -200), 900);
        await t.pump();
        await t.pump(const Duration(milliseconds: 50));
        expect(position(t).isScrollingNotifier.value, isTrue);
        await t.tapAt(const Offset(160, 250));
        final stopped = position(t).pixels;
        await t.pumpAndSettle();
        expect(position(t).pixels, stopped);
        expect(find.text('one'), findsOneWidget);
        await t.tapAt(const Offset(160, 250));
        await t.pumpAndSettle();
        expect(panel, findsNothing);
      });

      testWidgets('a word that was loading stays silent after the next one', (
        t,
      ) async {
        FlutterSecureStorage.setMockInitialValues({'voice': 'google key-1'});
        final wait = Completer<http.Response>();
        await open(t, text: saved, cloud: (_) => wait.future);
        await tapOn(t, find.text('Old title'));
        await t.tapAt(spotOf(t, 'Aba'));
        await t.pump();
        await t.pump(const Duration(milliseconds: 400));
        expect(find.bySemanticsLabel('Loading the voice: aba'), findsOneWidget);
        await t.tapAt(spotOf(t, 'ebe obo'));
        await t.pump();
        expect(find.bySemanticsLabel('Play: ebe obo'), findsOneWidget);
        wait.complete(http.Response('', 500));
        await t.pump(const Duration(seconds: 5));
        await t.pumpAndSettle();
        expect(phone.words, ['ebe obo']);
        expect(phone.played, isEmpty);
      });
    });

    testWidgets('a word above its panel does not move', (t) async {
      await open(t, text: saved);
      await tapOn(t, find.text('Old title'));
      final body = find.textContaining('Aba nor', findRichText: true).last;
      final before = t.getTopLeft(body);
      await tapWord(t, 'Aba');
      expect(t.getTopLeft(body), before);
      await back(t);
      await tapOn(t, find.text('Translation'));
      expect(t.getTopLeft(body), before);
    });

    testWidgets('words with the same spelling are shown together', (t) async {
      await open(
        t,
        items: const [
          ItemInput('aba', translations: {'yy': 'one'}),
          ItemInput('Aba', translations: {'yy': 'another'}),
        ],
        text: saved,
      );
      await tapOn(t, find.text('Old title'));
      await tapWord(t, 'Aba');
      expect(find.text('one'), findsOneWidget);
      expect(find.text('another'), findsOneWidget);
    });

    testWidgets('is deleted after a question, the words stay', (t) async {
      await open(t, text: saved);
      await tapOn(t, find.text('Old title'));
      await tapOn(t, find.text('Delete'));
      expect(find.text('Delete this text?'), findsOneWidget);
      await tapOn(t, find.text('Cancel'));
      expect(texts(), hasLength(1));
      await tapOn(t, find.text('Delete'));
      await tapOn(t, find.text('Delete').last);
      expect(find.byType(LessonTextScreen), findsNothing);
      expect(texts(), isEmpty);
      expect(store.items(lessonId()), hasLength(3));
    });

    testWidgets('stays when a full phone cannot delete it', (t) async {
      final db = sqlite3.openInMemory();
      final full = Store(db, now: testNow)
        ..setUpLanguages(learning: 'xx', hints: ['yy']);
      addTearDown(full.dispose);
      await open(t, into: full, text: saved);
      await tapOn(t, find.text('Old title'));
      fillDatabase(db);
      await tapOn(t, find.text('Delete'));
      await tapOn(t, find.text('Delete').last);
      expect(find.text('Not enough space on the phone'), findsOneWidget);
      await tapOn(t, find.text('OK'));
      expect(find.byType(LessonTextScreen), findsOneWidget);
      expect(texts(), hasLength(1));

      repair(db);
      await tapOn(t, find.text('Delete'));
      await tapOn(t, find.text('Delete').last);
      expect(find.byType(LessonTextScreen), findsNothing);
      expect(texts(), isEmpty);
    });

    testWidgets('keeps its translation after the main language is gone', (
      t,
    ) async {
      final into = readyStore(hints: ['zz-Aaaa', 'yy']);
      await open(
        t,
        into: into,
        text: const LessonText(
          title: '',
          body: 'Aba nor.',
          translation: 'From right to left',
          translationLanguage: 'zz-Aaaa',
          length: TextLength.short,
          used: 1,
          total: 3,
        ),
      );
      store
        ..reorderHintLanguages(['yy', 'zz-Aaaa'])
        ..removeHintLanguage('zz-Aaaa');
      await t.pumpAndSettle();
      // The beginning of the text stands in for the title.
      await tapOn(t, find.text('Aba nor.'));
      await tapOn(t, find.text('Translation'));
      final translation = t.widget<Text>(find.text('From right to left'));
      expect(translation.textDirection, TextDirection.rtl);
      expect(translation.locale, testLanguages['zz-Aaaa'].locale);
    });

    testWidgets('is counted in the list and before its lesson is deleted', (
      t,
    ) async {
      await open(t, text: saved);
      await tapOn(t, find.bySemanticsLabel('Lesson actions'));
      await tapOn(t, find.text('Delete lesson'));
      expect(
        find.textContaining('Its saved text will be deleted too.'),
        findsOneWidget,
      );
      await tapOn(t, find.text('Cancel'));
      await back(t);
      expect(
        find.text('Not started yet\u00a0· 3\u00a0words, 1\u00a0text'),
        findsOneWidget,
      );
    });
  });

  group('leaving an unsaved text asks:', () {
    for (final (how, leave) in <(String, Future<void> Function(WidgetTester))>[
      ('the button', (t) => tapOn(t, find.text('Texts').hitTestable())),
      ('the system "back"', back),
      ('a swipe', swipeBack),
    ]) {
      testWidgets(how, (t) async {
        await open(t);
        await write(t);
        await leave(t);
        expect(leaveQuestion, findsOneWidget);
        await tapOn(t, find.text('Keep reading'));
        expect(find.byType(LessonTextScreen), findsOneWidget);
        await leave(t);
        await tapOn(t, find.text('Save'));
        expect(find.byType(LessonTextScreen), findsNothing);
        expect(find.text('Texts · 1'), findsOneWidget);

        await write(t);
        await leave(t);
        await tapOn(t, find.text('Don’t save'));
        expect(find.byType(LessonTextScreen), findsNothing);
        expect(find.byType(LessonScreen), findsOneWidget);
        expect(texts(), hasLength(1));
      });
    }
  });

  testWidgets('a double tap saves one text', (t) async {
    await open(t);
    await write(t);
    await t.tap(find.text('Save to lesson'));
    await t.tap(find.text('Save to lesson'), warnIfMissed: false);
    await t.pumpAndSettle();
    expect(texts(), hasLength(1));
  });

  testWidgets('the sentences are saved with the words of both lists', (
    t,
  ) async {
    final db = sqlite3.openInMemory();
    final kept = Store(db, now: testNow)
      ..setUpLanguages(learning: 'xx', hints: ['yy', 'zz-Aaaa']);
    addTearDown(kept.dispose);
    // "ibi" is not in a text yet, so it is number 1 and "aba" is number 2.
    respond = () async => answer('Ibi nor aba.\nEbe obo.', words: [1, 2, 3]);
    await open(t, into: kept, text: saved);
    await write(t);
    await tapOn(t, find.text('Save to lesson'));
    expect(texts().last.body, 'Ibi nor aba.\nEbe obo.');
    expect(db.select('SELECT line, body, translation FROM sentence').rows, [
      [0, 'Ibi nor aba.', 'It rains.'],
      [1, 'Ebe obo.', 'It rains.'],
    ]);
    expect(
      db
          .select(
            'SELECT sentence_word.position, term FROM sentence_word '
            'JOIN item ON item.id = item_id ORDER BY term',
          )
          .rows,
      [
        [0, 'aba'],
        [0, 'ibi'],
      ],
    );
  });

  testWidgets('a full phone: the text stays and can be saved again', (t) async {
    final db = sqlite3.openInMemory();
    final full = Store(db, now: testNow)
      ..setUpLanguages(learning: 'xx', hints: ['yy']);
    addTearDown(full.dispose);
    respond = () async => answer('Aba. ${'$longPhrase\n' * 200}');
    await open(t, into: full);
    await write(t);
    final pages = db.select('PRAGMA page_count').single.values.single;
    db.execute('PRAGMA max_page_count = $pages');
    await tapOn(t, find.text('Save to lesson'));
    expect(find.text('Not enough space on the phone'), findsOneWidget);
    await tapOn(t, find.text('Try again'));
    expect(find.text('Not enough space on the phone'), findsOneWidget);
    await tapOn(t, find.text('Keep reading'));
    expect(find.text('Save to lesson'), findsOneWidget);
    expect(texts(), isEmpty);

    // The same on the way out, which goes on after the text is saved.
    await back(t);
    await tapOn(t, find.text('Save'));
    expect(find.text('Not enough space on the phone'), findsOneWidget);
    db.execute('PRAGMA max_page_count = 100000');
    await tapOn(t, find.text('Try again'));
    expect(find.byType(LessonTextScreen), findsNothing);
    expect(texts(), hasLength(1));
    expect(sent, hasLength(1));
  });

  testWidgets('another error: the text stays, the error is reported', (
    t,
  ) async {
    await open(t);
    await write(t);
    store.deleteLesson(lessonId());
    await tapOn(t, find.text('Save to lesson'));
    expect(t.takeException(), isA<SqliteException>());
    expect(find.text('The text could not be saved'), findsOneWidget);
    await tapOn(t, find.text('Keep reading'));
    expect(find.text('Save to lesson'), findsOneWidget);
  });

  group('"Rewrite"', () {
    testWidgets('shows what is sent and replaces the text', (t) async {
      await open(t);
      await write(t);
      respond = () async => answer('Ibi.', title: 'Second');
      await tapOn(t, find.text('Rewrite'));
      expect(find.text('What the AI will get'), findsWidgets);
      expect(sent, hasLength(1));
      await send(t);
      await t.pumpAndSettle();
      expect(find.text('Second'), findsWidgets);
      expect(find.text('1 of 3 words used'), findsOneWidget);
      await back(t);
      await tapOn(t, find.text('Don’t save'));
      expect(find.byType(LessonTextScreen, skipOffstage: false), findsNothing);
    });

    testWidgets('the text stays after "Cancel", a failure and "Close"', (
      t,
    ) async {
      await open(t);
      await write(t);
      respond = () async => http.Response('', 429);
      await tapOn(t, find.text('Rewrite'));
      await tapOn(t, find.text('Cancel'));
      expect(find.text('Ebe'), findsWidgets);
      for (final close in [
        (WidgetTester t) => tapOn(t, find.text('Close')),
        back,
      ]) {
        await tapOn(t, find.text('Rewrite'));
        await send(t);
        await t.pumpAndSettle();
        expect(find.text('Provider limit reached'), findsOneWidget);
        await close(t);
        expect(find.byType(LessonTextScreen), findsOneWidget);
        expect(find.text('Save to lesson'), findsOneWidget);
      }
    });
  });

  testWidgets('the end of a long wait is felt: a text and "Rewrite"', (
    t,
  ) async {
    final motor = FakeMotor();
    var now = testNow();
    await open(t, now: () => now);
    await openSend(t);
    for (final strengths in [
      [.8],
      [.8, .8],
    ]) {
      final wait = Completer<http.Response>();
      respond = () => wait.future;
      await send(t);
      now = now.add(const Duration(seconds: 3));
      wait.complete(answer('Aba.'));
      await t.pumpAndSettle();
      expect(find.byType(LessonTextScreen), findsOneWidget);
      expect(motor.strengths, strengths);
      await tapOn(t, find.text('Rewrite'));
    }
  });

  group('a text made in the background', () {
    const keeps = 'Google keeps the request and the answer';

    testWidgets('only its screen says that Google keeps it', (t) async {
      await open(t);
      for (final (provider, model, isKept) in [
        ('google', 'gemini-helium', true),
        ('google', 'gemini-3.8-flash', true),
        ('google', 'gemini-made-up', false),
        ('anthropic', 'claude-sonnet-5-6', false),
        ('openai', 'gpt-6.2-sol', false),
      ]) {
        FlutterSecureStorage.setMockInitialValues({provider: 'key-1'});
        store
          ..setSetting(Setting.provider, provider)
          ..setSetting(Setting.model, model);
        await openSend(t);
        await scrollTo(t, find.textContaining('goes to the provider'));
        expect(
          find.textContaining(keeps, skipOffstage: false),
          isKept ? findsOne : findsNothing,
          reason: model,
        );
        await back(t);
        await back(t);
      }
    });

    for (final locale in const [Locale('en'), Locale('ru')]) {
      for (final scale in [1.0, 3.12]) {
        testWidgets('all is in reach, $locale, x$scale', (t) async {
          final l10n = lookupAppLocalizations(locale);
          await open(
            t,
            textScale: scale,
            items: [ItemInput(longPhrase), ItemInput(longWord)],
          );
          await openSend(t);
          t.platformDispatcher.localesTestValue = [locale];
          await t.pumpAndSettle();
          await scrollTo(t, find.text(l10n.googleKeepsText));
          await t.ensureVisible(find.text(l10n.googleKeepsText));
          await t.pumpAndSettle();
          final line = t.getRect(find.text(l10n.googleKeepsText));
          expect(line.left, greaterThanOrEqualTo(0));
          expect(line.right, lessThanOrEqualTo(320));
          expect(t.takeException(), isNull);
        });
      }
    }

    for (final (model, isInBackground) in [
      ('gemini-helium', true),
      ('gemini-made-up', false),
    ]) {
      testWidgets('lost while the app was hidden, $model', (t) async {
        final wait = Completer<http.Response>();
        respond = () => wait.future;
        await open(t);
        store.setSetting(Setting.model, model);
        await openSend(t);
        await send(t);
        for (final state in [
          AppLifecycleState.inactive,
          AppLifecycleState.hidden,
          AppLifecycleState.inactive,
          AppLifecycleState.resumed,
        ]) {
          t.binding.handleAppLifecycleStateChanged(state);
        }
        wait.completeError(http.ClientException('closed'));
        await t.pumpAndSettle();
        expect(find.text('The connection was lost'), findsOne);
        final (shown, hidden) = isInBackground
            ? ('did not arrive', 'keep the app open')
            : ('keep the app open', 'did not arrive');
        expect(find.textContaining(shown), findsOne);
        expect(find.textContaining(hidden), findsNothing);
        expect(
          find.textContaining('Lost after'),
          isInBackground ? findsNothing : findsOne,
        );
      });
    }
  });

  testWidgets('"Cancel" stops the request, a late answer is dropped', (
    t,
  ) async {
    final wait = Completer<http.Response>();
    respond = () => wait.future;
    await open(t);
    await openSend(t);
    await send(t);
    expect(find.text('Writing a story'), findsOneWidget);
    expect(find.textContaining('photo'), findsNothing);
    await t.tap(find.text('Cancel'));
    await t.pump();
    wait.complete(answer('Aba.'));
    await t.pumpAndSettle();
    expect(find.byType(NewTextScreen), findsOneWidget);
    expect(find.byType(LessonTextScreen), findsNothing);
  });

  for (final (name, fail, title)
      in <(String, http.Response Function(), String)>[
        (
          'no network',
          () => throw const SocketException('Failed host lookup'),
          'No internet connection',
        ),
        (
          'a lost connection',
          () => throw http.ClientException('closed'),
          'The connection was lost',
        ),
        ('401', () => http.Response('', 401), 'The key was not accepted'),
        ('429', () => http.Response('', 429), 'Provider limit reached'),
        ('504', () => http.Response('', 504), 'The AI ran out of time'),
        (
          'a cut text',
          () => answer('Aba.', cut: true),
          'The text didn’t work out',
        ),
        (
          'a sentence without a translation',
          () => answer('Aba.', translation: ''),
          'The text didn’t work out',
        ),
        (
          'no answer in the response',
          () => http.Response('{}', 200),
          'The provider did not answer',
        ),
        ('503', () => http.Response('', 503), 'The provider did not answer'),
      ]) {
    testWidgets('$name: the reason without a word about photos', (t) async {
      respond = () async => fail();
      await open(t);
      await openSend(t);
      await send(t);
      await t.pumpAndSettle();
      expect(find.text(title), findsOneWidget);
      expect(find.textContaining('photo'), findsNothing);
      expect(find.text('Enter by hand'), findsNothing);
      // Nothing is sent again by itself.
      expect(sent, hasLength(1));
      expect(
        find.text('Try again'),
        title.contains('key') ? findsAny : findsOne,
      );
      await tapOn(t, find.text('Close'));
      expect(find.byType(LessonScreen), findsOneWidget);
      expect(find.text('Texts · 0'), findsOneWidget);
    });
  }

  for (final scale in [1.0, 3.12]) {
    for (final (status, title, text) in [
      (
        400,
        'This model doesn’t work here',
        '$longWord can’t write this text or is no longer available. Choose '
            'another one.',
      ),
      (
        429,
        'Provider limit reached',
        'This happens on the free plan. Try again later or choose another '
            'model: it may have its own limit.',
      ),
    ]) {
      testWidgets('another model after $status, x$scale', (t) async {
        respond = () async => http.Response('secret details', status);
        await open(
          t,
          textScale: scale,
          into: readyStore(hints: ['yy', 'zz-Aaaa'])
            ..setSetting(Setting.model, longWord),
        );
        await tapOn(t, find.text('New text'));
        await scrollTo(t, find.text('Medium'));
        await tapOn(t, find.text('Medium'));
        await tapOn(t, find.text('Next'));
        await send(t);
        await t.pumpAndSettle();
        expect(find.text(title), findsOneWidget);
        expect(find.text(text), findsOneWidget);
        expect(find.text('Enter by hand'), findsNothing);
        await tapOn(t, find.text('Choose a model'));
        expect(find.byType(ModelScreen), findsOneWidget);
        await back(t);
        expect(find.text(text), findsOneWidget);
        await tapOn(t, find.text('Choose a model'));
        await scrollTo(t, find.text('gemini-3.8-flash'));
        await tapOn(t, find.text('gemini-3.8-flash'));
        expect(find.textContaining('model gemini-3.8-flash'), findsOneWidget);
        expect(sent.where((request) => request.method == 'POST'), hasLength(1));

        final first = jsonDecode(sent.first.body) as Map<String, Object?>;
        respond = () async => answer('Aba.');
        await send(t);
        await t.pumpAndSettle();
        // The length and the words are the same, only the model is another one.
        final last = jsonDecode(sent.last.body) as Map<String, Object?>;
        expect(last['model'], 'gemini-3.8-flash');
        expect(first['messages'], [
          {'role': 'system', 'content': last['system_instruction']},
          {'role': 'user', 'content': last['input']},
        ]);
        expect(find.byType(LessonTextScreen), findsOneWidget);
      });
    }
  }

  testWidgets('without a key the user can add it', (t) async {
    FlutterSecureStorage.setMockInitialValues({});
    await open(t);
    await openSend(t);
    expect(find.text('An AI key is needed'), findsOneWidget);
    expect(find.textContaining('will write a text'), findsOneWidget);
    expect(find.text('Enter by hand'), findsNothing);
    await tapOn(t, find.text('Add a key'));
    FlutterSecureStorage.setMockInitialValues({'google': 'key-1'});
    await back(t);
    expect(find.text('Send'), findsOneWidget);
  });

  group('the voice', () {
    Finder play() => find.bySemanticsLabel('Play the text');

    testWidgets('reads the whole text until "Stop"', (t) async {
      await open(t, text: saved);
      await tapOn(t, find.text('Old title'));
      await tapOn(t, play());
      expect(phone.words, [saved.body]);
      expect(play(), findsNothing);
      await tapOn(t, find.text('Stop'));
      expect(phone.count('stop'), greaterThan(0));
      expect(play(), findsOneWidget);

      await tapOn(t, play());
      await phone.started();
      await phone.finished('spoken');
      await t.pumpAndSettle();
      expect(play(), findsOneWidget);
      expect(find.text('Stop'), findsNothing);
      // Leaving the screen stops it too.
      await tapOn(t, play());
      final stops = phone.count('stop');
      await back(t);
      expect(phone.count('stop'), greaterThan(stops));
    });

    testWidgets('has no button without a voice of the phone', (t) async {
      await open(t, text: saved, voices: const []);
      await tapOn(t, find.text('Old title'));
      expect(play(), findsNothing);
      expect(find.text('Stop'), findsNothing);
      await tapWord(t, 'Aba');
      expect(find.bySemanticsLabel('Play: aba'), findsNothing);
    });
  });

  group('a series', () {
    const part1 = (title: 'One', text: 'Aba0, nor aba1.', translation: 'T1.');
    const part2 = (title: 'Two', text: 'Aba1 aba2.', translation: 'T2.');
    const part3 = (title: 'Three', text: 'Aba30.\nNor.', translation: 'T3.');
    const three = [part1, part2, part3];
    final row = find.text('A series for the whole lesson');

    List<ItemInput> many(int count) => [
      for (var i = 0; i < count; i++)
        ItemInput('aba$i', translations: {'yy': 'one$i'}),
    ];

    Database? db;
    Store kept() {
      db = sqlite3.openInMemory();
      final store = Store(db!, now: testNow)
        ..setUpLanguages(learning: 'xx', hints: ['yy']);
      addTearDown(store.dispose);
      return store;
    }

    /// The series, the part and how many there were, for every saved text.
    List<List<Object?>> numbers() => db!
        .select(
          'SELECT series, part, parts, used FROM lesson_text ORDER BY created_at',
        )
        .rows;

    Future<bool> isChosen(WidgetTester t) async {
      await scrollTo(t, row);
      return t
          .widget<ChoiceCard>(
            find.ancestor(of: row, matching: find.byType(ChoiceCard)),
          )
          .isSelected;
    }

    for (final (count, parts) in [
      (30, null),
      (31, 2),
      (60, 2),
      (61, 3),
      (90, 3),
      (91, 4),
    ]) {
      testWidgets('of $count words has parts: $parts', (t) async {
        await open(t, items: many(count));
        await tapOn(t, find.text('New text'));
        await scrollTo(t, row);
        if (parts == null) {
          expect(row, findsNothing);
          return;
        }
        expect(find.text('$parts short parts that share a plot'), findsOne);
        expect(await isChosen(t), isTrue);
        await tapOn(t, find.text('Next'));
        await scrollTo(t, find.textContaining('a series of $parts parts'));
        expect(find.textContaining('a series of $parts parts'), findsOne);
      });
    }

    testWidgets('is chosen beforehand until there are sentences', (t) async {
      await open(t, items: many(31), text: saved);
      await tapOn(t, find.text('New text'));
      expect(await isChosen(t), isTrue);
      await tapOn(t, find.text('Short'));
      expect(await isChosen(t), isFalse);
      await tapOn(t, row);
      expect(await isChosen(t), isTrue);
      await tapOn(t, find.text('Medium'));
      await tapOn(t, find.text('Next'));
      await scrollTo(t, find.textContaining('medium'));
      expect(find.textContaining('medium'), findsOne);
      expect(find.textContaining('One request'), findsNothing);
      await send(t);
      await t.pumpAndSettle();
      await tapOn(t, find.text('Save to lesson'));
      await back(t);

      await tapOn(t, find.text('New text'));
      expect(await isChosen(t), isFalse);
      await tapOn(t, find.text('Next'));
      await scrollTo(t, find.textContaining('short'));
      expect(find.textContaining('short'), findsOne);
    });

    testWidgets('goes in one request as shown and is saved as a whole', (
      t,
    ) async {
      final screenOn = <Object?>[];
      respond = () async => seriesAnswer(three, words: [1]);
      await open(t, into: kept(), items: many(91), text: saved);
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('openpagelex/screen'),
        (call) async {
          screenOn.add(call.arguments);
          return null;
        },
      );
      await openSend(t);
      final instruction = textInstruction(
        'Xaxish',
        'Yoyish',
        TextLength.short,
        parts: 4,
      );
      await scrollTo(t, find.text('One request, all parts come together.'));
      await tapOn(t, find.text('Show in full'));
      expect(find.text(instruction), findsOneWidget);
      final wait = Completer<http.Response>();
      respond = () => wait.future;
      await send(t);
      expect(find.text('Writing a series'), findsOne);
      expect(find.text('4 parts. This can take a few minutes.'), findsOne);
      expect(screenOn, [true]);
      wait.complete(seriesAnswer(three, words: [1]));
      await t.pumpAndSettle();
      expect(screenOn, [true, false]);
      final body = jsonDecode(sent.single.body) as Map<String, Object?>;
      expect(body['system_instruction'], instruction);

      // Three parts instead of four: no warning. "aba1" counts once.
      expect(find.text('A series: 3 parts'), findsWidgets);
      expect(find.text('4 of 91 words used'), findsOne);
      final tops = [
        for (final title in ['One', 'Two', 'Three'])
          t.getTopLeft(find.text(title, skipOffstage: false)).dy,
      ];
      expect(tops, [...tops]..sort());
      expect(numbers(), [
        [null, null, null, 2],
      ]);
      await t.tap(find.text('Save all parts'));
      await t.tap(find.text('Save all parts'), warnIfMissed: false);
      await t.pumpAndSettle();
      expect(find.byType(LessonScreen), findsOne);
      expect(find.text('Texts · 4'), findsOne);
      expect(numbers(), [
        [null, null, null, 2],
        [1, 1, 3, 2],
        [1, 2, 3, 2],
        [1, 3, 3, 1],
      ]);
      expect(
        [for (final text in texts().skip(1)) text.title],
        ['One', 'Two', 'Three'],
      );

      // Another series, now with two lists of words.
      respond = () async => seriesAnswer(three);
      await tapOn(t, find.text('New text'));
      await tapOn(t, row);
      await tapOn(t, find.text('Next'));
      expect(find.text('Not in texts yet: 87'), findsOne);
      await scrollTo(t, find.textContaining('in 4 short parts'));
      expect(find.textContaining('from the first list'), findsOne);
      await send(t);
      await t.pumpAndSettle();
      await tapOn(t, find.text('Save all parts'));
      expect(numbers().last, [2, 3, 3, 1]);
      expect(sent, hasLength(2));
    });

    testWidgets(
      'of one part is an ordinary text, "Rewrite" asks for a series',
      (t) async {
        respond = () async => seriesAnswer([part1]);
        await open(t, into: kept(), items: many(31));
        await write(t);
        expect(find.text('One'), findsWidgets);
        expect(find.textContaining('A series'), findsNothing);
        await tapOn(t, find.text('Rewrite'));
        await scrollTo(t, find.textContaining('a series of 2 parts'));
        expect(find.textContaining('a series of 2 parts'), findsOne);
        await tapOn(t, find.text('Cancel'));
        await tapOn(t, find.text('Save to lesson'));
        expect(find.text('Delete'), findsOne);
        expect(numbers(), [
          [null, null, null, 2],
        ]);
      },
    );

    testWidgets('stays until "Rewrite" gives another one', (t) async {
      respond = () async => seriesAnswer(three);
      await open(t, items: many(91));
      await write(t);
      await tapOn(t, find.text('Rewrite'));
      await tapOn(t, find.text('Cancel'));
      expect(find.text('A series: 3 parts'), findsWidgets);
      respond = () async =>
          seriesAnswer([part1, (title: 'X', text: 'Nor.', translation: '')]);
      await tapOn(t, find.text('Rewrite'));
      await send(t);
      await t.pumpAndSettle();
      expect(find.text('The text didn’t work out'), findsOne);
      await tapOn(t, find.text('Close'));
      expect(find.text('A series: 3 parts'), findsWidgets);

      // More parts than asked for are all shown.
      respond = () async => seriesAnswer([...three, part1, part2]);
      await tapOn(t, find.text('Rewrite'));
      await scrollTo(t, find.textContaining('a series of 4 parts'));
      expect(find.textContaining('a series of 4 parts'), findsOne);
      await send(t);
      await t.pumpAndSettle();
      expect(find.text('A series: 5 parts'), findsWidgets);
      expect(sent, hasLength(3));
      await tapOn(t, find.text('Save all parts'));
      expect(find.byType(LessonTextScreen, skipOffstage: false), findsNothing);
      expect(texts(), hasLength(5));
    });

    testWidgets('that is not saved asks on the way out', (t) async {
      respond = () async => seriesAnswer(three);
      await open(t, items: many(91));
      await write(t);
      await back(t);
      expect(find.text('Save the series?'), findsOne);
      expect(find.text('If you don’t, all 3 parts will be lost.'), findsOne);
      await tapOn(t, find.text('Keep reading'));
      expect(texts(), isEmpty);
      await back(t);
      await tapOn(t, find.text('Save'));
      expect(find.byType(LessonScreen), findsOne);
      expect(texts(), hasLength(3));
    });

    testWidgets('stays on a full phone and none of it is saved', (t) async {
      respond = () async => seriesAnswer([
        part1,
        (title: 'Long', text: '$longPhrase\n' * 200, translation: 'T.'),
      ]);
      await open(t, into: kept(), items: many(31));
      await write(t);
      final pages = db!.select('PRAGMA page_count').single.values.single;
      db!.execute('PRAGMA max_page_count = $pages');
      await tapOn(t, find.text('Save all parts'));
      expect(find.text('Not enough space on the phone'), findsOne);
      expect(texts(), isEmpty);
      db!.execute('PRAGMA max_page_count = 100000');
      await tapOn(t, find.text('Try again'));
      expect(find.byType(LessonTextScreen), findsNothing);
      expect(texts(), hasLength(2));
    });

    testWidgets('has words with a panel in every part', (t) async {
      respond = () async => seriesAnswer(three);
      await open(t, items: many(91));
      await write(t);
      await tapWord(t, 'Aba30');
      expect(find.text('one30'), findsOne);
      expect(chosen(t), ['Aba30']);
      // The same place in another part is another word.
      await tapWord(t, 'Aba0');
      expect(find.text('one0'), findsOne);
      expect(find.text('one30'), findsNothing);
      expect(chosen(t), ['Aba0']);
      await tapWord(t, 'Aba1');
      expect(chosen(t), ['Aba1']);
      await back(t);
      expect(chosen(t), isEmpty);
    });

    testWidgets('translations do not move the part that is read', (t) async {
      respond = () async => seriesAnswer([
        for (final name in ['One', 'Two', 'Three', 'Four'])
          (title: name, text: 'nor ' * 120, translation: 'it rains ' * 60),
      ]);
      await open(t, items: many(91));
      await write(t);
      final bodies = find.textContaining(
        'nor nor',
        findRichText: true,
        skipOffstage: false,
      );
      ScrollPosition position() =>
          Scrollable.of(t.element(bodies.first)).position;
      double top(int part) => t.getTopLeft(bodies.at(part)).dy;
      for (final part in [0, 1, 3]) {
        position().jumpTo(part == 0 ? 0 : position().pixels + top(part) - 150);
        await t.pumpAndSettle();
        final before = top(part);
        await t.tap(find.text('Translation'));
        // In the very first frame.
        await t.pump();
        expect(top(part), closeTo(before, .01), reason: 'part $part');
        await t.pumpAndSettle();
        expect(top(part), closeTo(before, .01), reason: 'part $part');
        expect(
          find.textContaining('it rains', skipOffstage: true),
          findsNWidgets(4),
        );

        await t.tap(find.text('Hide translation'));
        await t.pumpAndSettle();
        expect(top(part), closeTo(before, .01), reason: 'part $part, back');
        expect(find.textContaining('it rains'), findsNothing);
      }

      // Only the translation of a part is seen: the next part takes its place.
      position().jumpTo(0);
      await tapOn(t, find.text('Translation'));
      position().jumpTo(position().pixels + top(1) - 500);
      await t.pumpAndSettle();
      final next = top(1);
      await t.tap(find.text('Hide translation'));
      await t.pumpAndSettle();
      expect(top(1), closeTo(next, .01));
      expect(position().outOfRange, isFalse);
    });

    testWidgets('is read part by part until "Stop" or the end', (t) async {
      respond = () async => seriesAnswer(three);
      await open(t, items: many(91));
      await write(t);
      final play = find.bySemanticsLabel('Play the text');
      Future<void> spoken() async {
        await phone.started();
        await phone.finished('spoken');
        await t.pumpAndSettle();
      }

      await tapOn(t, play);
      expect(phone.words, [part1.text]);
      await spoken();
      expect(phone.words, [part1.text, part2.text]);
      await phone.started();
      await tapOn(t, find.text('Stop'));
      expect(play, findsOne);
      expect(phone.words, hasLength(2));

      await tapOn(t, play);
      await spoken();
      await spoken();
      expect(find.text('Stop'), findsOne);
      await spoken();
      expect(play, findsOne);
      expect(phone.words.skip(2), [for (final part in three) part.text]);

      // Leaving stops all of it.
      await tapOn(t, play);
      await phone.started();
      await back(t);
      await tapOn(t, find.text('Don’t save'));
      expect(phone.words, hasLength(6));
    });

    testWidgets('tells a screen reader the number and the title', (t) async {
      final semantics = t.ensureSemantics();
      respond = () async => seriesAnswer(three);
      await open(t, items: many(91));
      await write(t);
      expect(
        t.getSemantics(find.text('Two')),
        isSemantics(label: 'Part 2 of 3\nTwo', isHeader: true),
      );
      semantics.dispose();
    });

    testWidgets('is read by a screen reader in the order of its parts', (
      t,
    ) async {
      final semantics = t.ensureSemantics();
      // The second part has no words of the lesson.
      const plain = (title: 'Two', text: 'Nor.', translation: 'T2.');
      respond = () async => seriesAnswer([part1, plain, part3]);
      await open(t, items: many(91));
      await write(t);
      List<String> labels() => [
        for (final node in t.semantics.simulatedAccessibilityTraversal())
          node.label,
      ];
      const first = ['Part 1 of 3\nOne', 'Aba0', ', nor ', 'aba1', '.'];
      const second = ['Part 2 of 3\nTwo', 'Nor.'];
      const third = ['Part 3 of 3\nThree', 'Aba30', '.\nNor.'];
      expect(labels(), containsAllInOrder([...first, ...second, ...third]));
      await tapOn(t, find.text('Translation'));
      expect(
        labels(),
        containsAllInOrder([
          ...[...first, 'T1.'],
          ...[...second, 'T2.'],
          ...[...third, 'T3.\nT3.'],
        ]),
      );
      semantics.dispose();
    });

    group('that is saved', () {
      LessonText part(
        String title, {
        String body = 'Aba nor.',
        int used = 1,
        bool isMarked = true,
      }) => LessonText(
        title: title,
        body: body,
        translation: 'It rains.',
        translationLanguage: 'yy',
        length: TextLength.short,
        used: used,
        total: 3,
        sentences: [
          Sentence(
            line: 0,
            body: body,
            translation: 'It rains.',
            words: isMarked ? store.items(lessonId()).take(1).toList() : [],
          ),
        ],
      );

      /// Adds a series with a part for each of [titles] while its lesson is open.
      Future<void> add(WidgetTester t, List<String> titles) async {
        store.addSeries(lessonId(), [
          for (final (i, title) in titles.indexed) part(title, used: i + 1),
        ]);
        await t.pumpAndSettle();
      }

      Finder cardOf(String title) =>
          find.ancestor(of: find.text(title), matching: find.byType(AppCard));

      Future<void> swipe(
        WidgetTester t,
        String title, [
        double by = -300,
      ]) async {
        await t.drag(find.text(title), Offset(by, 0));
        await t.pumpAndSettle();
      }

      final screen = find.byType(LessonTextScreen);
      final isNext = find.textContaining('Next: ');

      testWidgets('is one card, two series are two', (t) async {
        await open(t, text: saved);
        // All the cards at once.
        t.view.physicalSize = const Size(320, 1400);
        await add(t, ['One', 'Two', 'Three']);
        await add(t, ['Four', 'Five']);
        expect(find.text('Texts · 6'), findsOneWidget);
        expect(find.text('Story, medium, 2 of 3 words'), findsOneWidget);
        expect(find.byType(NumberDrop), findsNWidgets(5));
        expect(find.text('Story, part 2 of 3\n2 of 3 words'), findsOneWidget);
        final cards = [
          for (final title in ['Old title', 'One', 'Two', 'Three', 'Four'])
            t.element(cardOf(title)),
        ];
        expect(cards.toSet(), hasLength(3));
        expect(cards.sublist(1, 4).toSet(), hasLength(1));
        expect(t.element(cardOf('Five')), cards.last);
      });

      testWidgets('leads from part to part, "back" to the lesson', (t) async {
        await open(t);
        await add(t, ['One', 'Two', 'Three', 'Four']);
        // It is not a part of this series.
        await add(t, ['Five', 'Six']);
        store.deleteText(texts()[1].id!);
        await t.pumpAndSettle();
        expect(find.textContaining('part 3 of 4'), findsOneWidget);

        await tapOn(t, find.text('One'));
        expect(
          find.text('Story, part 1 of 4\n1 of 3 words used'),
          findsOneWidget,
        );
        expect(find.text('Next: part 3 of 4'), findsOneWidget);
        await tapOn(t, find.text('Three'));
        expect(find.textContaining('Story, part 3 of 4'), findsOneWidget);
        await tapOn(t, find.text('Four'));
        expect(find.textContaining('Story, part 4 of 4'), findsOneWidget);
        expect(isNext, findsNothing);
        await back(t);
        expect(screen, findsNothing);
        expect(find.text('Texts · 5'), findsOneWidget);

        // Without the last part the one before it is the last.
        store.deleteText(texts()[2].id!);
        await t.pumpAndSettle();
        await tapOn(t, find.text('Three'));
        expect(isNext, findsNothing);
      });

      testWidgets('a part opened from another one can be deleted', (t) async {
        await open(t);
        await add(t, ['One', 'Two', 'Three']);
        await tapOn(t, find.text('Two'));
        await tapOn(t, find.text('Three'));
        await tapOn(t, find.text('Delete'));
        expect(find.text('Delete part 3?'), findsOneWidget);
        await tapOn(t, find.text('Delete').last);
        expect(screen, findsNothing);
        expect(find.text('Three'), findsNothing);
        expect(find.text('Texts · 2'), findsOneWidget);
        expect(find.textContaining('part 2 of 3'), findsOneWidget);
      });

      testWidgets('the question before deleting tells what will go', (t) async {
        const leaves = 'Its sentences will leave your review.';
        const others = 'The other parts and the words of the lesson will stay.';
        const words = 'The words of the lesson will stay.';
        await open(t, text: saved);
        await add(t, ['One', 'Two']);
        store.addText(lessonId(), part('Alone'));
        await t.pumpAndSettle();
        Future<void> check(String title, String question, String text) async {
          await scrollTo(t, find.text(title));
          await swipe(t, title);
          expect(find.text(question), findsOneWidget);
          expect(find.text(text), findsOneWidget);
          await tapOn(t, find.text('Cancel'));

          await tapOn(t, find.text(title));
          await tapOn(t, find.text('Delete'));
          expect(find.text(question), findsOneWidget);
          expect(find.text(text), findsOneWidget);
        }

        Future<void> cancel() async {
          await tapOn(t, find.text('Cancel'));
          await back(t);
        }

        await check('Old title', 'Delete this text?', words);
        await cancel();
        await check('Alone', 'Delete this text?', '$leaves $words');
        await cancel();
        await check('One', 'Delete part 1?', '$leaves $others');
        await tapOn(t, find.text('Delete').last);
        await check('Two', 'Delete part 2?', '$leaves $words');
        await cancel();
        // No word is marked any more.
        store.deleteItem(store.items(lessonId()).first.id);
        await t.pumpAndSettle();
        await check('Two', 'Delete part 2?', words);
      });

      testWidgets('a text is deleted by a swipe, after a question', (t) async {
        await open(t, text: saved);
        t.view.physicalSize = const Size(320, 1400);
        // Two texts may have one name.
        store.addText(lessonId(), saved);
        await t.pumpAndSettle();
        final [first, second] = [for (final text in texts()) text.id];
        final rows = find.text('Old title');
        Future<void> swipeFirst() async {
          await t.drag(rows.first, const Offset(-300, 0));
          await t.pumpAndSettle();
        }

        await swipeFirst();
        expect(find.text('Delete this text?'), findsOneWidget);
        await tapOn(t, find.text('Cancel'));
        await swipeFirst();
        // No alert closes with a tap outside of it.
        await t.tapAt(const Offset(5, 5));
        await t.pumpAndSettle();
        expect(find.text('Delete this text?'), findsOneWidget);
        await t.binding.handlePopRoute();
        await t.pumpAndSettle();
        expect(find.text('Delete this text?'), findsNothing);
        expect(rows.hitTestable(), findsNWidgets(2));
        expect(texts(), hasLength(2));

        await swipeFirst();
        await tapOn(t, find.text('Delete'));
        expect(texts().single.id, second);
        expect(first, isNot(second));
        expect(rows, findsOneWidget);
        expect(find.text('Texts · 1'), findsOneWidget);
        expect(store.items(lessonId()), hasLength(words.length));

        await swipeFirst();
        await tapOn(t, find.text('Delete'));
        expect(rows, findsNothing);
        expect(find.text('Texts · 0'), findsOneWidget);
        expect(find.text('New text'), findsOneWidget);
      });

      testWidgets('a text is deleted when the lesson closes at once', (
        t,
      ) async {
        await open(t, text: saved);
        await scrollTo(t, find.text('Old title'));
        await t.drag(find.text('Old title'), const Offset(-300, 0));
        await t.pumpAndSettle();
        await t.tap(find.text('Delete'));
        await t.pump(const Duration(milliseconds: 100));
        await t.binding.handlePopRoute();
        await t.pumpAndSettle();
        expect(find.byType(LessonScreen), findsNothing);
        expect(texts(), isEmpty);
      });

      testWidgets('parts are deleted one by one, their card stays', (t) async {
        final db = sqlite3.openInMemory();
        await open(
          t,
          into: readyStore(db: db, hints: ['yy', 'zz-Aaaa']),
          text: saved,
        );
        // The same number as of the series.
        db.execute('UPDATE lesson_text SET id = 1');
        t.view.physicalSize = const Size(320, 1400);
        await add(t, ['One', 'Two', 'Three', 'Four']);
        expect(texts().first.id, texts().last.part!.series);
        final card = t.element(cardOf('Two'));

        for (final (title, number, left) in [
          ('One', 1, ['Two', 'Three', 'Four']),
          ('Three', 3, ['Two', 'Four']),
          ('Four', 4, ['Two']),
        ]) {
          await swipe(t, title);
          expect(find.text('Delete part $number?'), findsOneWidget);
          await tapOn(t, find.text('Cancel'));
          expect(find.text(title).hitTestable(), findsOneWidget);
          await swipe(t, title);
          await tapOn(t, find.text('Delete'));
          expect([for (final text in texts().skip(1)) text.title], left);
          expect(t.element(cardOf('Two')), card);
        }
        expect(find.textContaining('part 2 of 4'), findsOneWidget);
        await swipe(t, 'Two');
        await tapOn(t, find.text('Delete'));
        expect(find.byType(NumberDrop), findsNothing);
        expect(texts().single.title, 'Old title');
        expect(find.text('Texts · 1'), findsOneWidget);
      });

      testWidgets('a part is as wide as its card', (t) async {
        await open(t);
        await add(t, ['One', 'Two']);
        final card = t.getRect(cardOf('Two'));
        final y = t.getCenter(find.text('Two')).dy;
        await t.dragFrom(Offset(card.right - 4, y), const Offset(-250, 0));
        await t.pumpAndSettle();
        expect(find.text('Delete part 2?'), findsOneWidget);
        await tapOn(t, find.text('Cancel'));
        await t.tapAt(Offset(card.left + 4, y));
        await t.pumpAndSettle();
        expect(screen, findsOneWidget);
      });

      testWidgets('only a finished swipe to the left asks', (t) async {
        await open(t);
        await add(t, ['One', 'Two']);
        await swipe(t, 'One', 300);
        await t.drag(find.text('One'), const Offset(-10, -60));
        await t.pumpAndSettle();
        expect(find.text('Cancel'), findsNothing);

        // "Back" from the edge of an Android screen takes a fast swipe over.
        final finger = await t.startGesture(t.getCenter(find.text('One')));
        for (var i = 1; i <= 5; i++) {
          await finger.moveBy(
            const Offset(-40, 0),
            timeStamp: Duration(milliseconds: 8 * i),
          );
        }
        await finger.cancel(timeStamp: const Duration(milliseconds: 41));
        await t.pumpAndSettle();
        expect(find.text('Cancel'), findsNothing);
        expect(find.text('One').hitTestable(), findsOneWidget);
        expect(texts(), hasLength(2));

        await swipe(t, 'One');
        expect(find.text('Delete part 1?'), findsOneWidget);
      });

      testWidgets('a screen reader deletes a text and a part', (t) async {
        final semantics = t.ensureSemantics();
        await open(t, text: saved);
        await add(t, ['One', 'Two']);
        for (final (title, question) in [
          ('Old title', 'Delete this text?'),
          ('Two', 'Delete part 2?'),
        ]) {
          await scrollTo(t, find.text(title));
          t.semantics.customAction(
            find.semantics.byPredicate(
              (node) =>
                  node.mergeAllDescendantsIntoThisNode &&
                  node.getSemanticsData().label.contains(title),
            ),
            const CustomSemanticsAction(label: 'Delete'),
          );
          await t.pumpAndSettle();
          expect(find.text(question), findsOneWidget);
          await tapOn(t, find.text('Delete'));
        }
        expect(texts().single.title, 'One');
        semantics.dispose();
      });

      for (final scale in [1.0, 3.0]) {
        for (final long in [longPhrase, longWord]) {
          testWidgets('swiped with ${long.length} characters, x$scale', (
            t,
          ) async {
            await open(t, textScale: scale);
            store.addText(lessonId(), part(long));
            await add(t, ['$long 1', '$long 2']);
            for (final (title, question) in [
              (long, 'Delete this text?'),
              ('$long 1', 'Delete part 1?'),
              ('$long 2', 'Delete part 2?'),
            ]) {
              await scrollTo(t, find.text(title));
              await swipe(t, title);
              expect(find.text(question), findsOneWidget);
              await tapOn(t, find.text('Delete').last);
              expect(find.text(title), findsNothing);
            }
            expect(texts(), isEmpty);
            expect(t.takeException(), isNull);
          });
        }
      }

      testWidgets('a tap on the next part only closes the panel', (t) async {
        await open(t);
        await add(t, ['One', 'Two']);
        await tapOn(t, find.text('One'));
        await tapWord(t, 'Aba');
        final panel = find.byType(AppSheet);
        expect(panel, findsOneWidget);
        final next = t.getCenter(isNext);
        expect(next.dy, lessThan(t.getTopLeft(panel).dy));
        await t.tapAt(next);
        await t.pumpAndSettle();
        expect(panel, findsNothing);
        expect(find.textContaining('Story, part 1 of 2'), findsOneWidget);
        await tapOn(t, isNext);
        expect(find.textContaining('Story, part 2 of 2'), findsOneWidget);
      });

      testWidgets('the voice stops on the way to the next part', (t) async {
        await open(t);
        await add(t, ['One', 'Two']);
        await tapOn(t, find.text('One'));
        await tapOn(t, find.bySemanticsLabel('Play the text'));
        expect(find.text('Stop'), findsOneWidget);
        final stops = phone.count('stop');
        await tapOn(t, isNext);
        expect(phone.count('stop'), greaterThan(stops));
        expect(find.text('Stop'), findsNothing);
      });

      testWidgets('tells a screen reader the number of a part', (t) async {
        final semantics = t.ensureSemantics();
        await open(t);
        await add(t, ['One', 'Two']);
        const row = 'Two\nStory, part 2 of 2\n2 of 3 words';
        expect(
          t.getSemantics(find.text('Two')),
          isSemantics(label: row, isButton: true, hasTapAction: true),
        );
        await tapOn(t, find.text('One'));
        expect(
          t.getSemantics(isNext),
          isSemantics(label: 'Next: part 2 of 2\nTwo', isButton: true),
        );
        semantics.dispose();
      });

      for (final learning in ['xx', 'zz-Aaaa']) {
        for (final scale in [1.0, 1.5, 3.0]) {
          for (final long in [longPhrase, longWord]) {
            testWidgets(
              'no overflow: ${long.length} characters, $learning, x$scale',
              (t) async {
                await open(
                  t,
                  into: newStore()
                    ..setUpLanguages(learning: learning, hints: ['yy']),
                  textScale: scale,
                );
                await add(t, [long, '${long}2']);
                await scrollTo(t, find.text(long));
                expect(
                  find.byType(NumberDrop),
                  scale > 1.6 ? findsNothing : findsAny,
                );
                expect(t.takeException(), isNull);
                await tapOn(t, find.text(long));
                await tapOn(t, find.text('Translation'));
                await tapOn(t, isNext);
                await scrollTo(t, find.textContaining('Story, part 2 of 2'));
                expect(
                  find.textContaining('Story, part 2 of 2'),
                  findsOneWidget,
                );
                await tapOn(t, find.text('Delete'));
                expect(t.takeException(), isNull);
              },
            );
          }
        }
      }
    });

    for (final scale in [1.0, 3.0]) {
      testWidgets('from right to left: the number is by the title, x$scale', (
        t,
      ) async {
        respond = () async => seriesAnswer(three);
        final into = newStore()
          ..setUpLanguages(learning: 'zz-Aaaa', hints: ['yy']);
        await open(t, into: into, items: many(91), textScale: scale);
        await write(t);
        final title = t.getRect(find.text('One'));
        if (scale == 1) {
          final number = t.getRect(find.byType(NumberDrop).first);
          expect(number.left - title.right, Space.s8);
          expect(number.right, t.getRect(find.textContaining('nor')).right);
        } else {
          final number = t.getRect(find.text('Part 1 of 3'));
          expect(number.right, title.right);
          expect(number.bottom, title.top);
        }
      });
    }

    for (final scale in [1.0, 1.5, 3.0]) {
      for (final long in [longPhrase, longWord]) {
        testWidgets('no overflow: ${long.length} characters, x$scale', (
          t,
        ) async {
          respond = () async => seriesAnswer([
            for (var i = 0; i < 4; i++)
              (title: long, text: '$long$i nor. ' * 2, translation: long),
          ]);
          await open(
            t,
            textScale: scale,
            items: [
              for (var i = 0; i < 91; i++)
                ItemInput('$long$i', translations: {'yy': long}),
            ],
          );
          await tapOn(t, find.text('New text'));
          await tapOn(t, find.text('Next'));
          await tapOn(t, find.text('Show in full'));
          await send(t);
          expect(t.takeException(), isNull);
          await t.pumpAndSettle();
          await tapOn(t, find.text('Translation'));
          expect(
            find.byType(NumberDrop),
            scale > 1.6 ? findsNothing : findsAny,
          );
          expect(marks(t), hasLength(8));
          // The second word is chosen while the panel of the first one is open.
          for (final mark in [marks(t).first, marks(t).last]) {
            mark.$2.onTap!();
            await t.pumpAndSettle();
            expect(t.takeException(), isNull);
          }
          expect(find.byType(AppSheet), findsOne);
          await back(t);
          await back(t);
          await t.ensureVisible(find.text('Save'));
          await t.pumpAndSettle();
          await tapOn(t, find.text('Save'));
          expect(texts(), hasLength(4));
          expect(t.takeException(), isNull);
        });
      }
    }
  });

  group('a dialogue', () {
    // "Aba" is a word of the lesson too.
    const names = ('Aba', 'Nor');
    const talk = (
      title: 'Two',
      text: 'Aba, ebe obo!\nNor ibi aba.\nIbi, Aba?',
      translation: 'It rains.',
    );

    setUp(() => respond = () async => seriesAnswer([talk], names: names));

    Future<void> openDialogue(WidgetTester t, {bool isMedium = false}) async {
      await tapOn(t, find.text('New text'));
      await tapOn(t, find.text('Dialogue'));
      if (isMedium) await tapOn(t, find.text('Medium'));
      await tapOn(t, find.text('Next'));
    }

    Finder paragraph(String text) => find.byWidgetPredicate(
      (widget) => widget is RichText && widget.text.toPlainText() == text,
    );

    testWidgets('is chosen by a tile, a story is chosen beforehand', (t) async {
      await open(t);
      await tapOn(t, find.text('New text'));
      final semantics = t.ensureSemantics();
      void expectChosen(String name, {required bool isChosen}) => expect(
        t.getSemantics(find.text(name)),
        isSemantics(isSelected: isChosen, isButton: true),
        reason: name,
      );
      expectChosen('Story', isChosen: true);
      expectChosen('Dialogue', isChosen: false);
      await tapOn(t, find.text('Dialogue'));
      expectChosen('Story', isChosen: false);
      expectChosen('Dialogue', isChosen: true);
      semantics.dispose();
    });

    testWidgets('goes as shown, is saved and read again', (t) async {
      await open(t);
      await openDialogue(t, isMedium: true);
      await scrollTo(t, find.text('Dialogue, medium'));
      expect(find.text('Dialogue, medium'), findsOne);
      expect(
        find.textContaining('a dialogue between a woman and a man'),
        findsOne,
      );
      final instruction = textInstruction(
        'Xaxish',
        'Yoyish',
        TextLength.medium,
        kind: TextKind.dialogue,
      );
      await tapOn(t, find.text('Show in full'));
      expect(find.text(instruction), findsOne);
      expect(sent, isEmpty);
      final wait = Completer<http.Response>();
      respond = () => wait.future;
      await send(t);
      expect(find.text('Writing a dialogue'), findsOne);
      wait.complete(seriesAnswer([talk], names: names));
      await t.pumpAndSettle();
      final body = jsonDecode(sent.single.body) as Map<String, Object?>;
      expect(body['system_instruction'], instruction);

      Future<void> expectText() async {
        // The names are not words, neither before a line nor in it.
        expect(find.text('3 of 3 words used'), findsOne);
        for (final line in talk.text.split('\n')) {
          expect(paragraph(line), findsOne);
        }
        expect(
          [find.text('Nor'), find.text('Aba')],
          [findsNWidgets(2), findsOne],
        );
        expect(
          [for (final (word, _) in marks(t)) word],
          ['ebe obo', 'ibi', 'aba', 'Ibi'],
        );
        expect(find.text('It rains.'), findsNothing);
        await tapOn(t, find.text('Translation'));
        expect(find.text('It rains.'), findsNWidgets(3));
      }

      await expectText();
      await tapOn(t, find.text('Save to lesson'));
      await back(t);
      expect(find.text('Dialogue, medium, 3 of 3 words'), findsOne);
      final text = texts().single;
      expect(text.body, talk.text);
      expect(text.names, ['Aba', 'Nor']);
      await tapOn(t, find.text('Two'));
      await expectText();
    });

    testWidgets('a word is chosen in its own place', (t) async {
      await open(t);
      await openDialogue(t);
      await send(t);
      await t.pumpAndSettle();
      await scrollTo(t, paragraph('Ibi, Aba?'));
      await t.tapAt(spotOf(t, 'Ibi'));
      await t.pumpAndSettle();
      expect(chosen(t), ['Ibi']);
      expect(find.byType(AppSheet), findsOne);
      expect(t.takeException(), isNull);
    });

    testWidgets('"Rewrite" keeps the kind and the length', (t) async {
      await open(t);
      await openDialogue(t, isMedium: true);
      await send(t);
      await t.pumpAndSettle();
      await tapOn(t, find.text('Rewrite'));
      await scrollTo(t, find.text('Dialogue, medium'));
      expect(find.text('Dialogue, medium'), findsOne);
      await send(t);
      await t.pumpAndSettle();
      expect(sent.last.body, sent.first.body);
    });

    testWidgets('the voice does not read the names', (t) async {
      await open(t);
      await openDialogue(t);
      await send(t);
      await t.pumpAndSettle();
      await tapOn(t, find.bySemanticsLabel('Play the text'));
      expect(phone.words, [talk.text]);
      await tapOn(t, find.text('Stop'));
    });

    for (final scale in [1.0, 3.12]) {
      for (final (name, fail, reason) in [
        (
          'mixed up people',
          () => seriesAnswer([talk], names: ('Nor', 'Nor')),
          'The answer doesn’t make clear who is speaking. Ask the AI to write it '
              'again.',
        ),
        (
          'a cut answer',
          () => seriesAnswer([talk], names: names, cut: true),
          'The AI’s answer is incomplete. Ask it to write the dialogue again.',
        ),
      ]) {
        testWidgets('$name: again or a story instead, x$scale', (t) async {
          respond = () async => fail();
          await open(t, textScale: scale);
          await openDialogue(t, isMedium: true);
          await send(t);
          await t.pumpAndSettle();
          expect(find.text('The dialogue didn’t work out'), findsOne);
          expect(find.text(reason), findsOne);
          await tapOn(t, find.text('Try again'));
          await scrollTo(t, find.text('Dialogue, medium'));
          expect(find.text('Dialogue, medium'), findsOne);
          await send(t);
          await t.pumpAndSettle();

          await tapOn(t, find.text('Write a story instead'));
          await scrollTo(t, find.text('Story, medium'));
          expect(find.text('Story, medium'), findsOne);
          expect(find.byType(SendWordsScreen), findsOne);
          expect(sent, hasLength(2), reason: 'nothing is sent by itself');
          expect(texts(), isEmpty);
          // The failure is not under it.
          await back(t);
          expect(find.byType(NewTextScreen), findsOne);
          expect(t.takeException(), isNull);
        });
      }
    }

    testWidgets('that is not saved stays when a story instead of it is '
        'cancelled', (t) async {
      await open(t);
      await openDialogue(t);
      await send(t);
      await t.pumpAndSettle();
      respond = () async => seriesAnswer([talk], names: ('Nor', 'Nor'));
      await tapOn(t, find.text('Rewrite'));
      await send(t);
      await t.pumpAndSettle();
      await tapOn(t, find.text('Write a story instead'));
      await tapOn(t, find.text('Cancel'));
      expect(paragraph('Nor ibi aba.'), findsOne);
    });

    testWidgets('a story has no other way out of a failure', (t) async {
      respond = () async => answer('Aba.', cut: true);
      await open(t);
      await openSend(t);
      await send(t);
      await t.pumpAndSettle();
      expect(find.text('The text didn’t work out'), findsOne);
      expect(find.text('Write a story instead'), findsNothing);
    });

    testWidgets('can be a series', (t) async {
      respond = () async => seriesAnswer([
        talk,
        (title: 'Three', text: 'Nor.\nAba.', translation: 'T.'),
      ], names: names);
      await open(
        t,
        items: [...words, for (var i = 0; i < 30; i++) ItemInput('ubu$i')],
      );
      await openDialogue(t);
      await scrollTo(t, find.text('Dialogue, a series of 2 parts'));
      expect(find.text('Dialogue, a series of 2 parts'), findsOne);
      await send(t);
      await t.pumpAndSettle();
      expect(find.text('3 of 33 words used'), findsOne);
      await tapOn(t, find.text('Save all parts'));
      await scrollTo(t, find.text('Dialogue, part 2 of 2\n0 of 33 words'));
      await tapOn(t, find.text('Three'));
      expect(find.text('Dialogue, part 2 of 2\n0 of 33 words used'), findsOne);
      expect(paragraph('Nor.'), findsOne);
      expect(paragraph('Aba.'), findsOne);
      expect(marks(t), isEmpty);
    });

    group('on the screen:', () {
      /// A dialogue of [lines], where he and she talk in turn.
      LessonText dialogueOf(
        List<String> lines, {
        Speaker first = Speaker.man,
        String translation = 'It rains.',
        String woman = 'Umu',
        String man = 'Oro',
        String title = 'Two',
      }) {
        final speakers = [
          for (final i in Iterable<int>.generate(lines.length))
            Speaker.values[(first.index + i) % 2],
        ];
        return LessonText(
          title: title,
          body: lines.join('\n'),
          translation: List.filled(lines.length, translation).join('\n'),
          translationLanguage: 'yy',
          length: TextLength.short,
          used: 1,
          total: 3,
          dialogue: (woman: woman, man: man, speakers: speakers),
        );
      }

      Future<void> show(
        WidgetTester t,
        List<LessonText> texts, {
        List<ItemInput> items = words,
        String learning = 'xx',
        TextDirection interface = TextDirection.ltr,
        double width = 375,
        double height = 700,
        double textScale = 1,
        Brightness brightness = Brightness.light,
      }) async {
        store = newStore()..setUpLanguages(learning: learning, hints: ['yy']);
        reduceMotion(t, true);
        await pumpApp(
          t,
          store: store,
          voice: FakePhoneVoice(startsAtOnce: true),
          width: width,
          height: height,
          textScale: textScale,
          brightness: brightness,
          home: Directionality(
            textDirection: interface,
            child: LessonTextScreen(
              store.createLesson('Lesson 1', items),
              texts,
            ),
          ),
        );
      }

      /// What is painted around [text].
      Finder bubble(String text) => find
          .ancestor(of: paragraph(text), matching: find.byType(Container))
          .first;
      BoxDecoration look(WidgetTester t, String text) =>
          t.widget<Container>(bubble(text)).decoration! as BoxDecoration;
      int dropOf(WidgetTester t, String text) => t
          .widget<TalkDrop>(
            find.descendant(of: bubble(text), matching: find.byType(TalkDrop)),
          )
          .speaker;

      for (final first in Speaker.values) {
        testWidgets('the ${first.name} talks first, at the start', (t) async {
          await show(t, [
            dialogueOf(['Nor.', 'Nor nor.', 'Nor!'], first: first),
          ]);
          final c = AppTheme.of(t.element(find.byType(LessonTextScreen)));
          final names = first == Speaker.man ? ['Oro', 'Umu'] : ['Umu', 'Oro'];
          for (final (i, text) in ['Nor.', 'Nor nor.', 'Nor!'].indexed) {
            final box = t.getRect(bubble(text));
            final isFirst = i.isEven;
            expect(
              find.descendant(
                of: bubble(text),
                matching: find.text(names[i % 2]),
              ),
              findsOne,
            );
            expect(dropOf(t, text), i % 2);
            expect(look(t, text).color, isFirst ? c.talk1 : c.talk2);
            expect(
              look(t, text).borderRadius,
              isFirst ? Radii.talk1 : Radii.talk2,
            );
            // The page is 343 wide.
            expect(box.width, closeTo(343 * .6, .01));
            expect(isFirst ? box.left : 375 - box.right, Space.s16);
          }
          final next = t.getRect(bubble('Nor nor.'));
          expect(next.top - t.getRect(bubble('Nor.')).bottom, Space.s12);
        });
      }

      testWidgets('a long line leaves 24 points of the page', (t) async {
        await show(t, [
          dialogueOf(['nor ' * 40, 'Nor.']),
        ]);
        final box = t.getRect(bubble('nor ' * 40));
        expect((box.left, box.right), (16, 375 - 16 - 24));
      });

      for (final interface in TextDirection.values) {
        for (final learning in ['xx', 'zz-Aaaa']) {
          testWidgets('interface ${interface.name}, text in $learning', (
            t,
          ) async {
            await show(
              t,
              [
                dialogueOf(['Nor.', 'Nor nor.']),
              ],
              learning: learning,
              interface: interface,
            );
            final isLtr = interface == TextDirection.ltr;
            final first = t.getRect(bubble('Nor.'));
            final second = t.getRect(bubble('Nor nor.'));
            expect((isLtr ? first : second).left, 16);
            expect((isLtr ? second : first).right, 375 - 16);
            // The letters go by the language of the text, whatever the side.
            for (final (text, box) in [('Nor.', first), ('Nor nor.', second)]) {
              final line = t.renderObject<RenderParagraph>(paragraph(text));
              final letters = line
                  .getBoxesForSelection(
                    TextSelection(baseOffset: 0, extentOffset: text.length),
                  )
                  .map((box) => box.toRect().shift(line.localToGlobal(.zero)))
                  .reduce((a, b) => a.expandToInclude(b));
              learning == 'xx'
                  ? expect(letters.left, box.left + Space.s16)
                  : expect(letters.right, box.right - Space.s16);
            }
          });
        }
      }

      for (final (width, scale, isWide) in [
        (320.0, 1.0, false),
        (320.0, 1.2, true),
        (393.0, 1.3, false),
        (393.0, 1.4, true),
      ]) {
        testWidgets('$width, x$scale: the whole width: $isWide', (t) async {
          await show(
            t,
            [
              dialogueOf(['Nor.', 'Nor nor.']),
            ],
            width: width,
            textScale: scale,
          );
          for (final text in ['Nor.', 'Nor nor.']) {
            expect(t.getSize(bubble(text)).width == width - 32, isWide);
          }
        });
      }

      for (final parts in [1, 3]) {
        testWidgets('translations do not move the line that is read, '
            'parts: $parts', (t) async {
          final lines = [
            for (var i = 0; i < 18 ~/ parts; i++) 'Nor$i ${'nor ' * 30}',
          ];
          await show(t, [
            for (var i = 0; i < parts; i++)
              dialogueOf(lines, translation: 'it rains ' * (i + 3) * 4),
          ]);
          final all = find.textContaining(
            RegExp(r'^Nor\d'),
            findRichText: true,
            skipOffstage: false,
          );
          expect(all, findsNWidgets(18));
          final position = Scrollable.of(t.element(all.first)).position;
          double top(int line) => t.getTopLeft(all.at(line)).dy;
          double bottom(int line) => t.getBottomLeft(all.at(line)).dy;
          final bar = MediaQuery.paddingOf(t.element(all.first)).top;

          /// Which line stays when its text ends [seen] points under the top bar.
          Future<void> expectStays(int line, double seen) async {
            position.jumpTo(
              line == 0 && seen > 300
                  ? 0
                  : position.pixels + bottom(line) - bar - seen,
            );
            await t.pumpAndSettle();
            final before = top(line);
            for (final name in ['Translation', 'Hide translation']) {
              await t.tap(find.text(name));
              // In the very first frame.
              await t.pump();
              expect(top(line), closeTo(before, .01), reason: '$line, $name');
              await t.pumpAndSettle();
              expect(top(line), closeTo(before, .01), reason: '$line, $name');
            }
          }

          await expectStays(0, 999);
          await expectStays(0, 1);
          await expectStays(7, 1);
          await expectStays(8, 40);
          await expectStays(15, 20);

          // Only the translation of a line is seen: the next line stays.
          await tapOn(t, find.text('Translation'));
          position.jumpTo(position.pixels + bottom(4) - bar + 2);
          await t.pumpAndSettle();
          final next = top(5);
          await t.tap(find.text('Hide translation'));
          await t.pump();
          expect(top(5), closeTo(next, .01));
          await t.pumpAndSettle();
          expect(position.outOfRange, isFalse);
        });
      }

      testWidgets('a short line gets wider for its translation', (t) async {
        await show(t, [
          dialogueOf(['Nor.', 'Nor nor.'], translation: 'it rains ' * 4),
        ]);
        final before = t.getRect(bubble('Nor.'));
        await tapOn(t, find.text('Translation'));
        final after = t.getRect(bubble('Nor.'));
        expect((after.left, after.top), (before.left, before.top));
        expect(after.width, greaterThan(before.width));
        final translation = t.getRect(find.text('it rains ' * 4).first);
        expect(after.contains(translation.topLeft), isTrue);
        expect(translation.bottom, after.bottom - Space.s12);
        expect(translation.top - t.getRect(paragraph('Nor.')).bottom, Space.s4);
      });

      for (final brightness in Brightness.values) {
        testWidgets('words of two lines, ${brightness.name}', (t) async {
          final semantics = t.ensureSemantics();
          await show(
            t,
            [
              dialogueOf(['Nor aba, ibi.', 'Ibi nor.', 'Nor.']),
            ],
            height: 1000,
            brightness: brightness,
          );
          final c = AppTheme.of(t.element(find.byType(LessonTextScreen)));
          List<Color> colors(String text) => [
            for (final mark
                in (t
                            .widget<CustomPaint>(
                              find
                                  .ancestor(
                                    of: paragraph(text),
                                    matching: find.byWidgetPredicate(
                                      (w) =>
                                          w is CustomPaint &&
                                          w.painter is MarkPainter,
                                    ),
                                  )
                                  .first,
                            )
                            .painter!
                        as MarkPainter)
                    .marks)
              mark.color,
          ];
          expect(colors('Nor aba, ibi.'), [c.talkMark, c.talkMark]);
          await tapOn(t, find.text('Translation'));
          await t.tapAt(spotOf(t, 'ibi'));
          await t.pumpAndSettle();
          expect(find.byType(AppSheet), findsOne);
          expect(chosen(t), ['ibi']);
          expect(colors('Nor aba, ibi.'), [c.talkMark, c.link]);
          // One tap for the word of the other person.
          await t.tapAt(spotOf(t, 'Ibi'));
          await t.pumpAndSettle();
          expect(chosen(t), ['Ibi']);
          expect(colors('Nor aba, ibi.'), [c.talkMark, c.talkMark]);
          expect(colors('Ibi nor.'), [c.link]);
          expect(find.text('It rains.'), findsNWidgets(3));
          // A tap on a name only closes the panel.
          await t.tapAt(t.getCenter(find.text('Oro').first));
          await t.pumpAndSettle();
          expect(find.byType(AppSheet), findsNothing);
          expect(t.takeException(), isNull);
          semantics.dispose();
        });
      }

      testWidgets('a word of a low line stands above its panel', (t) async {
        await show(t, [
          dialogueOf([for (var i = 0; i < 9; i++) 'Nor nor.', 'Nor ibi.']),
        ]);
        await scrollTo(t, paragraph('Nor ibi.'));
        await t.tapAt(spotOf(t, 'ibi'));
        await t.pumpAndSettle();
        expect(
          spotOf(t, 'ibi').dy,
          lessThan(t.getTopLeft(find.byType(AppSheet)).dy),
        );
      });

      testWidgets('a screen reader gets the name, the line, the translation', (
        t,
      ) async {
        final semantics = t.ensureSemantics();
        await show(t, [
          dialogueOf(['Nor aba.', 'Nor.', 'Ibi nor.']),
        ], height: 1200);
        List<SemanticsNode> nodes() =>
            t.semantics.simulatedAccessibilityTraversal().toList();
        List<String> labels() => [
          for (final node in nodes())
            if (node.label.isNotEmpty) node.label,
        ];
        const lines = [
          ['Oro', 'Nor ', 'aba', '.'],
          ['Umu', 'Nor.'],
          ['Oro', 'Ibi', ' nor.'],
        ];
        final plain = labels();
        final start = plain.indexOf('Oro');
        final expected = [for (final line in lines) ...line];
        expect(plain.sublist(start, start + expected.length), expected);

        await tapOn(t, find.text('Translation'));
        final translated = labels();
        final all = [
          for (final line in lines) ...[...line, 'It rains.'],
        ];
        expect(translated.sublist(start, start + all.length), all);
        // The voice of the language that is learned, then of the translation.
        Locale? voice(String label) => nodes()
            .firstWhere((node) => node.label == label)
            .attributedLabel
            .attributes
            .whereType<LocaleStringAttribute>()
            .firstOrNull
            ?.locale;
        for (final (label, language) in [
          ('Umu', 'xx'),
          ('Nor.', 'xx'),
          ('It rains.', 'yy'),
        ]) {
          expect(voice(label)?.languageCode, language, reason: label);
        }
        semantics.dispose();
      });

      for (final brightness in Brightness.values) {
        for (final long in [longPhrase, longWord]) {
          for (final scale in [1.0, 1.5, 3.12]) {
            testWidgets('19 lines, no overflow: ${long.length} characters, '
                'x$scale, ${brightness.name}', (t) async {
              await show(
                t,
                [
                  dialogueOf(
                    [for (var i = 0; i < 19; i++) 'Nor $long$i, $long!'],
                    translation: '$long. $longPhrase',
                    title: long,
                    woman: longWord.toUpperCase(),
                    man: 'Oro $longPhrase',
                  ),
                ],
                items: [
                  ItemInput(long, translations: {'yy': long}),
                ],
                learning: 'word',
                width: 320,
                height: 568,
                textScale: scale,
                brightness: brightness,
              );
              final position = t
                  .state<ScrollableState>(
                    find
                        .descendant(
                          of: findPage,
                          matching: find.byType(Scrollable),
                        )
                        .first,
                  )
                  .position;
              Future<void> look() async {
                for (var i = 0; i < 400 && position.extentAfter > 0; i++) {
                  position.jumpTo(
                    min(
                      position.pixels + position.viewportDimension,
                      position.maxScrollExtent,
                    ),
                  );
                  await t.pump();
                }
                expect(position.extentAfter, 0);
                for (final box in t.widgetList<Container>(
                  find.ancestor(
                    of: find.byType(TalkDrop),
                    matching: find.byType(Container),
                  ),
                )) {
                  final rect = t.getRect(find.byWidget(box));
                  expect(rect.left, greaterThanOrEqualTo(16));
                  expect(rect.right, lessThanOrEqualTo(320 - 16));
                }
                expect(t.takeException(), isNull);
              }

              await look();
              await tapOn(t, find.text('Translation'));
              await look();
              expect(find.text('$long. $longPhrase'), findsNWidgets(19));
              await tapWord(t, long);
              expect(find.byType(AppSheet), findsOne);
              await back(t);
              expect(t.takeException(), isNull);
            });
          }
        }
      }
    });

    for (final (width, isRow) in [(320.0, false), (393.0, true)]) {
      testWidgets('the tiles at $width stand in a row: $isRow', (t) async {
        store = readyStore(hints: ['yy']);
        final id = store.createLesson('Lesson 1', words);
        await pumpApp(t, store: store, width: width, home: NewTextScreen(id));
        final story = t.getTopLeft(find.text('Story'));
        final dialogue = t.getTopLeft(find.text('Dialogue'));
        expect(dialogue.dy == story.dy, isRow);
        expect(dialogue.dx == story.dx, !isRow);
      });
    }

    for (final brightness in Brightness.values) {
      for (final long in [longPhrase, longWord]) {
        testWidgets('no overflow: ${long.length} characters, '
            '${brightness.name}', (t) async {
          final name = longWord.toUpperCase();
          respond = () async => seriesAnswer(
            [
              (
                title: long,
                text: List.filled(6, '$name, $long.').join('\n'),
                translation: '$long.',
              ),
            ],
            names: (name, '$name II'),
          );
          await open(
            t,
            textScale: 3.12,
            brightness: brightness,
            items: [
              ItemInput(long, translations: {'yy': long}),
            ],
          );
          await openDialogue(t);
          await tapOn(t, find.text('Show in full'));
          await send(t);
          await t.pumpAndSettle();
          await tapOn(t, find.text('Translation'));
          // The name in capital letters is not the word.
          await scrollTo(t, find.textContaining('$name, '));
          expect(marks(t), hasLength(6));
          for (final mark in [marks(t).first, marks(t).last]) {
            mark.$2.onTap!();
            await t.pumpAndSettle();
            expect(t.takeException(), isNull);
          }
          await back(t);
          await tapOn(t, find.text('Save to lesson'));
          await back(t);
          await scrollTo(t, find.text('Dialogue, short, 1 of 1 word'));
          expect(find.text('Dialogue, short, 1 of 1 word'), findsOne);
          expect(t.takeException(), isNull);
        });
      }
    }
  });

  for (final brightness in Brightness.values) {
    for (final long in [longPhrase, longWord]) {
      testWidgets(
        'no overflow: ${long.length} characters, ${brightness.name}',
        (t) async {
          final into = newStore()
            ..setUpLanguages(
              learning: 'word',
              hints: ['phrase', 'yy', 'zz-Aaaa'],
            )
            ..setSetting(Setting.model, long);
          await open(
            t,
            into: into,
            textScale: 3,
            brightness: brightness,
            items: [
              for (var i = 0; i < 52; i++)
                ItemInput(
                  i == 0 ? long : '$long$i',
                  translations: {
                    for (final code in into.hintLanguages) code: long,
                  },
                ),
            ],
            voices: [
              {...FakePhoneVoice.xaxa, 'language': 'word'},
            ],
          );
          respond = () async => answer(
            '$long, aba $long. ' * 3,
            title: long,
            translation: '$long. ' * 10,
          );
          await tapOn(t, find.text('New text'));
          await tapOn(t, find.text('Medium'));
          await tapOn(t, find.text('Next'));
          await tapOn(t, find.text('Show all 52'));
          await tapOn(t, find.text('Show in full'));
          await send(t);
          await t.pumpAndSettle();
          await tapOn(t, find.text('Translation'));
          await scrollTo(t, find.textContaining(', aba $long'));
          expect(marks(t), hasLength(6));
          await tapWord(t, long);
          // The same words further on: the panel gets new contents.
          marks(t).lastWhere((mark) => mark.$1 == long).$2.onTap!();
          await t.pumpAndSettle();
          expect(find.byType(AppSheet), findsOneWidget);
          await back(t);
          await tapOn(t, find.text('Save to lesson'));
          await back(t);
          expect(find.byType(LessonTextScreen), findsNothing);
          await scrollTo(t, find.textContaining('1 of 52'));
          expect(find.textContaining('1 of 52'), findsOneWidget);
          expect(t.takeException(), isNull);
        },
      );
    }
  }
}
