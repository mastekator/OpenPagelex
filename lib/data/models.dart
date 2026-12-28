import 'package:characters/characters.dart';

/// Setting names are stored in the database: do not rename them.
///
/// The learning language is not here, see `Store.setLearningLanguage`. AI keys and the voice
/// consent never go into the database, because a backup is a copy of it.
enum Setting {
  interfaceLanguage,
  newPerDay,
  reduceMotion,
  provider,
  model,

  /// Of the cloud voice.
  voiceModel,
  exportedAt,
  aiNoticeSeen,

  /// The tip about audio in a lesson was closed or followed. Not in a backup.
  noVoiceTipSeen,

  /// '0' when the user has turned the sounds of answers off.
  sounds,

  /// A name of [SoundSet].
  soundSet,

  /// '0' when the user has turned the vibration off.
  vibration,
}

/// Folders of `assets/sounds`. The names are also stored in the database: do not rename them.
enum SoundSet { drops, notes }

class Lesson {
  const Lesson({
    required this.id,
    required this.title,
    required this.createdAt,
    required this.itemCount,
    required this.textCount,
  });

  final int id;
  final String title;
  final DateTime createdAt;
  final int itemCount;

  /// Saved texts of the AI.
  final int textCount;
}

/// Photos and words that are not a lesson yet, or not a part of it.
class Draft {
  const Draft({
    required this.id,
    required this.title,
    this.lesson,
    required this.wordCount,
    required this.isManual,
  });

  final int id;

  /// As it was typed or suggested by the AI, may be blank.
  final String title;

  /// The title of the lesson that the words will be added to, with its id.
  final ({int id, String title})? lesson;

  /// Words the AI has found, 0 until the photos are sent, or words entered by hand.
  final int wordCount;

  /// A lesson entered by hand: it has no photos, see `Store.manualDraft`.
  final bool isManual;
}

/// Names, words, translations and notes are one line: replace every match with a space.
final lineBreaks = RegExp(r'\s*[\r\n\u2028\u2029]\s*');

/// What the user enters for a word or an expression.
class ItemInput {
  const ItemInput(this.term, {this.translations = const {}, this.note = ''});

  final String term;

  /// Hint language code to text. A missing language means there is no translation.
  final Map<String, String> translations;
  final String note;
}

/// A word read from the photos, to be checked by the user.
class FoundWord extends ItemInput {
  const FoundWord(
    super.term, {
    required super.translations,
    required super.note,
    required this.otherTranslations,
    required this.doubt,
    this.isOn,
  });

  /// Hint language code to the different translations that came with repeats of the word.
  final Map<String, List<String>> otherTranslations;

  /// Why the AI is not sure about the word, in the main hint language.
  final String? doubt;

  /// Whether to add the word although it is already in a lesson, null until the user decides.
  final bool? isOn;
}

class WordsAnswer {
  const WordsAnswer({
    required this.title,
    required this.words,
    required this.isComplete,
  });

  /// Empty if the AI did not suggest one.
  final String title;
  final List<FoundWord> words;

  /// False if a part of the answer was cut off or could not be used.
  final bool isComplete;
}

class Item extends ItemInput {
  const Item(
    super.term, {
    required this.id,
    required super.translations,
    required super.note,
  });

  final int id;
}

/// How long a text of the AI is. The names are stored in the database: do not rename them.
enum TextLength {
  short(80),
  medium(200);

  const TextLength(this.words);

  final int words;
}

/// A sentence of a text of the AI.
class Sentence {
  const Sentence({
    required this.line,
    this.speaker,
    required this.body,
    required this.translation,
    this.words = const [],
  });

  /// Which line of the text it is in, from 0: a paragraph of a story or a reply of a dialogue.
  final int line;

  /// Null in a story.
  final Speaker? speaker;
  final String body;
  final String translation;

  /// Words that are here in the meaning that was sent, as they were then.
  final List<Item> words;
}

/// Who says a line of a dialogue. The names are stored in the database: do not rename them.
enum Speaker { woman, man }

/// A paragraph of a story, which has no [speaker], or what one of the two says in a dialogue.
typedef TextLine = ({Speaker? speaker, String text});

/// The names of the two people of a dialogue, and who says each line of its text. The names are not
/// in the lines.
typedef Dialogue = ({String woman, String man, List<Speaker> speakers});

enum TextKind { story, dialogue }

/// Where a text stands in its series: the number of the series in the lesson, the number of the
/// part from 1, and how many parts there were when the series was saved.
typedef SeriesPart = ({int series, int number, int count});

/// A text that the AI has written with the words of a lesson.
class LessonText {
  const LessonText({
    this.id,
    required this.title,
    required this.body,
    required this.translation,
    required this.translationLanguage,
    required this.length,
    required this.used,
    required this.total,
    this.dialogue,
    this.part,
    this.sentences = const [],
  });

  /// Null until the text is saved.
  final int? id;

  /// In the learning language. Empty if the AI did not give one, see [name].
  final String title;
  final String body;
  final String translation;

  /// The code of the language that was the main one when the text was written.
  final String translationLanguage;
  final TextLength length;

  /// How many words of the lesson were in the text when it was written, and how many were sent.
  final int used, total;

  /// Null for a story.
  final Dialogue? dialogue;

  /// Only for a saved part of a series. The numbers stay when other parts are deleted.
  final SeriesPart? part;

  /// Only for saving a new text: `Store.texts` does not read them, so an empty list does not mean
  /// that the text has none.
  final List<Sentence> sentences;

  TextKind get kind => dialogue == null ? TextKind.story : TextKind.dialogue;

  /// See `findWords`. Empty for a story.
  List<String> get names => switch (dialogue) {
    null => const [],
    (:final woman, :final man, speakers: _) => [woman, man],
  };

  /// Who says the [line] of the text, null in a story.
  String? speakerOf(int line) => switch (dialogue) {
    null => null,
    (:final woman, :final man, :final speakers) => switch (speakers[line]) {
      Speaker.woman => woman,
      Speaker.man => man,
    },
  };

  /// The title, or the beginning of the text instead of it.
  String get name {
    if (title.isNotEmpty) return title;
    final start = body.replaceAll(lineBreaks, ' ').characters;
    return start.length <= 40 ? start.string : '${start.take(40)}…';
  }

  /// What a voice reads.
  List<TextLine> get lines => [
    for (final (i, line) in body.trim().split(lineBreaks).indexed)
      (speaker: dialogue?.speakers[i], text: line),
  ];

  LessonText withId(int id) => LessonText(
    id: id,
    title: title,
    body: body,
    translation: translation,
    translationLanguage: translationLanguage,
    length: length,
    used: used,
    total: total,
    dialogue: dialogue,
    part: part,
    sentences: sentences,
  );
}

/// What is asked about a word. The names are stored in the database: do not rename them.
enum Direction {
  /// The word is shown, its translation is the answer.
  recognize,

  /// The translation is shown, the word is the answer.
  recall,

  /// The word is only heard, its translation is the answer.
  listen,
}

/// When a card comes back. Days are local calendar day numbers, see `dayNumber`.
class Progress {
  const Progress({
    this.step = 0,
    this.streak = 0,
    this.lapsed = false,
    this.dueOn,
    this.introducedOn,
    this.lastOn,
    this.wrongOn,
  });

  /// Place on the ladder of intervals, 0 is before the first right answer.
  final int step;

  /// Right answers in a row, each on its own day.
  final int streak;

  /// Answered wrong and not yet right after that.
  final bool lapsed;
  final int? dueOn;

  /// The day of the first answer, null for a new card.
  final int? introducedOn;
  final int? lastOn;

  /// The day of the last mistake, null if there were none.
  final int? wrongOn;
}

/// One question of a review session.
class StudyCard {
  const StudyCard({
    required this.item,
    required this.direction,
    required this.language,
    required this.progress,
    required this.isTyped,
  });

  final Item item;
  final Direction direction;

  /// The hint language of the question and of its options.
  final String language;
  final Progress progress;

  /// The answer is typed instead of being chosen from options.
  final bool isTyped;
}

/// New cards a day until the user changes [Setting.newPerDay].
const defaultNewPerDay = 20;
