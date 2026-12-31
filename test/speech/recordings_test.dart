import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:openpagelex/data/models.dart';
import 'package:openpagelex/data/schema.dart';
import 'package:openpagelex/data/store.dart';
import 'package:openpagelex/speech/recordings.dart';

import '../helpers.dart';

void main() {
  late Store store;
  late Directory folder;
  late int lesson;

  setUp(() {
    store = readyStore();
    lesson = store.createLesson('Lesson 1', const [
      ItemInput('aba'),
      ItemInput('ebe'),
    ]);
    folder = newFolder();
  });

  Recordings create() {
    final recordings = Recordings(folder, store);
    addTearDown(recordings.dispose);
    return recordings;
  }

  int idOf(String term) =>
      store.terms().entries.firstWhere((e) => e.value == term).key;

  File record(Recordings recordings, String term) {
    final file = recordings.fileOf(idOf(term), term)!;
    recordings.save(file, testWav());
    return file;
  }

  Set<String> names() => {
    for (final file in folder.listSync()) file.uri.pathSegments.last,
  };

  test('the name depends only on the word and the language', () {
    // Written down on purpose: another name means that every recording is lost.
    final recordings = create();
    expect(
      recordings.fileOf(idOf('aba'), 'aba')!.uri.pathSegments.last,
      '${idOf('aba')}-260ab711.wav',
    );
    expect(
      recordings.fileOf(idOf('ebe'), 'ebe')!.uri.pathSegments.last,
      '${idOf('ebe')}-653313d9.wav',
    );
    store
      ..deleteLesson(lesson)
      ..setLearningLanguage('yy')
      ..createLesson('Lesson 1', const [ItemInput('aba')]);
    expect(
      recordings.fileOf(idOf('aba'), 'aba')!.uri.pathSegments.last,
      '${idOf('aba')}-4d1ca4e3.wav',
    );
  });

  test('a recording goes away with its word or its spelling', () {
    final recordings = create()..isOn = true;
    final aba = record(recordings, 'aba');
    final ebe = record(recordings, 'ebe');
    final id = idOf('aba');
    store.updateItem(
      id,
      const ItemInput('aba', translations: {'yy': 'one'}, note: 'note'),
    );
    expect(aba.readAsBytesSync(), testWav());
    store.updateItem(id, const ItemInput('abb'));
    expect((aba.existsSync(), ebe.existsSync()), (false, true));
    expect(recordings.fileOf(id, 'aba'), isNull);
    store.deleteItem(idOf('ebe'));
    expect(names(), {'on'});
    record(recordings, 'abb');
    store.deleteLesson(lesson);
    expect(names(), {'on'});
  });

  test('extra and unfinished files are deleted at launch', () {
    final kept = record(create()..isOn = true, 'aba');
    for (final name in [
      '1-260ab711.wav',
      '${idOf('aba')}-00000000.wav',
      '${kept.uri.pathSegments.last}.tmp',
    ]) {
      File('${folder.path}/$name').createSync();
    }
    create();
    expect(names(), {'on', kept.uri.pathSegments.last});
  });

  test('an unfinished file is not taken for a recording', () {
    final recordings = create();
    final file = recordings.fileOf(idOf('aba'), 'aba')!;
    File('${file.path}.tmp').writeAsBytesSync(testWav().sublist(0, 50));
    expect(file.existsSync(), isFalse);
    recordings.save(file, testWav());
    expect(names(), {file.uri.pathSegments.last});
  });

  test('the folder is not read while the words are the same', () {
    create();
    final extra = File('${folder.path}/1-260ab711.wav')..createSync();
    store
      ..setSetting(Setting.newPerDay, '5')
      ..renameLesson(lesson, 'Lesson 2');
    expect(extra.existsSync(), isTrue);
    store.addItems(lesson, const [ItemInput('new')]);
    expect(extra.existsSync(), isFalse);
  });

  test('is off until it is turned on, also when the mark is lost', () {
    final recordings = create();
    expect(recordings.isOn, isFalse);
    recordings.isOn = true;
    final file = record(recordings, 'aba');
    expect(create().isOn, isTrue);
    recordings.isOn = false;
    expect((recordings.isOn, file.existsSync()), (false, true));
    recordings
      ..isOn = false
      ..isOn = true;
    folder.listSync().forEach((file) => file.deleteSync());
    expect(recordings.isOn, isFalse);
  });

  group('texts', () {
    /// The text and its recording, saved for real.
    Future<(int, File)> recorded(Recordings recordings) async {
      final id = store.addText(lesson, testStory);
      final file = recordings.fileOfText(id)!;
      expect(await recordings.saveText(file, testWav()), isTrue);
      expect(file.readAsBytesSync(), testWav());
      return (id, file);
    }

    test('have their own files next to words', () async {
      final recordings = create();
      final (id, file) = await recorded(recordings);
      // Written down on purpose: another name means that every recording is lost.
      expect(names(), {'text-$id.wav'});
      expect(recordings.fileOfText(id + 1), isNull);
      record(recordings, 'aba');
      store.updateItem(idOf('aba'), const ItemInput('abb'));
      expect(names(), {'text-$id.wav'}, reason: 'only of the word');
      create();
      expect(file.existsSync(), isTrue);
    });

    test('go away with the text or the lesson, words stay', () async {
      final recordings = create()
        ..isOn = true
        ..readsTexts = true;
      final aba = record(recordings, 'aba');
      final word = aba.uri.pathSegments.last;
      final (first, _) = await recorded(recordings);
      final (second, _) = await recorded(recordings);
      store.deleteText(first);
      expect(names(), {'on', 'texts', word, 'text-$second.wav'});
      expect(recordings.fileOfText(first), isNull);
      store.deleteLesson(lesson);
      expect(names(), {'on', 'texts'});
    });

    test('extra and unfinished files are deleted at launch', () async {
      final (id, _) = await recorded(create());
      for (final name in ['text-1.wav', 'text-$id.wav.tmp']) {
        File('${folder.path}/$name').createSync();
      }
      create();
      expect(names(), {'text-$id.wav'});
    });

    test('a change of the lesson does not break the writing', () async {
      final recordings = create();
      final id = store.addText(lesson, testStory);
      final file = recordings.fileOfText(id)!;
      final end = _slowDisk();
      final saved = recordings.saveText(file, testWav());
      expect(names(), {'text-$id.wav.tmp'});
      store.addItems(lesson, const [ItemInput('new')]);
      end.complete();
      expect(await saved, isTrue);
      expect(names(), {'text-$id.wav'});
    });

    for (final (name, delete) in <(String, void Function(int id))>[
      ('text', (id) => store.deleteText(id)),
      ('lesson', (_) => store.deleteLesson(lesson)),
    ]) {
      test('a $name deleted during the writing leaves nothing', () async {
        final recordings = create();
        final id = store.addText(lesson, testStory);
        final end = _slowDisk();
        final saved = recordings.saveText(
          recordings.fileOfText(id)!,
          testWav(),
        );
        delete(id);
        end.complete();
        expect(await saved, isTrue);
        expect(names(), isEmpty);
      });
    }

    test('after an import only those of the copy stay', () async {
      final files = newFolder();
      final db = openDatabase('${files.path}/old.sqlite');
      store = readyStore(db: db);
      lesson = store.createLesson('Lesson 1', const [ItemInput('aba')]);
      final recordings = create()..readsTexts = false;
      final (kept, _) = await recorded(recordings);
      final copy = File('${files.path}/copy.sqlite');
      store.exportTo(copy);
      expect(names(), {'texts', 'text-$kept.wav'});
      await recorded(recordings);
      store.replaceWith(copy);
      expect(names(), {'texts', 'text-$kept.wav'});
      expect(recordings.readsTexts, isFalse, reason: 'not from the copy');
    });

    testWidgets('no space: no part of the file is left', (t) async {
      final recordings = create();
      final file = recordings.fileOfText(store.addText(lesson, testStory))!;
      IOOverrides.global = _HalfDisk();
      addTearDown(() => IOOverrides.global = null);
      expect(await recordings.saveText(file, testWav()), isFalse);
      expect(names(), isEmpty);
    });

    test('the decision to read them is kept until it is taken back', () {
      final recordings = create();
      expect(recordings.readsTexts, isNull);
      for (final value in [true, false]) {
        recordings.readsTexts = value;
        expect(create().readsTexts, value);
      }
      recordings.readsTexts = null;
      expect([create().readsTexts, names()], [null, isEmpty]);
      // The phone had no space for it.
      File('${folder.path}/texts').createSync();
      expect(create().readsTexts, isNull);
    });
  });

  test('the decision about batches is not cleaned up with the files', () {
    final recordings = create();
    expect(recordings.sendsBatches, isNull);
    for (final value in [true, false]) {
      recordings.sendsBatches = value;
      store.updateItem(idOf('ebe'), ItemInput('ebe $value'));
      expect(create().sendsBatches, value);
      store.updateItem(idOf('ebe $value'), const ItemInput('ebe'));
    }
    recordings.sendsBatches = null;
    expect([create().sendsBatches, names()], [null, isEmpty]);
  });

  testWidgets('a full disk is reported and leaves nothing to play', (t) async {
    final recordings = create();
    final file = recordings.fileOf(idOf('aba'), 'aba')!;
    // A folder in place of the file makes writing fail.
    Directory('${file.path}.tmp').createSync();
    recordings.save(file, testWav());
    expect(t.takeException(), isA<FileSystemException>());
    expect(file.existsSync(), isFalse);
  });
}

/// Files are written at once, but the phone says so only when the result is completed.
Completer<void> _slowDisk() {
  final end = Completer<void>();
  IOOverrides.global = _Disk((file, bytes) {
    file.writeAsBytesSync(bytes);
    return end.future;
  });
  addTearDown(() => IOOverrides.global = null);
  return end;
}

/// Has space only for a part of a file.
base class _HalfDisk extends _Disk {
  _HalfDisk()
    : super((file, bytes) async {
        file.writeAsBytesSync(bytes.sublist(0, bytes.length ~/ 2));
        throw const FileSystemException('', '', OSError('', 28));
      });
}

base class _Disk extends IOOverrides {
  _Disk(this._write);

  final Future<void> Function(File file, List<int> bytes) _write;

  @override
  File createFile(String path) => path.endsWith('.tmp')
      ? _TextFile(super.createFile(path), _write)
      : super.createFile(path);
}

class _TextFile extends Fake implements File {
  _TextFile(this._file, this._write);

  final File _file;
  final Future<void> Function(File file, List<int> bytes) _write;

  @override
  String get path => _file.path;

  @override
  Uri get uri => _file.uri;

  @override
  Future<File> writeAsBytes(
    List<int> bytes, {
    FileMode mode = FileMode.write,
    bool flush = false,
  }) async {
    await _write(_file, bytes);
    return this;
  }

  @override
  File renameSync(String newPath) => _file.renameSync(newPath);

  @override
  void deleteSync({bool recursive = false}) => _file.deleteSync();
}
