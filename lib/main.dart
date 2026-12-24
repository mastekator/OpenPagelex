import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/sqlite3.dart';

import 'ai/ai_client.dart';
import 'ai/ai_keys.dart';
import 'app.dart';
import 'app_scope.dart';
import 'data/draft_photos.dart';
import 'data/languages.dart';
import 'data/schema.dart';
import 'data/store.dart';
import 'screens/data_error.dart';
import 'speech/speech.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Android 14 and older do not draw under the system bars by default.
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  final languages = await rootBundle.loadString('assets/languages.json');
  runApp(
    await startApp(Languages.parse(languages), _openDatabase, _openPhotos),
  );
}

Future<Database> _openDatabase() async {
  final folder = await getApplicationSupportDirectory();
  return sqlite3.open('${folder.path}/openpagelex.db');
}

Future<Directory> _openPhotos() async {
  final folder = await getApplicationSupportDirectory();
  return Directory('${folder.path}/drafts');
}

/// The app, or an explanation if the user's data cannot be opened.
Future<Widget> startApp(
  Languages languages,
  Future<Database> Function() openDatabase,
  Future<Directory> Function() openPhotos,
) async {
  const keys = AiKeys();
  Store store;
  DraftPhotos photos;
  Widget home = const Home();
  try {
    final folder = await openPhotos();
    store = Store(await openDatabase(), now: DateTime.now);
    photos = DraftPhotos(folder, store);
  } catch (error, stack) {
    _report(error, stack, 'while opening the database');
    // The app around the screen needs a store; nothing is written to this one.
    store = Store(sqlite3.openInMemory(), now: DateTime.now);
    // Not the real folder: to an empty store every photo in it is an extra one.
    photos = DraftPhotos(
      Directory('${Directory.systemTemp.path}/no-drafts'),
      store,
    );
    home = DataError(isNewer: error is NewerDatabaseException);
  }
  try {
    await photos.restore();
  } catch (error, stack) {
    _report(error, stack, 'while restoring photos of drafts');
  }
  return AppScope(
    store: store,
    photos: photos,
    languages: languages,
    keys: keys,
    ai: AiClient(http.Client(), keys),
    speech: Speech(store, languages),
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
