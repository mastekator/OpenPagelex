import 'package:flutter/widgets.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:openpagelex/data/models.dart';
import 'package:openpagelex/screens/lesson.dart';

import '../helpers.dart';
import '../speech/voice_download_test.dart' show wordsOf;

/// Every look of the card and of the consent, with the longest words. An overflow fails the test.
void main() {
  for (final width in [320.0, 393.0]) {
    for (final scale in [1.0, 1.5, 3.1]) {
      for (final locale in ['en', 'ru']) {
        for (final count in [1, 200]) {
          testWidgets('$locale, $width, x$scale, words: $count', (t) async {
            FlutterSecureStorage.setMockInitialValues({
              'voice': 'google key-1',
            });
            t.platformDispatcher.localesTestValue = [Locale(locale)];
            String say(String en, String ru) => locale == 'en' ? en : ru;
            var now = DateTime(2030);
            // The digit sends the phrase alone. Of 200 words the rest is recorded later.
            final hard = [longWord, if (count > 1) '$longPhrase 1'];
            final store = readyStore(now: () => now);
            final lesson = store.createLesson('Lesson 1', [
              for (final word in hard) ItemInput(word),
              for (var i = hard.length; i < count; i++) ItemInput('aba $i'),
            ]);
            var answer = 429;
            final speech = testSpeech(
              store,
              now: () => now,
              respond: (request) async =>
                  answer == 200 || wordsOf(request).single.startsWith('aba')
                  ? voiceAnswer()
                  : http.Response('', answer),
            );
            await speech.setCloudOn(true);
            reduceMotion(t, true);
            await pumpApp(
              t,
              store: store,
              speech: speech,
              now: () => now,
              width: width,
              textScale: scale,
              brightness: locale == 'en' ? Brightness.light : Brightness.dark,
              home: LessonScreen(lesson),
            );

            Future<void> agree(String en, String ru) async {
              await tapOn(t, find.text(say(en, ru)));
              final send = find.text(
                say('Send and download', 'Отправить и скачать'),
              );
              // It scrolls with the text of the panel.
              await t.ensureVisible(send);
              await t.pumpAndSettle();
              await t.tap(send);
              await t.pumpAndSettle();
            }

            Future<void> expectTitle(String en, String ru) async {
              final title = find.text(say(en, ru));
              await scrollTo(t, title);
              expect(title.hitTestable(), findsOneWidget);
            }

            await agree('Download audio', 'Скачать озвучку');
            await expectTitle('Waiting for Google', 'Ждём Google');
            answer = 500;
            now = now.add(const Duration(minutes: 1));
            await t.pump(const Duration(minutes: 1));
            await t.pumpAndSettle();
            await expectTitle('Some audio is missing', 'Скачано не всё');
            answer = 403;
            await agree('Download the rest', 'Скачать остальные');
            await expectTitle(
              'Open voice settings',
              'Открыть настройки голоса',
            );
            answer = 200;
            // The same key works again.
            await speech.checkCloudKey('key-1');
            answer = 404;
            await agree('Continue', 'Продолжить');
            await expectTitle(
              'This voice model doesn’t work',
              'Модель голоса не подходит',
            );
            store.setSetting(Setting.voiceModel, longWord);
            answer = 200;
            await agree('Download audio', 'Скачать озвучку');
            await expectTitle('Audio downloaded', 'Озвучка скачана');
            await t.pump(const Duration(minutes: 2));
          });
        }
      }
    }
  }
}
