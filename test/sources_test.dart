import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('colors live only in the theme', () {
    final color = RegExp(
      r'\bColor(\(|\.from)|\b(Cupertino)?Colors\.|HSLColor|HSVColor',
    );
    final offenders = [
      for (final file in Directory('lib').listSync(recursive: true))
        if (file is File &&
            file.path.endsWith('.dart') &&
            !file.path.startsWith('lib/theme/') &&
            color.hasMatch(file.readAsStringSync()))
          file.path,
    ];
    expect(offenders, isEmpty);
  });

  test('English and Russian have the same texts', () {
    Set<String> keys(String locale) => {
      for (final key in (jsonDecode(
        File('lib/l10n/app_$locale.arb').readAsStringSync(),
      ) as Map<String, Object?>).keys)
        if (!key.startsWith('@')) key,
    };
    expect(keys('ru'), keys('en'));
  });

  test('no line of a Russian text can start with a dash', () {
    final texts = jsonDecode(
      File('lib/l10n/app_ru.arb').readAsStringSync(),
    ) as Map<String, Object?>;
    expect([
      for (final MapEntry(:key, :value) in texts.entries)
        if ('$value'.contains(RegExp('[^\u00a0]—'))) key,
    ], isEmpty);
  });
}
