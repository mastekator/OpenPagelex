import 'dart:convert';

import '../data/models.dart';
import '../study/answer_check.dart';
import '../study/find_words.dart';

/// [title] is empty if the AI did not give one. [text] and [translation] are made of [sentences].
/// [dialogue] is null for a story, and also if it is not clear who the two people are and who of them
/// says each line.
typedef TextAnswer = ({
  String title,
  String text,
  String translation,
  List<Sentence> sentences,
  Dialogue? dialogue,
});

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

/// The state of an answer that Google makes in the background. [content] is what the model wrote,
/// [errors] are the codes of what went wrong, in lower case.
typedef Interaction = ({
  String id,
  String status,
  String content,
  String errors,
});

extension InteractionProgress on Interaction {
  bool get isInProgress => status == 'in_progress';
}

/// Null if [body] is something else.
Interaction? parseInteraction(String body) {
  if (decodeJson(body)
      case {'id': final String id, 'status': final String status} && final json
      when id.isNotEmpty) {
    final content = StringBuffer();
    if (json case {'steps': final List<Object?> steps}) {
      for (final step in steps) {
        if (step case {
          'type': 'model_output',
          'content': final List<Object?> items,
        }) {
          for (final item in items) {
            if (item case {'type': 'text', 'text': final String text}) {
              content.write(text);
            }
          }
        }
      }
    }
    final errors = [
      if (json case {'errors': final List<Object?> list})
        for (final error in list)
          if (error case {'code': final String code}) code.toLowerCase(),
    ];
    return (
      id: id,
      status: status,
      content: '$content',
      errors: errors.join(' '),
    );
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

/// Returns null unless every sentence and its translation are whole. A missing title or wrong
/// numbers of words are not an error: the request has already spent the limit.
///
/// [words] are in the order of their numbers, which start from 1. Every part of a series is a
/// text, however many have come. Otherwise several parts are one text. A dialogue has the same names
/// in all parts.
List<TextAnswer>? parseText(
  Completion completion,
  List<Item> words, {
  bool isSeries = false,
  TextKind kind = TextKind.story,
}) {
  if (completion.isCut) return null;
  if (decodeJson(completion.content)
      case {'parts': final List<Object?> parts} && final answer
      when parts.isNotEmpty) {
    final people = kind == TextKind.dialogue ? answer['names'] : null;
    final (woman, man) = people is Map<String, Object?>
        ? (_text(people['woman']), _text(people['man']))
        : ('', '');
    final names = [
      for (final name in [woman, man])
        if (name.isNotEmpty) name,
    ];
    final terms = [for (final word in words) word.term];
    final texts = <({String title, List<Sentence> sentences})>[];
    for (final part in parts) {
      if (part is! Map<String, Object?>) return null;
      final lines = part['lines'];
      if (lines is! List<Object?>) return null;
      if (isSeries || texts.isEmpty) {
        texts.add((title: _text(part['title']), sentences: []));
      }
      final sentences = texts.last.sentences;
      final before = sentences.length;
      for (final paragraph in lines) {
        if (paragraph
            case {'sentences': final List<Object?> list} && final fields) {
          final speaker = kind == TextKind.dialogue
              ? Speaker.values.asNameMap()[fields['speaker']]
              : null;
          final line = sentences.isEmpty ? 0 : sentences.last.line + 1;
          for (final json in list) {
            final sentence = _sentence(
              json,
              line,
              speaker,
              words,
              terms,
              names,
            );
            if (sentence.body.isEmpty != sentence.translation.isEmpty) {
              return null;
            }
            if (sentence.body.isNotEmpty) sentences.add(sentence);
          }
        } else {
          return null;
        }
      }
      if (sentences.length == before) return null;
    }
    return [
      for (final (:title, :sentences) in texts)
        (
          title: title,
          text: _join(sentences, (sentence) => sentence.body),
          translation: _join(sentences, (sentence) => sentence.translation),
          sentences: sentences,
          dialogue: _dialogue(woman, man, sentences),
        ),
    ];
  }
  return null;
}

/// Null unless there are two people with different names, both of them talk, and every line is said by
/// one of them.
Dialogue? _dialogue(String woman, String man, List<Sentence> sentences) {
  final speakers = <Speaker>[];
  for (final (i, Sentence(:line, :speaker)) in sentences.indexed) {
    if (speaker == null) return null;
    if (i == 0 || line != sentences[i - 1].line) speakers.add(speaker);
  }
  final isClear =
      woman.isNotEmpty &&
      man.isNotEmpty &&
      woman != man &&
      speakers.toSet().length == Speaker.values.length;
  return isClear ? (woman: woman, man: man, speakers: speakers) : null;
}

/// What is missing is empty. A word that is not in the sentence is not marked.
Sentence _sentence(
  Object? json,
  int line,
  Speaker? speaker,
  List<Item> words,
  List<String> terms,
  List<String> names,
) {
  final fields = json is Map<String, Object?>
      ? json
      : const <String, Object?>{};
  final body = _text(fields['text']);
  final numbers = fields['words'];
  final marked = numbers is List<Object?> ? numbers.toSet() : const <Object?>{};
  final found = {
    for (final place in findWords(body, terms, names: names)) ...place.words,
  };
  return Sentence(
    line: line,
    speaker: speaker,
    body: body,
    translation: _text(fields['translation']),
    words: [
      for (final (i, word) in words.indexed)
        if (marked.contains(i + 1) && found.contains(i)) word,
    ],
  );
}

String _join(List<Sentence> sentences, String Function(Sentence) textOf) {
  final text = StringBuffer(textOf(sentences.first));
  for (var i = 1; i < sentences.length; i++) {
    final before = sentences[i - 1], sentence = sentences[i];
    if (sentence.line != before.line) {
      text.write('\n');
    } else if (!_needsNoSpace.hasMatch(textOf(before))) {
      text.write(' ');
    }
    text.write(textOf(sentence));
  }
  return '$text';
}

/// The end of a Chinese or Japanese sentence. The marks decide, not the language: Thai, for
/// one, has no spaces between words but needs them between sentences.
final _needsNoSpace = RegExp(r'[。！？｡][\p{Pe}\p{Pf}"\x27]*$', unicode: true);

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
