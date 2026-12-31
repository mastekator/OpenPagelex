import 'dart:convert';

import '../data/models.dart';
import '../data/sqlite.dart';
import '../data/store.dart';

typedef _Json = Map<String, Object?>;

List<_Json> _list(Object? json) => (json! as List<Object?>).cast();

/// Fills an empty [db] with the lesson, the dialogue and the draft of `site/demo/lesson.json`.
/// [recorded] are the texts that have a recording.
Store demoStore(
  CommonDatabase db,
  String lessonJson, {
  required Iterable<String> recorded,
  required DateTime Function() now,
  required int Function() newId,
}) {
  final data = jsonDecode(lessonJson) as _Json;
  final hints = (data['hints']! as List<Object?>).cast<String>();
  DateTime? past;
  final store = Store(db, now: () => past ?? now(), newId: newId)
    ..setUpLanguages(learning: data['learning']! as String, hints: hints)
    ..setSetting(Setting.interfaceLanguage, 'en');
  _listenOnlyToRecorded(db, recorded);

  Map<String, String> translations(_Json word) => {
    for (final code in hints) code: word[code]! as String,
  };

  final today = now();
  void goBack(int days) =>
      past = DateTime(today.year, today.month, today.day - days, 12);

  final lesson = data['lesson']! as _Json;
  final words = _list(lesson['words']);
  goBack(3);
  final lessonId = store.createLesson(lesson['title']! as String, [
    for (final word in words)
      ItemInput(word['term']! as String, translations: translations(word)),
  ]);
  final items = store.items(lessonId);

  // One right answer yesterday makes a card due today, two make it due later.
  for (final (i, item) in items.indexed) {
    final dueToday = words[i]['today'] as List<Object?>? ?? const [];
    for (final direction in store.cardsOf(item.id).keys) {
      for (final days in dueToday.contains(direction.name) ? [1] : [3, 2]) {
        goBack(days);
        store.answer(
          StudyCard(
            item: item,
            direction: direction,
            language: hints.first,
            progress: const Progress(),
            isTyped: false,
          ),
          correct: true,
          canSpeak: true,
        );
      }
    }
  }
  past = null;

  final dialogue = data['dialogue']! as _Json;
  final sentences = [
    for (final (i, line) in _list(dialogue['lines']).indexed)
      Sentence(
        line: i,
        speaker: Speaker.values.byName(line['who']! as String),
        body: line['text']! as String,
        translation: line[hints.first]! as String,
        words: [
          for (final item in items)
            if ((line['words']! as List<Object?>).contains(item.term)) item,
        ],
      ),
  ];
  store.addText(
    lessonId,
    LessonText(
      title: dialogue['title']! as String,
      body: [for (final it in sentences) it.body].join('\n'),
      translation: [for (final it in sentences) it.translation].join('\n'),
      translationLanguage: hints.first,
      length: TextLength.short,
      used: {for (final it in sentences) ...it.words}.length,
      total: items.length,
      dialogue: (
        woman: dialogue['woman']! as String,
        man: dialogue['man']! as String,
        speakers: [for (final it in sentences) it.speaker!],
      ),
      sentences: sentences,
    ),
  );

  final draft = data['draft']! as _Json;
  store.saveDraftWords(
    store.createDraft(),
    WordsAnswer(
      title: draft['title']! as String,
      isComplete: true,
      words: [
        for (final word in _list(draft['words']))
          FoundWord(
            word['term']! as String,
            translations: translations(word),
            note: '',
            otherTranslations: const {},
            doubt: word['doubt'] as String?,
          ),
      ],
    ),
  );
  return store;
}

/// A word that the visitor has entered or edited has no recording, so it gets no listening card.
/// The app knows nothing of it: on a phone every word can be read aloud.
void _listenOnlyToRecorded(CommonDatabase db, Iterable<String> recorded) {
  db.execute('CREATE TABLE recorded (term TEXT NOT NULL PRIMARY KEY) STRICT');
  for (final term in recorded) {
    db.execute('INSERT INTO recorded VALUES (?)', [term]);
  }
  db.execute('''
CREATE TRIGGER new_card AFTER INSERT ON card
WHEN NEW.direction = 'listen' AND NOT EXISTS (
  SELECT 1 FROM item JOIN recorded USING (term) WHERE item.id = NEW.item_id
)
BEGIN
  DELETE FROM card WHERE item_id = NEW.item_id AND direction = 'listen';
END;

CREATE TRIGGER edited_word AFTER UPDATE OF term ON item
BEGIN
  DELETE FROM card WHERE item_id = NEW.id AND direction = 'listen'
    AND NEW.term NOT IN (SELECT term FROM recorded);
  INSERT OR IGNORE INTO card (item_id, direction)
    SELECT NEW.id, 'listen' WHERE NEW.term IN (SELECT term FROM recorded);
END;
''');
}
