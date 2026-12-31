import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart';
import 'package:openpagelex/data/models.dart';
import 'package:openpagelex/screens/batches_question.dart';
import 'package:openpagelex/speech/speech.dart';
import 'package:openpagelex/widgets/app_button.dart';

import '../helpers.dart';

void main() {
  late Directory folder;
  late Speech speech;
  late int sent;

  /// What the question has returned, empty while it is open.
  late List<bool?> answers;

  final yes = find.widgetWithText(AppButton, 'Yes, up to 15 words');
  final no = find.widgetWithText(AppButton, 'No, one at a time');
  final title = find.text('Send several words at\u00a0once?');

  setUp(() {
    folder = newFolder();
    sent = 0;
    answers = [];
  });

  String? saved() {
    final file = File('${folder.path}/batches');
    return file.existsSync() ? file.readAsStringSync() : null;
  }

  Future<void> open(
    WidgetTester t, {
    String locale = 'en',
    String learning = 'xx',
    double textScale = 1,
    Brightness brightness = Brightness.light,
  }) async {
    final store = newStore()
      ..setUpLanguages(learning: learning, hints: ['yy'])
      ..setSetting(Setting.interfaceLanguage, locale);
    final phone = FakePhoneVoice();
    speech = testSpeech(
      store,
      folder: folder,
      respond: (_) async {
        sent++;
        return Response('{}', 200);
      },
    );
    await pumpApp(
      t,
      store: store,
      voice: phone,
      speech: speech,
      textScale: textScale,
      brightness: brightness,
      home: const SizedBox.expand(),
    );
    unawaited(
      askAboutBatches(t.element(find.byType(SizedBox).first)).then(answers.add),
    );
    await t.pumpAndSettle();
  }

  List<String> texts(WidgetTester t) => [
    for (final text in t.widgetList<RichText>(
      find.descendant(
        of: find.byType(SingleChildScrollView),
        matching: find.byType(RichText),
      ),
    ))
      text.text.toPlainText(),
  ];

  for (final (locale, expected) in [
    (
      'en',
      [
        'Send several words at\u00a0once?',
        'This word has no recording yet. Other words of the lesson can go to '
            'Google with it, up to 15 in all. That is one request, so the '
            'limit lasts longer.',
        'What is sent',
        'Words of the lesson without a recording, up to 15 at a time',
        'The language: Xaxish',
        'An instruction to read aloud',
        'What is not sent',
        'Translations and notes',
        'The text where you tapped the word',
        'The lesson name and your progress',
        'This is only about words you tap in texts. In review, exercises and '
            'the word list, words still go one at a time. You can change this '
            'in the voice settings.',
        'Yes, up to 15 words',
        'No, one at a time',
      ],
    ),
    (
      'ru',
      [
        'Отправлять несколько слов\u00a0сразу?',
        'У этого слова ещё нет записи. Вместе с ним в Google могут уйти и '
            'другие слова параграфа, всего до 15. Это один запрос, поэтому '
            'лимита хватит на большее.',
        'Что уходит',
        'Слова параграфа без записи, до 15 за один раз',
        'Язык: ксакский',
        'Инструкция, как прочитать',
        'Что не уходит',
        'Перевод и заметки',
        'Текст, в котором вы нажали на слово',
        'Название параграфа и ваш прогресс',
        'Это только о словах, на которые вы нажимаете в текстах. В '
            'повторении, упражнениях и списке слова по-прежнему уходят по '
            'одному. Изменить можно в настройках голоса.',
        'Да, до 15 слов',
        'Нет, по одному',
      ],
    ),
  ]) {
    testWidgets('says what is sent, the buttons are the last: $locale', (
      t,
    ) async {
      await open(t, locale: locale);
      expect(texts(t), expected);
    });
  }

  for (final (button, answer) in [(yes, true), (no, false)]) {
    testWidgets('the answer is saved: $answer', (t) async {
      await open(t);
      expect((speech.sendsBatches, saved()), (null, null));
      await tapOn(t, button);
      expect(title, findsNothing);
      expect(answers, [answer]);
      expect((speech.sendsBatches, saved()), (answer, answer ? 'yes' : 'no'));
      expect(sent, 0);
    });

    testWidgets('no space for the answer: $answer', (t) async {
      await open(t);
      IOOverrides.global = _NoSpace();
      addTearDown(() => IOOverrides.global = null);
      await tapOn(t, button);
      expect(find.text('Not enough space on the phone'), findsOneWidget);
      expect(answers, isEmpty);
      await tapOn(t, find.text('OK'));
      IOOverrides.global = null;
      expect(saved(), isNull);
      if (!answer) {
        expect(title, findsNothing);
        expect(answers, [false]);
        expect(speech.sendsBatches, isFalse);
        return;
      }
      // Not agreed yet, and there may be space now.
      expect(title, findsOneWidget);
      expect(answers, isEmpty);
      expect(speech.sendsBatches, isNull);
      await tapOn(t, yes);
      expect(answers, [true]);
      expect(saved(), 'yes');
    });
  }

  for (final (name, close) in <(String, Future<void> Function(WidgetTester))>[
    ('a tap above', (t) => t.tapAt(const Offset(160, 10))),
    (
      'a swipe down',
      (t) => t.flingFrom(
        // On the edge: the text itself scrolls.
        t.getTopLeft(title) - const Offset(-100, 12),
        const Offset(0, 300),
        1000,
      ),
    ),
    ('back', (t) => t.binding.handlePopRoute()),
  ]) {
    testWidgets('closed without an answer: $name', (t) async {
      await open(t);
      await close(t);
      await t.pumpAndSettle();
      expect(title, findsNothing);
      expect(answers, [null]);
      expect((speech.sendsBatches, saved(), sent), (null, null, 0));
    });
  }

  testWidgets('the buttons scroll with the text', (t) async {
    await open(t, textScale: 3);
    expect(yes.hitTestable(), findsNothing);
    final before = t.getTopLeft(title).dy;
    await t.drag(find.byType(SingleChildScrollView), const Offset(0, -9000));
    await t.pumpAndSettle();
    expect(t.getTopLeft(title).dy, lessThan(before));
    expect(no.hitTestable(), findsOneWidget);
  });

  for (final locale in ['en', 'ru']) {
    for (final scale in [1.0, 3.12]) {
      for (final learning in ['phrase', 'word', 'zz-Aaaa']) {
        testWidgets('fits: $locale, x$scale, the language $learning', (
          t,
        ) async {
          await open(
            t,
            locale: locale,
            learning: learning,
            textScale: scale,
            brightness: scale == 1 ? Brightness.light : Brightness.dark,
          );
          await t.drag(
            find.byType(SingleChildScrollView),
            const Offset(0, -9000),
          );
          await t.pumpAndSettle();
          await t.tap(find.byType(AppButton).last);
          await t.pumpAndSettle();
          expect(answers, [false]);
        });
      }
    }
  }
}

/// No space for the answer.
base class _NoSpace extends IOOverrides {
  @override
  File createFile(String path) =>
      path.endsWith('/batches') ? _FullFile() : super.createFile(path);
}

class _FullFile extends Fake implements File {
  @override
  bool existsSync() => false;

  @override
  void writeAsStringSync(
    String contents, {
    FileMode mode = FileMode.write,
    Encoding encoding = utf8,
    bool flush = false,
  }) => throw const FileSystemException('', '', OSError('', 28));
}
