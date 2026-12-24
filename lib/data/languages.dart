import 'dart:convert';
import 'dart:ui' show Locale, TextDirection;

/// One line of `assets/languages.json`.
class Language {
  const Language({
    required this.code,
    required this.name,
    this.isRtl = false,
    this.names = const {},
    this.voice,
  });

  /// BCP 47. It is stored in the database and in backups: never change a released one.
  final String code;

  /// How the language calls itself.
  final String name;
  final bool isRtl;

  /// Interface language code to the name in that language.
  final Map<String, String> names;

  /// BCP 47 with a region: the only voices that fit, when [code] is not enough to find them.
  final String? voice;

  /// The own name for use inside any text, see [isolate].
  String get label => isolate(name);

  /// For choosing the voice of a screen reader and the shapes of letters.
  Locale get locale {
    final parts = code.split('-');
    return Locale.fromSubtags(
      languageCode: parts.first,
      scriptCode: parts.elementAtOrNull(1),
    );
  }

  TextDirection get direction => isRtl ? TextDirection.rtl : TextDirection.ltr;

  /// [text] in this language wrapped in invisible marks that keep its own writing direction
  /// inside any other text.
  String isolate(String text) => '${isRtl ? '\u2067' : '\u2066'}$text\u2069';

  /// For the instructions of the AI.
  String get englishName => names['en'] ?? name;

  String nameIn(String interfaceLanguage) => names[interfaceLanguage] ?? label;
}

/// All languages the user can pick, in the order they are shown.
class Languages {
  const Languages(this.all);

  factory Languages.parse(String json) => Languages([
    for (final row in (jsonDecode(json) as List).cast<Map<String, Object?>>())
      Language(
        code: row['code']! as String,
        name: row['name']! as String,
        isRtl: row['dir'] == 'rtl',
        names: (row['names']! as Map<String, Object?>).cast(),
        voice: row['voice'] as String?,
      ),
  ]);

  final List<Language> all;

  /// A code from the database that is not in the file is shown as it is.
  Language operator [](String code) =>
      _find(code) ?? Language(code: code, name: code);

  /// The closest language to a system language [tag] such as `pt-BR`: the longest matching
  /// beginning of the tag, then any language with the same first part.
  Language? forTag(String tag) {
    final parts = tag.split('-');
    for (var n = parts.length; n > 0; n--) {
      if (_find(parts.take(n).join('-')) case final found?) return found;
    }
    return all.where((l) => l.code.startsWith('${parts.first}-')).firstOrNull;
  }

  /// Languages with [query] in any of their names or in the code, ignoring case and
  /// diacritics.
  Iterable<Language> search(String query) {
    final text = plain(query.trim());
    return all.where(
      (l) => [
        l.code,
        l.name,
        ...l.names.values,
      ].any((name) => plain(name).contains(text)),
    );
  }

  /// [text] for search: lower case, without diacritics. Only for search: in answers they
  /// matter.
  static String plain(String text) => text
      .toLowerCase()
      // After the lower case: it can split a letter into a plain one and a mark.
      .replaceAll(RegExp('[\u0300-\u036F]'), '')
      .split('')
      .map((letter) => _plainLetters[letter] ?? letter)
      .join();

  /// shortcut: only the letters used in `languages.json`, because Dart cannot decompose
  /// them; a test fails when the file gets a new one.
  static const _plainLetters = {
    'à': 'a',
    'â': 'a',
    'å': 'a',
    'ă': 'a',
    'ç': 'c',
    'č': 'c',
    'ê': 'e',
    'ế': 'e',
    'ệ': 'e',
    'í': 'i',
    'ñ': 'n',
    'š': 's',
    'ü': 'u',
    'ų': 'u',
    'ά': 'α',
    'ё': 'е',
    'й': 'и',
    'ӣ': 'и',
    'ї': 'і',
  };

  Language? _find(String code) => all.where((l) => l.code == code).firstOrNull;
}
