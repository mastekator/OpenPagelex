import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:openpagelex/data/languages.dart';
import 'package:openpagelex/l10n/app_localizations.dart';

void main() {
  group('assets/languages.json', () {
    final languages = Languages.parse(
      File('assets/languages.json').readAsStringSync(),
    );
    final interface = {
      for (final locale in AppLocalizations.supportedLocales)
        locale.languageCode,
    };

    test('every line is complete and no code repeats', () {
      final codes = {for (final l in languages.all) l.code};
      expect(codes, hasLength(languages.all.length));
      for (final l in languages.all) {
        expect(l.code, matches(RegExp(r'^[a-z]{2,3}(-[A-Z][a-z]{3})?$')));
        expect(l.name.trim(), allOf(isNotEmpty, l.name));
        expect(l.names.keys.toSet(), interface, reason: l.code);
        expect(l.names.values, everyElement(isNotEmpty), reason: l.code);
      }
      expect(codes, containsAll(interface));
    });

    test('are found by self-names typed without diacritics', () {
      for (final (query, name) in [
        ('espanol', 'Español'),
        ('español', 'Español'),
        ('ESPAÑOL', 'Español'),
        ('francais', 'Français'),
        ('turkce', 'Türkçe'),
      ]) {
        expect(
          languages.search(query).map((l) => l.name),
          contains(name),
          reason: query,
        );
      }
    });

    test('no letter keeps a diacritic in search', () {
      final marked = RegExp(
        '[à-öø-ɏḁ-ỿ' // Latin
        'ΐά-ΰϊ-ώἀ-ῼ' // Greek
        'йѐёѓїќ-ўѷӂӑӓӗӛ-ӟӣӥӧӫ-ӵӹ]', // Cyrillic
      );
      for (final l in languages.all) {
        for (final name in [l.name, ...l.names.values]) {
          final plain = Languages.plain(name);
          expect(plain, isNot(contains(marked)), reason: name);
          expect(languages.search(plain), contains(l), reason: name);
        }
      }
    });

    test('a voice is given with a region of the same language', () {
      for (final l in languages.all) {
        if (l.voice case final voice?) {
          expect(voice, matches(RegExp(r'^[a-z]{2,3}-[A-Z]{2}$')));
          expect(voice.split('-').first, l.code.split('-').first);
        }
      }
    });

    test('self-names in right-to-left scripts are marked so', () {
      final rtl = RegExp('[\u0590-\u08FF]');
      for (final l in languages.all) {
        expect(l.isRtl, rtl.hasMatch(l.name), reason: l.code);
      }
    });
  });

  group('lookup', () {
    const languages = Languages([
      Language(
        code: 'xx-Aaaa',
        name: 'Älä',
        names: {'en': 'Alish', 'ru': 'Эльский'},
      ),
      Language(code: 'xx-Bbbb', name: 'Bebe'),
      Language(code: 'yy', name: 'Yoyo', isRtl: true),
      Language(code: 'yy-Bbbb', name: 'Yoyo B'),
    ]);

    test(
      'system language: exact code, then its beginning, then the language',
      () {
        String? code(String tag) => languages.forTag(tag)?.code;
        expect(code('xx-Bbbb'), 'xx-Bbbb');
        expect(code('xx-Bbbb-ZZ'), 'xx-Bbbb');
        expect(code('yy-ZZ'), 'yy');
        expect(code('yy-Bbbb'), 'yy-Bbbb');
        expect(code('xx-ZZ'), 'xx-Aaaa');
        expect(code('xx'), 'xx-Aaaa');
        expect(code('x'), isNull);
        expect(code('qq'), isNull);
      },
    );

    test('search by any name or the code, ignoring case', () {
      List<String> codes(String query) => [
        for (final l in languages.search(query)) l.code,
      ];
      expect(codes(' äLÄ '), ['xx-Aaaa']);
      expect(codes('ALI'), ['xx-Aaaa']);
      expect(codes('эльск'), ['xx-Aaaa']);
      expect(codes('YY'), ['yy', 'yy-Bbbb']);
      expect(codes(''), hasLength(4));
      expect(codes('nothing'), isEmpty);
    });

    test('search ignores diacritics in the query and in the names', () {
      const languages = Languages([
        Language(code: 'aa', name: 'Çüñi'),
        // The same letters with separate marks.
        Language(code: 'bb', name: 'C\u0327u\u0308n\u0303i'),
      ]);
      for (final query in [
        'cuni',
        'çüñi',
        'ÇÜÑİ',
        'CUNI\u0307',
        'c\u0327u\u0308n\u0303i',
      ]) {
        expect(languages.search(query), hasLength(2), reason: query);
      }
      expect(languages.search('cumi'), isEmpty);
    });

    test('an unknown code is shown as it is', () {
      expect(languages['qq'].name, 'qq');
      expect(languages['qq'].nameIn('en'), contains('qq'));
    });

    test('the label keeps the direction of the self-name', () {
      expect(languages['yy'].label, '\u2067Yoyo\u2069');
      expect(languages['yy-Bbbb'].label, '\u2066Yoyo B\u2069');
    });
  });
}
