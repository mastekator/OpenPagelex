import 'dart:convert';

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:openpagelex/ai/providers.dart';
import 'package:openpagelex/data/models.dart';
import 'package:openpagelex/data/store.dart';
import 'package:openpagelex/l10n/app_localizations.dart';
import 'package:openpagelex/screens/lesson_text.dart';
import 'package:openpagelex/screens/model.dart';
import 'package:openpagelex/screens/model_hint.dart';
import 'package:openpagelex/screens/new_text.dart';
import 'package:openpagelex/speech/speech.dart';
import 'package:openpagelex/theme/theme.dart';
import 'package:openpagelex/widgets/choice_card.dart';
import 'package:openpagelex/widgets/pressable.dart';

import '../helpers.dart';
import 'lesson_text_test.dart' show answer, saved, words;

const other = 'made-up-3.5-lite';
const best = 'gemini-helium';
const second = 'gemini-3.8-flash';
const intro = 'The AI will write a text using the words from this lesson.';

const AiChoice byOther = (provider: AiProvider.google, model: other);
const AiChoice byBest = (provider: AiProvider.google, model: best);

/// Of 71 characters, as a trained model may have, and of 40 without a hyphen.
final name71 = 'ft:made-up-6-luna:${'some-school:' * 4}a1b2c';
final name40 = 'abcdefghij' * 4;

final hint = find.byType(HintPlate);

/// What a screen reader gets from the hint.
String said(WidgetTester t) => t
    .widget<Text>(find.descendant(of: hint, matching: find.byType(Text)).first)
    .semanticsLabel!;

RenderParagraph textOf(WidgetTester t) => t.renderObject<RenderParagraph>(
  find.descendant(of: hint, matching: find.byType(RichText)).first,
);

void main() {
  late Store store;
  late Speech speech;
  late List<http.Request> sent;
  late Future<http.Response> Function() respond;

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({'google': 'key-1'});
    sent = [];
    respond = () async => answer('Aba, ebe obo! Nor aba.');
    store = readyStore(hints: ['yy', 'zz-Aaaa']);
  });

  Future<void> open(
    WidgetTester t,
    Widget Function(int lessonId) screen, {
    String model = other,
    double width = 320,
    double height = 640,
    double textScale = 1,
    bool hasVoiceHint = false,
  }) async {
    final id = store.createLesson('Lesson 1', words);
    store.setSetting(Setting.model, model);
    // Before the speech, which looks for a voice at once.
    final phone = FakePhoneVoice();
    speech = testSpeech(store);
    if (hasVoiceHint) {
      FlutterSecureStorage.setMockInitialValues({
        'google': 'key-1',
        'voice': 'google+texts key-1',
      });
      await speech.setCloudOn(true);
      await speech.setReadsTexts(true);
    }
    await pumpApp(
      t,
      home: screen(id),
      store: store,
      voice: phone,
      speech: speech,
      width: width,
      height: height,
      textScale: textScale,
      respond: (request) {
        // The record of a background answer, see background_answer_test.dart.
        if (request.method == 'DELETE') {
          return Future.value(http.Response('{}', 200));
        }
        sent.add(request);
        return request.method == 'GET'
            ? Future.value(http.Response('', 500))
            : respond();
      },
    );
  }

  Widget draft(int id, {AiChoice? author = byOther, List<LessonText>? texts}) =>
      LessonTextScreen(id, texts ?? const [saved], author: author);

  Future<void> choose(WidgetTester t, String model) async {
    await tapOn(t, find.text('Choose a model'));
    expect(find.byType(ModelScreen), findsOne);
    await tapOn(t, find.text(model));
    expect(find.byType(ModelScreen), findsNothing);
  }

  Future<void> back(WidgetTester t) async {
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
  }

  Future<void> send(WidgetTester t) async {
    await tapOn(t, find.text('Send'));
    expect(find.byType(LessonTextScreen), findsOne);
  }

  String modelOf(http.Request request) =>
      (jsonDecode(request.body) as Map<String, Object?>)['model']! as String;

  test('the names for the tests', () {
    expect((name71.length, name40.length), (71, 40));
  });

  group('a new text', () {
    for (final model in [best, second]) {
      testWidgets('has no hint with $model', (t) async {
        await open(t, NewTextScreen.new, model: model);
        expect(hint, findsNothing);
        expect(find.text(intro), findsOne);
      });
    }

    testWidgets('has a hint until a recommended model is chosen', (t) async {
      await open(t, NewTextScreen.new);
      expect(find.text(intro), findsNothing);
      expect(
        said(t),
        'With $other, the text may make less sense. We recommend $best, but it '
        'can take a few minutes.',
      );
      await tapOn(t, find.text('Dialogue'));
      await tapOn(t, find.text('Medium'));

      Future<void> expectKept() async {
        for (final (name, type) in [
          ('Dialogue', ChoiceTiles),
          ('Medium', ChoiceCard),
        ]) {
          await scrollTo(t, find.text(name));
          expect(
            t.getSemantics(
              find.descendant(of: find.byType(type), matching: find.text(name)),
            ),
            isSemantics(isSelected: true),
            reason: name,
          );
        }
      }

      await expectKept();
      await tapOn(t, find.text('Choose a model'));
      await back(t);
      expect(said(t), contains(other));
      await expectKept();

      await choose(t, best);
      expect(hint, findsNothing);
      expect(find.text(intro), findsOne);
      await expectKept();
      expect(sent.where((request) => request.method == 'POST'), isEmpty);
    });

    testWidgets('can be sent with the hint', (t) async {
      await open(t, NewTextScreen.new);
      await tapOn(t, find.text('Next'));
      expect(hint, findsNothing);
      await send(t);
      expect(modelOf(sent.single), other);
      expect(said(t), startsWith('This text was written by $other.'));
    });
  });

  group('a text that is not saved', () {
    testWidgets('offers a better model, "Rewrite" takes it', (t) async {
      await open(t, draft);
      expect(
        said(t),
        'This text was written by $other. It may make more sense with $best, '
        'but that can take a few minutes.',
      );
      await tapOn(t, find.text('Choose a model'));
      await back(t);
      expect(said(t), startsWith('This text was written by'));

      await choose(t, best);
      expect(find.text(saved.title), findsWidgets);
      expect(
        said(t),
        '$best is chosen now. Press “Rewrite” and it will write a new text '
        'instead of this one.',
      );
      expect(find.text('Choose a model'), findsNothing);

      await tapOn(t, find.text('Rewrite'));
      expect(find.textContaining('model $best'), findsOne);
      await tapOn(t, find.text('Cancel'));
      expect(find.text(saved.title), findsWidgets);
      expect(said(t), startsWith('$best is chosen now.'));

      await tapOn(t, find.text('Rewrite'));
      await send(t);
      expect(modelOf(sent.last), best);
      expect(find.text('Ebe'), findsWidgets);
      expect(hint, findsNothing);
    });

    for (final (name, author, model, start) in [
      ('by a recommended model', byBest, best, null),
      (
        'by the second recommended model',
        (provider: AiProvider.google, model: second),
        second,
        null,
      ),
      ('by nobody known', null, other, null),
      ('and another choice', byBest, other, '$other is chosen now.'),
      (
        'and the same name of another provider',
        (provider: AiProvider.openai, model: other),
        other,
        '$other is chosen now.',
      ),
    ]) {
      testWidgets('$name: ${start ?? 'no hint'}', (t) async {
        await open(t, (id) => draft(id, author: author), model: model);
        expect(hint, start == null ? findsNothing : findsOne);
        if (start != null) expect(said(t), startsWith(start));
      });
    }

    testWidgets('was written by the model of the request', (t) async {
      await open(t, NewTextScreen.new);
      await tapOn(t, find.text('Next'));
      respond = () async {
        store.setSetting(Setting.model, best);
        return answer('Aba.');
      };
      await send(t);
      expect(said(t), startsWith('$best is chosen now.'));
    });

    for (final (hasModelHint, hasVoiceHint) in [
      (true, false),
      (false, true),
      (true, true),
    ]) {
      testWidgets('stays in its place when it is saved, a hint about the '
          'model: $hasModelHint, the voice: $hasVoiceHint', (t) async {
        final text = LessonText(
          title: saved.title,
          body: 'Aba nor ebe obo.\n' * 60,
          translation: saved.translation,
          translationLanguage: 'yy',
          length: TextLength.medium,
          used: 2,
          total: 3,
        );
        await open(
          t,
          (id) =>
              draft(id, texts: [text], author: hasModelHint ? byOther : byBest),
          model: hasModelHint ? other : best,
          hasVoiceHint: hasVoiceHint,
        );
        final voiceHint = find.textContaining('Google voice will read it');
        expect(hint, hasModelHint ? findsOne : findsNothing);
        expect(voiceHint, hasVoiceHint ? findsOne : findsNothing);

        final body = find.byWidgetPredicate(
          (widget) =>
              widget is RichText &&
              widget.text.toPlainText().startsWith('Aba nor'),
        );
        final position = t
            .state<ScrollableState>(
              find.descendant(of: findPage, matching: find.byType(Scrollable)),
            )
            .position;
        position.jumpTo(t.getTopLeft(body).dy);
        await t.pumpAndSettle();
        final top = t.getTopLeft(body).dy;
        final before = position.pixels;
        await t.tap(find.text('Save to lesson'));
        await t.pumpAndSettle();
        expect(find.text('Save to lesson'), findsNothing);
        expect(t.getTopLeft(body).dy, moreOrLessEquals(top));
        expect(before - position.pixels, greaterThan(20));
        position.jumpTo(0);
        await t.pumpAndSettle();
        expect(hint, findsNothing);
        expect(voiceHint, findsNothing);
      });
    }

    testWidgets('a tap over an open panel does not press the button', (
      t,
    ) async {
      await open(t, draft, height: 900);
      final button = t.getCenter(find.text('Choose a model'));
      await t.tapAt(
        t.getTopLeft(find.textContaining('Aba nor', findRichText: true)) +
            const Offset(8, 10),
      );
      await t.pumpAndSettle();
      expect(find.text('one'), findsOne);
      await t.tapAt(button);
      await t.pumpAndSettle();
      expect(find.byType(ModelScreen), findsNothing);
      expect(find.text('one'), findsNothing);
    });
  });

  group('a screen reader', () {
    testWidgets('gets the text, then the button', (t) async {
      await open(t, draft, hasVoiceHint: true);
      final order = readingOrder(t);
      final start = order.indexOf(said(t));
      expect(order.sublist(start - 1, start + 3), [
        '2 of 3 words used',
        said(t),
        'Choose a model',
        'Save the text, and the Google voice will read it.',
      ]);
      expect(
        t.getSemantics(find.text('Choose a model')),
        isSemantics(isButton: true, hasTapAction: true),
      );
    });

    testWidgets('gets only the news by itself, and only once', (t) async {
      Matcher isLive(bool on) => isSemantics(isLiveRegion: on);
      SemanticsNode node() => t.getSemantics(
        find.descendant(of: hint, matching: find.byType(Text)).first,
      );
      await open(t, draft, height: 900);
      expect(node(), isLive(false));
      await choose(t, second);
      expect(node(), isLive(true));

      await t.tapAt(
        t.getTopLeft(find.textContaining('Aba nor', findRichText: true)) +
            const Offset(8, 10),
      );
      await t.pumpAndSettle();
      expect(find.text('one'), findsOne);
      await back(t);
      expect(find.text('one'), findsNothing);
      expect(node(), isLive(false));

      store.setSetting(Setting.model, best);
      await t.pumpAndSettle();
      expect(node(), isLive(true));
    });
  });

  group('the name of a model', () {
    /// How many lines every part between hyphens takes.
    List<int> linesOf(WidgetTester t, String name) {
      final text = textOf(t);
      final plain = text.text.toPlainText().replaceAll('\u2011', '-');
      var end = 0;
      return [
        for (final match in RegExp('[^-]+-?').allMatches(name))
          text
              .getBoxesForSelection(
                TextSelection(
                  baseOffset: end = plain.indexOf(match[0]!, end),
                  extentOffset: end += match[0]!.length,
                ),
              )
              .map((box) => box.top)
              .toSet()
              .length,
      ];
    }

    const name24 = 'made-up-model-of-24-lett';

    testWidgets('of 24 characters stays in one line if it fits', (t) async {
      await open(t, NewTextScreen.new, model: name24, width: 600);
      expect(textOf(t).text.toPlainText(), contains('made\u2011up'));
      expect(said(t), contains(name24));
    });

    testWidgets('of 25 characters may go on in the next line', (t) async {
      await open(t, NewTextScreen.new, model: '${name24}e', width: 600);
      expect(textOf(t).text.toPlainText(), contains('made-\u200Bup'));
    });

    for (final (name, scale) in [
      (name24, 1.3),
      (name71, 1.0),
      ('made-up-6-luna-2026-10-01-my', 1.5),
    ]) {
      testWidgets('is split only after a hyphen: ${name.length}', (t) async {
        await open(t, NewTextScreen.new, model: name, textScale: scale);
        expect(linesOf(t, name), everyElement(1));
      });
    }
  });

  for (final language in ['en', 'ru']) {
    final l10n = lookupAppLocalizations(Locale(language));
    for (final (first, last) in [(name71, name40), (name40, name71)]) {
      testWidgets('no overflow in $language, ${first.length} characters', (
        t,
      ) async {
        store.setSetting(Setting.interfaceLanguage, language);
        AiChoice by(String model) =>
            (provider: AiProvider.google, model: model);
        final text = LessonText(
          title: longPhrase.padRight(80, 'e'),
          body: saved.body,
          translation: saved.translation,
          translationLanguage: 'yy',
          length: TextLength.medium,
          used: 2,
          total: 3,
        );
        await open(
          t,
          (id) => draft(id, author: by(first), texts: [text]),
          model: first,
          textScale: 3,
          hasVoiceHint: true,
        );
        await scrollTo(t, find.text(l10n.chooseModel));
        expect(find.text(l10n.chooseModel).hitTestable(), findsOne);
        expect(said(t), l10n.modelWroteText(first, best).replaceAll('*', ''));
        await scrollTo(t, find.text(l10n.saveForGoogle));
        store.setSetting(Setting.model, last);
        await t.pumpAndSettle();
        await scrollTo(t, hint);
        expect(said(t), l10n.modelChosenNow(last).replaceAll('*', ''));

        await t.pumpWidget(const SizedBox());
        await open(t, NewTextScreen.new, model: first, textScale: 3);
        await scrollTo(t, find.text(l10n.chooseModel));
        expect(
          said(t),
          l10n.modelMayWriteWorse(first, best).replaceAll('*', ''),
        );
      });
    }

    testWidgets('no overflow in $language, both names are long', (t) async {
      for (final text in [l10n.modelMayWriteWorse, l10n.modelWroteText]) {
        for (final name in [name40, name71]) {
          await open(
            t,
            (_) => SingleChildScrollView(child: HintPlate(text(name, name))),
            textScale: 3,
          );
          expect(t.getSize(hint).width, 320);
          expect(said(t), text(name, name).replaceAll('*', ''));
          await t.pumpWidget(const SizedBox());
        }
      }
    });
  }

  test('the text and the button are easy to read', () {
    for (final c in [lightColors, darkColors]) {
      for (final color in [c.ink, c.link]) {
        final light = [color, c.hint].map((c) => c.computeLuminance()).toList()
          ..sort();
        expect((light.last + .05) / (light.first + .05), greaterThan(4.5));
      }
    }
  });

  testWidgets('the button is high enough for a finger', (t) async {
    await open(t, NewTextScreen.new);
    final button = find.ancestor(
      of: find.text('Choose a model'),
      matching: find.byType(Pressable),
    );
    expect(t.getSize(button).height, greaterThanOrEqualTo(48));
  });

  testWidgets('the button in two lines does not touch the edge', (t) async {
    store.setSetting(Setting.interfaceLanguage, 'ru');
    await open(t, NewTextScreen.new, textScale: 1.35);
    final button = find.text(
      lookupAppLocalizations(const Locale('ru')).chooseModel,
    );
    final text = t.renderObject<RenderParagraph>(
      find.descendant(of: button, matching: find.byType(RichText)),
    );
    expect(text.size.height, greaterThan(text.preferredLineHeight * 1.5));
    expect(
      t.getRect(hint).bottom - t.getRect(button).bottom,
      greaterThanOrEqualTo(8),
    );
  });
}
