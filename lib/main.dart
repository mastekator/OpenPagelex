import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'app.dart';
import 'app_scope.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // Android 14 and older do not draw under the system bars by default.
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  runApp(const AppScope(child: OpenPagelexApp()));
}
