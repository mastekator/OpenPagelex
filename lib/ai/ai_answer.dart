import 'dart:convert';

import '../data/models.dart';
import '../study/answer_check.dart';

/// [title] is empty if the AI did not give one.
typedef TextAnswer = ({String title, String text, String translation});

/// What the model wrote. [isCut] means that it ran out of space.
typedef Completion = ({String content, bool isCut});

/// Takes the model's words out of a Chat Completions response, null if there are none.
Completion? parseCompletion(String body) {
  if (decodeJson(body) case {
    'choices': [final Map<String, Object?> choice, ...],
  }) {
    final isCut = choice['finish_reason'] == 'length';
    if (choice['message'] case {'content': final String content}) {
      return (content: content, isCut: isCut);
    }
    if (isCut) return (content: '', isCut: true);
  }
  return null;
}

/// Keeps every whole word of a cut or partly wrong answer and joins repeats. Returns null if
/// this is not an answer at all.
///
/// [languages] are hint language names, as they were sent, to their codes.
WordsAnswer? parseWords(Completion completion, Map<String, String> languages) {
  final (:content, :isCut) = completion;
  if (!isCut && !content.trimLeft().startsWith('{')) return null;

  var isComplete = !isCut;
  var json = decodeJson(content);
  if (json == null) {
    isComplete = false;
    json = _decodeWholeItems(content) ?? {'items': <Object?>[]};
  }
  if (json is! Map<String, Object?>) return null;
  final items = json['items'];
  if (items is! List<Object?>) return null;

  final words = <String, _WordBuilder>{};
  for (final item in items) {
    final term = item is Map<String, Object?> ? _expression(item['term']) : '';
    final key = normalizeAnswer(term);
    if (item is! Map<String, Object?> || key.isEmpty) {
      isComplete = false;
      continue;
    }
    final word = words.putIfAbsent(key, () => _WordBuilder(term));
    if (!word.add(item, languages)) isComplete = false;
  }
  return WordsAnswer(
    title: _text(json['title']),
    words: [for (final word in words.values) word.build()],
    isComplete: isComplete,
  );
}

/// Returns null unless both the text and its translation are whole. A missing title is not an
/// error: the request has already spent the limit.
TextAnswer? parseText(Completion completion) {
  if (completion.isCut) return null;
  final json = decodeJson(completion.content);
  if (json
      case {'text': final String text, 'translation': final String translation}
      when text.trim().isNotEmpty && translation.trim().isNotEmpty) {
    return (
      title: _text((json as Map<String, Object?>)['title']),
      text: text.trim(),
      translation: translation.trim(),
    );
  }
  return null;
}

class _WordBuilder {
  _WordBuilder(this.term);

  final String term;
  final translations = <String, String>{};
  final otherTranslations = <String, List<String>>{};
  String note = '';
  String? doubt;

  /// Fills what is still missing from [item]. Returns false if a part of it is wrong.
  bool add(Map<String, Object?> item, Map<String, String> languages) {
    final list = item['translations'];
    var isValid =
        list is List<Object?> &&
        item['note'] is String? &&
        item['doubt'] is String?;
    for (final translation in list is List<Object?> ? list : const []) {
      if (translation
          case {'lang': final String name, 'text': final String text}
          when languages.containsKey(name.trim())) {
        _addTranslation(languages[name.trim()]!, _expression(text));
      } else {
        isValid = false;
      }
    }
    if (note.isEmpty) note = _text(item['note']);
    final reason = _text(item['doubt']);
    if (reason.isNotEmpty) doubt ??= reason;
    return isValid;
  }

  void _addTranslation(String language, String text) {
    if (text.isEmpty) return;
    final known = [
      translations.putIfAbsent(language, () => text),
      ...?otherTranslations[language],
    ];
    final meaning = normalizeAnswer(text);
    if (known.any((other) => normalizeAnswer(other) == meaning)) return;
    (otherTranslations[language] ??= []).add(text);
  }

  FoundWord build() => FoundWord(
    term,
    translations: translations,
    note: note,
    otherTranslations: otherTranslations,
    doubt: doubt,
  );
}

/// A long expression often takes two lines in a book.
String _text(Object? value) =>
    value is String ? value.trim().replaceAll(lineBreaks, ' ') : '';

/// A word or a translation without the comma, semicolon or colon that follows it in the book.
String _expression(Object? value) => _text(value).replaceFirst(_separators, '');

/// In every script. After a Greek letter “;” is a question mark, a part of the expression.
/// Looks back only from a “;”: before every character it takes minutes on a long run of spaces.
final _separators = RegExp(
  r'(?:[\s,:،؛、，；：､፣-፦၊]|;(?<!\p{Script=Greek}[\p{M}\s]*;))+$',
  unicode: true,
);

/// Null if [text] is not JSON.
Object? decodeJson(String text) {
  try {
    return jsonDecode(text);
  } on FormatException {
    return null;
  }
}

/// Decodes `{…, "items": [{…}, {…}` up to the last item after which it still makes sense.
Object? _decodeWholeItems(String text) {
  final ends = <int>[];
  var depth = 0;
  var inString = false;
  for (var i = 0; i < text.length; i++) {
    final char = text[i];
    if (inString) {
      if (char == r'\') {
        i++;
      } else if (char == '"') {
        inString = false;
      }
    } else if (char == '"') {
      inString = true;
    } else if (char == '{' || char == '[') {
      depth++;
    } else if (char == '}' || char == ']') {
      depth--;
      // Inside the answer and its list.
      if (char == '}' && depth == 2) ends.add(i + 1);
    }
  }
  for (final end in ends.reversed) {
    final json = decodeJson('${text.substring(0, end)}]}');
    if (json != null) return json;
  }
  return null;
}
