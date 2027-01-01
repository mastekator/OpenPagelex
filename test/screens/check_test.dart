import 'package:flutter/cupertino.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openpagelex/data/models.dart';
import 'package:openpagelex/data/store.dart';
import 'package:openpagelex/screens/check.dart';
import 'package:openpagelex/screens/lesson.dart';
import 'package:openpagelex/theme/theme.dart';
import 'package:openpagelex/widgets/app_button.dart';
import 'package:openpagelex/widgets/app_field.dart';
import 'package:openpagelex/widgets/app_icon.dart';
import 'package:openpagelex/widgets/dialogs.dart';
import 'package:openpagelex/widgets/nav_bar.dart';
import 'package:openpagelex/widgets/row_group.dart';
import 'package:openpagelex/widgets/speak_button.dart';
import 'package:openpagelex/widgets/word_row.dart';

import '../helpers.dart';

FoundWord found(
  String term, {
  Map<String, String> translations = const {'yy': 'one'},
  Map<String, List<String>> others = const {},
  String note = '',
  String? doubt,
  bool? isOn,
}) => FoundWord(
  term,
  translations: translations,
  note: note,
  otherTranslations: others,
  doubt: doubt,
  isOn: isOn,
);

void main() {
  late Store store;
  late int draft;

  /// A draft with [words] in the list of lessons, which is open.
  Future<void> openList(
    WidgetTester t,
    List<FoundWord> words, {
    String title = 'Rain',
    bool isComplete = true,
    int? lessonId,
    double textScale = 1,
    Brightness brightness = Brightness.light,
  }) async {
    draft = store.createDraft(lessonId: lessonId);
    store.saveDraftWords(
      draft,
      WordsAnswer(title: title, words: words, isComplete: isComplete),
    );
    await pumpApp(
      t,
      store: store,
      textScale: textScale,
      brightness: brightness,
    );
    await tapOn(t, find.text('Lessons').last);
  }

  Future<void> openDraft(WidgetTester t) async {
    await tapOn(t, find.textContaining('not checked yet'));
    expect(find.byType(CheckScreen), findsOneWidget);
  }

  Future<void> open(
    WidgetTester t,
    List<FoundWord> words, {
    String title = 'Rain',
    bool isComplete = true,
    int? lessonId,
  }) async {
    await openList(
      t,
      words,
      title: title,
      isComplete: isComplete,
      lessonId: lessonId,
    );
    await openDraft(t);
  }

  Finder field(String label) => find.descendant(
    of: find.byWidgetPredicate((w) => w is AppField && w.label.contains(label)),
    matching: find.byType(CupertinoTextField),
  );

  Future<void> type(WidgetTester t, String label, String text) async {
    await scrollTo(t, field(label));
    await t.enterText(field(label), text);
    await t.pumpAndSettle();
  }

  /// Taps a button of the open panel or question, which may be longer than the phone.
  Future<void> tapInPanel(WidgetTester t, String button) async {
    await t.ensureVisible(find.text(button));
    await t.pumpAndSettle();
    await t.tap(find.text(button));
    await t.pumpAndSettle();
  }

  Future<void> back(WidgetTester t) async {
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
  }

  bool enabled(WidgetTester t, String button) =>
      t.widget<AppButton>(find.widgetWithText(AppButton, button)).onTap != null;

  List<FoundWord> saved() => store.draftWords(draft)!.words;
  List<String> savedTerms() => [for (final word in saved()) word.term];
  int cards() => store.today(canSpeak: true).cards.length;

  setUp(() => store = readyStore());

  testWidgets('every field can be changed, words are added and removed', (
    t,
  ) async {
    await open(t, [found('aba'), found('ebe'), found('ibi')]);
    expect(find.textContaining('to check'), findsNothing);
    await type(t, 'Lesson name', 'Lesson 4');
    await tapOn(t, find.text('aba'));
    await type(t, 'Xaxa', 'abaca');
    await type(t, 'Yoyo', 'two');
    await type(t, 'Note', 'hm');
    await tapInPanel(t, 'Done');

    await tapOn(t, find.text('ebe'));
    await tapInPanel(t, 'Remove from the list');
    expect(
      find.text('Remove “\u2066ebe\u2069” from the list?'),
      findsOneWidget,
    );
    await tapOn(t, find.text('Remove'));

    await t.drag(find.text('ibi'), const Offset(-300, 0));
    await t.pumpAndSettle();
    expect(
      find.text('Remove “\u2066ibi\u2069” from the list?'),
      findsOneWidget,
    );
    await tapOn(t, find.text('Cancel'));
    expect(savedTerms(), ['abaca', 'ibi']);
    await t.drag(find.text('ibi'), const Offset(-300, 0));
    await t.pumpAndSettle();
    await tapOn(t, find.text('Remove'));

    await tapOn(t, find.text('Add a word'));
    await type(t, 'Xaxa', 'obo');
    await tapInPanel(t, 'Done');

    // Nothing is in the review yet, everything is in the draft.
    expect(store.lessons(), isEmpty);
    expect(savedTerms(), ['abaca', 'obo']);
    expect(store.drafts().single.title, 'Lesson 4');

    await tapOn(t, find.text('Save 2 words'));
    expect(find.byType(LessonScreen), findsOneWidget);
    final lesson = store.lessons().single;
    expect(lesson.title, 'Lesson 4');
    final item = store.items(lesson.id).first;
    expect(
      (item.term, item.translations['yy'], item.note),
      ('abaca', 'two', 'hm'),
    );
    expect(store.drafts(), isEmpty);
  });

  testWidgets('a name and a word are required', (t) async {
    await open(t, [found('aba')], title: '');
    expect(enabled(t, 'Save 1 word'), isFalse);
    await type(t, 'Lesson name', '  ');
    expect(enabled(t, 'Save 1 word'), isFalse);
    await type(t, 'Lesson name', 'Rain');
    expect(enabled(t, 'Save 1 word'), isTrue);
    await tapOn(t, find.text('aba'));
    await tapInPanel(t, 'Remove from the list');
    await tapOn(t, find.text('Remove'));
    expect(enabled(t, 'Save'), isFalse);
  });

  testWidgets('a double tap saves one lesson', (t) async {
    await open(t, [found('aba')]);
    reduceMotion(t, false);
    await t.pump();
    await t.tap(find.text('Save 1 word'));
    await t.pump(const Duration(milliseconds: 20));
    await t.tap(find.text('Save 1 word'), warnIfMissed: false);
    reduceMotion(t, true);
    await t.pumpAndSettle();
    expect(store.lessons().single.itemCount, 1);
  });

  testWidgets('two taps on a word in one frame open one panel', (t) async {
    await open(t, [found('aba')]);
    // By a screen reader: the navigator itself drops only touches until the next frame.
    final row = find.semantics.byLabel(RegExp('^aba'));
    t.semantics.tap(row);
    t.semantics.tap(row);
    await t.pumpAndSettle();
    expect(find.byType(AppSheet), findsOneWidget);
  });

  testWidgets('the return key goes past the speaker of a found word', (
    t,
  ) async {
    await open(t, [found('aba')]);
    await tapOn(t, find.text('aba'));
    expect(find.byType(SpeakButton).hitTestable(), findsOneWidget);
    final fields = find.descendant(
      of: find.byType(AppSheet),
      matching: find.byType(EditableText),
    );
    await t.showKeyboard(fields.first);
    await t.testTextInput.receiveAction(TextInputAction.next);
    await t.pumpAndSettle();
    final translation = t.widget<EditableText>(fields.at(1));
    expect(translation.focusNode.hasPrimaryFocus, isTrue);
    expect(t.testTextInput.isVisible, isTrue);
  });

  group('doubtful words', () {
    testWidgets('name the language of another translation in Russian', (
      t,
    ) async {
      store.setSetting(Setting.interfaceLanguage, 'ru');
      final id = store.createDraft();
      store.saveDraftWords(
        id,
        WordsAnswer(
          title: 'Rain',
          words: [
            found(
              'obo',
              others: {
                'yy': ['two'],
              },
            ),
          ],
          isComplete: true,
        ),
      );
      await pumpApp(t, store: store, home: CheckScreen(id));
      expect(
        find.textContaining('Другой перевод, йойский: \u2066two\u2069'),
        findsOneWidget,
      );
    });

    testWidgets('are marked with the reason and led through', (t) async {
      store.createLesson('Lesson 1', [const ItemInput('ibi')]);
      await open(t, [
        found('aba', doubt: 'blurred'),
        found('ebe'),
        found(
          'obo',
          others: {
            'yy': ['two', 'three'],
          },
        ),
        found('Ibi!'),
      ]);
      expect(find.text('AI is not sure'), findsOneWidget);
      expect(find.textContaining('Another translation'), findsOneWidget);
      expect(find.textContaining('two'), findsOneWidget);
      expect(find.text('Already in “\u2068Lesson 1\u2069”'), findsOneWidget);
      expect(find.text('4 words'), findsOneWidget);

      await tapOn(t, find.text('3 to check'));
      expect(find.text('1 of 3 to check'), findsOneWidget);
      expect(find.textContaining('blurred'), findsOneWidget);
      await type(t, 'Xaxa', 'abab');
      await tapInPanel(t, 'Next');
      expect(find.text('2 of 3 to check'), findsOneWidget);
      expect(find.textContaining('three'), findsWidgets);
      await tapInPanel(t, 'Next');
      expect(find.text('3 of 3 to check'), findsOneWidget);
      expect(find.textContaining('will not be added again'), findsOneWidget);
      await tapInPanel(t, 'Done');

      expect(find.textContaining('to check'), findsNothing);
      expect(find.text('AI is not sure'), findsNothing);
      expect(find.textContaining('Another translation'), findsNothing);
      // This one stays: it is why the word is not added.
      expect(find.textContaining('Already in'), findsOneWidget);
      expect(savedTerms(), ['abab', 'ebe', 'obo', 'Ibi!']);
      expect(
        [for (final word in saved()) word.isOn],
        [null, null, null, false],
      );
      await tapOn(t, find.text('Save 3 words'));
      expect(store.lessons().last.itemCount, 3);
    });

    testWidgets('closing ends the way even with saved edits', (t) async {
      await open(t, [found('aba', doubt: 'x'), found('ebe', doubt: 'y')]);
      await tapOn(t, find.text('2 to check'));
      await tapOn(t, find.text('Close').last);
      expect(find.textContaining('of 2 to check'), findsNothing);
      expect(find.text('2 to check'), findsOneWidget);

      await tapOn(t, find.text('2 to check'));
      await type(t, 'Xaxa', 'abab');
      await back(t);
      await tapOn(t, find.text('Save'));
      expect(find.textContaining('of 2 to check'), findsNothing);
      expect(find.text('1 to check'), findsOneWidget);
      expect(savedTerms(), ['abab', 'ebe']);
    });

    testWidgets('removing one leads to the next', (t) async {
      await open(t, [found('aba', doubt: 'x'), found('ebe', doubt: 'y')]);
      await tapOn(t, find.text('2 to check'));
      await tapInPanel(t, 'Remove from the list');
      await tapOn(t, find.text('Remove'));
      expect(find.text('2 of 2 to check'), findsOneWidget);
      expect(find.textContaining('y'), findsWidgets);
      await tapInPanel(t, 'Done');
      expect(savedTerms(), ['ebe']);
    });

    /// Two of them, the panel of the first one is on its way out.
    Future<void> leaveFirst(WidgetTester t) async {
      await open(t, [found('aba', doubt: 'x'), found('ebe', doubt: 'y')]);
      await tapOn(t, find.text('2 to check'));
      await t.ensureVisible(find.text('Next'));
      await t.pumpAndSettle();
      reduceMotion(t, false);
      await t.pump();
      await t.tap(find.text('Next'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 100));
      expect(find.text('1 of 2 to check'), findsOneWidget);
    }

    testWidgets('saving while a panel leaves ends the way', (t) async {
      await leaveFirst(t);
      await t.tap(find.text('Save 2 words'));
      reduceMotion(t, true);
      await t.pumpAndSettle();
      expect(find.byType(CheckScreen), findsNothing);
      expect(find.byType(LessonScreen), findsOneWidget);
      expect(find.byType(AppSheet), findsNothing);
      expect(store.lessons().single.itemCount, 2);
    });

    testWidgets('a word opened while a panel leaves ends the way', (t) async {
      await leaveFirst(t);
      // Its row, the panel does not cover it any more.
      await t.tap(find.text('aba').hitTestable());
      reduceMotion(t, true);
      await t.pumpAndSettle();
      expect(find.byType(AppSheet), findsOneWidget);
      expect(find.text('2 of 2 to check'), findsNothing);
      await back(t);
      expect(find.byType(AppSheet), findsNothing);
      expect(find.byType(CheckScreen), findsOneWidget);
    });

    testWidgets('a word changed into a known one waits for the next time', (
      t,
    ) async {
      store.createLesson('Lesson 1', [const ItemInput('ibi')]);
      await open(t, [found('aba', doubt: 'x')]);
      await tapOn(t, find.text('1 to check'));
      await type(t, 'Xaxa', 'ibi');
      await tapInPanel(t, 'Done');
      expect(find.textContaining('of 1 to check'), findsNothing);
      expect(find.text('1 to check'), findsOneWidget);
      expect(enabled(t, 'Save'), isFalse);
    });

    testWidgets('translations into a deleted language do not count', (t) async {
      store = readyStore(hints: ['yy', 'zz-Aaaa']);
      draft = store.createDraft();
      final word = found(
        'aba',
        others: {
          'zz-Aaaa': ['two'],
        },
      );
      await open(t, [word]);
      expect(find.textContaining('translation, Zuzish'), findsOneWidget);
      await tapOn(t, find.text('Close'));
      await tapInPanel(t, 'Keep as a draft');
      store.removeHintLanguage('zz-Aaaa');
      await t.pumpAndSettle();
      await openDraft(t);
      expect(find.textContaining('to check'), findsNothing);
    });
  });

  group('a word of another lesson', () {
    testWidgets('is added only after the switch', (t) async {
      store.createLesson('Lesson 1', [const ItemInput('aba')]);
      await open(t, [found('aba'), found('ebe')]);
      final semantics = t.ensureSemantics();
      expect(find.text('Save 1 word'), findsOneWidget);
      final toggle = find.bySemanticsLabel('Add anyway');
      expect(
        t.getSemantics(toggle),
        matchesSemantics(
          label: 'Add anyway',
          hasToggledState: true,
          hasEnabledState: true,
          isEnabled: true,
          hasTapAction: true,
        ),
      );
      await tapOn(t, toggle);
      expect(find.text('Save 2 words'), findsOneWidget);
      expect(find.textContaining('to check'), findsNothing);
      expect(saved().first.isOn, isTrue);
      await tapOn(t, find.text('Save 2 words'));
      expect(store.lessons().last.itemCount, 2);
      semantics.dispose();
    });

    testWidgets('another term drops the decision, another case does not', (
      t,
    ) async {
      store.createLesson('Lesson 1', [
        const ItemInput('aba'),
        const ItemInput('ebe'),
      ]);
      await open(t, [found('aba', isOn: true)]);
      Future<void> rename(String from, String to) async {
        await tapOn(t, find.text(from));
        await type(t, 'Xaxa', to);
        await tapInPanel(t, 'Done');
      }

      await rename('aba', 'Aba');
      expect(find.text('Save 1 word'), findsOneWidget);
      await rename('Aba', 'ebe');
      expect(find.text('1 to check'), findsOneWidget);
      expect(enabled(t, 'Save'), isFalse);
      await rename('ebe', 'obo');
      expect(find.textContaining('Already in'), findsNothing);
      expect(find.text('Save 1 word'), findsOneWidget);
    });
  });

  testWidgets('words are added to the lesson of the draft', (t) async {
    final lesson = store.createLesson('Lesson 1', [const ItemInput('aba')]);
    await open(t, [found('aba'), found('ebe')], lessonId: lesson);
    // The name of the lesson is not changed here.
    expect(field('Lesson name'), findsNothing);
    expect(find.text('Lesson 1'), findsOneWidget);
    // The same lesson counts too.
    expect(find.textContaining('Already in'), findsOneWidget);
    await tapOn(t, find.text('Save 1 word'));
    expect(find.byType(LessonScreen), findsOneWidget);
    expect(store.lessons().single.title, 'Lesson 1');
    expect(store.lessons().single.itemCount, 2);
    expect(store.drafts(), isEmpty);
  });

  testWidgets('every way out asks, the edits stay in the draft', (t) async {
    await open(t, [found('aba'), found('ebe')]);
    final before = cards();
    var notifications = 0;
    store.addListener(() => notifications++);
    await type(t, 'Lesson name', 'Lesson 4');
    // "Today" must not be counted again on every letter.
    expect(notifications, 0);
    await back(t);
    expect(find.text('Keep the list for later?'), findsOneWidget);
    expect(find.textContaining('2 words and your edits'), findsOneWidget);
    await tapInPanel(t, 'Keep checking');
    await tapOn(t, find.text('Close'));
    await tapInPanel(t, 'Keep as a draft');
    expect(find.byType(CheckScreen), findsNothing);
    expect(find.text('Lesson 4'), findsOneWidget);
    expect(cards(), before);

    await openDraft(t);
    expect(find.text('Lesson 4'), findsOneWidget);
    await swipeBack(t);
    expect(find.text('Keep the list for later?'), findsOneWidget);
    // Not over the question.
    await swipeBack(t);
    expect(find.text('Keep the list for later?'), findsOneWidget);
    await tapInPanel(t, 'Keep checking');
    expect(find.text('Lesson 4'), findsOneWidget);
    expect(savedTerms(), ['aba', 'ebe']);

    await swipeBack(t);
    await tapInPanel(t, 'Delete draft');
    expect(store.drafts(), isEmpty);
    expect(find.text('No lessons yet'), findsOneWidget);
  });

  testWidgets('the list scrolls from the left edge too', (t) async {
    await open(t, [for (var i = 0; i < 20; i++) found('word $i')]);
    final before = t.getTopLeft(find.text('word 0')).dy;
    await t.dragFrom(const Offset(5, 400), const Offset(0, -100));
    await t.pumpAndSettle();
    expect(t.getTopLeft(find.text('word 0')).dy, lessThan(before - 50));
    expect(find.text('Keep the list for later?'), findsNothing);
  });

  testWidgets('the edits are there after the phone has closed the app', (
    t,
  ) async {
    await open(t, [found('aba', doubt: 'x'), found('ebe')], isComplete: false);
    await type(t, 'Lesson name', 'Lesson 4');
    await tapOn(t, find.text('1 to check'));
    await type(t, 'Xaxa', 'abab');
    await tapInPanel(t, 'Done');
    await t.pumpWidget(const SizedBox());
    await pumpApp(t, store: store);
    await tapOn(t, find.text('Lessons').last);
    await openDraft(t);
    expect(find.text('Lesson 4'), findsOneWidget);
    expect(find.text('abab'), findsOneWidget);
    expect(find.textContaining('to check'), findsNothing);
    expect(find.textContaining('Not everything'), findsOneWidget);
  });

  testWidgets('a draft without a name is just a draft in the list', (t) async {
    await openList(t, [found('aba')], title: ' ');
    expect(find.text('Draft'), findsOneWidget);
  });

  for (final language in ['en', 'ru']) {
    /// The screen itself, in [language].
    Future<void> openScreen(
      WidgetTester t,
      List<FoundWord> words, {
      double width = 320,
      double textScale = 3.1,
    }) async {
      store.setSetting(Setting.interfaceLanguage, language);
      draft = store.createDraft();
      store.saveDraftWords(
        draft,
        WordsAnswer(title: 'Rain', words: words, isComplete: true),
      );
      await pumpApp(
        t,
        home: CheckScreen(draft),
        store: store,
        width: width,
        textScale: textScale,
      );
    }

    final isRussian = language == 'ru';

    for (final width in [320.0, 390.0]) {
      testWidgets('the number to check is not cut, $width pt, $language', (
        t,
      ) async {
        final label = find.text(isRussian ? 'Проверить 12' : '12 to check');
        final button = find.ancestor(
          of: label,
          matching: find.byType(NavButton),
        );
        final words = [
          for (var i = 0; i < 12; i++) found('word $i', doubt: 'x'),
        ];
        await openScreen(t, words, width: width);
        await scrollTo(t, label);
        final text = t.renderObject<RenderParagraph>(
          find.descendant(of: label, matching: find.byType(RichText)),
        );
        expect(text.didExceedMaxLines, isFalse);
        expect(text.size.height, greaterThan(2 * text.preferredLineHeight - 1));
        expect(t.getRect(button).right, lessThanOrEqualTo(width));
        expect(t.takeException(), isNull);

        await openScreen(t, words, width: width, textScale: 1);
        expect(t.getSize(button).height, Sizes.touch);
      });
    }

    for (final count in [1, 12]) {
      testWidgets('$count to check: in the line of the title if it fits, '
          '$language', (t) async {
        final words = [
          for (var i = 0; i < 12; i++)
            found('word $i', doubt: i < count ? 'x' : null),
        ];
        final title = find.text(isRussian ? '12 слов' : '12 words');
        final label = find.text(
          isRussian ? 'Проверить $count' : '$count to check',
        );
        final list = find.ancestor(
          of: find.byType(WordRow).first,
          matching: find.byType(RowGroup),
        );
        final button = find.ancestor(
          of: label,
          matching: find.byType(NavButton),
        );

        await openScreen(t, words, width: 390, textScale: 1);
        expect(
          t.getCenter(label).dy,
          moreOrLessEquals(t.getCenter(title).dy, epsilon: 2),
        );
        expect(t.getRect(label).right, moreOrLessEquals(t.getRect(list).right));
        expect(t.getTopLeft(title).dx, t.getRect(list).left);
        expect(t.getSize(button).height, greaterThanOrEqualTo(Sizes.touch));
        expect(t.getSize(button).width, greaterThanOrEqualTo(Sizes.touch));
        await t.tapAt(t.getRect(label).centerRight - const Offset(1, 0));
        await t.pumpAndSettle();
        expect(find.byType(WordRow).hitTestable(), findsNothing);
        await t.binding.handlePopRoute();
        await t.pumpAndSettle();

        await openScreen(t, words);
        await scrollTo(t, label);
        expect(
          t.getTopLeft(label).dy,
          greaterThanOrEqualTo(t.getBottomLeft(title).dy),
        );
        expect(
          t.getTopLeft(label).dx,
          moreOrLessEquals(t.getTopLeft(title).dx),
        );
        expect(t.getSize(button).height, greaterThanOrEqualTo(Sizes.touch));
        final text = t.renderObject<RenderParagraph>(
          find.descendant(of: label, matching: find.byType(RichText)),
        );
        expect(
          text.getMinIntrinsicWidth(double.infinity),
          lessThanOrEqualTo(text.size.width),
          reason: 'no word is split',
        );
      });
    }

    testWidgets('nothing to check: only the title, $language', (t) async {
      final title = find.text(isRussian ? '1 слово' : '1 word');
      await openScreen(t, [found('aba', doubt: 'x')], width: 390, textScale: 1);
      final place = t.getTopLeft(title).dx;
      await t.pumpWidget(const SizedBox());
      await openScreen(t, [found('aba')], width: 390, textScale: 1);
      expect(t.getTopLeft(title).dx, place);
      expect(
        find.textContaining(isRussian ? 'Проверить' : 'to check'),
        findsNothing,
      );
    });

    for (final long in [longPhrase, longWord]) {
      testWidgets('the question about ${long.length} characters fits, '
          '$language', (t) async {
        await openScreen(t, [found(long)]);
        await scrollTo(t, find.byType(WordRow));
        await t.drag(find.byType(WordRow), const Offset(-300, 0));
        await t.pumpAndSettle();
        final word = '\u2066$long\u2069';
        final question = find.text(
          isRussian
              ? 'Убрать «$word» из списка?'
              : 'Remove “$word” from the list?',
        );
        expect(question, findsOneWidget);
        expect(t.getSize(question).width, lessThan(320));
        await tapInPanel(t, isRussian ? 'Убрать' : 'Remove');
        expect(saved(), isEmpty);
        expect(t.takeException(), isNull);
      });
    }
  }

  testWidgets('the icon of a mark stands at its first line', (t) async {
    for (final scale in [1.0, 1.6, 3.1]) {
      await pumpApp(
        t,
        home: ListView(
          children: [const WordMark.doubt('x'), WordMark.known(longPhrase)],
        ),
        textScale: scale,
      );
      final reason = 'x$scale';
      final icons = find.byType(AppIcon);
      if (scale <= 1.6) {
        expect(
          t.getCenter(find.text('x')).dy,
          moreOrLessEquals(t.getCenter(icons.first).dy),
          reason: reason,
        );
      }
      expect(
        t.getTopLeft(find.text(longPhrase)).dy,
        t.getTopLeft(icons.last).dy,
        reason: reason,
      );
    }
  });

  for (final brightness in Brightness.values) {
    for (final long in [longPhrase, longWord]) {
      for (final scale in [1.0, 3.0]) {
        testWidgets('no overflow: ${long.length} characters, x$scale, '
            '${brightness.name}', (t) async {
          const hints = ['yy', 'zz-Aaaa', 'phrase', 'word'];
          store = readyStore(hints: hints)
            ..createLesson(long, [ItemInput('${long}1')]);
          final all = {for (final code in hints) code: long};
          await openList(
            t,
            [
              for (var i = 0; i < 52; i++)
                found(
                  '$long$i',
                  translations: all,
                  note: long,
                  doubt: i < 2 ? long : null,
                  others: {
                    if (i < 2)
                      for (final code in hints) code: [long, '$long!!a'],
                  },
                ),
            ],
            title: long,
            isComplete: false,
            textScale: scale,
            brightness: brightness,
          );
          await openDraft(t);
          expect(find.text('Save 51 words'), findsOneWidget);
          await tapOn(t, find.text('2 to check'));
          await tapInPanel(t, 'Next');
          await tapInPanel(t, 'Done');
          // At once: the list is too long to go through in small steps.
          final position = t
              .state<ScrollableState>(
                find
                    .descendant(
                      of: findPage.hitTestable(),
                      matching: find.byType(Scrollable),
                    )
                    .first,
              )
              .position;
          position.jumpTo(position.maxScrollExtent);
          await t.pumpAndSettle();
          expect(find.text('Add a word'), findsOneWidget);
          await tapOn(t, find.text('Close'));
          await tapInPanel(t, 'Keep checking');
          await tapOn(t, find.text('Save 51 words'));
          expect(store.lessons().last.itemCount, 51);
          expect(t.takeException(), isNull);
        });
      }
    }
  }
}
