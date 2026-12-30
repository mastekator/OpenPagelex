import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openpagelex/ai/ai_keys.dart';
import 'package:openpagelex/ai/providers.dart';
import 'package:openpagelex/data/backup.dart';
import 'package:openpagelex/data/disk_full.dart';
import 'package:openpagelex/data/models.dart';
import 'package:openpagelex/data/schema.dart';
import 'package:openpagelex/data/store.dart';
import 'package:openpagelex/study/exercise.dart';
import 'package:openpagelex/study/word_level.dart';
import 'package:sqlite3/sqlite3.dart';

import '../helpers.dart';

/// Everything in the file at [path] except what a backup leaves out, row by row.
Map<String, List<String>> _dump(String path) {
  final db = sqlite3.open(path);
  try {
    return {
      for (final table in db.select(
        "SELECT name FROM sqlite_schema WHERE type = 'table' AND name <> 'draft'",
      ))
        table['name'] as String: [
          for (final row in db.select('SELECT * FROM ${table['name']}'))
            if (row.values.first != Setting.exportedAt.name)
              row.values.join('|'),
        ]..sort(),
    };
  } finally {
    db.close();
  }
}

/// Real files whose changes fail from the one number [_failAt] on, or only that one.
base class _FailingFiles extends IOOverrides {
  _FailingFiles(this._failAt, {required this.forever});

  final int _failAt;
  final bool forever;
  int steps = 0;

  void step() {
    final n = steps++;
    if (n == _failAt || forever && n > _failAt) {
      throw const FileSystemException('made up');
    }
  }

  @override
  File createFile(String path) => _FailingFile(this, super.createFile(path));
}

class _FailingFile extends Fake implements File {
  _FailingFile(this._files, this._file);

  final _FailingFiles _files;
  final File _file;

  @override
  String get path => _file.path;

  @override
  bool existsSync() => _file.existsSync();

  @override
  void deleteSync({bool recursive = false}) {
    _files.step();
    _file.deleteSync();
  }

  @override
  File renameSync(String newPath) {
    _files.step();
    return _file.renameSync(newPath);
  }
}

const _dialogue = LessonText(
  title: 'two talk',
  body: 'Blumo.\nArbo.',
  translation: 'Flower.\nTree.',
  translationLanguage: 'yy',
  length: TextLength.short,
  used: 2,
  total: 2,
  dialogue: (woman: 'Ebe', man: 'Nor', speakers: [Speaker.man, Speaker.woman]),
  sentences: [
    Sentence(
      line: 0,
      speaker: Speaker.man,
      body: 'Blumo.',
      translation: 'Flower.',
    ),
    Sentence(
      line: 1,
      speaker: Speaker.woman,
      body: 'Arbo.',
      translation: 'Tree.',
    ),
  ],
);

void main() {
  late Directory folder;
  late String path;
  late Store store;
  late FakeSystemFiles files;
  late Backup backup;

  /// A store in a real file with a row in every table. All words are made up.
  Store fill(String path, {String word = 'blumo'}) {
    final db = sqlite3.open(path);
    final store = Store(db, now: testNow)
      ..setUpLanguages(learning: 'xx', hints: ['yy', 'zz-Aaaa'])
      ..setSetting(Setting.newPerDay, '35')
      ..setSetting(Setting.reduceMotion, '1')
      ..setSetting(Setting.sounds, '0')
      ..setSetting(Setting.soundSet, 'notes')
      ..setSetting(Setting.vibration, '0');
    final lesson = store.createLesson('Lesson 1', [
      ItemInput(word, translations: const {'yy': 'flower'}, note: 'a note'),
      const ItemInput('arbo', translations: {'yy': 'tree', 'zz-Aaaa': 'tri'}),
    ]);
    for (final (i, card)
        in store.today(canSpeak: true).cards.take(3).toList().indexed) {
      store.answer(card, correct: i != 1, canSpeak: true, typed: 'arbbo');
    }
    final [first, second] = store.items(lesson);
    store
      ..answerExercise(first.id, Exercise.spelling, correct: false)
      ..answerExercise(second.id, Exercise.dictation, correct: true);
    store.addText(
      lesson,
      LessonText(
        title: 'a title',
        body: 'a story',
        translation: 'in yy',
        translationLanguage: 'yy',
        length: TextLength.short,
        used: 1,
        total: 2,
        sentences: [
          Sentence(
            line: 0,
            body: 'a story',
            translation: 'in yy',
            words: store.items(lesson),
          ),
        ],
      ),
    );
    store.addSeries(lesson, const [_dialogue]);
    return store;
  }

  setUp(() {
    folder = newFolder();
    path = '${folder.path}/test.db';
    store = fill(path);
    addTearDown(() => store.dispose());
    files = FakeSystemFiles();
    backup = Backup(
      Directory('${folder.path}/backup'),
      store,
      files: files,
      now: testNow,
    );
  });

  /// Saves a backup of [store] in a file and returns its bytes.
  Future<Uint8List> saved() async {
    files.result = true;
    expect(await backup.save(), isTrue);
    return files.sent!;
  }

  void expectNoTraces() => expect(
    [
      for (final file in folder.listSync(recursive: true).whereType<File>())
        file.path,
    ],
    [path],
  );

  test('a restored backup is the same database', () async {
    final before = _dump(path);
    expect(before.values, everyElement(isNotEmpty));
    final bytes = await saved();
    expect(files.name, 'OpenPagelex-2030-01-01-000000.openpagelex');
    expect(_dump(path), before, reason: 'the export changes nothing');

    store.createLesson('Lesson 2', const [ItemInput('nova')]);
    store.setSetting(Setting.newPerDay, '5');
    store.setSetting(Setting.vibration, null);
    final exportedAt = store.setting(Setting.exportedAt);
    store.setSetting(Setting.exportedAt, null);
    var notifications = 0;
    store.addListener(() => notifications++);

    files.toOpen = bytes;
    final chosen = (await backup.choose())!;
    expect((chosen.lessons, chosen.words), (1, 2));
    expect(chosen.createdAt.toLocal(), testNow());
    backup.restore(chosen);
    expect(_dump(path), before);
    final dialogue = store.texts(store.lessons().single.id).last;
    expect(dialogue.names, _dialogue.names);
    expect(dialogue.dialogue!.speakers, _dialogue.dialogue!.speakers);
    expect(store.setting(Setting.exportedAt), exportedAt);
    expect(store.hasVibration, isFalse);
    expect((notifications, store.replacements), (1, 1));
    expectNoTraces();

    // The new database works, with foreign keys.
    store.deleteLesson(store.lessons().single.id);
    expect(_dump(path)['card'], isEmpty);
    expect(_dump(path)['exercise_answer'], isEmpty);
  });

  test('every backup has its own name, and the newer one goes last', () async {
    final names = <String>[];
    for (final time in [
      DateTime(2030, 1, 2, 3, 4, 5, 678),
      DateTime(2030, 1, 2, 3, 4, 6),
      DateTime(2030, 1, 2, 15, 30, 45),
    ]) {
      backup = Backup(
        Directory('${folder.path}/backup'),
        store,
        files: files,
        now: () => time,
      );
      await saved();
      names.add(files.name!);
    }
    expect(names, [
      'OpenPagelex-2030-01-02-030405.openpagelex',
      'OpenPagelex-2030-01-02-030406.openpagelex',
      'OpenPagelex-2030-01-02-153045.openpagelex',
    ]);
    expect([...names]..sort(), names);
  });

  test('the tip about audio is shown again on another phone', () async {
    store.setSetting(Setting.noVoiceTipSeen, '1');
    expect(latin1.decode(await saved()), isNot(contains('noVoiceTipSeen')));
    expect(store.setting(Setting.noVoiceTipSeen), '1');
  });

  test('a copy without the vibration setting opens with it on', () async {
    store.setSetting(Setting.vibration, null);
    files.toOpen = await saved();
    store.setSetting(Setting.vibration, '0');
    backup.restore((await backup.choose())!);
    expect(store.hasVibration, isTrue);
  });

  test('a model of any name survives a restart and a backup', () async {
    const choice = (provider: AiProvider.openai, model: 'ft:gpt-6-luna:a:b');
    store
      ..setSetting(Setting.provider, choice.provider.name)
      ..setSetting(Setting.model, choice.model);
    final again = Store(sqlite3.open(path), now: testNow);
    expect(chosenAi(again), choice);
    again.dispose();

    files.toOpen = await saved();
    store
      ..setSetting(Setting.model, null)
      ..setSetting(Setting.provider, 'google');
    backup.restore((await backup.choose())!);
    expect(chosenAi(store), choice);
  });

  test('there are no drafts and no keys in the file', () async {
    FlutterSecureStorage.setMockInitialValues({});
    await const AiKeys().write(KeySlot.google, 'made-up-key-1');
    final lesson = store.lessons().single.id;
    final db = sqlite3.open(path);
    addTearDown(db.close);
    for (final (i, title) in ['secretdraft', 'deletedraft'].indexed) {
      db.execute('INSERT INTO draft VALUES (?, ?, ?, ?, 1)', [
        i,
        lesson,
        title,
        jsonEncode({
          'words': ['$title ' * 5000],
        }),
      ]);
    }
    db.execute("DELETE FROM draft WHERE title = 'deletedraft'");
    expect(
      latin1.decode(File(path).readAsBytesSync()),
      contains('deletedraft'),
    );

    final text = latin1.decode(await saved());
    expect(text, contains('blumo'));
    for (final hidden in ['secretdraft', 'deletedraft', 'made-up-key-1']) {
      expect(text, isNot(contains(hidden)));
    }
    expect(store.drafts(), hasLength(1));
  });

  group('the date of the last copy', () {
    test('changes when the file is safe', () async {
      await saved();
      expect(
        store.setting(Setting.exportedAt),
        '${testNow().millisecondsSinceEpoch}',
      );
      expectNoTraces();
    });

    test('stays after a closed window or an error', () async {
      store.setSetting(Setting.exportedAt, '5');
      expect(await backup.save(), isFalse);
      expect(await backup.share(Rect.zero), isFalse);
      files.error = const FileSystemException('made up');
      await expectLater(backup.save(), throwsA(files.error!));
      expect(store.setting(Setting.exportedAt), '5');
      expectNoTraces();
    });

    for (final (answer, expected) in const [
      ('made.up.app', true),
      ('', false),
      ('dev.fluttercommunity.plus/share/unavailable', false),
    ]) {
      test('sharing that ended with "$answer" is $expected', () async {
        TestWidgetsFlutterBinding.ensureInitialized();
        const channel = MethodChannel('dev.fluttercommunity.plus/share');
        final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              ..setMockMethodCallHandler(channel, (_) async => answer);
        addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
        expect(
          await const SystemFiles().share(File(path), Rect.zero),
          expected,
        );
      });
    }
  });

  group('refuses and does not touch the data', () {
    Future<void> expectRefused(List<int> bytes, [Matcher? error]) async {
      final before = File(path).readAsBytesSync();
      files.toOpen = bytes;
      await expectLater(
        backup.choose(),
        throwsA(
          error ??
              allOf(
                isA<UnsupportedDatabaseException>(),
                isNot(isA<NewerDatabaseException>()),
              ),
        ),
      );
      expect(File(path).readAsBytesSync(), before);
      expect(files.isClear, isTrue);
      expectNoTraces();
    }

    /// A good backup after [sql].
    Future<Uint8List> changed(String sql) async {
      final other = File('${newFolder().path}/a')
        ..writeAsBytesSync(await saved());
      sqlite3.open(other.path)
        ..execute(sql)
        ..close();
      return other.readAsBytesSync();
    }

    test('an empty file', () => expectRefused([]));
    test('a text', () => expectRefused(utf8.encode('made up ' * 1000)));
    test('a file cut in half', () async {
      final bytes = await saved();
      await expectRefused(bytes.sublist(0, bytes.length ~/ 2));
    });
    test('a file with damaged pages', () async {
      final bytes = await saved();
      bytes.fillRange(bytes.length ~/ 2, bytes.length, 0xA5);
      await expectRefused(bytes);
    });
    test('a file that is too big', () async {
      files.parts = maxBackupSize ~/ (1 << 20) + 1;
      await expectRefused(Uint8List(1 << 20));
    });
    test('a newer version', () async {
      await expectRefused(
        await changed('PRAGMA user_version = ${schemaMigrations.length + 1}'),
        isA<NewerDatabaseException>(),
      );
    });

    for (final (name, sql) in const [
      ('another app', 'PRAGMA application_id = 42'),
      ('no version', 'PRAGMA user_version = 0'),
      ('a negative version', 'PRAGMA user_version = -1'),
      (
        'an extra trigger',
        'CREATE TRIGGER t AFTER UPDATE ON card BEGIN DELETE FROM lesson; END',
      ),
      ('an extra table', 'CREATE TABLE fruit (name)'),
      ('an extra view', 'CREATE VIEW fruit AS SELECT * FROM lesson'),
      ('a missing table', 'DROP TABLE day'),
      ('broken links', "INSERT INTO translation VALUES (5, 'yy', 'a')"),
      ('no date', "DELETE FROM setting WHERE key = 'exportedAt'"),
      ('no language', "DELETE FROM setting WHERE key = 'learningLanguage'"),
      ('no translations', 'DELETE FROM hint_language'),
      ('an impossible time', 'UPDATE lesson SET created_at = 1 << 62'),
    ]) {
      test(name, () async => expectRefused(await changed(sql)));
    }

    test('no file at all', () async {
      expect(await backup.choose(), isNull);
      expect(files.isClear, isTrue);
      expectNoTraces();
    });
  });

  group('replacing', () {
    late Map<String, List<String>> before, after;
    late File next;

    /// A checked backup with other words, next to the database.
    void prepare() {
      next = File('${folder.path}/next.db');
      fill(next.path, word: 'nova').dispose();
      before = _dump(path);
      after = _dump(next.path);
      expect(after, isNot(before));
    }

    /// Opens the app again.
    Map<String, List<String>> reopened() {
      Store(openDatabase(path), now: testNow).dispose();
      return _dump(path);
    }

    for (var n = 0; n < 3; n++) {
      test('an error at step $n brings the old data back', () {
        prepare();
        store.addListener(() => fail('nothing has changed'));
        IOOverrides.runWithIOOverrides(
          () => expect(
            () => store.replaceWith(File(next.path)),
            throwsA(isA<FileSystemException>()),
          ),
          _FailingFiles(n, forever: false),
        );
        expect(store.lessons().single.itemCount, 2, reason: 'it still works');
        expect(oldDatabase(path).existsSync(), isFalse);
        expect(_dump(path), before);
        expect(store.replacements, 0);
      });

      test('an app closed at step $n opens with the old data', () {
        prepare();
        IOOverrides.runWithIOOverrides(
          () => expect(
            () => store.replaceWith(File(next.path)),
            throwsA(isA<FileSystemException>()),
          ),
          _FailingFiles(n, forever: true),
        );
        expect(reopened(), before);
        expect(oldDatabase(path).existsSync(), isFalse);
      });
    }

    test('has no other steps', () {
      prepare();
      final files = _FailingFiles(1000, forever: false);
      IOOverrides.runWithIOOverrides(
        () => store.replaceWith(File(next.path)),
        files,
      );
      expect(files.steps, 3);
      expect(_dump(path), after);
      expect(reopened(), after);
    });

    test('a file that does not open brings the old data back', () {
      prepare();
      next.writeAsStringSync('made up words ' * 1000);
      expect(() => store.replaceWith(next), throwsA(isA<SqliteException>()));
      expect(store.lessons(), hasLength(1));
      expect(_dump(path), before);
    });

    test('the old data comes back without the journal of the new one', () {
      prepare();
      store.dispose();
      File(path).renameSync(oldDatabase(path).path);
      // A journal that would undo a change of the new database.
      final db = sqlite3.open(next.path)
        ..execute('PRAGMA cache_size = 1')
        ..execute('PRAGMA cache_spill = 1')
        ..execute('BEGIN')
        ..execute("UPDATE item SET note = printf('%.*c', 100000, 'x')")
        // Makes SQLite finish with the pages of the first change.
        ..execute("UPDATE answer SET typed = printf('%.*c', 100000, 'x')");
      File('${next.path}-journal').copySync('$path-journal');
      File(next.path).copySync(path);
      db.close();
      // SQLite writes the number of pages here once the journal can be used.
      expect(
        File('$path-journal').readAsBytesSync().sublist(8, 12),
        isNot(everyElement(0)),
      );
      expect(reopened(), before);
      store = fill('${folder.path}/other.db');
    });

    test('an old database that cannot come back is not replaced by an empty '
        'one', () {
      prepare();
      store.dispose();
      File(path).renameSync(oldDatabase(path).path);
      IOOverrides.runWithIOOverrides(
        () => expect(
          () => openDatabase(path),
          throwsA(isA<FileSystemException>()),
        ),
        _FailingFiles(0, forever: true),
      );
      expect(File(path).existsSync(), isFalse);
      expect(reopened(), before);
      store = fill('${folder.path}/other.db');
    });
  });

  test('an old backup without space for its journal is not damaged', () {
    final path = '${newFolder().path}/a';
    File('test/data/backups/v1.openpagelex').copySync(path);
    // The database cannot make a file with this name, as on a full phone.
    Link('$path-journal').createSync('${newFolder().path}/none/a');
    expect(() => checkBackup(path), throwsA(predicate(isDiskFull)));
  });

  test('backups of every released version open', () async {
    for (var version = 1; version <= schemaMigrations.length; version++) {
      files.toOpen = File('test/data/backups/v$version.openpagelex')
          .readAsBytesSync();
      final chosen = (await backup.choose())!;
      expect((chosen.lessons, chosen.words), (1, 2), reason: 'v$version');
      backup.restore(chosen);
      expect(store.items(store.lessons().single.id).map((item) => item.term), [
        'blumo',
        'arbo',
      ]);
      final text = store.texts(store.lessons().single.id).single;
      expect((text.body, text.translationLanguage), ('a story', 'yy'));
      expect(text.kind, TextKind.story);
      final dump = _dump(path);
      // Texts by sentences came with version 3.
      expect(
        (dump['sentence']!.length, dump['sentence_word']!.length),
        version < 3 ? (0, 0) : (1, 1),
        reason: 'v$version',
      );
      final lesson = store.lessons().single.id;
      // Answers in exercises came with version 7.
      expect(
        [
          for (final exercise in Exercise.values)
            [
              for (final answers
                  in store.exerciseAnswers(lesson, exercise).values)
                exerciseMark(answers),
            ],
        ],
        version < 7
            ? [isEmpty, isEmpty]
            : [
                [ExerciseMark.needsWork],
                [ExerciseMark.correct],
              ],
        reason: 'v$version',
      );
      expect(
        [
          for (final word in store.toFix(lesson))
            if (word.mistakes.containsKey(AnswerPlace.spelling)) word.item.term,
        ],
        [if (version >= 7) 'blumo'],
        reason: 'v$version',
      );
      final levels = store.wordLevels(lesson);
      expect(
        [for (final item in store.items(lesson)) levels[item.id]],
        [WordLevel.started, WordLevel.fresh],
        reason: 'v$version',
      );
      // Only newer backups have a mistake: the word was not recalled.
      expect(
        [
          for (final card in dump['card']!)
            if (!card.endsWith('|null')) card.split('|')[1],
        ],
        [if (version >= 4) 'recall'],
        reason: 'v$version',
      );
      expect(
        store.options(store.today(canSpeak: true).cards.first, Random(1)),
        isNotEmpty,
      );
    }
  });
}
