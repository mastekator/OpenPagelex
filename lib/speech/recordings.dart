import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../data/disk_full.dart';
import '../data/store.dart';

/// Words and texts read by the cloud voice, one file each: `<word id>-<fingerprint>.wav` and
/// `text-<text id>.wav`. Files of deleted and edited words and of deleted texts disappear by
/// themselves.
///
/// Files of words are small, so they are written and deleted synchronously: no change of [Store]
/// can come in the middle.
class Recordings {
  Recordings(this._folder, this._store) {
    _store.addListener(_onStore);
    _onStore();
  }

  final Directory _folder;
  final Store _store;

  /// The files that may exist. Null before the first look at the folder.
  Set<String>? _names;

  /// Says that the user has turned the cloud voice on. Not a setting in the database: importing
  /// an old backup must not turn it on again. Not in the Keychain either: that outlives the app.
  File get _mark => File('${_folder.path}/on');

  bool get isOn => _mark.existsSync();

  set isOn(bool value) {
    if (value) {
      _mark.createSync(recursive: true);
    } else if (isOn) {
      _mark.deleteSync();
    }
  }

  /// Says whether the cloud voice reads texts. Not in the database for the same reason.
  File get _textsChoice => File('${_folder.path}/texts');

  /// Null until the user has decided.
  bool? get readsTexts => _decision(_textsChoice);
  set readsTexts(bool? value) => _decide(_textsChoice, value);

  /// Says whether several words may go in one request after a tap on one of them. Not in the
  /// database for the same reason.
  File get _batchesChoice => File('${_folder.path}/batches');

  /// Null until the user has decided.
  bool? get sendsBatches => _decision(_batchesChoice);
  set sendsBatches(bool? value) => _decide(_batchesChoice, value);

  bool? _decision(File choice) => choice.existsSync()
      ? switch (choice.readAsStringSync()) {
          'yes' => true,
          'no' => false,
          // The phone had no space for it.
          _ => null,
        }
      : null;

  void _decide(File choice, bool? value) {
    // First of all: if the new decision cannot be saved, the old one must not come back.
    if (choice.existsSync()) choice.deleteSync();
    if (value == null) return;
    _folder.createSync(recursive: true);
    choice.writeAsStringSync(value ? 'yes' : 'no', flush: true);
  }

  /// The files that are being written now.
  final _unfinished = <String>{};

  void dispose() => _store.removeListener(_onStore);

  /// Where the recording of a word is or will be. Null if no lesson has this word any more, or
  /// it is written differently now.
  File? fileOf(int itemId, String term) => _file(_name(itemId, term));

  /// Where the recording of a text is or will be. Null if no lesson has this text any more. The id
  /// is enough: texts are not edited.
  File? fileOfText(int textId) => _file(_textName(textId));

  File? _file(String name) =>
      _names!.contains(name) ? File('${_folder.path}/$name') : null;

  /// Whether there is anything to play. Neither the choices nor a file that is not finished is one.
  bool get isNotEmpty =>
      _folder.existsSync() &&
      _folder.listSync().any((file) => file.path.endsWith('.wav'));

  /// Deletes a recording that cannot be played: otherwise it would never sound again.
  void delete(File file) {
    if (file.existsSync()) file.deleteSync();
  }

  /// Saves [wav] unless the word was edited or deleted meanwhile. Returns false if the phone could
  /// not write it.
  bool save(File file, Uint8List wav) {
    if (!_names!.contains(_nameOf(file))) return true;
    // A file that is not finished never gets the name that is played.
    final unfinished = File('${file.path}.tmp');
    try {
      _folder.createSync(recursive: true);
      unfinished
        ..writeAsBytesSync(wav, flush: true)
        ..renameSync(file.path);
      return true;
    } on FileSystemException catch (error, stack) {
      _giveUp(unfinished, error, stack);
      return false;
    }
  }

  /// The same for a text. Its recording takes megabytes, so the screen does not wait for it.
  Future<bool> saveText(File file, Uint8List wav) async {
    if (!_names!.contains(_nameOf(file))) return true;
    final unfinished = File('${file.path}.tmp');
    final name = '${_nameOf(file)}.tmp';
    _unfinished.add(name);
    try {
      _folder.createSync(recursive: true);
      await unfinished.writeAsBytes(wav, flush: true);
      // No `await` from here on: the text may have been deleted during the one above.
      if (_names!.contains(_nameOf(file))) {
        unfinished.renameSync(file.path);
      } else {
        unfinished.deleteSync();
      }
      return true;
    } on FileSystemException catch (error, stack) {
      _giveUp(unfinished, error, stack);
      return false;
    } finally {
      _unfinished.remove(name);
    }
  }

  void _giveUp(File unfinished, FileSystemException error, StackTrace stack) {
    isDiskFullFor('a recording', error, stack);
    try {
      // It would take up the last of the space.
      unfinished.deleteSync();
    } on FileSystemException {
      // There is nothing to delete.
    }
  }

  /// [Store] also notifies after every answer of a review: the folder is read only if the words or
  /// the texts have changed.
  void _onStore() {
    final names = {
      for (final MapEntry(:key, :value) in _store.terms().entries)
        _name(key, value),
      for (final id in _store.textIds()) _textName(id),
    };
    if (setEquals(names, _names)) return;
    _names = names;
    try {
      if (!_folder.existsSync()) return;
      final kept = {
        ...names,
        ..._unfinished,
        _nameOf(_mark),
        _nameOf(_textsChoice),
        _nameOf(_batchesChoice),
      };
      for (final file in _folder.listSync().whereType<File>()) {
        if (!kept.contains(_nameOf(file))) file.deleteSync();
      }
    } on FileSystemException catch (error, stack) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stack,
          library: 'openpagelex',
          context: ErrorDescription('while deleting recordings'),
        ),
      );
    }
  }

  static String _nameOf(File file) => file.uri.pathSegments.last;

  static String _textName(int textId) => 'text-$textId.wav';

  /// Neither the provider nor its voice is in the name: old recordings stay after a change.
  String _name(int itemId, String term) {
    // FNV-1a. Never change it: all recordings would be lost.
    var hash = 0x811C9DC5;
    for (final byte in utf8.encode('${_store.learningLanguage}\n$term')) {
      hash = ((hash ^ byte) * 0x01000193) & 0xFFFFFFFF;
    }
    return '$itemId-${hash.toRadixString(16).padLeft(8, '0')}.wav';
  }
}
