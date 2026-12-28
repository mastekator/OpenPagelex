import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';

/// Why a PDF or its page was not opened. The names are the codes of the native side: the texts of
/// the system may have the name of the file in them.
enum PdfProblem { password, cannotOpen, cannotLoad, noSpace }

class PdfException implements Exception {
  const PdfException(this.problem);

  final PdfProblem problem;

  @override
  String toString() => 'PdfException: ${problem.name}';
}

/// A PDF that the user chose, read by the phone itself. Whoever gets it has to [close] it.
///
/// Only one is open at a time. Pages are counted from 0.
class PdfFile {
  PdfFile._(this._id, this.name, this.isInCloud);

  static const _channel = MethodChannel('openpagelex/pdf');

  static PdfFile? _open;

  final int _id;

  /// Only for the screen: it must not get into the database, a request or an error report.
  final String name;

  /// Whether it has to be loaded first. False if the phone does not know.
  final bool isInCloud;

  final _closed = Completer<void>();

  /// The pages whose thumbnail has failed. One that is drawn later leaves it.
  final badPages = ValueNotifier(const <int>{});

  /// Shows the window of the system. Null if the user chose nothing.
  static Future<PdfFile?> pick() async {
    final file = await _invoke<Map<Object?, Object?>>('pick');
    if (file == null) return null;
    return PdfFile._(
      file['id']! as int,
      file['name']! as String,
      file['isInCloud']! as bool,
    );
  }

  /// Returns the number of pages, or null if the file was closed meanwhile. Waits until the
  /// previous file is closed. After a [PdfException] it may be called again.
  Future<int?> open() async {
    while (_open != null && _open != this && !_closed.isCompleted) {
      await Future.any([_open!._closed.future, _closed.future]);
    }
    if (_closed.isCompleted) return null;
    _open = this;
    try {
      final count = await _call<int>('open');
      return _closed.isCompleted ? null : count;
    } catch (_) {
      if (_closed.isCompleted) return null;
      _open = null;
      rethrow;
    }
  }

  /// A JPEG of the page. The height is limited for a page that is a long strip.
  Future<Uint8List> _thumbnail(int page) async => (await _call<Uint8List>(
    'thumbnail',
    {'page': page, 'width': 516, 'height': 1032},
  ))!;

  void _mark(int page, {required bool isBad}) {
    // Nothing can be drawn after that, whatever the page is.
    if (_closed.isCompleted || badPages.value.contains(page) == isBad) return;
    badPages.value = isBad
        ? {...badPages.value, page}
        : badPages.value.difference({page});
  }

  /// Writes a JPEG of the page. Its size is the most that a photo is read with.
  Future<void> save(int page, File to) =>
      _call('save', {'page': page, 'side': 4000, 'path': to.path});

  /// Also stops [open].
  Future<void> close() async {
    if (_closed.isCompleted) return;
    _closed.complete();
    if (_open == this) _open = null;
    await _call<void>('close');
  }

  Future<T?> _call<T>(String method, [Map<String, Object> more = const {}]) =>
      _invoke(method, {'id': _id, ...more});

  static Future<T?> _invoke<T>(String method, [Object? arguments]) async {
    try {
      return await _channel.invokeMethod<T>(method, arguments);
    } on PlatformException catch (error) {
      throw PdfException(
        PdfProblem.values.asNameMap()[error.code] ?? PdfProblem.cannotOpen,
      );
    }
  }

  /// Deletes the copies that interrupted work has left. Android makes one of a file that cannot be
  /// read from any place. [cache] is the cache folder of the app.
  static void clearCopies(Directory cache) {
    final copies = Directory('${cache.path}/pdf');
    if (copies.existsSync()) copies.deleteSync(recursive: true);
  }
}

/// The thumbnail of a page of an open [file].
@immutable
class PdfPageImage extends ImageProvider<PdfPageImage> {
  const PdfPageImage(this.file, this.page);

  final PdfFile file;
  final int page;

  @override
  Future<PdfPageImage> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(
    PdfPageImage key,
    ImageDecoderCallback decode,
  ) => MultiFrameImageStreamCompleter(codec: _load(decode), scale: 1);

  Future<ui.Codec> _load(ImageDecoderCallback decode) async {
    try {
      final jpeg = await file._thumbnail(page);
      final codec = await decode(await ui.ImmutableBuffer.fromUint8List(jpeg));
      file._mark(page, isBad: false);
      return codec;
    } catch (_) {
      file._mark(page, isBad: true);
      // The cache would keep the failure. It has not got the image yet, hence later.
      scheduleMicrotask(() => PaintingBinding.instance.imageCache.evict(this));
      rethrow;
    }
  }

  @override
  bool operator ==(Object other) =>
      other is PdfPageImage && other.file == file && other.page == page;

  @override
  int get hashCode => Object.hash(file, page);
}
