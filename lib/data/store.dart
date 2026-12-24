import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:sqlite3/sqlite3.dart';

import 'models.dart';
import 'schema.dart';

const _learningLanguage = 'learningLanguage';

final _random = Random.secure();

/// 63 random bits, so that records made on different phones never share an id.
int _randomId() => _random.nextInt(1 << 31) << 32 | _random.nextInt(1 << 32);

/// All user data. Every change is one transaction followed by one notification.
class Store extends ChangeNotifier {
  /// Takes over [db] and closes it in [dispose], or right away if the file cannot be used.
  Store(this._db, {required this._now, this._newId = _randomId}) {
    try {
      migrate(_db);
    } catch (_) {
      _db.close();
      rethrow;
    }
  }

  final Database _db;
  final DateTime Function() _now;
  final int Function() _newId;

  @override
  void dispose() {
    _db.close();
    super.dispose();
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

  // Hint languages

  /// Language codes in the user's order, the first one is the main one.
  List<String> get hintLanguages => [
    for (final row in _db.select(
      'SELECT code FROM hint_language ORDER BY position',
    ))
      row['code'] as String,
  ];

  void addHintLanguage(String code) => _write(() {
    _db.execute(
      'INSERT INTO hint_language (code, position) '
      'SELECT ?, coalesce(max(position) + 1, 0) FROM hint_language',
      [code],
    );
  });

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
      '(SELECT count(*) FROM item WHERE lesson_id = lesson.id) AS item_count '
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
      ),
  ];

  /// Returns the id of the new lesson.
  int createLesson(String title, List<ItemInput> items) => _write(() {
    // Later than any other lesson even if the phone clock went back: this is the display order.
    final last = _int('SELECT coalesce(max(created_at), 0) FROM lesson');
    final id = _insertWithId(
      'INSERT INTO lesson (id, title, created_at) VALUES (?, ?, ?)',
      [title.trim(), max(_now().millisecondsSinceEpoch, last + 1)],
    );
    _insertItems(id, items);
    return id;
  });

  void renameLesson(int id, String title) => _write(() {
    _db.execute('UPDATE lesson SET title = ? WHERE id = ?', [title.trim(), id]);
  });

  /// Also deletes its items with their progress, its texts and its draft.
  void deleteLesson(int id) => _write(() {
    _db.execute('DELETE FROM lesson WHERE id = ?', [id]);
  });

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

  void addItems(int lessonId, List<ItemInput> items) =>
      _write(() => _insertItems(lessonId, items));

  /// Replaces the term, the note and all translations. The progress stays.
  void updateItem(int id, ItemInput input) => _write(() {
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

  /// The first lesson that already has each of [terms], ignoring case. New terms are left out.
  Map<String, Lesson> lessonsWithTerms(Iterable<String> terms) {
    final byId = {for (final lesson in lessons()) lesson.id: lesson};
    final byTerm = <String, Lesson>{};
    // Compared in Dart: lower() in SQLite only knows ASCII letters.
    for (final row in _db.select(
      'SELECT term, lesson_id FROM item JOIN lesson ON lesson.id = lesson_id ORDER BY created_at',
    )) {
      byTerm.putIfAbsent(
        _fold(row['term'] as String),
        () => byId[row['lesson_id']]!,
      );
    }
    return {for (final term in terms) term: ?byTerm[_fold(term)]};
  }

  // shortcut: a letter with a separate combining mark differs from the same single-code letter,
  // normalize to NFC when typed answers get the same normalization.
  static String _fold(String term) => term.trim().toLowerCase();

  // Helpers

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

  T _write<T>(T Function() body) {
    final result = inTransaction(_db, body);
    notifyListeners();
    return result;
  }
}
