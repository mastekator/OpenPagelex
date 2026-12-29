// All poses of the blots and their movements, for screenshots and frame times.
// Not a part of the app:
//   flutter run -t tool/ink_gallery.dart
//   flutter run --profile -t tool/ink_gallery.dart --dart-define=AUTO=true
// With AUTO it plays the movements for 20 seconds, then the bars alone for 10, then a list of 30
// lessons in a phone that is rocked for 10, and prints the frame times of each.
import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/cupertino.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart';
import 'package:openpagelex/ai/ai_client.dart';
import 'package:openpagelex/ai/ai_keys.dart';
import 'package:openpagelex/app.dart';
import 'package:openpagelex/app_scope.dart';
import 'package:openpagelex/data/backup.dart';
import 'package:openpagelex/data/draft_photos.dart';
import 'package:openpagelex/data/languages.dart';
import 'package:openpagelex/data/store.dart';
import 'package:openpagelex/ink/ink_body.dart';
import 'package:openpagelex/ink/ink_scene.dart';
import 'package:openpagelex/ink/ink_stage.dart';
import 'package:openpagelex/ink/ink_trail.dart';
import 'package:openpagelex/speech/haptics.dart';
import 'package:openpagelex/speech/sounds.dart';
import 'package:openpagelex/speech/speech.dart';
import 'package:openpagelex/study/word_level.dart';
import 'package:openpagelex/theme/theme.dart';
import 'package:openpagelex/widgets/app_card.dart';
import 'package:openpagelex/widgets/app_page.dart';
import 'package:openpagelex/widgets/app_switch.dart';
import 'package:openpagelex/widgets/glass.dart';
import 'package:openpagelex/widgets/ink_bars.dart';
import 'package:openpagelex/widgets/running_drop.dart';
import 'package:openpagelex/widgets/segments.dart';
import 'package:openpagelex/widgets/soft_edge.dart';
import 'package:openpagelex/widgets/typed_answer.dart';
import 'package:openpagelex/widgets/wait_ring.dart';
import 'package:sqlite3/sqlite3.dart' show sqlite3;

const _auto = bool.fromEnvironment('AUTO');

const _poses = {
  'Calm': InkPose.calm,
  'Good': InkPose.good,
  'Bad': InkPose.bad,
  'Puddle': InkPose.puddle,
  'Shut': InkPose.shut,
};

/// The scenes of a question with the poses they end in.
final _scenes = <String, (InkScene Function(), InkPose)>{
  'Right answer': (InkScene.good, InkPose.good),
  'Right answer, asker': (InkScene.goodAsker, InkPose.good),
  'Wrong answer': (InkScene.bad, InkPose.bad),
  'Typo': (InkScene.typo, InkPose.calm),
  'Don’t know': (InkScene.nod, InkPose.calm),
  'Next question': (InkScene.ask, InkPose.calm),
};

InkPose _day(double left) => InkPose.day(left, numberOutside: left < .75);

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  const languages = Languages([]);
  final store = Store(sqlite3.openInMemory(), now: DateTime.now);
  final client = Client();
  final folder = Directory.systemTemp.createTempSync();
  runApp(
    AppScope(
      store: store,
      photos: DraftPhotos(Directory('${folder.path}/drafts'), store),
      backup: Backup(Directory('${folder.path}/backup'), store),
      languages: languages,
      keys: const AiKeys(),
      ai: AiClient(client, const AiKeys()),
      speech: Speech(
        store,
        languages,
        keys: const AiKeys(),
        client: client,
        folder: Directory('${folder.path}/voice'),
      ),
      sounds: Sounds(store),
      haptics: Haptics(store),
      child: const OpenPagelexApp(home: _auto ? _Live() : _Gallery()),
    ),
  );
}

class _Gallery extends StatelessWidget {
  const _Gallery();

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final screen = MediaQuery.widthOf(context);
    return AppPage(
      title: 'Poses',
      navBar: false,
      children: [
        CupertinoButton(
          onPressed: () => Navigator.of(context)
              .push(CupertinoPageRoute<void>(builder: (_) => const _Live())),
          child: const Text('Movements'),
        ),
        const _Bars(),
        const SizedBox(height: Space.s24),
        // One character has one body; with reduced motion each place shows its
        // own still pose.
        AppScopeData(
          now: scope.now,
          day: scope.day,
          store: scope.store,
          photos: scope.photos,
          backup: scope.backup,
          languages: scope.languages,
          keys: scope.keys,
          ai: scope.ai,
          speech: scope.speech,
          sounds: scope.sounds,
          haptics: scope.haptics,
          hasVoice: scope.hasVoice,
          postponedBecause: scope.postponedBecause,
          hasSystemVoice: scope.hasSystemVoice,
          phoneReducesMotion: scope.phoneReducesMotion,
          reduceMotion: true,
          reduceTransparency: scope.reduceTransparency,
          child: Column(
            children: [
              for (final MapEntry(:key, value: pose) in _poses.entries) ...[
                Text(key, style: AppText.sub),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: Space.s16),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      for (final who in Ink.values)
                        Blot(who, pose: pose, width: 72),
                    ],
                  ),
                ),
              ],
              for (final left in [1.0, .5, .125, 0.0]) ...[
                Text('Left: $left', style: AppText.sub),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: Space.s24),
                  child: Blot(
                    Ink.blot,
                    pose: _day(left),
                    width: InkPose.dayWidth(left, screen),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// The waiting bar, the waiting rings, the progress of a download and of a session, the drops of the
/// tabs, of the menu and of a switch, the color of two answers. They go on by themselves.
class _Bars extends StatefulWidget {
  const _Bars();

  @override
  State<_Bars> createState() => _BarsState();
}

class _BarsState extends State<_Bars> {
  static const _all = 24;
  int _done = 5;
  late final Timer _timer;

  @override
  void initState() {
    super.initState();
    // Sooner than the ink comes to rest.
    _timer = Timer.periodic(
      const Duration(milliseconds: 600),
      (_) => setState(() => _done = (_done + 1) % (_all + 1)),
    );
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  /// An option that is answered every other time.
  Widget _answer(
    BuildContext context,
    BorderRadius radius, {
    required bool isRight,
  }) {
    final c = AppTheme.of(context);
    final isAnswered = _done.isOdd;
    final plate = answerDecoration(
      color: !isAnswered
          ? c.surf
          : isRight
          ? c.good
          : c.bad,
      border: isAnswered ? c.onGood : c.line,
      radius: radius,
    );
    return SoftEdge(
      shape: SoftPlate.shapeOf(plate),
      isColored: isAnswered,
      builder: (context, edge) => SoftPlate(
        edge,
        decoration: plate,
        under: c.surf,
        child: const SizedBox(height: Sizes.option),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Column(
    spacing: Space.s24,
    children: [
      const WaitBar(),
      FillBar(done: _done, of: _all, track: AppTheme.of(context).track),
      FillBar(
        done: _done,
        of: _all,
        requested: min(5, _all - _done),
        asks: _done < _all,
        track: AppTheme.of(context).trackCard,
      ),
      Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          for (final size in [Sizes.ringLarge, Sizes.ring, Sizes.ringPage])
            WaitRing(size: size, color: AppTheme.of(context).link),
          WaitRing.small(color: AppTheme.of(context).link),
          AppSwitch(_done.isOdd),
        ],
      ),
      Segments(
        const ['Words · 12', 'Texts · 3'],
        selected: _done % 2,
        onSelect: (_) {},
      ),
      Row(
        spacing: Space.s12,
        children: [
          for (final (i, radius) in Radii.options.indexed)
            Expanded(child: _answer(context, radius, isRight: i == 0)),
        ],
      ),
      // The drop of the menu runs over blurred glass.
      SizedBox(
        height: Sizes.menu,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Glass(
              softTop: true,
              tint: AppTheme.of(context).glass,
              solid: AppTheme.of(context).sheet,
            ),
            RunningDrop(
              place: _done % 3,
              places: 3,
              builder: (drop, repaint) => RepaintBoundary(
                child: CustomPaint(
                  painter: DropPainter(
                    drop,
                    places: 3,
                    spot: Sizes.tabSpot,
                    color: AppTheme.of(context).pri,
                    radius: Radii.work,
                    repaint: repaint,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    ],
  );
}

/// A made-up reading of the sensor, between the real ones if there are any: [right] is 1 when the
/// right side of the phone is down.
void _tilt(double right) => ServicesBinding.instance.channelBuffers.push(
  'dev.fluttercommunity.plus/sensors/accelerometer',
  const StandardMethodCodec().encodeSuccessEnvelope([
    -9.81 * right,
    9.81 * sqrt(1 - right * right),
    0.0,
    DateTime.now().microsecondsSinceEpoch.toDouble(),
  ]),
  (_) {},
);

class _Live extends StatefulWidget {
  const _Live();

  @override
  State<_Live> createState() => _LiveState();
}

class _LiveState extends State<_Live> {
  InkPose _pose = InkPose.calm;
  InkScene? _scene;
  double _left = 1;

  /// Of Today: the big blot and the two small ones.
  List<InkScene>? _today;
  final _timings = <FrameTiming>[];
  String _stats = '';

  /// Only the bars are on the screen, or only the lessons.
  bool _isBars = false, _isLessons = false;

  late final _actions = <String, VoidCallback>{
    for (final MapEntry(:key, :value) in _poses.entries)
      key: () => setState(() => _pose = value),
    for (final MapEntry(:key, value: (create, pose)) in _scenes.entries)
      key: () => setState(() {
        _scene = create();
        _today = null;
        _pose = pose;
      }),
    'App start': () => setState(() {
      _pose = _day(_left);
      _today = [
        InkScene.launch(_pose, InkPose.dayWidth(_left, 393)),
        for (final i in [0, 1]) InkScene.launchSmall(_small, i),
      ];
    }),
    'After a review': () => _review(1, .5),
    'All done': () => _review(.125, 0),
    'Splash': () => _play((b) {
      b
        ..hop(330)
        ..burst(4, 460, from: -1.2, to: 1.2);
    }),
    'Hop': () => _play((b) => b.hop(210)),
    'Kick': () => _play((b) => b.kick(1.6, 260)),
    'Size': () => setState(() {
      _left = _left == 0 ? 1 : max(0, _left - .5);
      _pose = _day(_left);
    }),
  };

  InkPose get _small => _left == 0 ? InkPose.good : InkPose.calm;

  Future<void> _review(double from, double to) async {
    void show(double left) => setState(() {
      _left = left;
      _pose = _day(left);
      _today = null;
    });
    show(from);
    await Future<void>.delayed(const Duration(milliseconds: 200));
    if (!mounted) return;
    show(to);
    _today = [
      InkScene.drain(_pose, from - to),
      for (final i in [0, 1]) InkScene.drainSmall(_small, i),
    ];
  }

  void _play(void Function(InkBody) scene) {
    for (final who in Ink.values) {
      InkStage.of(context).play(who, scene);
    }
  }

  @override
  void initState() {
    super.initState();
    SchedulerBinding.instance.addTimingsCallback(_timings.addAll);
    if (_auto) unawaited(_playAll());
  }

  @override
  void dispose() {
    SchedulerBinding.instance.removeTimingsCallback(_timings.addAll);
    super.dispose();
  }

  Future<void> _playAll() async {
    await Future<void>.delayed(const Duration(seconds: 2));
    _timings.clear();
    for (var i = 0; i < 40; i++) {
      if (!mounted) return;
      _actions.values.elementAt(i % _actions.length)();
      await Future<void>.delayed(const Duration(milliseconds: 500));
    }
    _showStats();
    debugPrint('INK $_stats');
    setState(() => _isBars = true);
    // The times of the last frames of the blots come up to a second later.
    await Future<void>.delayed(const Duration(seconds: 2));
    _timings.clear();
    await Future<void>.delayed(const Duration(seconds: 10));
    if (!mounted) return;
    _showStats();
    debugPrint('BARS $_stats');
    setState(() => _isLessons = true);
    await Future<void>.delayed(const Duration(seconds: 2));
    _timings.clear();
    final time = Stopwatch()..start();
    while (mounted && time.elapsed < const Duration(seconds: 10)) {
      _tilt(sin(time.elapsedMilliseconds / 1000 * 4));
      await SchedulerBinding.instance.endOfFrame;
    }
    if (!mounted) return;
    _showStats();
    debugPrint('LESSONS $_stats');
  }

  void _showStats() {
    if (_timings.isEmpty) return;
    String line(String name, Duration Function(FrameTiming) of) {
      final ms = [for (final t in _timings) of(t).inMicroseconds / 1000]
        ..sort();
      String at(double share) =>
          ms[((ms.length - 1) * share).round()].toStringAsFixed(2);
      return '$name ms: median ${at(.5)}, 95% ${at(.95)}, max ${at(1)}';
    }

    setState(
      () => _stats =
          '${_timings.length} frames; ${line('UI', (t) => t.buildDuration)}; '
          '${line('raster', (t) => t.rasterDuration)}',
    );
    _timings.clear();
  }

  @override
  Widget build(BuildContext context) {
    if (_isLessons) {
      return AppPage(
        title: 'Lessons',
        children: [
          Text(_stats, style: AppText.sub),
          for (var i = 0; i < 30; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: Space.s8),
              child: AppCard(
                child: LessonTrail({
                  WordLevel.learned: 4 * (i % 8),
                  WordLevel.growing: 20,
                  WordLevel.started: 10,
                  WordLevel.fresh: i.isEven ? 0 : 60 - 2 * i,
                }),
              ),
            ),
        ],
      );
    }
    if (_isBars) {
      return AppPage(
        title: 'Bars',
        children: [
          const _Bars(),
          Text(_stats, style: AppText.sub),
        ],
      );
    }
    final width = InkPose.dayWidth(_left, MediaQuery.widthOf(context));
    return AppPage(
      title: 'Movements',
      children: [
        SizedBox(
          height: 318,
          child: Center(
            child: Blot(
              Ink.blot,
              pose: _pose,
              width: width,
              scene: _today?[0] ?? _scene,
            ),
          ),
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            Blot(
              Ink.pink,
              pose: _today == null ? _pose : _small,
              width: 92,
              scene: _today?[1] ?? _scene,
            ),
            Blot(
              Ink.amber,
              pose: _today == null ? _pose : _small,
              width: 76,
              scene: _today?[2] ?? _scene,
            ),
          ],
        ),
        Wrap(
          children: [
            for (final MapEntry(:key, value: action) in _actions.entries)
              CupertinoButton(onPressed: action, child: Text(key)),
            CupertinoButton(onPressed: _showStats, child: const Text('Times')),
          ],
        ),
        Text(_stats, style: AppText.sub),
      ],
    );
  }
}
