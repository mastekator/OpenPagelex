import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openpagelex/ink/ink_body.dart';
import 'package:openpagelex/ink/ink_painter.dart';
import 'package:openpagelex/ink/ink_scene.dart';

const _color = Color(0xFF000000);
const _colors = (body: _color, belly: _color, cheek: _color);

/// Remembers which drops are joined to the blot: a neck is drawn right after its drop.
class _Necks extends Fake implements Canvas {
  _Necks(InkBody body) : _drops = [...body.drops.where((d) => !d.isWaiting)] {
    InkPainter(body, _colors, width: 120).paint(this, const Size.square(120));
  }

  final List<InkDrop> _drops;
  final joined = <(InkDrop, Path)>[];
  var _drop = -1, _scales = 0;

  @override
  void drawOval(Rect rect, Paint paint) => _drop++;

  /// The second scale starts the blot itself.
  @override
  void scale(double sx, [double? sy]) => _scales++;

  @override
  void drawPath(Path path, Paint paint) {
    if (_scales == 1) joined.add((_drops[_drop], path));
  }

  @override
  void save() {}
  @override
  void restore() {}
  @override
  void translate(double dx, double dy) {}
  @override
  void rotate(double radians) {}
  @override
  void transform(Float64List matrix4) {}
}

/// The length of every neck and its width in the thinnest place, in radii of its drop, for
/// [seconds] at 120 frames a second.
Iterable<({double long, double thin})> necks(
  InkBody body,
  double seconds,
) sync* {
  for (var i = 0; i < seconds * 120; i++) {
    body
      ..step()
      ..step();
    for (final (d, path) in _Necks(body).joined) {
      final far = sqrt(d.x * d.x + d.y * d.y);
      final edge = body.edge(atan2(d.x, -d.y)), gap = far - edge - d.r;
      final way = Offset(d.x, d.y) / far, across = Offset(-way.dy, way.dx);
      var thin = double.infinity;
      for (var at = .1; at < 1; at += .2) {
        final middle = way * (edge + gap * at);
        var inside = 0;
        for (var side = -1.0; side < 1; side += .05) {
          if (path.contains(middle + across * d.r * side)) inside++;
        }
        thin = min(thin, inside * .05);
      }
      yield (long: gap / d.r, thin: thin);
    }
  }
}

void main() {
  for (final who in Ink.values) {
    test('a touch never joins the drops around the glad ${who.name}', () {
      for (var i = 0; i < 80; i++) {
        final body = InkBody(who)..settle(InkPose.good);
        for (var k = 0; k < i * 29; k++) {
          body.step();
        }
        final angle = i * 2.4;
        body.poke(angle);
        expect(necks(body, .8), isEmpty, reason: 'touch $i');
        for (var k = 0; k < 5; k++) {
          body.poke(angle);
          expect(necks(body, k < 4 ? .12 : .8), isEmpty, reason: 'touches $i');
        }
      }
    });
  }

  final scenes = <String, void Function(InkBody)>{
    'becomes glad': (b) => b.pose = InkPose.good,
    'is glad no more': (b) => b
      ..settle(InkPose.good)
      ..pose = InkPose.calm,
    'splashes': (b) => b.play(InkScene.good().play),
    'asked and splashes': (b) => b.play(InkScene.goodAsker().play),
    'loses a drop': (b) => b.play(InkScene.typo().play),
    'gathers': (b) => b.play(InkScene.launch(InkPose.good, 200).play),
    'ends the day': (b) => b.play(InkScene.drain(InkPose.good, .35).play),
  };
  for (final MapEntry(key: name, value: start) in scenes.entries) {
    for (final who in Ink.values) {
      test('necks are short and thick when the ${who.name} one $name', () {
        final body = InkBody(who);
        start(body);
        final all = necks(body, 2.5).toList();
        expect(all, isNotEmpty);
        expect(all.map((n) => n.long).reduce(max), lessThan(.75));
        final apart = all.where((n) => n.long > 0).map((n) => n.thin);
        expect(apart.reduce(min), greaterThan(.5));
      });
    }
  }
}
