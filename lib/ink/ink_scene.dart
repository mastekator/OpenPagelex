import 'dart:ui' show Offset;

import 'ink_body.dart';

/// A movement that a `Blot` plays once. Every new object is a new movement, so
/// a rebuild with the same one plays nothing.
class InkScene {
  InkScene(
    this.play, {
    this.fromBelow = false,
    this.hidesText = false,
    this.keepsLook = false,
    this.source,
  });

  /// The app has started: the blot of the day gathers from drops, in a place of [width] points.
  /// [onFirst] runs when the first drop joins it, never if nobody sees that.
  InkScene.launch(InkPose pose, double width, {void Function()? onFirst})
    : this(
        (b) => b.gather(pose, 235 * 120 / width, 330 * 120 / width, onFirst),
        hidesText: true,
      );

  /// A small blot next to it, [i] is its number.
  InkScene.launchSmall(InkPose pose, int i)
    : this((b) => b.sprout(pose, .5 + i * .1));

  /// After a review the blot of the day still looks as before and then loses what has been [done],
  /// a share of the day. When nothing is left, it is glad.
  InkScene.drain(InkPose pose, double done)
    : this((b) {
        final isLast = pose.joyful;
        b
          ..wait(pose.alone, .1)
          // Beside the number, or above the headline.
          ..drain(done > .3 ? 5 : 4, isLast ? 62 : 96);
        if (!isLast) return;
        b.later(
          .8,
          () => b
            ..hop(380)
            ..burst(4, 430, from: -1.3, to: 1.3)
            ..pose = pose,
        );
      }, hidesText: true);

  /// A small blot next to it changes with a hop.
  InkScene.drainSmall(InkPose pose, int i)
    : this((b) {
        final delay = .5 + i * .12;
        b
          ..wait(pose, delay)
          ..later(
            delay,
            () => b
              ..fill()
              ..hop(pose.joyful ? 260 : 90),
          );
      });

  /// A finished day goes on: the blot is still [from] of its new width and glad, then drops leave
  /// [source] on the page and fill it. [onFirst] is as in [InkScene.launch].
  InkScene.fill(
    InkPose pose,
    double from,
    Offset source, {
    void Function()? onFirst,
  }) : this(
         (b) => b.pour(pose, 5, from, onFirst),
         hidesText: true,
         keepsLook: true,
         source: source,
       );

  /// A small blot next to it changes with a hop.
  InkScene.fillSmall(InkPose pose, int i)
    : this((b) {
        final delay = .3 + i * .12;
        b
          ..wait(pose, delay)
          ..later(
            delay,
            () => b
              ..fill()
              ..hop(160),
          );
      }, keepsLook: true);

  /// A right answer: a hop and a splash.
  InkScene.good()
    : this(
        (b) => b.later(
          .02,
          () => b
            ..hop(330)
            ..burst(4, 460, from: -1.2, to: 1.2),
        ),
        fromBelow: true,
      );

  /// The one that asks is glad too, but less.
  InkScene.goodAsker()
    : this(
        (b) => b.later(
          .08,
          () => b
            ..hop(210)
            ..burst(2, 330, from: -.8, to: .8),
        ),
      );

  /// A wrong answer: spreads into a puddle and gathers again.
  InkScene.bad()
    : this((b) {
        b
          ..pose = InkPose.puddle
          ..later(
            .42,
            () => b
              ..pose = InkPose.bad
              ..kick(0, 160),
          );
      }, fromBelow: true);

  /// One drop is out of place and comes back. It flies to the left: the typed
  /// word is above and would cover it.
  InkScene.typo()
    : this(
        (b) => b.later(.28, () => b.burst(1, 640, from: -1.1, r: 9)),
        fromBelow: true,
      );

  /// "I don't know" and a postponed card.
  InkScene.nod() : this((b) => b.hop(110), fromBelow: true);

  /// The next question.
  InkScene.ask()
    : this(
        (b) => b
          ..kick(1.6, 260)
          ..hop(70),
      );

  final void Function(InkBody body) play;

  /// The text in the way of the blot comes only when it has left the place.
  final bool hidesText;

  /// It starts from the look that the blot had in the same place, not from the new one.
  final bool keepsLook;

  /// Where on the page its drops come from.
  final Offset? source;

  /// Who has played it or could not in time: a blot built again, for example after scrolling,
  /// does not start it once more.
  final playedBy = <Ink>{};

  /// A blot that was not on the screen grows from below into its place.
  final bool fromBelow;
}
