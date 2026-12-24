import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:openpagelex/data/languages.dart';
import 'package:openpagelex/speech/choose_voice.dart';

void main() {
  const xx = Language(code: 'xx', name: 'Xaxa');

  Voice voice(
    String id,
    String language, {
    int quality = 1,
    bool isOffline = true,
  }) => (id: id, language: language, quality: quality, isOffline: isOffline);

  test('the exact code wins, then any region', () {
    final voices = [
      voice('region', 'xx-AA', quality: 9),
      voice('exact', 'xx'),
      voice('other', 'xxx-AA', quality: 9),
    ];
    expect(chooseVoice(voices, xx), 'exact');
    expect(chooseVoice([voices.first, voices.last], xx), 'region');
    expect(chooseVoice([voices.last], xx), isNull);
    expect(chooseVoice(const [], xx), isNull);
  });

  test('a code with a script finds a region too', () {
    const language = Language(code: 'xx-Aaaa', name: 'Xaxa');
    expect(chooseVoice([voice('a', 'xx-AA')], language), 'a');
  });

  test('a voice that needs a network is never used', () {
    final online = voice('online', 'xx', quality: 9, isOffline: false);
    expect(chooseVoice([online], xx, preferred: 'online'), isNull);
    expect(
      chooseVoice([online, voice('a', 'xx-AA')], xx, preferred: 'online'),
      'a',
    );
  });

  test('the best quality wins over the choice of the phone', () {
    final voices = [voice('a', 'xx-AA'), voice('b', 'xx-BB', quality: 2)];
    expect(chooseVoice(voices, xx, preferred: 'a'), 'b');
  });

  test('equal voices: the choice of the phone, then by id in any order', () {
    final voices = [
      for (final id in ['b', 'c', 'a']) voice(id, 'xx-AA'),
    ];
    for (final list in [voices, voices.reversed]) {
      expect(chooseVoice(list, xx, preferred: 'c'), 'c');
      expect(chooseVoice(list, xx, preferred: 'gone'), 'a');
      expect(chooseVoice(list, xx), 'a');
    }
  });

  test('each Chinese gets its own voice and never the Cantonese one', () {
    final languages = Languages.parse(
      File('assets/languages.json').readAsStringSync(),
    );
    final cantonese = voice('hk', 'zh-HK', quality: 9);
    final voices = [cantonese, voice('tw', 'zh-TW'), voice('cn', 'zh-CN')];
    for (final (code, id) in [('zh-Hans', 'cn'), ('zh-Hant', 'tw')]) {
      expect(chooseVoice(voices, languages[code]), id);
      expect(chooseVoice([cantonese], languages[code]), isNull);
    }
  });
}
