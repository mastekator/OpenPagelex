import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import 'ai/ai_client.dart';
import 'ai/ai_keys.dart';
import 'app.dart';
import 'app_scope.dart';
import 'data/backup.dart';
import 'data/draft_photos.dart';
import 'data/languages.dart';
import 'data/pdf.dart';
import 'data/schema.dart';
import 'data/sqlite.dart';
import 'data/store.dart';
import 'screens/data_error.dart';
import 'speech/haptics.dart';
import 'speech/sounds.dart';
import 'speech/speech.dart';
import 'widgets/app_icon.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Android 14 and older do not draw under the system bars by default.
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  final languages = await rootBundle.loadString('assets/languages.json');
  runApp(
    await startApp(
      Languages.parse(languages),
      _openDatabase,
      getApplicationSupportDirectory,
      getTemporaryDirectory,
    ),
  );
  await WidgetsBinding.instance.waitUntilFirstFrameRasterized;
  await loadIcons(
    (error, stack) => _report(error, stack, 'while reading an icon'),
  );
}

Future<CommonDatabase> _openDatabase() async {
  final folder = await getApplicationSupportDirectory();
  return openDatabase('${folder.path}/openpagelex.db');
}

/// The app, or an explanation if the user's data cannot be opened.
Future<Widget> startApp(
  Languages languages,
  Future<CommonDatabase> Function() openDatabase,
  Future<Directory> Function() openFolder,
  Future<Directory> Function() openCache,
) async {
  const keys = AiKeys();
  final client = http.Client();
  Directory folder;
  Store store;
  Widget home = const Home();
  try {
    folder = await openFolder();
    store = Store(await openDatabase(), now: DateTime.now);
  } catch (error, stack) {
    _report(error, stack, 'while opening the database');
    // The app around the screen needs a store; nothing is written to this one.
    store = Store(sqlite3.openInMemory(), now: DateTime.now);
    // Not the real folder: to an empty store every file in it is an extra one.
    folder = Directory('${Directory.systemTemp.path}/no-data');
    home = DataError(isNewer: error is NewerDatabaseException);
  }
  final photos = DraftPhotos(Directory('${folder.path}/drafts'), store);
  try {
    await photos.restore();
  } catch (error, stack) {
    _report(error, stack, 'while restoring photos of drafts');
  }
  final backup = Backup(Directory('${folder.path}/backup'), store);
  try {
    backup.clear();
  } catch (error, stack) {
    _report(error, stack, 'while deleting unfinished backups');
  }
  try {
    PdfFile.clearCopies(await openCache());
  } catch (error, stack) {
    _report(error, stack, 'while deleting copies of PDFs');
  }
  return AppScope(
    store: store,
    photos: photos,
    backup: backup,
    languages: languages,
    keys: keys,
    ai: AiClient(client, keys),
    speech: Speech(
      store,
      languages,
      keys: keys,
      client: client,
      folder: Directory('${folder.path}/voice'),
    ),
    sounds: Sounds(store),
    haptics: Haptics(store),
    child: OpenPagelexApp(home: home),
  );
}

void _report(Object error, StackTrace stack, String context) =>
    FlutterError.reportError(
      FlutterErrorDetails(
        exception: error,
        stack: stack,
        library: 'openpagelex',
        context: ErrorDescription(context),
      ),
    );
