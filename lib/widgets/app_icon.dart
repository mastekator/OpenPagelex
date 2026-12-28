import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// Decorative: the control around it carries the label. Grows with the text up to
/// 1.6 times, so the text next to it keeps its room.
class AppIcon extends StatelessWidget {
  const AppIcon(this.name, {super.key, required this.color, this.size});

  /// File name in `assets/icons/`.
  final String name;
  final Color color;

  /// Instead of [sizeOf].
  final double? size;

  static double sizeOf(BuildContext context) =>
      MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.6).scale(25);

  @override
  Widget build(BuildContext context) {
    final size = this.size ?? sizeOf(context);
    return SvgPicture.asset(
      'assets/icons/$name.svg',
      width: size,
      height: size,
      colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
      excludeFromSemantics: true,
    );
  }
}
