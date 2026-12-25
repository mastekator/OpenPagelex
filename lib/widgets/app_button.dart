import 'dart:math';

import 'package:flutter/cupertino.dart';

import '../l10n/app_localizations.dart';
import '../theme/theme.dart';
import 'app_icon.dart';
import 'measure_text.dart';
import 'pressable.dart';

enum AppButtonKind { primary, secondary, quiet, danger }

/// Full-width button. Without [onTap] it is disabled.
class AppButton extends StatelessWidget {
  const AppButton(
    this.label, {
    super.key,
    this.kind = AppButtonKind.primary,
    this.icon,
    this.work = false,
    this.busy = false,
    this.colors,
    required this.onTap,
  });

  /// On the left and on the right.
  static const padding = Space.s16;

  final String label;
  final AppButtonKind kind;
  final String? icon;

  /// Calmer look for work screens and sheets: no shadow or rim, an outline on white.
  final bool work;

  /// Shows that the action is going on; until it ends the button is disabled.
  final bool busy;

  /// Instead of the usual ones, on a colored panel.
  final ({Color face, Color text})? colors;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final onTap = busy ? null : this.onTap;
    final c = AppTheme.of(context);
    final raised =
        kind == AppButtonKind.primary || kind == AppButtonKind.secondary;
    final color = onTap == null
        ? c.ink2
        : colors?.text ??
              switch (kind) {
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
        horizontal: padding,
        vertical: Space.s12,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        spacing: Space.s8,
        children: [
          if (busy)
            Semantics(
              label: AppLocalizations.of(context).wait,
              liveRegion: true,
              child: CupertinoActivityIndicator(color: color),
            )
          else if (icon case final icon?)
            AppIcon(icon, color: color),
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
    final button = Pressable(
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
          : work && kind == AppButtonKind.secondary
          ? DecoratedBox(
              decoration: BoxDecoration(
                color: c.surf,
                borderRadius: Radii.blobby,
                border: Border.all(color: c.line, width: 1.5),
              ),
              child: content,
            )
          : DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: Radii.blobby,
                boxShadow: work || colors != null ? null : [c.shadowButton],
              ),
              child: CustomPaint(
                painter: _RaisedPainter(
                  c,
                  primary: kind == AppButtonKind.primary,
                  work: work,
                  colors: colors,
                ),
                child: content,
              ),
            ),
    );
    return DisplayTextScale(child: button);
  }
}

/// Two raised buttons side by side. The labels get smaller only when they do not fit.
class ButtonPair extends StatelessWidget {
  const ButtonPair({
    super.key,
    required this.labels,
    this.canStack = false,
    required this.children,
  });

  final List<String> labels;

  /// Keeps each label in one line and puts the buttons one under the other when the labels would
  /// be too small. Otherwise only a word is never split.
  final bool canStack;
  final List<Widget> children;

  /// The smallest size of a label that has to fit in one line.
  static const _minScale = .8;

  @override
  Widget build(BuildContext context) => DisplayTextScale(
    child: LayoutBuilder(
      builder: (context, constraints) {
        final room =
            (constraints.maxWidth - Space.s12) / 2 - 2 * AppButton.padding;
        final longest = [
          for (final label in labels)
            if (measureText(context, label, AppText.button) case final size)
              canStack ? size.line : size.word,
        ].reduce(max);
        final fit = min(1.0, (room - 1) / longest);
        if (canStack && fit < _minScale) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: Space.s12,
            children: children,
          );
        }
        final size = AppText.button.fontSize!;
        final scale = MediaQuery.textScalerOf(context).scale(size) / size;
        return MediaQuery.withClampedTextScaling(
          maxScaleFactor: scale * fit,
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: Space.s12,
              children: [for (final child in children) Expanded(child: child)],
            ),
          ),
        );
      },
    ),
  );
}

/// Face with a lip below: 5 pt, or 4 pt on work screens. The main button of the
/// study screens also has a light rim on top.
class _RaisedPainter extends CustomPainter {
  _RaisedPainter(
    this.c, {
    required this.primary,
    required this.work,
    required this.colors,
  });

  final AppColors c;
  final bool primary, work;
  final ({Color face, Color text})? colors;

  @override
  void paint(Canvas canvas, Size size) {
    final shape = Radii.blobby.toRRect(Offset.zero & size);
    final face = Paint();
    if (colors case (:final face, :final text)?) {
      canvas
        ..save()
        ..clipRRect(shape)
        ..drawRRect(shape, Paint()..color = Color.lerp(face, text, .38)!)
        ..drawRRect(shape.shift(const Offset(0, -5)), Paint()..color = face)
        ..restore();
      return;
    }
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
      ..drawRRect(shape.shift(Offset(0, work ? -4 : -5)), face);
    if (primary) {
      if (!work) {
        canvas.drawDRRect(
          shape.inflate(8),
          shape.shift(const Offset(0, 4)),
          Paint()..color = c.rim,
        );
      }
    } else if (c.edge.a > 0) {
      canvas.drawDRRect(shape, shape.deflate(2), Paint()..color = c.edge);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_RaisedPainter old) =>
      c != old.c ||
      primary != old.primary ||
      work != old.work ||
      colors != old.colors;
}
