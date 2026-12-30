import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openpagelex/data/languages.dart';
import 'package:openpagelex/data/models.dart';
import 'package:openpagelex/data/store.dart';
import 'package:openpagelex/ink/ink_body.dart';
import 'package:openpagelex/ink/ink_stage.dart';
import 'package:openpagelex/l10n/app_localizations.dart';
import 'package:openpagelex/screens/review.dart';
import 'package:openpagelex/study/answer_check.dart';
import 'package:openpagelex/widgets/app_button.dart';
import 'package:openpagelex/widgets/note.dart';
import 'package:openpagelex/widgets/typed_answer.dart';
import 'package:sqlite3/sqlite3.dart';

import '../helpers.dart';

// All words are made up.
void main() {
  const words = [
    ItemInput('lumeta', translations: {'yy': 'one'}, note: 'rare'),
    ItemInput('sirope', translations: {'yy': 'one'}),
    ItemInput('ibi', translations: {'yy': 'three'}),
  ];
  late DateTime now;
  late Database db;
  late Store store;

  /// The first of [items] is learned and is the only one left for today.
  void learn(
    List<ItemInput> items, {
    String learning = 'xx',
    List<String> hints = const ['yy'],
  }) {
    now = DateTime(2030, 1, 1, 12);
    db = sqlite3.openInMemory();
    store = Store(db, now: () => now)
      ..setUpLanguages(learning: learning, hints: hints);
    addTearDown(store.dispose);
    final first = store.items(store.createLesson('Lesson 1', items)).first.id;
    // Only with a wrong option a word can be learned.
    final other = store.createLesson('Lesson 2', [
      ItemInput('other', translations: {for (final code in hints) code: '-'}),
    ]);
    bool isAsked(StudyCard card) =>
        card.item.id == first && card.direction == Direction.recall;
    void answer(bool Function(StudyCard) which) {
      for (final card in store.today(canSpeak: true).cards.where(which)) {
        store.answer(card, correct: true, canSpeak: true);
      }
    }

    for (final days in [1, 3, 7]) {
      answer(isAsked);
      now = DateTime(2030, now.month, now.day + days, 12);
    }
    store.deleteLesson(other);
    answer((card) => !isAsked(card));
    expect(store.today(canSpeak: true).cards.single.isTyped, isTrue);
  }

  setUp(() => learn(words));

  final session = find.byType(ReviewScreen);
  final field = find.byType(CupertinoTextField);
  Finder inSession(Finder finder) =>
      find.descendant(of: session, matching: finder);
  Finder text(String text) => inSession(find.text(text));
  final check = find.widgetWithText(AppButton, 'Check');

  late FakePhoneVoice phone;

  Future<void> open(
    WidgetTester t, {
    double textScale = 1,
    double width = 393,
    double height = 852,
    double keyboard = 0,
    Brightness brightness = Brightness.light,
  }) async {
    phone = FakePhoneVoice();
    await pumpApp(
      t,
      store: store,
      voice: phone,
      now: () => now,
      textScale: textScale,
      width: width,
      height: height,
      brightness: brightness,
    );
    await tapOn(t, find.widgetWithText(AppButton, 'Review'));
    if (keyboard == 0) return;
    t.view
      ..viewInsets = FakeViewPadding(bottom: keyboard)
      ..padding = const FakeViewPadding(top: 40);
    await t.pumpAndSettle();
  }

  Future<void> answer(WidgetTester t, String typed) async {
    await t.enterText(field, typed);
    await t.pump();
    await t.tap(check);
    await t.pumpAndSettle();
    await hearAnswer(t, phone);
  }

  /// What the user typed and whether it was right, mistakes first.
  List<(String, int)> saved() => [
    for (final row in db.select(
      'SELECT typed, correct FROM answer WHERE typed IS NOT NULL ORDER BY correct',
    ))
      (row['typed'] as String, row['correct'] as int),
  ];

  InkPose pose(WidgetTester t, Ink who) => t
      .widgetList<Blot>(inSession(find.byType(Blot)))
      .singleWhere((blot) => blot.who == who)
      .pose;

  /// The highlighted characters in [where], a space as ⎵.
  String highlighted(WidgetTester t, Finder where) => [
    for (final HighlightedText(:text, :spot) in t.widgetList<HighlightedText>(
      find.descendant(
        of: where,
        matching: find.byType(HighlightedText),
        matchRoot: true,
      ),
    ))
      if (spot != null)
        text.characters
            .getRange(spot.start, spot.start + spot.length)
            .string
            .replaceAll(' ', '⎵'),
  ].join();

  final typedText = find.byType(TypedText);
  final rightWord = find.byType(HighlightedText).last;

  group('the cue names the language in the language of the app', () {
    final languages = Languages.parse(
      File('assets/languages.json').readAsStringSync(),
    );

    Future<void> openIn(
      WidgetTester t,
      String locale, {
      required String learning,
      double textScale = 1,
    }) {
      learn(words, learning: learning);
      store.setSetting(Setting.interfaceLanguage, locale);
      reduceMotion(t, true);
      return pumpApp(
        t,
        home: const ReviewScreen(),
        store: store,
        languages: languages,
        now: () => now,
        textScale: textScale,
      );
    }

    for (final (locale, learning, cue) in [
      ('ru', 'es', 'Введите слово: испанский'),
      ('en', 'es', 'Type it in Spanish'),
      ('ru', 'ar', 'Введите слово: арабский'),
      ('en', 'ar', 'Type it in Arabic'),
    ]) {
      testWidgets('$learning, $locale', (t) async {
        await openIn(t, locale, learning: learning);
        expect(text(cue), findsOneWidget);
      });
    }

    testWidgets('and does not split the longest name', (t) async {
      final longest = languages.all.reduce(
        (a, b) => b.nameIn('ru').length > a.nameIn('ru').length ? b : a,
      );
      await openIn(t, 'ru', learning: longest.code, textScale: 3.12);
      final p = t.renderObject<RenderParagraph>(
        inSession(
          find.byWidgetPredicate(
            (w) =>
                w is RichText &&
                w.text.toPlainText() ==
                    'Введите слово: ${longest.nameIn('ru')}',
          ),
        ),
      );
      expect(
        p.getMinIntrinsicWidth(double.infinity),
        lessThanOrEqualTo(p.constraints.maxWidth),
      );
    });
  });

  testWidgets('a right answer', (t) async {
    await open(t);
    expect(inSession(find.textContaining('Type it in')), findsOneWidget);
    expect(text('lumeta'), findsNothing);
    await answer(t, ' Lumeta. ');
    expect(text('Correct!'), findsOneWidget);
    expect(text('Lumeta.'), findsOneWidget);
    expect(text('lumeta'), findsOneWidget);
    expect(text('Note: rare'), findsOneWidget);
    expect(highlighted(t, session), isEmpty);
    expect(pose(t, Ink.blot), InkPose.good);
    expect(field, findsNothing);
    expect(saved(), [('Lumeta.', 1)]);
    await tapOn(t, text('Next'));
    expect(session, findsNothing);
    expect(store.today(canSpeak: true).cards, isEmpty);
  });

  testWidgets('a mistake comes back with options', (t) async {
    await open(t);
    await answer(t, 'wrong');
    expect(phone.sounds, ['drops/mistake']);
    expect(phone.words, ['lumeta']);
    expect(text('Incorrect'), findsOneWidget);
    expect(text('Correct spelling:'), findsOneWidget);
    expect(text('wrong'), findsOneWidget);
    expect(
      text('It will come back in this session with answer options.'),
      findsOneWidget,
    );
    expect(pose(t, Ink.blot), InkPose.bad);
    expect(saved(), [('wrong', 0)]);

    await tapOn(t, text('Next'));
    expect(field, findsNothing);
    await tapOn(t, text('lumeta'));
    await hearAnswer(t, phone);
    expect(text('Correct!'), findsOneWidget);
  });

  testWidgets('without options it is typed again', (t) async {
    learn(words.take(1).toList());
    await open(t);
    await answer(t, 'wrong');
    expect(text('This word will come back in this session.'), findsOneWidget);
    await tapOn(t, text('Next'));
    expect(t.widget<CupertinoTextField>(field).controller!.text, isEmpty);
    expect(t.testTextInput.isVisible, isTrue);
    await answer(t, 'lumeta');
    expect(text('Correct!'), findsOneWidget);
    expect(saved(), [('wrong', 0), ('lumeta', 1)]);
  });

  testWidgets('"I don’t know" saves no text', (t) async {
    await open(t);
    await t.enterText(field, 'lum');
    await t.pump();
    await tapOn(t, text('I don’t know'));
    await hearAnswer(t, phone);
    expect(text('Here it is'), findsOneWidget);
    expect(typedText, findsNothing);
    expect(saved(), isEmpty);
    expect(store.today(canSpeak: true).cards.single.progress.lapsed, isTrue);
  });

  testWidgets('another right word gives one more try', (t) async {
    final semantics = t.ensureSemantics();
    await open(t);
    await answer(t, 'Sirope');
    expect(phone.sounds, isEmpty);
    expect(phone.words, isEmpty);
    final note = find.byType(Note);
    expect(note, findsOneWidget);
    expect(t.widget<Note>(note).text, contains('“Sirope” is also correct'));
    expect(t.getSemantics(note), isSemantics(isLiveRegion: true));
    expect(t.widget<CupertinoTextField>(field).controller!.text, isEmpty);
    expect(t.testTextInput.isVisible, isTrue);
    expect(saved(), isEmpty);

    await answer(t, 'lumeta');
    expect(note, findsNothing);
    expect(text('Correct!'), findsOneWidget);
    expect(saved(), [('lumeta', 1)]);
    semantics.dispose();
  });

  testWidgets('a typo counts as a right answer', (t) async {
    await open(t);
    // The spaces do not move the place of the typo.
    await answer(t, '  lummeta ');
    expect(text('Correct, with a typo'), findsOneWidget);
    expect(text('Extra letter “m”'), findsOneWidget);
    expect(
      t.widget<HighlightedText>(find.byType(HighlightedText).first).text,
      'lummeta',
    );
    expect(highlighted(t, typedText), 'm');
    expect(highlighted(t, rightWord), isEmpty);
    expect(pose(t, Ink.blot), InkPose.calm);
    expect(pose(t, Ink.pink), InkPose.calm);
    expect(saved(), [('lummeta', 1)]);
    expect(store.today(canSpeak: true).cards, isEmpty);
  });

  for (final (right, typed, en, ru, place, inTyped) in [
    (
      'lumeta',
      'lumta',
      'Missing letter “e”',
      'Не хватает буквы «e»',
      'e',
      false,
    ),
    (
      'lumeta',
      'lumita',
      'It should be “e”, not “i”',
      'Нужно «e», а не «i»',
      'e',
      false,
    ),
    (
      'lumeta',
      'lumtea',
      'It should be “et”, not “te”',
      'Нужно «et», а не «te»',
      'et',
      false,
    ),
    ('ora lum', 'oralum', 'Missing space', 'Не хватает пробела', '⎵', false),
    ('ora-lum', 'oralum', 'Missing hyphen', 'Не хватает дефиса', '-', false),
    ('lumeta', 'lum eta', 'Extra space', 'Лишний пробел', '⎵', true),
    ('lumeta', 'lum-eta', 'Extra hyphen', 'Лишний дефис', '-', true),
    (
      'ora-lum',
      'ora lum',
      'It should be a hyphen, not a space',
      'Нужен дефис, а не пробел',
      '-',
      false,
    ),
    (
      'ora lum',
      'ora–lum',
      'It should be a space, not a hyphen',
      'Нужен пробел, а не дефис',
      '⎵',
      false,
    ),
    (
      'oras lum',
      'orasxlum',
      'It should be a space, not “x”',
      'Нужен пробел, а не «x»',
      '⎵',
      false,
    ),
    (
      'lumeta',
      'lum ta',
      'It should be “e”, not a space',
      'Нужно «e», а не пробел',
      'e',
      false,
    ),
    (
      'oras lum',
      'ora slum',
      'You swapped “s” and the space',
      'Переставлены «s» и пробел',
      's⎵',
      false,
    ),
    (
      'ora -lum',
      'ora- lum',
      'You swapped the space and the hyphen',
      'Переставлены пробел и дефис',
      '⎵-',
      false,
    ),
    // An apostrophe is not a letter.
    ("lu'meta", 'lumeta', "Missing “'”", "Не хватает «'»", "'", false),
    ('lumeta', "lu'meta", "Extra character “'”", "Лишний знак «'»", "'", true),
    (
      "lu'meta",
      "l'umeta",
      "You swapped “u” and “'”",
      "Переставлены «u» и «'»",
      "u'",
      false,
    ),
  ]) {
    testWidgets('typo: $typed for $right', (t) async {
      final semantics = t.ensureSemantics();
      learn([
        ItemInput(right, translations: const {'yy': 'one'}),
      ]);
      await open(t);
      await answer(t, typed);
      expect(text(en), findsOneWidget);
      expect(highlighted(t, typedText), inTyped ? place : '');
      expect(highlighted(t, rightWord), inTyped ? '' : place);
      // A screen reader hears the words as they are, not the sign of a space.
      expect(t.getSemantics(typedText).label, 'You typed\n$typed');
      expect(find.bySemanticsLabel(RegExp('⎵')), findsNothing);
      expect(find.bySemanticsLabel(RegExp(RegExp.escape(right))), findsWidgets);
      final result = checkAnswer(
        right: right,
        typed: typed,
        vocabulary: const [],
      );
      expect(
        typoReason(
          lookupAppLocalizations(const Locale('ru')),
          result as AnswerWithTypo,
          right: right,
          typed: typed,
        ),
        ru,
      );
      semantics.dispose();
    });
  }

  testWidgets('the plate of a typo has an edge under the line', (t) async {
    learn(const [
      ItemInput('oras lum', translations: {'yy': 'one'}),
    ]);
    await open(t);
    await answer(t, 'ora slum');
    final word = find.descendant(
      of: rightWord,
      matching: find.byType(RichText),
    );
    expect(
      t.widget<RichText>(word).text.toPlainText(includeSemanticsLabels: false),
      'oras⎵lum',
    );
    final size = t.getSize(word);
    late RRect plate;
    late Rect line;
    expect(
      find.ancestor(of: word, matching: find.byType(CustomPaint)).first,
      paints
        ..paragraph()
        ..something((method, arguments) {
          if (method != #drawRRect) return false;
          plate = arguments.first as RRect;
          return true;
        })
        ..clipRRect()
        ..paragraph()
        ..something((method, arguments) {
          if (method != #drawRect) return false;
          line = arguments.first as Rect;
          return true;
        }),
    );
    // The letter and the space are on the plate, only the letter is underlined.
    expect(line.left, greaterThan(plate.left));
    expect(line.right, lessThan(plate.center.dx));
    expect(line.top, greaterThanOrEqualTo(size.height));
    expect(plate.bottom - line.bottom, greaterThanOrEqualTo(3));
  });

  testWidgets('the field is ready at once and helps with nothing', (t) async {
    await open(t);
    expect(t.testTextInput.isVisible, isTrue);
    final input = t.widget<EditableText>(find.byType(EditableText));
    expect(input.focusNode.hasFocus, isTrue);
    expect(input.autocorrect, isFalse);
    expect(input.enableSuggestions, isFalse);
    expect(input.enableIMEPersonalizedLearning, isFalse);
    expect(input.textCapitalization, TextCapitalization.none);
    expect(input.spellCheckConfiguration?.spellCheckEnabled ?? false, isFalse);
  });

  testWidgets('an empty answer cannot be checked', (t) async {
    await open(t);
    for (final empty in ['', '   ', ' . ']) {
      await t.enterText(field, empty);
      await t.pump();
      expect(t.widget<AppButton>(check).onTap, isNull);
      await t.testTextInput.receiveAction(TextInputAction.done);
      await t.pumpAndSettle();
      expect(field, findsOneWidget);
      expect(t.testTextInput.isVisible, isTrue);
    }
    expect(saved(), isEmpty);
    // The return key checks too.
    await t.enterText(field, 'lumeta');
    await t.testTextInput.receiveAction(TextInputAction.done);
    await t.pumpAndSettle();
    await hearAnswer(t, phone);
    expect(text('Correct!'), findsOneWidget);
  });

  group('above the keyboard with', () {
    const hints = ['yy', 'zz-Aaaa', 'phrase', 'word'];
    for (final (name, term) in [
      ('80 characters', longPhrase),
      ('40 letters', longWord),
    ]) {
      for (final (scale, brightness) in [
        (1.0, Brightness.light),
        (1.5, Brightness.dark),
        (3.1, Brightness.light),
      ]) {
        testWidgets('$name, x$scale', (t) async {
          final translations = {for (final code in hints) code: term};
          final another = 'x${term.substring(1)}';
          learn([
            ItemInput(term, translations: translations, note: term),
            ItemInput(another, translations: translations),
          ], hints: hints);
          await open(
            t,
            width: 320,
            height: 568,
            textScale: scale,
            brightness: brightness,
            keyboard: 260,
          );

          /// The line of the text and both buttons, between the bar and the keyboard.
          void expectVisible() {
            final buttons = t.getRect(find.byType(TypingButtons));
            expect(buttons.bottom, lessThanOrEqualTo(568 - 260));
            for (final label in ['I don’t know', 'Check']) {
              expect(text(label).hitTestable(), findsOneWidget);
            }
            final line = t.getRect(find.byType(EditableText));
            expect(line.top, greaterThanOrEqualTo(84));
            expect(line.bottom, lessThanOrEqualTo(buttons.top));
          }

          expectVisible();
          // The first letter takes the place of a hint of several lines.
          await t.enterText(field, 'l');
          await t.pumpAndSettle();
          expectVisible();
          await answer(t, another);
          expect(find.byType(Note), findsOneWidget);
          expectVisible();
          await answer(t, term.replaceRange(1, 2, ''));
          t.view.viewInsets = FakeViewPadding.zero;
          await t.pumpAndSettle();
          expect(
            t.getTopLeft(text('Correct, with a typo')).dy,
            inInclusiveRange(84, 568),
          );
          await scrollTo(t, find.text('nothing'));
          await tapOn(t, text('Next'));
        });
      }
    }
  });
}
