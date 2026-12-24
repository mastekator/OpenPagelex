import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:openpagelex/data/models.dart';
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
