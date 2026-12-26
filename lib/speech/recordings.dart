import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../data/disk_full.dart';
import '../data/store.dart';

/// Words read by the cloud voice, one file each: `<word id>-<fingerprint>.wav`. Files of deleted
/// and edited words disappear by themselves.
///
/// Files are small, so they are written and deleted synchronously: no change of [Store] can come
/// in the middle.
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

  void dispose() => _store.removeListener(_onStore);

  /// Where the recording of a word is or will be. Null if no lesson has this word any more, or
  /// it is written differently now.
  File? fileOf(int itemId, String term) {
    final name = _name(itemId, term);
    return _names!.contains(name) ? File('${_folder.path}/$name') : null;
  }

  /// Whether there is any word to play. Neither the mark nor a file that is not finished is one.
  bool get isNotEmpty =>
      _folder.existsSync() &&
      _folder.listSync().any((file) => file.path.endsWith('.wav'));

  /// Deletes a recording that cannot be played: otherwise the word would never sound again.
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
      isDiskFullFor('a recording', error, stack);
      try {
        // It would take up the last of the space.
        unfinished.deleteSync();
      } on FileSystemException {
        // There is nothing to delete.
      }
      return false;
    }
  }

  /// [Store] also notifies after every answer of a review: the folder is read only if the words
  /// have changed.
  void _onStore() {
    final names = {
      for (final MapEntry(:key, :value) in _store.terms().entries)
        _name(key, value),
    };
    if (setEquals(names, _names)) return;
    _names = names;
    try {
      if (!_folder.existsSync()) return;
      for (final file in _folder.listSync().whereType<File>()) {
        if (file.path != _mark.path && !names.contains(_nameOf(file))) {
          file.deleteSync();
        }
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
