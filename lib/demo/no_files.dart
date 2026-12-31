import 'dart:io';

/// A browser has no files: every file and folder is missing, and none can be made.
final class NoFiles extends IOOverrides {
  @override
  File createFile(String path) => _NoFile(path);

  @override
  Directory createDirectory(String path) => _NoFolder(path);
}

class _NoFile implements File {
  _NoFile(this.path);

  @override
  final String path;

  @override
  Uri get uri => Uri.file(path);

  @override
  bool existsSync() => false;

  @override
  Future<bool> exists() async => false;

  @override
  Never noSuchMethod(Invocation invocation) =>
      throw FileSystemException('The demo has no files', path);
}

class _NoFolder implements Directory {
  _NoFolder(this.path);

  @override
  final String path;

  @override
  bool existsSync() => false;

  @override
  Future<bool> exists() async => false;

  @override
  Never noSuchMethod(Invocation invocation) =>
      throw FileSystemException('The demo has no files', path);
}
