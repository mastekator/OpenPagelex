/// The same app in a browser, for the site of the project. `tool/build_site.py` builds it.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:js_interop';
import 'dart:math';
import 'dart:ui_web' as ui_web;

import 'package:flutter/cupertino.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_web_plugins/flutter_web_plugins.dart';
import 'package:http/http.dart' as http;
import 'package:sqlite3/wasm.dart';

import '../ai/ai_client.dart';
import '../ai/ai_keys.dart';
import '../app.dart';
import '../app_scope.dart';
import '../data/backup.dart';
import '../data/draft_photos.dart';
import '../data/languages.dart';
import '../data/sqlite_web.dart' as browser;
import '../speech/haptics.dart';
import '../speech/sounds.dart';
import '../speech/speech.dart';
import '../theme/theme.dart';
import '../widgets/app_icon.dart';
import 'escape.dart';
import 'keyboard_room.dart';
import 'late_focus.dart';
import 'lesson.dart';
import 'no_files.dart';
import 'no_recording.dart';
import 'only_in_app.dart';
import 'voice.dart';

Future<void> main() async {
  // "Back" leaves for the site: the screens of the app are not in the history of the browser.
  ui_web.urlStrategy = null;
  IOOverrides.global = NoFiles();
  WidgetsFlutterBinding.ensureInitialized();
  // Without this a screen reader finds only a hidden button that turns the labels on.
  SemanticsBinding.instance.ensureSemantics();
  final dispatcher = WidgetsBinding.instance.platformDispatcher;
  final focus = LateFocus(dispatcher.onSemanticsActionEvent!);
  dispatcher.onSemanticsActionEvent = focus.onAction;
  _listen('focus', ((JSAny _) => focus.onFocus(_focusedNode())).toJS, true);
  _listen('keydown', ((JSAny _) => focus.onKey()).toJS, true);
  // `AppScope` listens to it on iPhone, and nobody else answers.
  MethodChannel(
    'openpagelex/reduce_transparency',
    const StandardMethodCodec(),
    webPluginRegistrar,
  ).setMethodCallHandler((_) async => null);

  final (languagesJson, sqlite, lesson, voice) = await (
    rootBundle.loadString('assets/languages.json'),
    WasmSqlite3.loadFromUrlString('sqlite3.wasm'),
    http.read(Uri.parse('lesson.json')),
    http.read(Uri.parse('voice.json')),
  ).wait;
  // In the memory of the tab: loading the page again starts the demo from the beginning.
  sqlite.registerVirtualFileSystem(InMemoryFileSystem(), makeDefault: true);
  browser.sqlite3 = sqlite;

  final recordings = (jsonDecode(voice) as Map<String, Object?>)
      .cast<String, String>();
  DemoVoice(recordings);
  final app = _find('#app');
  final random = Random();
  final store = demoStore(
    sqlite.openInMemory(),
    lesson,
    recorded: recordings.keys,
    now: DateTime.now,
    // The ids of the phone do not fit into a number of JavaScript.
    newId: () => random.nextInt(1 << 26) * (1 << 26) + random.nextInt(1 << 26),
  );
  final languages = Languages.parse(languagesJson);
  const keys = AiKeys();
  final client = http.Client();
  runApp(
    AppScope(
      store: store,
      photos: DraftPhotos(Directory('drafts'), store),
      backup: Backup(Directory('backup'), store),
      languages: languages,
      keys: keys,
      ai: AiClient(client, keys),
      speech: Speech(
        store,
        languages,
        keys: keys,
        client: client,
        folder: Directory('voice'),
      ),
      sounds: Sounds(store),
      haptics: Haptics(store),
      tellOnlyInApp: (context) => showOnlyInApp(
        context,
        // Scrolls the site if the demo is in its frame, and opens the site otherwise.
        install: () => _open('../#install', '_top'),
      ),
      whyNotRecorded: whyNotRecorded(recordings.keys),
      child: EscapeToSite(
        // For `demo.js`. In Safari the site would not know who sends a message of WebAssembly.
        onLeave: () => _window.postMessage('leave', Uri.base.origin),
        child: KeyboardRoom(
          seenHeight: () => app.clientHeight,
          // `demo.js` sets it before the app starts.
          corners: _hasAttribute('data-framed')
              ? const EdgeInsets.only(top: Space.s20, bottom: Space.s12)
              : EdgeInsets.zero,
          child: const OpenPagelexApp(scrollBehavior: _PhoneScroll()),
        ),
      ),
    ),
  );
  await WidgetsBinding.instance.waitUntilFirstFrameRasterized;
  await loadIcons(
    (error, stack) => FlutterError.reportError(
      FlutterErrorDetails(exception: error, stack: stack),
    ),
  );
}

@JS('document.querySelector')
external _Element _find(String selector);

extension type _Element(JSObject _) implements JSObject {
  external double get clientHeight;
  external String get id;
  external _Element? closest(String selector);
}

@JS('document.activeElement')
external _Element? get _activeElement;

/// `flt-semantic-node-7` is the element of the node 7.
int? _focusedNode() {
  final id = _activeElement?.closest('flt-semantics')?.id;
  return id == null ? null : int.tryParse(id.split('-').last);
}

@JS('document.addEventListener')
external void _listen(String type, JSFunction listener, bool capture);

@JS('document.documentElement.hasAttribute')
external bool _hasAttribute(String name);

@JS('window.open')
external void _open(String url, String target);

@JS('window')
external _Window get _window;

extension type _Window(JSObject _) implements JSObject {
  external void postMessage(String message, String origin);
}

/// Without the scroll bars of a computer, which break the following of a dialogue, and with
/// dragging by a mouse.
class _PhoneScroll extends CupertinoScrollBehavior {
  const _PhoneScroll();

  @override
  TargetPlatform getPlatform(BuildContext context) => TargetPlatform.android;

  @override
  Set<PointerDeviceKind> get dragDevices => PointerDeviceKind.values.toSet();
}
