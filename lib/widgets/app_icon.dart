import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// Reads all icons ahead, one by one: an icon that is not in the cache yet is missing from its first
/// frames. What fails goes to [onError] and is read again when it is shown.
Future<void> loadIcons(void Function(Object, StackTrace) onError) async {
  try {
    final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
    for (final asset in manifest.listAssets()) {
      if (!asset.startsWith(AppIcon._folder)) continue;
      try {
        // The same key in the cache as that of [SvgPicture.asset].
        await SvgAssetLoader(asset).loadBytes(null);
      } catch (error, stack) {
        onError(error, stack);
      }
    }
  } catch (error, stack) {
    onError(error, stack);
  }
}

/// Decorative: the control around it carries the label. Grows with the text up to
/// 1.6 times, so the text next to it keeps its room.
class AppIcon extends StatelessWidget {
  const AppIcon(this.name, {super.key, required this.color, this.size});

  static const _folder = 'assets/icons/';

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
      '$_folder$name.svg',
      width: size,
      height: size,
      colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
      excludeFromSemantics: true,
    );
  }
}
