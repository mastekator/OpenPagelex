import 'dart:ui' show ImageFilter;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/widgets.dart';

import '../app_scope.dart';
import '../theme/theme.dart';

/// Material of a panel that floats over the content: blur, tint and a soft edge on
/// the side of the content. Solid when the system asks for less transparency.
class Glass extends StatelessWidget {
  const Glass({
    super.key,
    this.visible = true,
    this.strength,
    required this.softTop,
    required this.tint,
    required this.solid,
  });

  /// Comes and goes by itself in a moment.
  final bool visible;

  /// From 0 to 1, replaces [visible]: the panel follows it in the same frame.
  final ValueListenable<double>? strength;

  /// True for panels at the bottom, false for panels at the top.
  final bool softTop;
  final Color tint;
  final Color solid;

  @override
  Widget build(BuildContext context) {
    final opaque = AppScope.of(context).reduceTransparency;
    Widget panel(BuildContext _, double t, Widget? _) => _panel(t, opaque);
    // The filters fade by themselves: they do not work inside an Opacity layer.
    return IgnorePointer(
      child: switch (strength) {
        final strength? => ValueListenableBuilder(
          valueListenable: strength,
          builder: panel,
        ),
        null => TweenAnimationBuilder<double>(
          tween: Tween(end: visible ? 1 : 0),
          duration: const Duration(milliseconds: 200),
          builder: panel,
        ),
      },
    );
  }

  Widget _panel(double t, bool opaque) {
    if (t == 0) return const SizedBox.expand();
    if (opaque) {
      return Padding(
        padding: EdgeInsets.only(
          top: softTop ? Sizes.softEdge : 0,
          bottom: softTop ? 0 : Sizes.softEdge,
        ),
        child: ColoredBox(
          color: solid.withValues(alpha: t),
          child: const SizedBox.expand(),
        ),
      );
    }
    final color = tint.withValues(alpha: tint.a * t);
    final clear = tint.withValues(alpha: 0);
    // A blur cannot be masked, so the soft edge is three strips, each weaker.
    final edge = [
      for (final (i, part) in const [.15, .35, .65].indexed)
        SizedBox(
          height: Sizes.softEdge / 3,
          child: _Blur(
            sigma: Sizes.blur * part * t,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: softTop ? Alignment.topCenter : Alignment.bottomCenter,
                  end: softTop ? Alignment.bottomCenter : Alignment.topCenter,
                  colors: [
                    Color.lerp(clear, color, i / 3)!,
                    Color.lerp(clear, color, (i + 1) / 3)!,
                  ],
                ),
              ),
            ),
          ),
        ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (softTop) ...edge,
        Expanded(
          child: _Blur(
            sigma: Sizes.blur * t,
            child: ColoredBox(color: color),
          ),
        ),
        if (!softTop) ...edge.reversed,
      ],
    );
  }
}

class _Blur extends StatelessWidget {
  const _Blur({required this.sigma, required this.child});

  final double sigma;
  final Widget child;

  @override
  Widget build(BuildContext context) => ClipRect(
    child: BackdropFilter(
      filter: ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
      child: child,
    ),
  );
}
