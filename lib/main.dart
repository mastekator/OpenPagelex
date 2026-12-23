// Spike for OPL-4, not production code: is the liquid blot smooth with CustomPainter?
// AUTO=true plays all scenes for 20 s, prints one line with the frame times and stops.
import 'dart:async';
import 'dart:math';
import 'dart:ui' show FramePhase;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:sensors_plus/sensors_plus.dart';

import 'ink/ink_body.dart';

const _auto = bool.fromEnvironment('AUTO');

void main() => runApp(const MaterialApp(home: InkSpike()));

/// One clock for all characters. Full rate while something moves, 30 fps at rest.
class InkStage extends ChangeNotifier {
  InkStage(TickerProvider vsync) {
    _ticker = vsync.createTicker(_tick)..start();
  }

  final tilt = InkTilt();
  final blue = InkBody();
  final pink = InkBody(phase: 2.1, way: 7, tiltK: 110, tiltC: 15);
  final amber = InkBody(phase: 4.2, way: 3, tiltK: 35, tiltC: 11);
  late final bodies = [blue, pink, amber];
  late final Ticker _ticker;
  Timer? _rest;
  Duration _last = Duration.zero;
  double _acc = 0;

  void _tick(Duration now) {
    advance((now - _last).inMicroseconds / 1e6);
    _last = now;
    if (!bodies.any((b) => b.busy)) {
      // A running Ticker asks for every display frame, so at rest a timer drives the clock.
      _ticker.stop();
      _rest = Timer.periodic(const Duration(milliseconds: 33), (_) {
        advance(.033);
        if (bodies.any((b) => b.busy)) wake();
      });
    }
  }

  void wake() {
    _rest?.cancel();
    _rest = null;
    if (_ticker.isActive) return;
    _last = Duration.zero;
    unawaited(_ticker.start());
  }

  void advance(double seconds) {
    _acc += min(.05, seconds);
    while (_acc >= inkStep) {
      _acc -= inkStep;
      tilt.step(inkStep);
      for (final b in bodies) {
        b.step(inkStep, tilt);
      }
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _rest?.cancel();
    _ticker.dispose();
    super.dispose();
  }
}

class _InkPainter extends CustomPainter {
  _InkPainter(this.stage, this.body, this.color, this.belly)
    : super(repaint: stage);
  final InkStage stage;
  final InkBody body;
  final Color color, belly;

  @override
  void paint(Canvas canvas, Size size) {
    final unit = size.width / 120;
    canvas
      ..translate(size.width / 2, size.height / 2)
      ..scale(unit);
    body.paint(canvas, color, belly, const Color(0xFFFF7FB2), unit);
  }

  @override
  bool shouldRepaint(_InkPainter old) => old.body != body;
}

class InkSpike extends StatefulWidget {
  const InkSpike({super.key});

  @override
  State<InkSpike> createState() => _InkSpikeState();
}

class _InkSpikeState extends State<InkSpike>
    with SingleTickerProviderStateMixin {
  late final stage = InkStage(this);
  final _ui = <double>[], _raster = <double>[], _gap = <double>[];
  int _lastVsync = 0;
  String _stats = 'Play the scenes, then press Stats';
  StreamSubscription<AccelerometerEvent>? _sensor;

  late final scenes = <String, void Function()>{
    'Right': () {
      stage.blue
        ..pose(InkPose.good)
        ..hop(330)
        ..burst(4, 330);
      stage.pink
        ..pose(InkPose.good)
        ..hop(160);
    },
    'Wrong': () => stage.blue
      ..pose(InkPose.flat)
      ..kick(pi, 200),
    'Calm': () {
      for (final b in stage.bodies) {
        b.pose(InkPose.calm);
      }
    },
    'Size': () => stage.blue.size = stage.blue.size == 1 ? .44 : 1,
  };

  @override
  void initState() {
    super.initState();
    SchedulerBinding.instance.addTimingsCallback((list) {
      for (final t in list) {
        final v = t.timestampInMicroseconds(FramePhase.vsyncStart);
        _ui.add(t.buildDuration.inMicroseconds / 1000);
        _raster.add(t.rasterDuration.inMicroseconds / 1000);
        if (_lastVsync > 0) _gap.add((v - _lastVsync) / 1000);
        _lastVsync = v;
      }
    });
    _sensor =
        accelerometerEventStream(
          samplingPeriod: const Duration(microseconds: 16667),
        ).listen((e) {
          stage.tilt.hold(-e.x / 9.81, e.y / 9.81, -e.z / 9.81);
        }, onError: (Object _) {});
    if (_auto) unawaited(_play());
  }

  Future<void> _play() async {
    for (var i = 0; i < 20; i++) {
      _run(scenes.values.elementAt(i % scenes.length));
      await Future<void>.delayed(const Duration(seconds: 1));
    }
    _show();
    debugPrint('INK $_stats');
  }

  void _run(void Function() scene) {
    scene();
    stage.wake();
  }

  void _show() => setState(() {
    String line(String name, List<double> all) {
      final s = [...all]..sort();
      double at(double q) => s[min(s.length - 1, (s.length * q).floor())];
      return '$name: median ${at(.5).toStringAsFixed(2)}, '
          '95% ${at(.95).toStringAsFixed(2)}, max ${at(1).toStringAsFixed(2)} ms';
    }

    if (_ui.isEmpty || _gap.isEmpty) return;
    _stats =
        '${_ui.length} frames; ${line('UI', _ui)}; '
        '${line('raster', _raster)}; ${line('gap', _gap)}';
    _ui.clear();
    _raster.clear();
    _gap.clear();
  });

  @override
  void dispose() {
    unawaited(_sensor?.cancel());
    stage.dispose();
    super.dispose();
  }

  Widget _blot(InkBody b, double size, Color color, Color belly) =>
      GestureDetector(
        onTapDown: (d) => _run(() {
          final o = d.localPosition - Offset(size / 2, size / 2);
          b
            ..kick(atan2(o.dx, -o.dy), -330, .6)
            ..hop(60);
        }),
        child: RepaintBoundary(
          child: CustomPaint(
            size: Size.square(size),
            painter: _InkPainter(stage, b, color, belly),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xFFC4EAFF),
    body: SafeArea(
      child: Column(
        children: [
          const Spacer(),
          _blot(
            stage.blue,
            286,
            const Color(0xFF2F66F6),
            const Color(0xFF1B45BE),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              _blot(
                stage.pink,
                110,
                const Color(0xFFFF7FB2),
                const Color(0xFFD9508A),
              ),
              _blot(
                stage.amber,
                80,
                const Color(0xFFFFB52E),
                const Color(0xFFDE8B00),
              ),
            ],
          ),
          const Spacer(),
          Padding(padding: const EdgeInsets.all(16), child: Text(_stats)),
          Wrap(
            spacing: 8,
            children: [
              for (final s in scenes.entries)
                FilledButton(
                  onPressed: () => _run(s.value),
                  child: Text(s.key),
                ),
              OutlinedButton(onPressed: _show, child: const Text('Stats')),
            ],
          ),
        ],
      ),
    ),
  );
}
