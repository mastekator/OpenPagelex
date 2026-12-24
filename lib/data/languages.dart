import 'dart:convert';
import 'dart:ui' show Locale, TextDirection;

/// One line of `assets/languages.json`.
class Language {
  const Language({
    required this.code,
    required this.name,
    this.isRtl = false,
    this.names = const {},
  });

  /// BCP 47. It is stored in the database and in backups: never change a released one.
  final String code;

  /// How the language calls itself.
  final String name;
  final bool isRtl;

  /// Interface language code to the name in that language.
  final Map<String, String> names;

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

  /// Languages with [query] in any of their names or in the code, ignoring case.
  Iterable<Language> search(String query) {
    final text = query.trim().toLowerCase();
    return all.where(
      (l) => [
        l.code,
        l.name,
        ...l.names.values,
      ].any((name) => name.toLowerCase().contains(text)),
    );
  }

  Language? _find(String code) => all.where((l) => l.code == code).firstOrNull;
}
