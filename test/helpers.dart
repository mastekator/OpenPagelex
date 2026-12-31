import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data' show Endian;

import 'package:flutter/cupertino.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:openpagelex/ai/ai_client.dart' hide Language;
import 'package:openpagelex/ai/ai_keys.dart';
import 'package:openpagelex/app.dart';
import 'package:openpagelex/app_scope.dart';
import 'package:openpagelex/data/backup.dart';
import 'package:openpagelex/data/draft_photos.dart';
import 'package:openpagelex/data/languages.dart';
import 'package:openpagelex/data/models.dart';
import 'package:openpagelex/data/pdf.dart';
import 'package:openpagelex/data/store.dart';
import 'package:openpagelex/ink/ink_body.dart';
import 'package:openpagelex/ink/ink_painter.dart';
import 'package:openpagelex/ink/ink_stage.dart';
import 'package:openpagelex/screens/exercises.dart';
import 'package:openpagelex/speech/haptics.dart';
import 'package:openpagelex/speech/sounds.dart';
import 'package:openpagelex/speech/speech.dart';
import 'package:openpagelex/theme/theme.dart';
import 'package:openpagelex/widgets/app_button.dart';
import 'package:openpagelex/widgets/drawn_mark.dart';
import 'package:openpagelex/widgets/wait_ring.dart';
import 'package:sqlite3/common.dart';
import 'package:sqlite3/sqlite3.dart';

/// The whole screen as it is drawn now, four bytes for a pixel: red, green, blue and alpha.
Future<Uint8List> pixels(WidgetTester t) async => (await t.runAsync(() async {
  // ignore: invalid_use_of_protected_member
  final layer = t.binding.renderViews.first.layer! as OffsetLayer;
  final image = await layer.toImage(Offset.zero & t.view.physicalSize);
  final data = await image.toByteData();
  image.dispose();
  return data!.buffer.asUint8List();
}))!;

/// The check mark of a choice while it is being drawn.
final drawnMark = _choiceMark((stroke) => stroke.isAnimating);

/// The check mark of a choice that just stands there, drawn to the end.
final stillMark = _choiceMark((stroke) => stroke.isCompleted);

Finder _choiceMark(bool Function(Animation<double> stroke) test) =>
    find.byWidgetPredicate(
      (w) => switch (w) {
        CustomPaint(painter: MarkStroke(:final stroke)) => test(stroke),
        _ => false,
      },
    );

/// 80 characters with spaces and 40 characters without them.
final longPhrase = 'made up words ' * 5 + 'and an end';
final longWord = 'abcdefghij' * 4;

/// Made-up languages prove that no code depends on a real one.
final testLanguages = Languages([
  const Language(
    code: 'xx',
    name: 'Xaxa',
    names: {'en': 'Xaxish', 'ru': 'ксакский'},
  ),
  const Language(
    code: 'yy',
    name: 'Yoyo',
    names: {'en': 'Yoyish', 'ru': 'йойский'},
  ),
  const Language(
    code: 'zz-Aaaa',
    name: 'Zuzu',
    isRtl: true,
    names: {'en': 'Zuzish', 'ru': 'зузский'},
  ),
  Language(code: 'phrase', name: longPhrase, names: {'en': longPhrase}),
  Language(code: 'word', name: longWord, names: {'en': longWord}),
]);

DateTime testNow() => DateTime(2030);

/// An empty store, before the first run.
Store newStore({DateTime Function() now = testNow, CommonDatabase? db}) {
  final store = Store(db ?? sqlite3.openInMemory(), now: now);
  addTearDown(store.dispose);
  return store;
}

/// A store after the first run.
Store readyStore({
  List<String> hints = const ['yy'],
  DateTime Function() now = testNow,
  CommonDatabase? db,
}) => newStore(now: now, db: db)..setUpLanguages(learning: 'xx', hints: hints);

/// An empty folder that is deleted after the test.
Directory newFolder() {
  final folder = Directory.systemTemp.createTempSync('openpagelex');
  addTearDown(() => folder.deleteSync(recursive: true));
  return folder;
}

DraftPhotos testPhotos(Store store, {Directory? folder, ImagePicker? picker}) {
  final photos = DraftPhotos(
    folder ?? newFolder(),
    store,
    picker: picker ?? FakePicker(),
  );
  addTearDown(photos.dispose);
  return photos;
}

/// Stands for the native code that reads PDFs. Page n is [testPicture] of the width 60 + n.
class FakePdf {
  FakePdf() {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(_channel, _answer);
    addTearDown(() => messenger.setMockMethodCallHandler(_channel, null));
  }

  static const _channel = MethodChannel('openpagelex/pdf');
  static const name = 'Made-up private name.pdf';

  /// `open 1`, `save 1 3`, `close 1`: the method, the file and the page.
  final calls = <String>[];
  bool isInCloud = false, isCancelled = false;

  /// Of the next file: its name and the number of pages.
  String fileName = name;
  int count = 12;

  /// Codes of the problems. The text of the system may have the name in it.
  String? pickError, openError;
  final badPages = <int, String>{};

  /// Hold the answer until they are completed.
  Completer<void>? opening, saving;
  int _lastId = 0;

  /// A file that is closed after the test.
  Future<PdfFile> pick() async {
    final file = (await PdfFile.pick())!;
    addTearDown(file.close);
    return file;
  }

  Future<Object?> _answer(MethodCall call) async {
    if (call.method == 'pick') {
      if (pickError case final code?) _fail(code);
      if (isCancelled) return null;
      return {'id': ++_lastId, 'name': fileName, 'isInCloud': isInCloud};
    }
    final arguments = call.arguments as Map;
    final page = arguments['page'] as int?;
    calls.add([call.method, arguments['id'], ?page].join(' '));
    switch (call.method) {
      case 'open':
        await opening?.future;
        if (openError case final code?) _fail(code);
        return count;
      case 'save' || 'thumbnail':
        if (call.method == 'save') await saving?.future;
        if (badPages[page] case final code?) _fail(code);
        final picture = testPicture(width: 60 + page!);
        if (call.method == 'thumbnail') return picture;
        File(arguments['path'] as String).writeAsBytesSync(picture);
    }
    return null;
  }

  Never _fail(String code) =>
      throw PlatformException(code: code, message: 'Cannot read $name');
}

/// A drawn picture: the top half is red, the bottom half is blue.
Uint8List testPicture({int width = 60, int height = 80}) {
  final picture = img.Image(width: width, height: height)
    ..clear(img.ColorRgb8(0, 0, 255));
  img.fillRect(
    picture,
    x1: 0,
    y1: 0,
    x2: width - 1,
    y2: height ~/ 2 - 1,
    color: img.ColorRgb8(255, 0, 0),
  );
  return img.encodeJpg(picture);
}

/// Gives [pictures] as the camera and the gallery do: in temporary files.
class FakePicker extends Fake implements ImagePicker {
  /// Taken from the start; the camera takes one at a time.
  final pictures = <Uint8List>[];
  Exception? cameraError;

  /// Called while the camera or the gallery is open.
  void Function()? onOpen;

  /// The limit that the gallery was opened with.
  int? limit;
  List<XFile>? lost;

  XFile file(Uint8List picture) {
    final folder = Directory.systemTemp.createTempSync('picked');
    addTearDown(() => folder.deleteSync(recursive: true));
    return XFile((File('${folder.path}/a')..writeAsBytesSync(picture)).path);
  }

  @override
  Future<XFile?> pickImage({
    required ImageSource source,
    double? maxWidth,
    double? maxHeight,
    int? imageQuality,
    CameraDevice preferredCameraDevice = CameraDevice.rear,
    bool requestFullMetadata = true,
  }) async {
    expect(source, ImageSource.camera);
    expect(requestFullMetadata, isFalse);
    onOpen?.call();
    if (cameraError case final error?) throw error;
    return pictures.isEmpty ? null : file(pictures.removeAt(0));
  }

  @override
  Future<List<XFile>> pickMultiImage({
    double? maxWidth,
    double? maxHeight,
    int? imageQuality,
    int? limit,
    bool requestFullMetadata = true,
  }) async {
    expect(requestFullMetadata, isFalse);
    this.limit = limit;
    onOpen?.call();
    final picked = pictures.map(file).toList();
    pictures.clear();
    return picked;
  }

  @override
  Future<LostDataResponse> retrieveLostData() async =>
      LostDataResponse(file: lost?.last, files: lost, type: RetrieveType.image);
}

/// Every change in [db] fails until [repair]: for lack of space, or for another reason if it is
/// [broken].
void fillDatabase(Database db, {bool broken = false}) {
  db.execute('CREATE TABLE IF NOT EXISTS ballast (a)');
  final tables = db.select(
    "SELECT name FROM sqlite_schema WHERE type = 'table' "
    "AND name <> 'ballast' AND name NOT LIKE 'sqlite_%'",
  );
  for (final row in tables) {
    for (final change in ['INSERT', 'UPDATE', 'DELETE']) {
      db.execute(
        'CREATE TEMP TRIGGER "full ${row['name']} $change" '
        'BEFORE $change ON main."${row['name']}" BEGIN '
        '${broken ? "SELECT RAISE(ABORT, 'broken')" : 'INSERT INTO ballast VALUES (zeroblob(1000000))'}; '
        'END',
      );
    }
  }
  if (broken) return;
  final pages = db.select('PRAGMA page_count').single.values.single;
  db.execute('PRAGMA max_page_count = $pages');
}

/// Undoes [fillDatabase].
void repair(Database db) {
  for (final row in db.select(
    "SELECT name FROM sqlite_temp_schema WHERE type = 'trigger'",
  )) {
    db.execute('DROP TRIGGER temp."${row['name']}"');
  }
  db.execute('PRAGMA max_page_count = 100000');
}

/// Until the end of the test the phone has no space for prepared photos and recordings.
void fillDisk() {
  IOOverrides.global = _FullDisk();
  addTearDown(() => IOOverrides.global = null);
}

base class _FullDisk extends IOOverrides {
  @override
  File createFile(String path) =>
      path.endsWith('.tmp') ? _FullFile() : super.createFile(path);
}

class _FullFile extends Fake implements File {
  @override
  Future<File> writeAsBytes(
    List<int> bytes, {
    FileMode mode = FileMode.write,
    bool flush = false,
  }) async => throw const FileSystemException('', '', OSError('', 28));

  @override
  void writeAsBytesSync(
    List<int> bytes, {
    FileMode mode = FileMode.write,
    bool flush = false,
  }) => throw const FileSystemException('', '', OSError('', 28));

  @override
  void deleteSync({bool recursive = false}) =>
      throw const FileSystemException('', '', OSError('', 2));
}

/// Takes the place of the system windows for files.
class FakeSystemFiles extends Fake implements SystemFiles {
  /// What [save] and [share] answer, unless there is an [error].
  bool result = false;
  Exception? error;

  /// The last file that left the app.
  String? name;
  Uint8List? sent;

  /// What the user chooses, [parts] times in a row. Null if nothing.
  List<int>? toOpen;
  int parts = 1;

  /// Interrupts the reading of the chosen file.
  Exception? readError;

  /// Whether the copy of the chosen file is deleted.
  bool isClear = true;

  @override
  Future<bool> save(File file) async {
    if (error case final error?) throw error;
    name = file.uri.pathSegments.last;
    sent = file.readAsBytesSync();
    return result;
  }

  @override
  Future<bool> share(File file, Rect origin) => save(file);

  @override
  Future<Stream<List<int>>?> open() async {
    isClear = false;
    if (readError case final error?) return Stream.error(error);
    if (toOpen case final bytes?) {
      return Stream.fromIterable(List.filled(parts, bytes));
    }
    return null;
  }

  @override
  Future<void> clear() async => isClear = true;
}

/// Finds the self-name of a language, which is shown with direction marks.
Finder findLanguage(String code) => find.text(testLanguages[code].label);

/// Answers with [respond] instead of a provider; without it no request is expected.
MockClient testClient([MockClientHandler? respond]) =>
    MockClient(respond ?? (request) => throw StateError('${request.url}'));

AiClient testAi([MockClientHandler? respond]) =>
    AiClient(testClient(respond), const AiKeys());

/// A WAV file of [length] bytes in total. After the header of 44 bytes there is something to hear.
Uint8List testWav([int length = 60]) {
  final wav = Uint8List(length)
    ..setAll(0, ascii.encode('RIFF'))
    ..setAll(8, ascii.encode('WAVEfmt '))
    ..setAll(36, ascii.encode('data'))
    ..fillRange(44, length, 1);
  ByteData.sublistView(wav)
    ..setUint32(4, length - 8, Endian.little)
    ..setUint32(16, 16, Endian.little)
    ..setUint16(20, 1, Endian.little)
    ..setUint16(22, 1, Endian.little)
    ..setUint32(24, 24000, Endian.little)
    ..setUint32(28, 48000, Endian.little)
    ..setUint16(32, 2, Endian.little)
    ..setUint16(34, 16, Endian.little)
    ..setUint32(40, length - 44, Endian.little);
  return wav;
}

/// A made-up story. Its paragraphs are divided as in an answer of the AI.
const testStory = LessonText(
  title: 'Ebe',
  body: 'Aba ebe.\n\nEbe aba!',
  translation: 'One two.\n\nTwo one!',
  translationLanguage: 'yy',
  length: TextLength.short,
  used: 2,
  total: 2,
);

/// An answer of the cloud voice with [sound].
http.Response voiceAnswer([List<int>? sound]) => http.Response(
  jsonEncode({
    'status': 'completed',
    'steps': [
      {'type': 'thought'},
      {
        'type': 'model_output',
        'content': [
          {
            'type': 'audio',
            'data': base64Encode(sound ?? testWav()),
            'mime_type': 'audio/wav',
          },
        ],
      },
    ],
  }),
  200,
);

/// The voices of the phone. Install it before creating a [Speech].
class FakePhoneVoice {
  FakePhoneVoice({this.voices = const [xaxa], this.startsAtOnce = false}) {
    _messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      if (call.method == 'prepareSounds') await loading;
      if (call.arguments
          case {'id': final int id, 'isQuiet': final bool isQuiet}
          when isQuiet || startsAtOnce) {
        // Nobody has asked for a quiet word, so a test need not wait for it.
        scheduleMicrotask(() => started(id));
      }
      if (call.method != 'voices') return null;
      await answer;
      return {'voices': voices, 'preferred': preferred};
    });
    addTearDown(() => _messenger.setMockMethodCallHandler(channel, null));
  }

  static const channel = MethodChannel('openpagelex/speech');
  static const xaxa = {
    'id': 'xaxa',
    'language': 'xx-XX',
    'quality': 1,
    'offline': true,
  };

  /// Whether everything starts by itself, not only what nobody has asked for.
  final bool startsAtOnce;

  /// What [voices] waits for before it answers.
  Future<void>? answer;

  /// What the loading of sounds waits for.
  Future<void>? loading;
  List<Map<String, Object?>> voices;
  String? preferred;
  final calls = <MethodCall>[];

  TestDefaultBinaryMessenger get _messenger =>
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  int count(String method) => calls.where((c) => c.method == method).length;

  Map<Object?, Object?> get _last =>
      calls.lastWhere((c) => ['speak', 'play'].contains(c.method)).arguments
          as Map;
  int get id => _last['id']! as int;

  /// The files the app asked to play, in order.
  List<File> get played => [
    for (final call in calls)
      if (call.method == 'play')
        if ((call.arguments as Map)['path'] case final String path) File(path),
  ];

  /// The recordings without a file the app asked to play, in order.
  List<Object?> get playedFromMemory => [
    for (final call in calls)
      if (call.method == 'play') ?(call.arguments as Map)['data'],
  ];

  /// The words the app asked to read, in order. The lines of a text make one.
  List<Object?> get words => [
    for (final call in calls)
      if (call.method == 'speak')
        ((call.arguments as Map)['lines'] as List).join('\n'),
  ];

  /// Whether the phone was told to keep each word or recording silent in the silent mode, in order.
  List<bool> get quiet => [
    for (final call in calls)
      if (call.arguments case {'isQuiet': final bool isQuiet}) isQuiet,
  ];

  /// The sounds of answers the app asked to play, in order, such as `drops/typo`.
  List<String> get sounds => [
    for (final call in calls)
      if (call.method == 'playSound')
        (call.arguments as String)
            .replaceFirst('assets/sounds/', '')
            .replaceFirst('.wav', ''),
  ];

  Future<void> started([int? id]) => _send('started', [id ?? this.id]);
  Future<void> line(int number, [int? id]) =>
      _send('line', [id ?? this.id, number]);
  Future<void> finished(String result, [int? id]) =>
      _send('finished', [id ?? this.id, result]);

  Future<void> _send(String method, List<Object?> arguments) =>
      _messenger.handlePlatformMessage(
        channel.name,
        channel.codec.encodeMethodCall(MethodCall(method, arguments)),
        null,
      );
}

/// The motor of the phone. Install it before creating [Haptics].
class FakeMotor {
  FakeMotor([this.ability = HapticAbility.strength]) {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'ability') {
        await answer;
        return ability.name;
      }
      touches.add(call.arguments as Map);
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
  }

  static const channel = MethodChannel('openpagelex/haptics');

  final HapticAbility ability;

  /// What the phone waits for before it tells what it can.
  Future<void>? answer;
  final touches = <Map<Object?, Object?>>[];

  /// The strengths of [touches].
  List<Object?> get strengths => [
    for (final touch in touches) touch['strength'],
  ];
}

/// The accelerometer of the phone. It is silent until [hold].
class FakeSensor {
  FakeSensor({this.isMissing = false}) {
    _messenger
      ..setMockMethodCallHandler(_settings, (call) async {
        period = call.arguments as int;
        return null;
      })
      ..setMockMethodCallHandler(_readings, (call) async {
        isOn = call.method == 'listen';
        if (isOn && isMissing) {
          _send(_readings.codec.encodeErrorEnvelope(code: 'NO_SENSOR'));
        }
        return null;
      });
    addTearDown(() {
      _messenger
        ..setMockMethodCallHandler(_settings, null)
        ..setMockMethodCallHandler(_readings, null);
    });
  }

  static const _name = 'dev.fluttercommunity.plus/sensors';
  static const _settings = MethodChannel('$_name/method');
  static const _readings = MethodChannel('$_name/accelerometer');

  final bool isMissing;

  /// Whether the app reads it now.
  bool isOn = false;

  /// Between two readings, in microseconds.
  int? period;

  TestDefaultBinaryMessenger get _messenger =>
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  void _send(ByteData event) =>
      _messenger.handlePlatformMessage(_readings.name, event, null);

  /// The phone leans back by [back] degrees from upright, and its right side is [right] degrees
  /// lower than the left one. The numbers are those of Android; the plugin gives the same on iPhone.
  void hold({double back = 0, double right = 0}) {
    final b = back * pi / 180, r = right * pi / 180;
    if (!isOn) return;
    _send(
      _readings.codec.encodeSuccessEnvelope([
        -9.81 * sin(r),
        9.81 * cos(r) * cos(b),
        9.81 * cos(r) * sin(b),
        TestWidgetsFlutterBinding.instance.clock
            .now()
            .microsecondsSinceEpoch
            .toDouble(),
      ]),
    );
  }
}

/// Needs a [FakePhoneVoice] if a language is chosen in [store]. [respond] is the provider of the
/// cloud voice, [folder] keeps its recordings.
Speech testSpeech(
  Store store, {
  MockClientHandler? respond,
  Directory? folder,
  DateTime Function() now = DateTime.now,
}) {
  final speech = Speech(
    store,
    testLanguages,
    keys: const AiKeys(),
    client: testClient(respond),
    folder: folder ?? newFolder(),
    now: now,
  );
  addTearDown(speech.dispose);
  return speech;
}

Sounds testSounds(Store store) {
  final sounds = Sounds(store);
  addTearDown(sounds.dispose);
  return sounds;
}

/// The phone cannot vibrate without a [FakeMotor].
Haptics testHaptics(Store store) {
  final haptics = Haptics(store);
  addTearDown(haptics.dispose);
  return haptics;
}

/// As the phone does it.
void reduceMotion(WidgetTester t, bool on) =>
    t.platformDispatcher.accessibilityFeaturesTestValue =
        FakeAccessibilityFeatures(reduceMotion: on);

/// Sends the app to the background and returns to it.
void hideApp(WidgetTester t) {
  const [
    AppLifecycleState.inactive,
    AppLifecycleState.hidden,
    AppLifecycleState.paused,
    AppLifecycleState.hidden,
    AppLifecycleState.inactive,
    AppLifecycleState.resumed,
  ].forEach(t.binding.handleAppLifecycleStateChanged);
}

/// Shows [app], or [home] in the real app, or the real app itself on a narrow phone with system bars.
Future<void> pumpApp(
  WidgetTester tester, {
  Widget? app,
  Widget? home,
  Store? store,
  DraftPhotos? photos,
  Backup? backup,
  AiKeys keys = const AiKeys(),
  MockClientHandler? respond,
  FakePhoneVoice? voice,
  Speech? speech,
  FakeSensor? sensor,
  Languages? languages,
  double width = 320,
  double height = 640,
  double textScale = 1,
  Brightness brightness = Brightness.light,
  DateTime Function() now = testNow,
}) async {
  tester.view
    ..devicePixelRatio = 1
    ..physicalSize = Size(width, height)
    ..padding = const FakeViewPadding(top: 40, bottom: 30)
    ..viewPadding = const FakeViewPadding(top: 40, bottom: 30);
  tester.platformDispatcher
    ..textScaleFactorTestValue = textScale
    ..platformBrightnessTestValue = brightness;
  if (app == null && home == null) {
    // The blots of the tabs never rest otherwise, and this function would wait forever.
    reduceMotion(tester, true);
  }
  addTearDown(tester.view.reset);
  sensor ?? FakeSensor();
  addTearDown(tester.platformDispatcher.clearAllTestValues);
  if (app == null) {
    voice ?? FakePhoneVoice();
    store ??= readyStore();
  }
  await tester.pumpWidget(
    app ??
        AppScope(
          now: now,
          store: store!,
          photos: photos ?? testPhotos(store),
          backup: backup ?? Backup(newFolder(), store),
          languages: languages ?? testLanguages,
          keys: keys,
          ai: testAi(respond),
          speech: speech ?? testSpeech(store),
          sounds: testSounds(store),
          haptics: testHaptics(store),
          child: home == null
              ? const OpenPagelexApp()
              : OpenPagelexApp(home: home),
        ),
  );
  await tester.pumpAndSettle();
}

/// The scrolling content of a page or a panel, not a list inside it.
final findPage = find.byWidgetPredicate(
  (widget) => widget is ScrollView && !widget.shrinkWrap,
);

/// Scrolls the open page to [finder], clear of the floating panels.
Future<void> scrollTo(WidgetTester t, Finder finder) async {
  final list = findPage.hitTestable();
  if (finder.hitTestable().evaluate().isEmpty && list.evaluate().isNotEmpty) {
    final position = t
        .state<ScrollableState>(
          find
              .descendant(of: list.last, matching: find.byType(Scrollable))
              .first,
        )
        .position;
    position.jumpTo(0);
    await t.pumpAndSettle();
    while (finder.hitTestable().evaluate().isEmpty &&
        position.extentAfter > 0) {
      position.jumpTo(position.pixels + 100);
      await t.pumpAndSettle();
    }
  }
  // A panel is built whole.
  if (list.evaluate().isEmpty &&
      finder.hitTestable().evaluate().isEmpty &&
      finder.evaluate().length == 1) {
    await t.ensureVisible(finder);
    await t.pumpAndSettle();
  }
}

/// Swipes from the left edge over [share] of the screen at [y], fast or with a stop at the end.
Future<void> swipeBack(
  WidgetTester t, {
  double share = 0.8,
  double y = 300,
  bool isFast = false,
}) async {
  final width = t.view.physicalSize.width / t.view.devicePixelRatio;
  final finger = await t.startGesture(Offset(5, y));
  for (var step = 1; step <= 10; step++) {
    await finger.moveBy(
      Offset(width * share / 10, 0),
      timeStamp: Duration(milliseconds: 10 * step),
    );
  }
  final end = Duration(milliseconds: isFast ? 100 : 1100);
  if (!isFast) await finger.moveBy(Offset.zero, timeStamp: end);
  await finger.up(timeStamp: end);
  await t.pumpAndSettle();
}

/// Labels in the order in which a screen reader goes through the screen.
List<String> readingOrder(WidgetTester t) => [
  for (final node in t.semantics.simulatedAccessibilityTraversal()) node.label,
];

/// The button that starts the main set of words of 'Spelling' or 'Dictation' on the screen with both.
Finder startOf(String exercise) {
  final buttons = find.descendant(
    of: find.byType(ExercisesScreen),
    matching: find.byWidgetPredicate(
      (widget) =>
          widget is AppButton &&
          (widget.label.startsWith('Practice') ||
              widget.label.startsWith('Пройти')),
    ),
  );
  return switch (exercise) {
    'Spelling' || 'Написание' => buttons.first,
    'Dictation' || 'Диктант' => buttons.last,
    _ => throw ArgumentError.value(exercise),
  };
}

/// Taps [finder] after scrolling the open page to it.
Future<void> tapOn(WidgetTester t, Finder finder) async {
  await scrollTo(t, finder);
  await t.tap(finder.hitTestable());
  await t.pumpAndSettle();
  // Sooner a new button at the bottom of a review takes no tap.
  await t.pump(Motion.secondTap);
}

/// "More" over the button, only while it is seen. With a large text it has no word.
Finder moreTag() => find.byElementPredicate(
  (element) =>
      '${element.widget.runtimeType}' == '_More' &&
      element.findAncestorWidgetOfExactType<Opacity>()!.opacity == 1,
);

/// Where the text of an answer fades over the button.
final fadeOverButton = find.byWidgetPredicate(
  (widget) =>
      widget is Container &&
      switch (widget.decoration) {
        BoxDecoration(gradient: LinearGradient(stops: [0, .72])) => true,
        _ => false,
      },
);

/// Lets [phone] read the word that comes by itself after an answer, if there is one. Otherwise it
/// may begin or not at the end of a test, as the length of the animations changes with the card.
Future<void> hearAnswer(WidgetTester t, FakePhoneVoice phone) async {
  await t.pump(const Duration(seconds: 1));
  if (phone.words.isNotEmpty) await phone.finished('spoken');
  await t.pumpAndSettle();
}

/// The waiting ring on the screen has the right size, and its drop stands out from [back] by 3 to 1.
void expectRingIsSeen(
  WidgetTester t,
  Color back, {
  double size = Sizes.ringSmall,
}) {
  final ring = find.byType(WaitRing);
  expect(t.getSize(ring), Size.square(size));
  final drop = Color.alphaBlend(t.widget<WaitRing>(ring).color, back);
  final [dark, light] = [drop.computeLuminance(), back.computeLuminance()]
    ..sort();
  expect((light + .05) / (dark + .05), greaterThanOrEqualTo(3));
}

/// Photos are prepared and decoded in real time, which stands still in a widget
/// test: waits until no photo is loading and every picture is there.
Future<void> settlePhotos(WidgetTester t) async {
  // Test time, not a real wait: sheets close, screens open, the work starts.
  for (var i = 0; i < 20; i++) {
    await t.pump(const Duration(milliseconds: 50));
  }
  bool loading() =>
      t.any(find.byType(WaitRing, skipOffstage: false)) ||
      t
          .widgetList<RawImage>(find.byType(RawImage, skipOffstage: false))
          .any((picture) => picture.image == null);
  for (var i = 0; i < 2000 && loading(); i++) {
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
    await t.pump(const Duration(milliseconds: 50));
  }
  await t.pumpAndSettle();
}

/// Over the places of [blots] every touch goes to the blot whose color is seen there, and to none
/// where the background is seen. Returns the points by blot, null for the background.
Future<Map<Ink?, List<Offset>>> expectTouchesAsSeen(
  WidgetTester t,
  Finder blots,
) async {
  final colors = AppTheme.of(t.element(blots.first));
  final owners = {
    colors.bg: null,
    for (final who in Ink.values) ...{
      inkColors(colors, who).body: who,
      inkColors(colors, who).belly: who,
    },
  };
  final targets = {
    for (final element in blots.evaluate())
      t.renderObject(
        find.descendant(
          of: find.byElementPredicate((e) => e == element),
          matching: find.byType(Listener),
        ),
      ): (element.widget as Blot).who,
  };
  final screen = Offset.zero & t.view.physicalSize / t.view.devicePixelRatio;
  final area = blots
      .evaluate()
      .map((e) => t.getRect(find.byElementPredicate((other) => other == e)))
      .reduce((a, b) => a.expandToInclude(b))
      .intersect(screen.deflate(1));
  final width = t.view.physicalSize.width.toInt();
  final shot = ByteData.sublistView(await pixels(t));
  final seen = <Ink?, List<Offset>>{};
  for (var y = area.top + 1; y < area.bottom; y += 4) {
    for (var x = area.left + 1; x < area.right; x += 4) {
      final pixel = Offset(x, y) * t.view.devicePixelRatio;
      final index = pixel.dy.floor() * width + pixel.dx.floor();
      int at(int step) => shot.getUint32((index + step) * 4);
      final rgba = at(0);
      final color = Color((rgba & 0xFF) << 24 | rgba >> 8);
      // An edge pixel belongs to both sides.
      final isEdge = [1, -1, width, -width].any((step) => at(step) != rgba);
      if (isEdge || !owners.containsKey(color)) continue;
      final hits = HitTestResult();
      t.binding.hitTestInView(hits, Offset(x, y), t.view.viewId);
      expect(
        [for (final hit in hits.path) ?targets[hit.target]],
        [?owners[color]],
        reason: 'at $x, $y',
      );
      (seen[owners[color]] ??= []).add(Offset(x, y));
    }
  }
  return seen;
}
