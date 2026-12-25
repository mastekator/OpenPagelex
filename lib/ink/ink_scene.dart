import 'ink_body.dart';

/// A movement that a `Blot` plays once. Every new object is a new movement, so
/// a rebuild with the same one plays nothing.
class InkScene {
  InkScene(this.play, {this.fromBelow = false});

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

  /// A blot that was not on the screen grows from below into its place.
  final bool fromBelow;
}
