import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import 'disk_full.dart';
import 'models.dart';
import 'pdf.dart';
import 'prepare_photo.dart';
import 'store.dart';

/// The AI gets no more photos than this at once.
const maxPhotos = 4;

/// Why a photo was not prepared.
enum PhotoProblem { cannotOpen, noSpace }

/// A photo of a draft. The original has the place of the shot in it, so it is never given out:
/// only [file] may leave the phone.
class DraftPhoto {
  const DraftPhoto._(this._original);

  final File _original;

  /// The prepared JPEG. Missing until [DraftPhotos.prepare] makes it.
  File get file => File('${_original.path}.jpg');

  bool get isReady => file.existsSync();

  ImageProvider get thumbnail => _sized(file, 600);

  /// The whole photo to choose a crop on.
  ImageProvider get original => _sized(_original, 2000);

  static ImageProvider _sized(File file, int side) => ResizeImage(
    FileImage(file),
    width: side,
    height: side,
    policy: ResizeImagePolicy.fit,
  );

  @override
  bool operator ==(Object other) =>
      other is DraftPhoto && other._original.path == _original.path;

  @override
  int get hashCode => _original.path.hashCode;
}

/// Photo files of the drafts in [Store]: `<draft>/<n>` is an original, `<draft>/<n>.jpg` is the
/// prepared photo. Folders of deleted drafts disappear by themselves.
class DraftPhotos extends ChangeNotifier {
  DraftPhotos(this._root, this._store, {ImagePicker? picker})
    : _picker = picker ?? ImagePicker() {
    _store.addListener(_deleteOrphans);
  }

  static const _camera = MethodChannel('openpagelex/camera');

  final Directory _root;
  final Store _store;
  final ImagePicker _picker;

  final _busy = <DraftPhoto>{};
  Future<void> _queue = Future.value();

  /// Pages of a PDF whose originals are not saved yet. Their numbers are already taken.
  final _coming = <DraftPhoto>{};

  /// Pages that were not saved, by draft, until [takeFailed].
  final _failed = <int, Map<int, PhotoProblem>>{};

  /// Drafts whose screen of photos is open.
  final _shown = <int>{};

  /// A number is not used twice: a deleted photo may still be in the queue or in the image cache.
  int _lastNumber = 0;

  Directory _folder(int draftId) => Directory('${_root.path}/$draftId');

  /// Says whose photo is being taken. Android may close the app meanwhile.
  File get _pending => File('${_root.path}/pending');

  @override
  void dispose() {
    _store.removeListener(_deleteOrphans);
    super.dispose();
  }

  /// In the order they were added.
  List<DraftPhoto> of(int draftId) => [
    for (final n in _numbers(draftId)) _photo(draftId, n),
  ];

  DraftPhoto _photo(int draftId, int number) =>
      DraftPhoto._(File('${_folder(draftId).path}/$number'));

  List<int> _numbers(int draftId) {
    final folder = _folder(draftId);
    return [
      if (folder.existsSync())
        for (final file in folder.listSync())
          ?int.tryParse(file.uri.pathSegments.last),
      for (final page in _coming)
        if (_isIn(page, draftId))
          int.parse(page._original.uri.pathSegments.last),
    ]..sort();
  }

  /// Whether the photo is being prepared now or waits for it.
  bool isBusy(DraftPhoto photo) =>
      _busy.contains(photo) || _coming.contains(photo);

  /// Whether pages of a PDF are still being saved into [draftId].
  bool isAdding(int draftId) => _coming.any((page) => _isIn(page, draftId));

  bool _isIn(DraftPhoto photo, int draftId) =>
      photo._original.parent.path == _folder(draftId).path;

  /// To be called when the photos of [draftId] are shown: the draft stays even if it gets empty.
  void show(int draftId) => _shown.add(draftId);

  /// To be called as soon as they start to close.
  void hide(int draftId) => _shown.remove(draftId);

  /// The pages that [addPages] could not save and that nobody has been told about yet.
  Map<int, PhotoProblem> takeFailed(int draftId) =>
      _failed.remove(draftId) ?? const {};

  void _deleteIfLeft(int draftId) {
    if (!_shown.contains(draftId)) deleteIfEmpty(draftId);
  }

  /// Lets the user take or choose photos for [draftId], or for a new draft, which may belong to a
  /// lesson. Returns the draft, or null if the user chose nothing for a new one.
  ///
  /// Throws a [PlatformException] if the camera or the gallery cannot be used.
  Future<int?> pick(ImageSource source, {int? draftId, int? lessonId}) async {
    // Without a camera the picker on iOS shows its own window, always in English.
    if (source == ImageSource.camera &&
        defaultTargetPlatform == TargetPlatform.iOS &&
        await _camera.invokeMethod<bool>('isAvailable') != true) {
      throw PlatformException(code: 'no_available_camera');
    }
    final id = draftId ?? _store.createDraft(lessonId: lessonId);
    try {
      _pending
        ..parent.createSync(recursive: true)
        ..writeAsStringSync('$id', flush: true);
      final List<XFile> picked;
      if (source == ImageSource.camera) {
        picked = [
          ?await _picker.pickImage(source: source, requestFullMetadata: false),
        ];
      } else {
        picked = await _picker.pickMultiImage(
          limit: maxPhotos - _numbers(id).length,
          requestFullMetadata: false,
        );
      }
      _add(id, picked);
    } finally {
      if (_pending.existsSync()) _pending.deleteSync();
      if (draftId == null) deleteIfEmpty(id);
    }
    return _numbers(id).isEmpty ? null : id;
  }

  /// Old systems ignore the limit of the gallery, so extra photos are dropped here.
  void _add(int draftId, List<XFile> picked) {
    final numbers = _numbers(draftId);
    _lastNumber = max(_lastNumber, numbers.lastOrNull ?? 0);
    final folder = _folder(draftId)..createSync(recursive: true);
    for (final (i, file) in picked.indexed) {
      final temporary = File(file.path);
      if (i < maxPhotos - numbers.length) {
        // The picker gives a copy in the cache of the app. Moving it cannot stop halfway.
        temporary.renameSync('${folder.path}/${++_lastNumber}');
      } else {
        temporary.deleteSync();
      }
    }
    notifyListeners();
  }

  /// Adds [pages] of an open [file] to [draftId], or to a new draft, which may belong to a lesson.
  /// They take their places at once, in the order of the file, and are saved one by one. [file] is
  /// closed after the last one, or if the draft was not made. The photos of the draft have to be
  /// shown next, see [show].
  ///
  /// `failed` has the pages that were not saved, when all is done. So has [takeFailed].
  ({int draftId, Future<Map<int, PhotoProblem>> failed}) addPages(
    PdfFile file,
    Set<int> pages, {
    int? draftId,
    int? lessonId,
  }) {
    final int id;
    final List<int> numbers;
    try {
      id = draftId ?? _store.createDraft(lessonId: lessonId);
      numbers = _numbers(id);
    } catch (_) {
      unawaited(file.close());
      rethrow;
    }
    _lastNumber = max(_lastNumber, numbers.lastOrNull ?? 0);
    final photos = {
      for (final page in (pages.toList()..sort()).take(
        maxPhotos - numbers.length,
      ))
        page: _photo(id, ++_lastNumber),
    };
    _coming.addAll(photos.values);
    // The screen comes only in the next frame, and all the pages may fail before that.
    show(id);
    notifyListeners();
    // In the same queue, so [prepare] gets to these photos after the last page.
    final failed = _queue.then((_) => _savePages(file, id, photos));
    _queue = failed;
    return (draftId: id, failed: failed);
  }

  Future<Map<int, PhotoProblem>> _savePages(
    PdfFile file,
    int draftId,
    Map<int, DraftPhoto> photos,
  ) async {
    final failed = <int, PhotoProblem>{};
    try {
      for (final MapEntry(key: page, value: photo) in photos.entries) {
        if (await _savePage(file, page, photo) case final problem?) {
          failed[page] = problem;
        }
      }
    } finally {
      await file.close();
    }
    if (failed.isNotEmpty) (_failed[draftId] ??= {}).addAll(failed);
    _deleteIfLeft(draftId);
    return failed;
  }

  Future<PhotoProblem?> _savePage(
    PdfFile file,
    int page,
    DraftPhoto photo,
  ) async {
    // Deleted meanwhile, here and below.
    if (!_coming.contains(photo)) return null;
    final temporary = File('${photo._original.path}.tmp');
    try {
      temporary.parent.createSync(recursive: true);
      await file.save(page, temporary);
      if (_coming.contains(photo)) temporary.renameSync(photo._original.path);
      return null;
    } catch (error, stack) {
      if (!_coming.contains(photo)) return null;
      if (error case PdfException(:final problem)) {
        return problem == PdfProblem.noSpace
            ? PhotoProblem.noSpace
            : PhotoProblem.cannotOpen;
      }
      return isDiskFullFor('a page', error, stack)
          ? PhotoProblem.noSpace
          : PhotoProblem.cannotOpen;
    } finally {
      _coming.remove(photo);
      if (temporary.existsSync()) temporary.deleteSync();
      notifyListeners();
    }
  }

  /// Makes the prepared files that are missing. Returns what went wrong, each problem once. A photo
  /// that cannot be opened is removed.
  Future<Set<PhotoProblem>> prepare(int draftId) async {
    final results = await Future.wait([
      for (final photo in of(draftId))
        if (!photo.isReady) _prepare(photo),
    ]);
    return results.nonNulls.toSet();
  }

  /// Prepares the photo again from its original. If it did not work, the old file stays.
  Future<PhotoProblem?> crop(DraftPhoto photo, Rect crop) =>
      _prepare(photo, crop);

  /// One at a time: a photo from the camera takes a lot of memory.
  Future<PhotoProblem?> _prepare(DraftPhoto photo, [Rect? crop]) {
    _busy.add(photo);
    notifyListeners();
    final result = _queue.then((_) => _run(photo, crop));
    _queue = result;
    return result;
  }

  Future<PhotoProblem?> _run(DraftPhoto photo, Rect? crop) async {
    try {
      if (crop == null && photo.isReady) return null;
      final jpeg = await preparePhoto(photo._original, crop ?? wholePhoto);
      final temporary = File('${photo.file.path}.tmp');
      await temporary.writeAsBytes(jpeg, flush: true);
      // Deleted meanwhile.
      if (!photo._original.existsSync()) {
        temporary.deleteSync();
        return null;
      }
      temporary.renameSync(photo.file.path);
      await photo.thumbnail.evict();
      return null;
    } catch (error, stack) {
      if (!photo._original.existsSync()) return null;
      // Not the fault of the photo: it is prepared next time.
      if (isDiskFull(error)) return PhotoProblem.noSpace;
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stack,
          library: 'openpagelex',
          context: ErrorDescription('while preparing a photo'),
        ),
      );
      // Neither is any other trouble with files.
      if (!photo.isReady && error is! FileSystemException) delete(photo);
      return PhotoProblem.cannotOpen;
    } finally {
      _busy.remove(photo);
      notifyListeners();
      _deleteIfLeft(int.parse(photo._original.parent.path.split('/').last));
    }
  }

  void delete(DraftPhoto photo) {
    _coming.remove(photo);
    for (final file in [photo._original, photo.file]) {
      if (file.existsSync()) file.deleteSync();
    }
    notifyListeners();
  }

  /// Whether the draft has neither photos nor words, as while its first photo is being taken. Such
  /// a draft is not shown. One entered by hand may have only a title, `Store` itself deletes it
  /// when it is empty.
  bool isEmpty(Draft draft) =>
      !draft.isManual && draft.wordCount == 0 && _numbers(draft.id).isEmpty;

  /// An empty draft would lock the learning language. If it cannot be deleted, [restore] does it at
  /// the next launch.
  void deleteIfEmpty(int draftId) {
    final draft = _store.drafts().where((d) => d.id == draftId).firstOrNull;
    if (draft != null && isEmpty(draft)) {
      try {
        _store.deleteDraft(draftId);
      } on Exception catch (error, stack) {
        isDiskFullFor('the list of drafts', error, stack);
      }
    }
  }

  /// To be called once at launch. Takes the photo that was made while Android had closed the app,
  /// then deletes what is left from interrupted work.
  Future<void> restore() async {
    // First: the lost photo may belong to a draft that is still empty.
    if (_pending.existsSync()) {
      final draftId = int.tryParse(_pending.readAsStringSync());
      _pending.deleteSync();
      final lost = defaultTargetPlatform == TargetPlatform.android
          ? (await _picker.retrieveLostData()).files
          : null;
      if (lost != null && _store.drafts().any((d) => d.id == draftId)) {
        _add(draftId!, lost);
      }
    }
    _deleteOrphans();
    for (final draft in _store.drafts()) {
      deleteIfEmpty(draft.id);
      final folder = _folder(draft.id);
      if (!folder.existsSync()) continue;
      for (final file in folder.listSync()) {
        if (file.path.endsWith('.tmp')) file.deleteSync();
      }
    }
  }

  void _deleteOrphans() {
    if (_coming.isEmpty && _failed.isEmpty && !_root.existsSync()) return;
    final ids = {for (final draft in _store.drafts()) '${draft.id}'};
    _failed.removeWhere((draftId, _) => !ids.contains('$draftId'));
    _coming.removeWhere(
      (page) => !ids.contains(page._original.parent.path.split('/').last),
    );
    if (!_root.existsSync()) return;
    for (final folder in _root.listSync().whereType<Directory>()) {
      final name = folder.path.split('/').last;
      if (!ids.contains(name)) folder.deleteSync(recursive: true);
    }
  }
}
