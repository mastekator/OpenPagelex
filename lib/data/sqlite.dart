/// SQLite of the phone, or of the browser for the demo. Both have the same types.
library;

export 'package:sqlite3/common.dart';

export 'sqlite_phone.dart' if (dart.library.js_interop) 'sqlite_web.dart';
