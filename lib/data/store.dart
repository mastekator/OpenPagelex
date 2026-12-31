import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../study/answer_check.dart';
import '../study/exercise.dart';
import '../study/options.dart';
import '../study/schedule.dart';
import '../study/sentence_question.dart';
import '../study/word_level.dart';
import 'disk_full.dart';
import 'models.dart';
import 'schema.dart';
import 'sqlite.dart';

const _learningLanguage = 'learningLanguage';

final _random = Random.secure();

/// 63 random bits, so that records made on different phones never share an id.
int _randomId() => _random.nextInt(1 << 31) << 32 | _random.nextInt(1 << 32);

typedef _Day = ({List<StudyCard> cards, bool needsMoreWords});

/// All user data. Every change is one transaction followed by one notification; the only
/// exceptions are [saveManualDraft] and [saveDraftWords].
class Store extends ChangeNotifier {
  /// Takes over [db] and closes it in [dispose], or right away if the file cannot be used.
  Store(CommonDatabase db, {required this._now, this._newId = _randomId})
    : _db = _migrated(db);

  static CommonDatabase _migrated(CommonDatabase db) {
    try {
      migrate(db);
      return db;
    } catch (_) {
      db.close();
      rethrow;
    }
  }

  CommonDatabase _db;
  final DateTime Function() _now;
  final int Function() _newId;

  @override
  void dispose() {
    _db.close();
    super.dispose();
  }

  // Backup

  /// Writes a copy of all data except drafts and [Setting.noVoiceTipSeen] to [file], which does
  /// not exist yet. Returns the value of [Setting.exportedAt] in the copy; here it changes only
  /// when the copy is safe.
  String exportTo(File file) {
    _db.execute('VACUUM INTO ?', [file.path]);
    final copy = Store(sqlite3.open(file.path), now: _now);
    try {
      final exportedAt = '${_now().millisecondsSinceEpoch}';
      copy._db.execute('DELETE FROM draft');
      // Another phone may have no voice either.
      copy.setSetting(Setting.noVoiceTipSeen, null);
      copy._saveSetting(Setting.exportedAt.name, exportedAt);
      // Deleted rows stay in the file until this.
      copy._db.execute('VACUUM');
      return exportedAt;
    } finally {
      copy.dispose();
    }
  }

  /// How many times all data was replaced. Open screens of the old data make no sense any more.
  int get replacements => _replacements;
  int _replacements = 0;

  /// Replaces all data with [next], a closed database that `Backup` has checked, on the same
  /// disk as this one. After an error the old data is back.
  ///
  /// Without `await` anywhere: no screen may ask a closed database. Listeners delete photos of
  /// drafts for good, so they are told only when there is no way back.
  void replaceWith(File next) {
    final path = _db.select('PRAGMA database_list').first['file'] as String;
    final old = oldDatabase(path);
    _db.close();
    try {
      if (File('$path-journal').existsSync()) {
        throw FileSystemException('The database was not closed', path);
      }
      File(path).renameSync(old.path);
      next.renameSync(path);
      final db = _migrated(sqlite3.open(path));
      try {
        old.deleteSync();
      } catch (_) {
        db.close();
        rethrow;
      }
      _db = db;
    } catch (_) {
      _db = _migrated(openDatabase(path));
      rethrow;
    }
    _replacements++;
    notifyListeners();
  }

  // Settings

  String? setting(Setting setting) => _setting(setting.name);

  /// A null [value] removes the setting.
  void setSetting(Setting setting, String? value) => _write(() {
    if (value == null) {
      _db.execute('DELETE FROM setting WHERE key = ?', [setting.name]);
    } else {
      _saveSetting(setting.name, value);
    }
  });

  int get newPerDay =>
      int.tryParse(setting(Setting.newPerDay) ?? '') ?? defaultNewPerDay;

  /// The switch in the app; the phone may reduce motion too, see `AppScopeData.reduceMotion`.
  bool get reduceMotion => setting(Setting.reduceMotion) == '1';

  bool get hasSounds => setting(Setting.sounds) != '0';

  bool get hasVibration => setting(Setting.vibration) != '0';

  /// Stays the same while the sounds are off.
  SoundSet get soundSet =>
      SoundSet.values.asNameMap()[setting(Setting.soundSet)] ?? SoundSet.drops;

  String? get learningLanguage => _setting(_learningLanguage);

  /// A draft counts as data too: it may already hold words in the current language.
  bool get canChangeLearningLanguage =>
      _int(
        'SELECT EXISTS (SELECT 1 FROM lesson) OR EXISTS (SELECT 1 FROM draft)',
      ) ==
      0;

  void setLearningLanguage(String code) => _write(() {
    if (!canChangeLearningLanguage) {
      throw StateError(
        'The learning language can only change while there are no lessons',
      );
    }
    _saveSetting(_learningLanguage, code);
  });

  /// Finishes the first run: both choices are saved together or not at all.
  void setUpLanguages({required String learning, required List<String> hints}) {
    if (hints.isEmpty || hints.contains(learning)) {
      throw ArgumentError.value(hints, 'hints');
    }
    _write(() {
      _saveSetting(_learningLanguage, learning);
      hints.forEach(_insertHintLanguage);
    });
  }

  // Hint languages

  /// Language codes in the user's order, the first one is the main one.
  List<String> get hintLanguages => [
    for (final row in _db.select(
      'SELECT code FROM hint_language ORDER BY position',
    ))
      row['code'] as String,
  ];

  void addHintLanguage(String code) => _write(() => _insertHintLanguage(code));

  /// Also deletes all translations into this language.
  void removeHintLanguage(String code) => _write(() {
    _db.execute('DELETE FROM hint_language WHERE code = ?', [code]);
    if (hintLanguages.isEmpty) {
      throw StateError('The last hint language cannot be removed');
    }
  });

  /// [codes] are the current hint languages in the new order.
  void reorderHintLanguages(List<String> codes) => _write(() {
    final current = hintLanguages;
    if (codes.length != current.length ||
        !setEquals(codes.toSet(), current.toSet())) {
      throw ArgumentError.value(
        codes,
        'codes',
        'must be the current hint languages',
      );
    }
    // In place: deleting or replacing a row would cascade to its translations.
    for (final (position, code) in codes.indexed) {
      _db.execute('UPDATE hint_language SET position = ? WHERE code = ?', [
        position,
        code,
      ]);
    }
  });

  // Lessons

  /// In the order they were added.
  List<Lesson> lessons() => [
    for (final row in _db.select(
      'SELECT id, title, created_at, '
      '(SELECT count(*) FROM item WHERE lesson_id = lesson.id) AS item_count, '
      '(SELECT count(*) FROM lesson_text WHERE lesson_id = lesson.id) AS text_count '
      'FROM lesson ORDER BY created_at',
    ))
      Lesson(
        id: row['id'] as int,
        title: row['title'] as String,
        createdAt: DateTime.fromMillisecondsSinceEpoch(
          row['created_at'] as int,
          isUtc: true,
        ),
        itemCount: row['item_count'] as int,
        textCount: row['text_count'] as int,
      ),
  ];

  /// Returns the id of the new lesson. It takes the place of the draft with [draftId].
  int createLesson(String title, List<ItemInput> items, {int? draftId}) =>
      _write(() {
        // Later than any other lesson even if the phone clock went back: this is the display order.
        final last = _int('SELECT coalesce(max(created_at), 0) FROM lesson');
        final id = _insertWithId(
          'INSERT INTO lesson (id, title, created_at) VALUES (?, ?, ?)',
          [title.trim(), max(_now().millisecondsSinceEpoch, last + 1)],
        );
        _insertItems(id, items);
        if (draftId != null) _deleteDraft(draftId);
        return id;
      });

  void renameLesson(int id, String title) => _write(() {
    _db.execute('UPDATE lesson SET title = ? WHERE id = ?', [title.trim(), id]);
  });

  /// Also deletes its items with their progress, its texts and its draft.
  void deleteLesson(int id) => _write(() {
    _db.execute('DELETE FROM lesson WHERE id = ?', [id]);
  });

  // Drafts

  /// In the order they were added.
  List<Draft> drafts() => [
    for (final row in _db.select(
      'SELECT draft.id, draft.title, lesson_id, lesson.title AS lesson_title, '
      "json_extract(items, '\$.manual') IS NOT NULL AS is_manual, "
      "coalesce(json_array_length(items, '\$.words'), 0) AS word_count FROM draft "
      'LEFT JOIN lesson ON lesson.id = lesson_id ORDER BY draft.created_at',
    ))
      Draft(
        id: row['id'] as int,
        title: row['title'] as String,
        lesson: row['lesson_id'] == null
            ? null
            : (
                id: row['lesson_id'] as int,
                title: row['lesson_title'] as String,
              ),
        wordCount: row['word_count'] as int,
        isManual: row['is_manual'] == 1,
      ),
  ];

  /// Returns the id of the new draft. Its photos are in `DraftPhotos`.
  int createDraft({int? lessonId}) => _write(
    () => _insertWithId(
      'INSERT INTO draft (id, lesson_id, created_at) VALUES (?, ?, ?)',
      [lessonId, _now().millisecondsSinceEpoch],
    ),
  );

  /// Keeps what the AI has found, with the edits of the user, until it is saved as a lesson.
  /// [notify] is the same as in [saveManualDraft].
  void saveDraftWords(int id, WordsAnswer answer, {bool notify = true}) =>
      _write(notify: notify, () {
        _db.execute('UPDATE draft SET title = ?, items = ? WHERE id = ?', [
          answer.title,
          jsonEncode({
            'isComplete': answer.isComplete,
            'words': [
              for (final word in answer.words)
                {
                  ..._wordJson(word),
                  'otherTranslations': word.otherTranslations,
                  'doubt': word.doubt,
                  'isOn': word.isOn,
                },
            ],
          }),
          id,
        ]);
      });

  Map<String, Object?> _wordJson(ItemInput word) => {
    'term': word.term,
    'translations': word.translations,
    'note': word.note,
  };

  /// Null if the draft has no words of the AI.
  WordsAnswer? draftWords(int id) {
    final row = _db.select('SELECT title, items FROM draft WHERE id = ?', [
      id,
    ]).firstOrNull;
    if (row == null) return null;
    if (jsonDecode(row['items'] as String) case {
      'isComplete': final bool isComplete,
      'words': final List<Object?> words,
    }) {
      return WordsAnswer(
        title: row['title'] as String,
        isComplete: isComplete,
        words: [
          for (final word in words.cast<Map<String, Object?>>())
            FoundWord(
              word['term']! as String,
              translations: (word['translations']! as Map).cast(),
              otherTranslations: {
                for (final MapEntry(:key, :value)
                    in (word['otherTranslations']! as Map).entries)
                  key as String: (value as List).cast(),
              },
              note: word['note']! as String,
              doubt: word['doubt'] as String?,
              isOn: word['isOn'] as bool?,
            ),
        ],
      );
    }
    return null;
  }

  /// Keeps what the user has entered for a new lesson until it is saved. Returns the id of the
  /// draft: a null [id] makes a new one. Nothing entered means no draft, then it is null.
  ///
  /// Without [notify] listeners do not hear of the new text: it is saved on every letter, and
  /// they count the whole day again each time. They always hear that a draft is deleted.
  int? saveManualDraft(
    int? id,
    String title,
    List<ItemInput> words, {
    bool notify = true,
  }) {
    if (title.trim().isEmpty && words.isEmpty) {
      if (id != null) deleteDraft(id);
      return null;
    }
    final items = jsonEncode({
      'manual': true,
      'words': [for (final word in words) _wordJson(word)],
    });
    return _write(notify: notify, () {
      if (id == null) {
        return _insertWithId(
          'INSERT INTO draft (id, title, items, created_at) VALUES (?, ?, ?, ?)',
          [title, items, _now().millisecondsSinceEpoch],
        );
      }
      _db.execute('UPDATE draft SET title = ?, items = ? WHERE id = ?', [
        title,
        items,
        id,
      ]);
      return id;
    });
  }

  /// Null if the draft was not entered by hand.
  ({String title, List<ItemInput> words})? manualDraft(int id) {
    final row = _db.select('SELECT title, items FROM draft WHERE id = ?', [
      id,
    ]).firstOrNull;
    if (row == null) return null;
    if (jsonDecode(row['items'] as String) case {
      'manual': true,
      'words': final List<Object?> words,
    }) {
      return (
        title: row['title'] as String,
        words: [
          for (final word in words.cast<Map<String, Object?>>())
            ItemInput(
              word['term']! as String,
              translations: (word['translations']! as Map).cast(),
              note: word['note']! as String,
            ),
        ],
      );
    }
    return null;
  }

  void deleteDraft(int id) => _write(() => _deleteDraft(id));

  void _deleteDraft(int id) =>
      _db.execute('DELETE FROM draft WHERE id = ?', [id]);

  // Items

  List<Item> items(int lessonId) {
    final translations = <int, Map<String, String>>{};
    for (final row in _db.select(
      'SELECT item_id, lang, text FROM translation '
      'JOIN item ON item.id = item_id WHERE lesson_id = ?',
      [lessonId],
    )) {
      (translations[row['item_id'] as int] ??= {})[row['lang'] as String] =
          row['text'] as String;
    }
    return [
      for (final row in _db.select(
        'SELECT id, term, note FROM item WHERE lesson_id = ? ORDER BY position',
        [lessonId],
      ))
        Item(
          row['term'] as String,
          id: row['id'] as int,
          translations: translations[row['id']] ?? const {},
          note: row['note'] as String,
        ),
    ];
  }

  /// Every word of all lessons by its id.
  Map<int, String> terms() => {
    for (final row in _db.select('SELECT id, term FROM item'))
      row['id'] as int: row['term'] as String,
  };

  /// The words take the place of the draft with [draftId].
  void addItems(int lessonId, List<ItemInput> items, {int? draftId}) =>
      _write(() {
        _insertItems(lessonId, items);
        if (draftId != null) _deleteDraft(draftId);
      });

  /// Replaces the term, the note and all translations. The progress stays.
  ///
  /// The word is no longer marked in the texts where it had another spelling or meaning.
  void updateItem(int id, ItemInput input) => _write(() {
    final term = _db.select('SELECT term FROM item WHERE id = ?', [
      id,
    ]).firstOrNull?['term'];
    final translations = {
      for (final row in _db.select(
        'SELECT lang, text FROM translation WHERE item_id = ?',
        [id],
      ))
        row['lang']: row['text'] as String,
    };
    if (!_isSame(term as String?, input.term)) {
      _db.execute('DELETE FROM sentence_word WHERE item_id = ?', [id]);
    }
    for (final lang in hintLanguages) {
      if (_isSame(translations[lang], input.translations[lang])) continue;
      _db.execute(
        'DELETE FROM sentence_word WHERE item_id = ? AND text_id IN '
        '(SELECT id FROM lesson_text WHERE translation_lang = ?)',
        [id, lang],
      );
    }
    _db.execute('UPDATE item SET term = ?, note = ? WHERE id = ?', [
      input.term.trim(),
      input.note.trim(),
      id,
    ]);
    _db.execute('DELETE FROM translation WHERE item_id = ?', [id]);
    _insertTranslations(id, input.translations);
  });

  /// Also deletes its translations, cards and answers.
  void deleteItem(int id) => _write(() {
    _db.execute('DELETE FROM item WHERE id = ?', [id]);
  });

  /// The first lesson that already has each of [terms], compared as answers are. New terms are left out.
  Map<String, Lesson> lessonsWithTerms(Iterable<String> terms) {
    final byId = {for (final lesson in lessons()) lesson.id: lesson};
    final byTerm = <String, Lesson>{};
    for (final row in _db.select(
      'SELECT term, lesson_id FROM item JOIN lesson ON lesson.id = lesson_id ORDER BY created_at',
    )) {
      byTerm.putIfAbsent(
        normalizeAnswer(row['term'] as String),
        () => byId[row['lesson_id']]!,
      );
    }
    return {for (final term in terms) term: ?byTerm[normalizeAnswer(term)]};
  }

  // Texts of the AI

  /// In the order they were added.
  List<LessonText> texts(int lessonId) {
    final speakers = <int, List<Speaker>>{};
    for (final row in _db.select(
      'SELECT DISTINCT text_id, line, speaker '
      'FROM sentence JOIN lesson_text ON id = text_id '
      'WHERE lesson_id = ? AND speaker IS NOT NULL ORDER BY text_id, line',
      [lessonId],
    )) {
      (speakers[row['text_id'] as int] ??= []).add(
        Speaker.values.byName(row['speaker'] as String),
      );
    }
    return [
      for (final row in _db.select(
        'SELECT * FROM lesson_text WHERE lesson_id = ? ORDER BY created_at',
        [lessonId],
      ))
        LessonText(
          id: row['id'] as int,
          title: row['title'] as String,
          body: row['body'] as String,
          translation: row['translation'] as String,
          translationLanguage: row['translation_lang'] as String,
          length: TextLength.values.byName(row['length'] as String),
          used: row['used'] as int,
          total: row['total'] as int,
          dialogue: row['woman'] == null
              ? null
              : (
                  woman: row['woman'] as String,
                  man: row['man'] as String,
                  speakers: speakers[row['id']]!,
                ),
          part: row['series'] == null
              ? null
              : (
                  series: row['series'] as int,
                  number: row['part'] as int,
                  count: row['parts'] as int,
                ),
        ),
    ];
  }

  /// The ids of the texts of all lessons.
  Set<int> textIds() => {
    for (final row in _db.select('SELECT id FROM lesson_text'))
      row['id'] as int,
  };

  /// Returns the id of the saved text. A word that has changed since it was sent is not marked.
  int addText(int lessonId, LessonText text) =>
      _write(() => _insertText(lessonId, text));

  /// Saves all [parts] of a series in their order, or none of them.
  void addSeries(int lessonId, List<LessonText> parts) => _write(() {
    final series =
        1 +
        _int(
          'SELECT coalesce(max(series), 0) FROM lesson_text WHERE lesson_id = ?',
          [lessonId],
        );
    for (final (i, part) in parts.indexed) {
      final id = _insertText(lessonId, part);
      _db.execute(
        'UPDATE lesson_text SET series = ?, part = ?, parts = ? WHERE id = ?',
        [series, i + 1, parts.length, id],
      );
    }
  });

  /// Whether a review can take a sentence from a text of the lesson: older texts have none.
  bool hasSentences(int lessonId) => _db.select(
    'SELECT 1 FROM sentence JOIN lesson_text ON id = text_id '
    'WHERE lesson_id = ? LIMIT 1',
    [lessonId],
  ).isNotEmpty;

  /// Whether to suggest writing texts for the lesson: no review can take a sentence from it yet, and
  /// the user has not refused.
  bool offersTexts(int lessonId) =>
      !hasSentences(lessonId) &&
      _int('SELECT texts_declined FROM lesson WHERE id = ?', [lessonId]) == 0;

  /// Texts for the lesson are never suggested again.
  void declineTexts(int lessonId) => _write(() {
    _db.execute('UPDATE lesson SET texts_declined = 1 WHERE id = ?', [
      lessonId,
    ]);
  });

  /// Whether a word is marked in the text, so a review can ask it in a sentence from there.
  bool isInReview(int textId) => _db.select(
    'SELECT 1 FROM sentence_word WHERE text_id = ? LIMIT 1',
    [textId],
  ).isNotEmpty;

  /// Inside a transaction.
  int _insertText(int lessonId, LessonText text) {
    // Later than any other text even if the phone clock went back: this is the display order.
    final last = _int('SELECT coalesce(max(created_at), 0) FROM lesson_text');
    final id = _insertWithId(
      'INSERT INTO lesson_text (id, lesson_id, title, body, translation, '
      'translation_lang, length, used, total, woman, man, created_at) '
      'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
      [
        lessonId,
        text.title,
        text.body,
        text.translation,
        text.translationLanguage,
        text.length.name,
        text.used,
        text.total,
        text.dialogue?.woman,
        text.dialogue?.man,
        max(_now().millisecondsSinceEpoch, last + 1),
      ],
    );
    final lang = text.translationLanguage;
    final saved = {for (final item in items(lessonId)) item.id: item};
    for (final (position, sentence) in text.sentences.indexed) {
      _db.execute(
        'INSERT INTO sentence '
        '(text_id, position, line, speaker, body, translation) '
        'VALUES (?, ?, ?, ?, ?, ?)',
        [
          id,
          position,
          sentence.line,
          sentence.speaker?.name,
          sentence.body,
          sentence.translation,
        ],
      );
      for (final sent in sentence.words) {
        final item = saved[sent.id];
        if (item == null ||
            !_isSame(item.term, sent.term) ||
            !_isSame(item.translations[lang], sent.translations[lang])) {
          continue;
        }
        _db.execute(
          'INSERT INTO sentence_word (item_id, text_id, position) '
          'VALUES (?, ?, ?)',
          [item.id, id, position],
        );
      }
    }
    return id;
  }

  void deleteText(int id) => _write(() {
    _db.execute('DELETE FROM lesson_text WHERE id = ?', [id]);
  });

  // Review

  /// What to review today: every due card, then new ones within the daily limit.
  ///
  /// [canSpeak] tells whether there is any voice, without one there are no listening cards.
  /// [needsMoreWords] is set when there was nothing to review today only because no wrong option
  /// exists. After at least one finished card the day is simply done.
  ({List<StudyCard> cards, bool needsMoreWords}) today({
    required bool canSpeak,
    int? lessonId,
  }) => _cardsOn(dayNumber(_now()), _words(), canSpeak, lessonId: lessonId);

  /// Everything about today at once: [today] with the number of cards that a review of each
  /// lesson has, and `minLeft`, the smallest share of cards left today.
  ///
  /// `done` cards were answered today and do not come back today. `isFinished` is not the same
  /// as having no cards: maybe there are no words yet that could be reviewed.
  ({
    List<StudyCard> cards,
    Map<int, int> byLesson,
    int done,
    double minLeft,
    bool isFinished,
    bool needsMoreWords,
  })
  overview({required bool canSpeak}) {
    final day = dayNumber(_now());
    final words = _words();
    final progress = _progressOn(day);
    final newLeft = _newLeft(day);
    final today = _cardsOn(
      day,
      words,
      canSpeak,
      progress: progress,
      newLeft: newLeft,
    );
    return (
      cards: today.cards,
      byLesson: {
        for (final id in {for (final word in words) word.lessonId})
          id: _cardsOn(
            day,
            words,
            canSpeak,
            lessonId: id,
            progress: progress,
            newLeft: newLeft,
          ).cards.length,
      },
      done: _doneOn(day),
      minLeft: _updateMinLeft(day, words, today, isRequired: false),
      isFinished: _isFinished(words, today),
      needsMoreWords: today.needsMoreWords,
    );
  }

  /// How many cards there will be tomorrow if everything stays as it is now. For one lesson, as
  /// many as its review will have if it goes first: lessons share the limit of new cards.
  int tomorrow({required bool canSpeak, int? lessonId}) => _cardsOn(
    dayNumber(_now()) + 1,
    _words(),
    canSpeak,
    lessonId: lessonId,
  ).cards.length;

  /// How many new cards there are for one more set, not looking further than one above the daily
  /// limit. It makes sense only on a finished day: due cards would count too.
  int moreCards({required bool canSpeak}) => _cardsOn(
    dayNumber(_now()),
    _words(),
    canSpeak,
    newLeft: newPerDay + 1,
  ).cards.length;

  /// Gives a finished day as many new cards as the daily limit allows, or fewer if there are not so
  /// many. Returns false and changes nothing if today is not finished or there is nothing to take.
  bool takeMoreCards({required bool canSpeak}) => _write(() {
    final day = dayNumber(_now());
    final words = _words();
    final today = _cardsOn(day, words, canSpeak);
    final more = _cardsOn(day, words, canSpeak, newLeft: newPerDay);
    if (!_isFinished(words, today) || more.cards.isEmpty) return false;
    // The share of the finished day may have not been saved yet, and the new set needs its row.
    _updateMinLeft(day, words, today);
    _db.execute('UPDATE day SET new_before = ? WHERE day = ?', [
      _startedOn(day),
      day,
    ]);
    _updateMinLeft(day, words, more);
    return true;
  });

  /// The answer to [card] and wrong ones in random order, two to four in total.
  List<Item> options(StudyCard card, Random random) {
    final words = _words();
    return pickOptions(
      words.firstWhere((word) => word.item.id == card.item.id),
      words,
      direction: card.direction,
      language: card.language,
      random: random,
    );
  }

  /// The sentence to ask [card] in. Null for a question without a sentence. Only for a review: an
  /// exercise never has one.
  AskedSentence? sentenceFor(StudyCard card) {
    final id = card.item.id;
    final marked = _db.select(
      'SELECT sentence.body, sentence.translation, translation_lang, woman, man '
      'FROM sentence_word JOIN sentence USING (text_id, position) '
      'JOIN lesson_text ON lesson_text.id = text_id '
      'WHERE item_id = ? ORDER BY created_at, position',
      [id],
    );
    if (marked.isEmpty) return null;
    final lesson = _db.select(
      'SELECT id, term FROM item '
      'WHERE lesson_id = (SELECT lesson_id FROM item WHERE id = ?)',
      [id],
    );
    final languages = hintLanguages;
    final picked = pickSentence(
      [
        for (final row in marked)
          (
            body: row['body'] as String,
            names: [?row['woman'] as String?, ?row['man'] as String?],
          ),
      ],
      terms: [for (final row in lesson) row['term'] as String],
      word: lesson.indexWhere((row) => row['id'] == id),
      direction: card.direction,
      progress: card.progress,
      languages: languages.length,
      today: dayNumber(_now()),
    );
    if (picked == null) return null;
    final row = marked[picked.index];
    final language = row['translation_lang'] as String;
    return (
      body: row['body'] as String,
      places: picked.places,
      translation: languages.contains(language)
          ? row['translation'] as String
          : null,
      translationLanguage: language,
    );
  }

  /// Checks [typed] against [card] and all other words; saves nothing. A heard word is the only
  /// right one: nothing else was asked.
  AnswerCheck check(StudyCard card, String typed) => checkAnswer(
    right: card.item.term,
    typed: typed,
    translation: card.direction == Direction.listen
        ? null
        : card.item.translations[card.language],
    vocabulary: [
      for (final Word(:item) in _words())
        (term: item.term, translation: item.translations[card.language]),
    ],
  );

  /// Saves an answer. [typed] is what the user entered, if the card was typed.
  ///
  /// `again` is the card to show again in this session, or null if it is done for today. `before`
  /// and `after` are the levels of the word. `isFixed`: this answer made up for its last mistake.
  ({StudyCard? again, WordLevel before, WordLevel after, bool isFixed}) answer(
    StudyCard card, {
    required bool correct,
    required bool canSpeak,
    String? typed,
  }) => _write(() {
    final now = _now();
    final day = dayNumber(now);
    final key = [card.item.id, card.direction.name];
    // Not from [card]: it is as old as the queue.
    final cards = _progressByWord('item_id = ?', [card.item.id]).values.single;
    final levelBefore = wordLevel(cards.values);
    final hadMistakes = correct && mistakesOf(card.item.id).isNotEmpty;
    final after = afterAnswer(
      cards[card.direction.name]!,
      correct: correct,
      today: day,
    );
    cards[card.direction.name] = after;
    _db.execute(
      'UPDATE card SET step = ?, streak = ?, lapsed = ?, due_on = ?, introduced_on = ?, '
      'last_on = ?, wrong_on = ? WHERE item_id = ? AND direction = ?',
      [
        after.step,
        after.streak,
        after.lapsed ? 1 : 0,
        after.dueOn,
        after.introducedOn,
        after.lastOn,
        after.wrongOn,
        ...key,
      ],
    );
    _insertWithId(
      'INSERT INTO answer (id, item_id, direction, day, at, correct, typed) '
      'VALUES (?, ?, ?, ?, ?, ?, ?)',
      [...key, day, now.millisecondsSinceEpoch, correct ? 1 : 0, typed],
    );
    final words = _words();
    _updateMinLeft(day, words, _cardsOn(day, words, canSpeak));
    StudyCard? again;
    if (!correct) {
      final word = words.firstWhere((word) => word.item.id == card.item.id);
      again = _studyCard(
        word,
        card.direction,
        hintLanguages,
        after,
        words,
      ).card;
    }
    return (
      again: again,
      before: levelBefore,
      after: wordLevel(cards.values),
      isFixed: hadMistakes && mistakesOf(card.item.id).isEmpty,
    );
  });

  // Exercises

  /// Saves an answer in [exercise]. Cards, levels and review dates stay as they are. Whether it made
  /// up for the last mistake of the word.
  bool answerExercise(
    int itemId,
    Exercise exercise, {
    required bool correct,
  }) => _write(() {
    final now = _now();
    final hadMistakes = correct && mistakesOf(itemId).isNotEmpty;
    _insertWithId(
      'INSERT INTO exercise_answer (id, item_id, exercise, day, at, correct) '
      'VALUES (?, ?, ?, ?, ?, ?)',
      [
        itemId,
        exercise.name,
        dayNumber(now),
        now.millisecondsSinceEpoch,
        correct ? 1 : 0,
      ],
    );
    return hadMistakes && mistakesOf(itemId).isEmpty;
  });

  /// The answers in [exercise] by the id of the word, from the oldest. A word of the lesson that
  /// was not asked is absent.
  Map<int, List<ExerciseAnswer>> exerciseAnswers(
    int lessonId,
    Exercise exercise,
  ) {
    final answers = <int, List<ExerciseAnswer>>{};
    for (final row in _db.select(
      'SELECT item_id, day, at, correct FROM exercise_answer '
      'WHERE item_id IN (SELECT id FROM item WHERE lesson_id = ?) '
      'AND exercise = ? ORDER BY at',
      [lessonId, exercise.name],
    )) {
      (answers[row['item_id'] as int] ??= []).add((
        day: row['day'] as int,
        at: row['at'] as int,
        correct: row['correct'] == 1,
      ));
    }
    return answers;
  }

  /// The words of the lesson that need work, in the order of their list, see [wordsToFix].
  List<WordToFix> toFix(int lessonId) =>
      wordsToFix(items(lessonId), _suspectAnswers('lesson_id = ?', lessonId));

  /// Where a saved word needs work. Empty when it does not.
  Map<AnswerPlace, OpenMistake> mistakesOf(int itemId) =>
      openMistakes(_suspectAnswers('id = ?', itemId)[itemId] ?? const []);

  /// All answers about those words [where] there may be an open mistake, from the oldest, by the id
  /// of the word.
  Map<int, List<PlacedAnswer>> _suspectAnswers(String where, int id) {
    final answers = <int, List<PlacedAnswer>>{};
    // Only the words that may have an open mistake: the whole history is long.
    for (final row in _db.select(
      'WITH word AS (SELECT id FROM item WHERE $where), '
      'suspect AS ('
      'SELECT item_id FROM card '
      'WHERE item_id IN (SELECT id FROM word) AND last_on <= wrong_on '
      'UNION SELECT item_id FROM exercise_answer '
      'WHERE item_id IN (SELECT id FROM word) AND correct = 0) '
      'SELECT item_id, direction AS place, day, at, correct FROM answer '
      'WHERE item_id IN (SELECT item_id FROM suspect) '
      'UNION ALL SELECT item_id, exercise, day, at, correct '
      'FROM exercise_answer WHERE item_id IN (SELECT item_id FROM suspect) '
      'ORDER BY at',
      [id],
    )) {
      (answers[row['item_id'] as int] ??= []).add((
        AnswerPlace.values.byName(row['place'] as String),
        (
          day: row['day'] as int,
          at: row['at'] as int,
          correct: row['correct'] == 1,
        ),
      ));
    }
    return answers;
  }

  // Levels of words

  /// The cards of a saved word.
  Map<Direction, Progress> cardsOf(int itemId) => {
    for (final MapEntry(:key, :value) in _progressByWord('item_id = ?', [
      itemId,
    ]).values.single.entries)
      Direction.values.byName(key): value,
  };

  /// The level of every word of the lesson by its id.
  Map<int, WordLevel> wordLevels(int lessonId) => {
    for (final MapEntry(:key, :value) in _progressByWord(
      'item_id IN (SELECT id FROM item WHERE lesson_id = ?)',
      [lessonId],
    ).entries)
      key: wordLevel(value.values),
  };

  /// How many words each lesson has on every level, by its id. A lesson without words has zeros.
  Map<int, Map<WordLevel, int>> lessonLevels() {
    final counts = {
      for (final row in _db.select('SELECT id FROM lesson'))
        row['id'] as int: {for (final level in WordLevel.values) level: 0},
    };
    final cards = _progressByWord('TRUE');
    for (final row in _db.select('SELECT id, lesson_id FROM item')) {
      final level = wordLevel(cards[row['id']]!.values);
      counts[row['lesson_id']]!.update(level, (count) => count + 1);
    }
    return counts;
  }

  /// How many words are on a higher level now than they were when the day began.
  int grownToday() {
    final day = dayNumber(_now());
    const isAnswered =
        'item_id IN (SELECT item_id FROM card WHERE last_on = ?)';
    final morning = <(int, String), Progress>{};
    for (final row in _db.select(
      'SELECT item_id, direction, day, correct FROM answer '
      'WHERE $isAnswered AND day < ? ORDER BY at',
      [day, day],
    )) {
      final key = (row['item_id'] as int, row['direction'] as String);
      morning[key] = afterAnswer(
        morning[key] ?? const Progress(),
        correct: row['correct'] == 1,
        today: row['day'] as int,
      );
    }
    var grown = 0;
    for (final MapEntry(key: id, value: cards) in _progressByWord(isAnswered, [
      day,
    ]).entries) {
      final before = wordLevel([
        for (final MapEntry(key: direction, value: current) in cards.entries)
          current.lastOn == day
              ? morning[(id, direction)] ?? const Progress()
              : current,
      ]);
      if (wordLevel(cards.values).index > before.index) grown++;
    }
    return grown;
  }

  // Helpers

  /// All words in the order of lessons.
  List<Word> _words() {
    final translations = <int, Map<String, String>>{};
    for (final row in _db.select(
      'SELECT item_id, lang, text FROM translation',
    )) {
      (translations[row['item_id'] as int] ??= {})[row['lang'] as String] =
          row['text'] as String;
    }
    return [
      for (final row in _db.select(
        'SELECT item.id, lesson_id, term, note FROM item '
        'JOIN lesson ON lesson.id = lesson_id ORDER BY created_at, position',
      ))
        Word(
          Item(
            row['term'] as String,
            id: row['id'] as int,
            translations: translations[row['id']] ?? const {},
            note: row['note'] as String,
          ),
          lessonId: row['lesson_id'] as int,
        ),
    ];
  }

  /// New cards and those that are due on [day], by the word and the direction.
  Map<(int, String), Progress> _progressOn(int day) => {
    for (final row in _db.select(
      'SELECT * FROM card WHERE introduced_on IS NULL OR due_on <= ?',
      [day],
    ))
      (row['item_id'] as int, row['direction'] as String): _progress(row),
  };

  /// [progress] is [_progressOn] the same [day], if it is known already. [newLeft] is how many new
  /// cards to take at most, by default what the limit still allows.
  _Day _cardsOn(
    int day,
    List<Word> words,
    bool canSpeak, {
    int? lessonId,
    Map<(int, String), Progress>? progress,
    int? newLeft,
  }) {
    progress ??= _progressOn(day);
    var left = newLeft ?? _newLeft(day);
    final languages = hintLanguages;
    final cards = <StudyCard>[];
    var isWaiting = false;
    for (final word in words) {
      if (lessonId != null && word.lessonId != lessonId) continue;
      for (final direction in Direction.values) {
        final before = progress[(word.item.id, direction.name)];
        if (before == null) continue;
        final isNew = before.introducedOn == null;
        if (isNew && left <= 0) continue;
        if (direction == Direction.listen && !canSpeak) continue;
        final (:card, :isTranslated) = _studyCard(
          word,
          direction,
          languages,
          before,
          words,
        );
        if (card == null) {
          isWaiting |= isTranslated;
          continue;
        }
        cards.add(card);
        if (isNew) left--;
      }
    }
    return (
      cards: cards,
      needsMoreWords: cards.isEmpty && isWaiting && _doneOn(day, lessonId) == 0,
    );
  }

  /// The card is null if it lacks the needed translation or, when it `isTranslated`, if it has to
  /// wait for more words: there is no wrong option for it in any of [languages].
  ({StudyCard? card, bool isTranslated}) _studyCard(
    Word word,
    Direction direction,
    List<String> languages,
    Progress progress,
    List<Word> words,
  ) {
    final asked = questionLanguages(
      word.item,
      direction,
      languages,
      streak: progress.streak,
    );
    final isRecall = direction == Direction.recall;
    var isTyped = isRecall && progress.streak >= typingStreak;
    var language = isTyped
        ? asked.firstOrNull
        : asked
              .where(
                (code) =>
                    words.any((other) => isWrongOption(word, other, code)),
              )
              .firstOrNull;
    // Typed again after a mistake, otherwise it would never be corrected.
    if (language == null && isRecall && progress.lapsed) {
      language = asked.firstOrNull;
      isTyped = true;
    }
    return (
      card: language == null
          ? null
          : StudyCard(
              item: word.item,
              direction: direction,
              language: language,
              progress: progress,
              isTyped: isTyped,
            ),
      isTranslated: asked.isNotEmpty,
    );
  }

  /// Nothing to review is not a finished day while there are no words that could be reviewed.
  bool _isFinished(List<Word> words, _Day today) =>
      today.cards.isEmpty &&
      !today.needsMoreWords &&
      words.any((word) => word.item.translations.isNotEmpty);

  /// The smallest share of cards left on [day], from 1 to 0. It grows only when cards appear after
  /// it was 0: they are a new set, which starts from 1 and does not count what was done before.
  ///
  /// Saves a changed share without a notification: screens read it while they are being built.
  /// If the share is not [isRequired] to be saved, one that cannot be is only returned. Never so
  /// inside a transaction: SQLite may have undone all of it.
  double _updateMinLeft(
    int day,
    List<Word> words,
    _Day today, {
    bool isRequired = true,
  }) {
    final row = _db.select('SELECT * FROM day WHERE day = ?', [
      day,
    ]).firstOrNull;
    final saved = row?['min_left'] as double? ?? 1;
    final cards = today.cards;
    final isFinished = _isFinished(words, today);
    if (cards.isEmpty && !isFinished) return saved;

    final isNewSet = saved == 0 && !isFinished;
    final done = _doneOn(day);
    final doneBefore = isNewSet ? done : row?['done_before'] as int? ?? 0;
    // Deleted words may leave fewer done cards than there were before the set.
    final left = isFinished
        ? 0.0
        : cards.length / (cards.length + max(0, done - doneBefore));
    if (left >= saved && !isNewSet) return saved;
    try {
      _db.execute(
        'INSERT INTO day (day, min_left, done_before) VALUES (?, ?, ?) '
        'ON CONFLICT (day) DO UPDATE '
        'SET min_left = excluded.min_left, done_before = excluded.done_before',
        [day, left, doneBefore],
      );
    } on SqliteException catch (error, stack) {
      if (isRequired) rethrow;
      isDiskFullFor('the share of the day', error, stack);
    }
    return left;
  }

  /// How many new cards the limit still allows on [day].
  int _newLeft(int day) =>
      // Deleted words may leave fewer started cards than there were before the set.
      newPerDay - max(0, _startedOn(day) - _newBefore(day));

  /// Cards that were new until [day].
  int _startedOn(int day) =>
      _int('SELECT count(*) FROM card WHERE introduced_on = ?', [day]);

  /// How many of them were started before the last set was taken.
  int _newBefore(int day) =>
      _int('SELECT coalesce(max(new_before), 0) FROM day WHERE day = ?', [day]);

  /// Cards answered on [day] that do not come back on it.
  int _doneOn(int day, [int? lessonId]) => _int(
    'SELECT count(*) FROM card WHERE last_on = ?1 AND due_on > ?1 '
    'AND (?2 IS NULL OR item_id IN (SELECT id FROM item WHERE lesson_id = ?2))',
    [day, lessonId],
  );

  Progress _progress(Row row) => Progress(
    step: row['step'] as int,
    streak: row['streak'] as int,
    lapsed: row['lapsed'] == 1,
    dueOn: row['due_on'] as int?,
    introducedOn: row['introduced_on'] as int?,
    lastOn: row['last_on'] as int?,
    wrongOn: row['wrong_on'] as int?,
  );

  /// The cards that match [where], by the id of the word and the direction.
  Map<int, Map<String, Progress>> _progressByWord(
    String where, [
    List<Object?> parameters = const [],
  ]) {
    final words = <int, Map<String, Progress>>{};
    for (final row in _db.select(
      'SELECT * FROM card WHERE $where',
      parameters,
    )) {
      (words[row['item_id'] as int] ??= {})[row['direction'] as String] =
          _progress(row);
    }
    return words;
  }

  void _insertItems(int lessonId, List<ItemInput> items) {
    var position = _int(
      'SELECT coalesce(max(position) + 1, 0) FROM item WHERE lesson_id = ?',
      [lessonId],
    );
    for (final input in items) {
      final id = _insertWithId(
        'INSERT INTO item (id, lesson_id, term, note, position) VALUES (?, ?, ?, ?, ?)',
        [lessonId, input.term.trim(), input.note.trim(), position++],
      );
      _insertTranslations(id, input.translations);
      _db.execute(
        "INSERT INTO card (item_id, direction) VALUES (?1, 'recognize'), (?1, 'recall'), (?1, 'listen')",
        [id],
      );
    }
  }

  /// Whether a word or its translation stays the same in everything that matters. None is empty.
  bool _isSame(String? a, String? b) =>
      normalizeAnswer(a ?? '') == normalizeAnswer(b ?? '');

  /// Skips languages that are no longer hint languages: a draft may outlive one.
  void _insertTranslations(int itemId, Map<String, String> translations) {
    for (final lang in hintLanguages) {
      final text = translations[lang]?.trim() ?? '';
      if (text.isEmpty) continue;
      _db.execute(
        'INSERT INTO translation (item_id, lang, text) VALUES (?, ?, ?)',
        [itemId, lang, text],
      );
    }
  }

  /// [sql] takes the new id as its first parameter, before [values].
  int _insertWithId(String sql, List<Object?> values) {
    while (true) {
      final id = _newId();
      try {
        _db.execute(sql, [id, ...values]);
        return id;
      } on SqliteException catch (e) {
        const taken = SqlExtendedError.SQLITE_CONSTRAINT_PRIMARYKEY;
        if (e.extendedResultCode != taken) rethrow;
      }
    }
  }

  void _insertHintLanguage(String code) => _db.execute(
    'INSERT INTO hint_language (code, position) '
    'SELECT ?, coalesce(max(position) + 1, 0) FROM hint_language',
    [code],
  );

  String? _setting(String key) =>
      _db.select('SELECT value FROM setting WHERE key = ?', [
            key,
          ]).firstOrNull?['value']
          as String?;

  void _saveSetting(String key, String value) => _db.execute(
    'INSERT INTO setting (key, value) VALUES (?, ?) '
    'ON CONFLICT (key) DO UPDATE SET value = excluded.value',
    [key, value],
  );

  int _int(String sql, [List<Object?> parameters = const []]) =>
      _db.select(sql, parameters).single.values.single! as int;

  T _write<T>(T Function() body, {bool notify = true}) {
    final result = inTransaction(_db, body);
    if (notify) notifyListeners();
    return result;
  }
}
