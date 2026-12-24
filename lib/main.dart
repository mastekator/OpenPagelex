import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/sqlite3.dart';

import 'app.dart';
import 'app_scope.dart';
import 'data/languages.dart';
import 'data/store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Android 14 and older do not draw under the system bars by default.
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  final folder = await getApplicationSupportDirectory();
  final languages = await rootBundle.loadString('assets/languages.json');
  runApp(
    AppScope(
      store: Store(
        sqlite3.open('${folder.path}/openpagelex.db'),
        now: DateTime.now,
      ),
      languages: Languages.parse(languages),
      child: const OpenPagelexApp(),
    ),
  );
}
