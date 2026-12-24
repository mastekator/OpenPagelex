import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/sqlite3.dart';

import 'ai/ai_client.dart';
import 'ai/ai_keys.dart';
import 'app.dart';
import 'app_scope.dart';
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
  runApp(await startApp(Languages.parse(languages), _openDatabase));
}

Future<Database> _openDatabase() async {
  final folder = await getApplicationSupportDirectory();
  return sqlite3.open('${folder.path}/openpagelex.db');
}

/// The app, or an explanation if the user's data cannot be opened.
Future<Widget> startApp(
  Languages languages,
  Future<Database> Function() openDatabase,
) async {
  const keys = AiKeys();
  Store store;
  Widget home = const Home();
  try {
    store = Store(await openDatabase(), now: DateTime.now);
  } catch (error, stack) {
    FlutterError.reportError(
      FlutterErrorDetails(
        exception: error,
        stack: stack,
        library: 'openpagelex',
        context: ErrorDescription('while opening the database'),
      ),
    );
    // The app around the screen needs a store; nothing is written to this one.
    store = Store(sqlite3.openInMemory(), now: DateTime.now);
    home = DataError(isNewer: error is NewerDatabaseException);
  }
  return AppScope(
    store: store,
    languages: languages,
    keys: keys,
    ai: AiClient(http.Client(), keys),
    speech: Speech(store, languages),
    child: OpenPagelexApp(home: home),
  );
}
