import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openpagelex/ink/ink_skin.dart';
import 'package:openpagelex/theme/theme.dart';

const size = Size(300, 58);
const button = (radius: Radii.blobby, border: EdgeInsets.zero, lip: 5.0);

/// The other shapes in the app, as big as they are there. The way of the bottom border under the
/// finger is the last.
final shapes = <(String, SkinShape, Size, double)>[
  (
    'the main button of a work screen',
    (radius: Radii.blobby, border: EdgeInsets.zero, lip: 4),
    const Size(300, 58),
    1,
  ),
  (
    'the white button of a work screen',
    (radius: Radii.blobby, border: const EdgeInsets.all(1.5), lip: 0),
    const Size(300, 58),
    1.5,
  ),
  (
    'the white button in the dark theme',
    (radius: Radii.blobby, border: const EdgeInsets.all(2), lip: 5),
    const Size(300, 58),
    2.75,
  ),
  (
    'the button that plays the word',
    (radius: Radii.blobbyCard, border: EdgeInsets.zero, lip: 0),
    const Size(328, 74),
    0,
  ),
  for (final (i, radius) in Radii.options.indexed)
    for (final size in const [Size(160, 100), Size(328, 60)])
      (
        'option $i of ${size.width}',
        (radius: radius, border: const EdgeInsets.fromLTRB(2, 2, 2, 6), lip: 0),
        size,
        3,
      ),
];
const finger = Offset(150, 0);

void play(InkSkin skin, double seconds, {int fps = 120}) {
  for (var i = 0; i < seconds * fps; i++) {
    skin.advance(Duration(microseconds: 1000000 ~/ fps));
  }
}

/// Where the [path] begins and ends on a vertical line.
(double, double) across(Path path, double x) {
  final inside = [
    for (var y = -20.0; y < 120; y += .05)
      if (path.contains(Offset(x, y))) y,
  ];
  return (inside.first, inside.last);
}

void main() {
  test('the first frame has the shape of the button at rest', () {
    final skin = InkSkin(size, button)..press(finger);
    for (final x in [6.0, 14.0, 150.0, 286.0, 294.0]) {
      final (top, bottom) = across(skin.body, x);
      final (faceTop, faceBottom) = across(skin.face, x);
      final (rimBottom, _) = across(skin.faceBelowRim, x);
      expect(faceTop, moreOrLessEquals(top, epsilon: .1));
      expect(bottom - faceBottom, moreOrLessEquals(5, epsilon: .4));
      expect(rimBottom - top, moreOrLessEquals(4, epsilon: .4));
    }
    final (top, bottom) = across(skin.body, 150);
    expect(top, moreOrLessEquals(0, epsilon: .1));
    expect(bottom, moreOrLessEquals(58, epsilon: .1));
  });

  test('the edge goes in under the finger and out at the sides', () {
    final skin = InkSkin(size, button)..press(finger);
    play(skin, 1);
    expect(skin.depth, moreOrLessEquals(1, epsilon: .01));
    final (under, _) = across(skin.body, 150);
    final (aside, _) = across(skin.body, 40);
    // Pressing alone moves the top 4 pt down.
    expect(under, greaterThan(6));
    expect(aside, lessThan(4));
    expect(skin.body.getBounds().left, lessThan(-1));
    expect(skin.body.getBounds().right, greaterThan(301));
    final (_, bottom) = across(skin.body, 150);
    final (_, faceBottom) = across(skin.face, 150);
    expect(bottom - faceBottom, moreOrLessEquals(1.25, epsilon: .1));
  });

  test('calms down while held and after the finger is gone', () {
    final skin = InkSkin(size, button)..press(finger);
    expect(skin.busy, isTrue);
    play(skin, 2);
    expect(skin.busy, isFalse);
    skin.release();
    expect(skin.busy, isTrue);
    play(skin, 2);
    expect(skin.busy, isFalse);
    expect(skin.depth, moreOrLessEquals(0, epsilon: .01));
    final rest = InkSkin(size, button).body.getBounds();
    final now = skin.body.getBounds();
    expect(now.top, moreOrLessEquals(rest.top, epsilon: .1));
    expect(now.left, moreOrLessEquals(rest.left, epsilon: .1));
    expect(now.right, moreOrLessEquals(rest.right, epsilon: .1));
  });

  test('moves the same at 60 and 120 frames a second', () {
    final slow = InkSkin(size, button)..press(finger);
    final fast = InkSkin(size, button)..press(finger);
    play(slow, .2, fps: 60);
    play(fast, .2);
    expect(slow.depth, moreOrLessEquals(fast.depth, epsilon: .02));
    final (a, _) = across(slow.body, 150);
    final (b, _) = across(fast.body, 150);
    expect(a, moreOrLessEquals(b, epsilon: .2));
  });

  test('a long pause does not break the shape', () {
    final skin = InkSkin(size, button)..press(finger);
    for (var i = 0; i < 20; i++) {
      skin.advance(const Duration(seconds: 5));
    }
    final bounds = skin.body.getBounds();
    expect(bounds.isFinite, isTrue);
    expect(
      const Rect.fromLTRB(-12, -12, 312, 70).contains(bounds.topLeft),
      isTrue,
    );
    expect(bounds.bottom, lessThan(70));
  });

  test('a new size starts over, also under the finger', () {
    final skin = InkSkin(size, button)..press(finger);
    play(skin, .1);
    skin.fit(const Size(200, 90));
    expect(skin.body.getBounds().right, lessThan(212));
    expect(skin.busy, isTrue);
    play(skin, 1);
    final (_, bottom) = across(skin.body, 100);
    expect(bottom, greaterThan(88));
    expect(skin.busy, isFalse);
  });

  for (final (name, shape, size, pressed) in shapes) {
    group(name, () {
      /// The whole plate and its face as the app draws them at rest.
      void expectRest(InkSkin skin) {
        final outer = Path()
          ..addRRect(shape.radius.toRRect(Offset.zero & size).scaleRadii());
        final face = Path.combine(
          PathOperation.intersect,
          Path()..addRRect(InkSkin.inside(size, shape.radius, shape.border)),
          outer.shift(Offset(0, -shape.lip)),
        );
        for (final (now, rest) in [(skin.body, outer), (skin.face, face)]) {
          for (final share in [.03, .06, .1, .3, .5, .7, .9, .94, .97]) {
            final x = size.width * share;
            final (top, bottom) = across(now, x);
            final (restTop, restBottom) = across(rest, x);
            expect(top, moreOrLessEquals(restTop, epsilon: .5));
            expect(bottom, moreOrLessEquals(restBottom, epsilon: .5));
          }
          final a = now.getBounds(), b = rest.getBounds();
          expect(a.left, moreOrLessEquals(b.left, epsilon: .3));
          expect(a.right, moreOrLessEquals(b.right, epsilon: .3));
        }
      }

      test('begins and ends with the shape at rest', () {
        final skin = InkSkin(size, shape)..press(Offset(size.width / 2, 20));
        expectRest(skin);
        play(skin, 1);
        skin.release();
        play(skin, 2);
        expect(skin.busy, isFalse);
        expectRest(skin);
      });

      test('gets thinner below under the finger', () {
        final skin = InkSkin(size, shape)..press(Offset(size.width / 2, 20));
        play(skin, 2);
        final (_, bottom) = across(skin.body, size.width / 2);
        final (_, face) = across(skin.face, size.width / 2);
        expect(bottom - face, moreOrLessEquals(pressed, epsilon: .1));
      });
    });
  }
}
