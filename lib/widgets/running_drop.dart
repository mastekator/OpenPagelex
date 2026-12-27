import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../app_scope.dart';
import '../ink/ink_drop.dart';
import '../ink/ink_motion.dart';

/// Moves a [Drop] to [place]. The child is built anew only when the drop comes under a place or
/// leaves it; everything between is drawn at the ticks of `repaint`.
class RunningDrop extends StatefulWidget {
  const RunningDrop({
    super.key,
    required this.place,
    required this.places,
    required this.builder,
  });

  final int place;

  /// How many there are.
  final int places;
  final Widget Function(Drop drop, Listenable repaint) builder;

  @override
  State<RunningDrop> createState() => _RunningDropState();
}

class _RunningDropState extends State<RunningDrop>
    with SingleTickerProviderStateMixin {
  late final _drop = Drop(widget.place);
  late final _clock = InkClock(this, (passed) {
    _drop.advance(passed);
    if (!listEquals(_built, _covered)) setState(() {});
    return _drop.busy;
  });

  /// What the child has been built with. A new width may change what is covered between two ticks.
  late List<bool> _built;

  List<bool> get _covered => [
    for (var i = 0; i < widget.places; i++) _drop.covers(i),
  ];

  void _move() {
    if (AppScope.of(context).reduceMotion) {
      _clock.stop();
      _drop.settle();
    } else if (_drop.busy) {
      _clock.start();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _move();
  }

  @override
  void didUpdateWidget(RunningDrop old) {
    super.didUpdateWidget(old);
    if (widget.place != old.place) _drop.go(widget.place);
    _move();
  }

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _built = _covered;
    return widget.builder(_drop, _clock);
  }
}

/// The drop in a row of equal places.
class DropPainter extends CustomPainter {
  const DropPainter(
    this.drop, {
    required this.places,
    this.spot,
    required this.color,
    required this.radius,
    required super.repaint,
  });

  final Drop drop;
  final int places;

  /// The size of the drop in the middle of its place. Null fills the place.
  final Size? spot;
  final Color color;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final place = Size(size.width / places, size.height);
    final spot = this.spot ?? place;
    final first = Rect.fromCenter(
      center: place.center(Offset.zero),
      width: spot.width,
      height: spot.height,
    );
    drop
      ..fit(first, first.translate(place.width, 0))
      ..paint(canvas, color, radius);
  }

  @override
  bool shouldRepaint(DropPainter old) => true;
}
