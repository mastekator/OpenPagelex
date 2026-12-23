import 'package:flutter/widgets.dart';

import '../theme/theme.dart';
import 'app_icon.dart';
import 'pressable.dart';

enum AppButtonKind { primary, secondary, quiet, danger }

/// Full-width button. Without [onTap] it is disabled.
class AppButton extends StatelessWidget {
  const AppButton(
    this.label, {
    super.key,
    this.kind = AppButtonKind.primary,
    this.icon,
    required this.onTap,
  });

  final String label;
  final AppButtonKind kind;
  final String? icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = AppTheme.of(context);
    final raised =
        kind == AppButtonKind.primary || kind == AppButtonKind.secondary;
    final color = onTap == null
        ? c.ink2
        : switch (kind) {
            AppButtonKind.primary => c.onPri,
            AppButtonKind.secondary => c.ink,
            AppButtonKind.quiet => c.link,
            AppButtonKind.danger => c.danger,
          };
    final content = Container(
      constraints: BoxConstraints(
        minHeight: raised ? Sizes.button : Sizes.quietButton,
      ),
      padding: const EdgeInsets.symmetric(
        horizontal: Space.s16,
        vertical: Space.s12,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        spacing: Space.s8,
        children: [
          if (icon case final icon?) AppIcon(icon, color: color),
          Flexible(
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: (raised ? AppText.button : AppText.headline).copyWith(
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
    return Pressable(
      onTap: onTap,
      child: !raised
          ? content
          : onTap == null
          ? DecoratedBox(
              decoration: BoxDecoration(
                color: c.off,
                borderRadius: Radii.blobby,
              ),
              child: content,
            )
          : DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: Radii.blobby,
                boxShadow: [c.shadowButton],
              ),
              child: CustomPaint(
                painter: _RaisedPainter(c, kind == AppButtonKind.primary),
                child: content,
              ),
            ),
    );
  }
}

/// Face with a 5 pt lip below; the main button also has a light rim on top.
class _RaisedPainter extends CustomPainter {
  _RaisedPainter(this.c, this.primary);

  final AppColors c;
  final bool primary;

  @override
  void paint(Canvas canvas, Size size) {
    final shape = Radii.blobby.toRRect(Offset.zero & size);
    final face = Paint();
    if (primary) {
      face.shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [c.pri, Color.lerp(c.pri, c.lip, .2)!],
        stops: const [.62, 1],
      ).createShader(shape.outerRect);
    } else {
      face.color = c.surf;
    }
    canvas
      ..save()
      ..clipRRect(shape)
      ..drawRRect(shape, Paint()..color = primary ? c.lip : c.track)
      ..drawRRect(shape.shift(const Offset(0, -5)), face);
    if (primary) {
      canvas.drawDRRect(
        shape.inflate(8),
        shape.shift(const Offset(0, 4)),
        Paint()..color = c.rim,
      );
    } else if (c.edge.a > 0) {
      canvas.drawDRRect(shape, shape.deflate(2), Paint()..color = c.edge);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_RaisedPainter old) =>
      c != old.c || primary != old.primary;
}
