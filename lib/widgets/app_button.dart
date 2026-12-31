import 'dart:math';

import 'package:flutter/cupertino.dart';

import '../ink/ink_skin.dart';
import '../l10n/app_localizations.dart';
import '../theme/theme.dart';
import 'app_icon.dart';
import 'measure_text.dart';
import 'pressable.dart';
import 'soft_edge.dart';
import 'wait_ring.dart';

enum AppButtonKind { primary, secondary, quiet, danger }

/// Full-width button. Without [onTap] it is disabled. The edge of a raised one gives way under the
/// finger.
class AppButton extends StatelessWidget {
  const AppButton(
    this.label, {
    super.key,
    this.kind = AppButtonKind.primary,
    this.icon,
    this.work = false,
    this.isSmall = false,
    this.busy,
    this.colors,
    this.semanticsLabel,
    this.focusLine,
    this.focusNode,
    required this.onTap,
  }) : assert(busy == null || icon == null, 'the ring takes the place');

  /// On the left and on the right.
  static const padding = Space.s16;

  final String label;
  final AppButtonKind kind;
  final String? icon;

  /// Calmer look for work screens and sheets: no shadow or rim, an outline on white.
  final bool work;

  /// Next to a text in a card: lower and with a smaller label.
  final bool isSmall;

  /// Shows that the action is going on; until it ends the button is disabled. Null in a button
  /// that never waits: the others keep the place for the ring, so that the label stays put.
  final bool? busy;

  /// Instead of the usual ones, on a colored panel. A quiet button is underlined there: its color is
  /// that of the text around it.
  final ({Color face, Color text})? colors;

  /// Read aloud instead of a [label] that is short for the lack of room.
  final String? semanticsLabel;

  /// Null for the usual one: around a raised button and inside a flat one.
  final FocusLine? focusLine;

  /// See [Pressable.focusNode].
  final FocusNode? focusNode;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final AppButton(:icon, :busy) = this;
    final onTap = busy ?? false ? null : this.onTap;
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
        minHeight: raised && !isSmall ? Sizes.button : Sizes.quietButton,
      ),
      padding: EdgeInsets.symmetric(
        horizontal: isSmall
            ? Space.s12
            : busy == null
            ? AppButton.padding
            : Space.s8,
        vertical: isSmall ? Space.s8 : Space.s12,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        spacing: Space.s8,
        children: [
          if (busy ?? false)
            Semantics(
              label: AppLocalizations.of(context).wait,
              liveRegion: true,
              child: WaitRing.small(color: color),
            )
          else if (busy != null)
            const SizedBox(width: Sizes.ringSmall)
          else if (icon != null)
            AppIcon(icon, color: color),
          Flexible(
            child: Text(
              label,
              semanticsLabel: semanticsLabel,
              textAlign: TextAlign.center,
              style:
                  (!raised
                          ? AppText.headline
                          : isSmall
                          ? AppText.buttonSmall
                          : AppText.button)
                      .copyWith(
                        color: color,
                        decoration: !raised && colors != null
                            ? TextDecoration.underline
                            : null,
                      ),
            ),
          ),
          if (busy != null) const SizedBox(width: Sizes.ringSmall),
        ],
      ),
    );
    final flat = BoxDecoration(
      color: onTap == null ? c.off : c.surf,
      borderRadius: Radii.blobby,
      border: onTap == null ? null : Border.all(color: c.line, width: 1.5),
    );
    final isFlat = work && kind == AppButtonKind.secondary;
    final shape = isFlat
        ? SoftPlate.shapeOf(flat)
        : _RaisedPainter.shapeOf(c, kind, work: work);
    final button = Pressable(
      onTap: onTap,
      sinks: !raised || !SoftEdge.isAllowed(context),
      focusLine:
          focusLine ??
          (raised ? FocusLine.around(Radii.blobby) : const FocusLine.inside()),
      focusNode: focusNode,
      child: !raised
          ? content
          : onTap == null
          ? DecoratedBox(decoration: flat, child: content)
          : SoftEdge(
              // Another button in the same place gets nothing from this one.
              key: ValueKey(kind),
              shape: shape,
              builder: (context, edge) => isFlat
                  ? SoftPlate(edge, decoration: flat, child: content)
                  : RepaintBoundary(
                      child: ListenableBuilder(
                        listenable: edge.repaint,
                        child: content,
                        builder: (context, content) {
                          final depth = edge.depth;
                          final shadow = c.shadowButton;
                          return Transform.translate(
                            offset: Offset(0, 2 * depth),
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                borderRadius: Radii.blobby,
                                boxShadow: work || colors != null
                                    ? null
                                    : [
                                        shadow.copyWith(
                                          color: shadow.color.withValues(
                                            alpha:
                                                shadow.color.a *
                                                (1 - depth.clamp(0, 1)),
                                          ),
                                        ),
                                      ],
                              ),
                              child: CustomPaint(
                                painter: _RaisedPainter(
                                  c,
                                  primary: kind == AppButtonKind.primary,
                                  work: work,
                                  colors: colors,
                                  shape: shape,
                                  edge: edge,
                                ),
                                child: content,
                              ),
                            ),
                          );
                        },
                      ),
                    ),
            ),
    );
    return DisplayTextScale(child: button);
  }
}

/// Quieter than the raised buttons of the page.
class OutlinedAppButton extends StatelessWidget {
  const OutlinedAppButton(this.label, {super.key, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      borderRadius: Radii.blobby,
      border: Border.all(color: AppTheme.of(context).line, width: 1.5),
    ),
    child: AppButton(
      label,
      kind: AppButtonKind.quiet,
      focusLine: FocusLine.around(Radii.blobby),
      onTap: onTap,
    ),
  );
}

/// Two buttons side by side. The labels get smaller only when they do not fit.
class ButtonPair extends StatelessWidget {
  const ButtonPair({
    super.key,
    required this.labels,
    this.style = AppText.button,
    this.canStack = false,
    this.shares = const [1, 1],
    required this.children,
  });

  final List<String> labels;

  /// Of the labels.
  final TextStyle style;

  /// Keeps each label in one line and puts the buttons one under the other when the labels would
  /// be too small. Otherwise only a word is never split.
  final bool canStack;

  /// How the buttons divide the width.
  final List<int> shares;
  final List<Widget> children;

  /// The smallest size of a label that has to fit in one line.
  static const _minScale = .8;

  @override
  Widget build(BuildContext context) => DisplayTextScale(
    child: LayoutBuilder(
      builder: (context, constraints) {
        final part =
            (constraints.maxWidth - Space.s12) / (shares[0] + shares[1]);
        final fit = [
          1.0,
          for (final (i, label) in labels.indexed)
            if (measureText(context, label, style) case final size)
              (part * shares[i] - 2 * AppButton.padding - 1) /
                  (canStack ? size.line : size.word),
        ].reduce(min);
        if (canStack && fit < _minScale) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: Space.s12,
            children: children,
          );
        }
        final size = style.fontSize!;
        final scale = MediaQuery.textScalerOf(context).scale(size) / size;
        return MediaQuery.withClampedTextScaling(
          maxScaleFactor: scale * fit,
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: Space.s12,
              children: [
                for (final (i, child) in children.indexed)
                  Expanded(flex: shares[i], child: child),
              ],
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
    required this.shape,
    required this.edge,
  }) : isMoving = edge.isMoving;

  final AppColors c;
  final bool primary, work;
  final ({Color face, Color text})? colors;
  final SkinShape shape;
  final SoftEdgeState edge;
  final bool isMoving;

  /// In the dark theme a white button has an outline.
  static SkinShape shapeOf(
    AppColors c,
    AppButtonKind kind, {
    required bool work,
  }) => (
    radius: Radii.blobby,
    border: EdgeInsets.all(
      kind == AppButtonKind.secondary && c.edge.a > 0 ? 2 : 0,
    ),
    lip: work ? 4 : 5,
  );

  @override
  void paint(Canvas canvas, Size size) {
    final outer = Radii.blobby.toRRect(Offset.zero & size);
    final face = Paint();
    final lip = Paint();
    if (colors case (face: final top, :final text)?) {
      face.color = top;
      lip.color = Color.lerp(top, text, .38)!;
    } else if (primary) {
      lip.color = c.lip;
      face.shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [c.pri, Color.lerp(c.pri, c.lip, .2)!],
        stops: const [.62, 1],
      ).createShader(outer.outerRect);
    } else {
      face.color = c.surf;
      lip.color = c.track;
    }
    final hasRim = primary && !work && colors == null;
    final rim = Paint()..color = c.rim;
    final border = shape.border.top;
    final outline = Paint()..color = c.edge;
    if (edge.skinFor(size) case final skin?) {
      final top = skin.face;
      if (border > 0) canvas.drawPath(skin.body, outline);
      canvas
        ..drawPath(skin.bodyInBorder, lip)
        ..drawPath(top, face);
      if (hasRim) {
        final edge = Path()
          ..fillType = PathFillType.evenOdd
          ..addPath(top, Offset.zero)
          ..addPath(skin.faceBelowRim, Offset.zero);
        canvas.drawPath(edge, rim);
      }
      return;
    }
    canvas
      ..save()
      ..clipRRect(outer)
      ..drawRRect(outer, lip)
      ..drawRRect(outer.shift(Offset(0, -shape.lip)), face);
    if (hasRim) {
      canvas.drawDRRect(
        outer.inflate(8),
        outer.shift(const Offset(0, InkSkin.rim)),
        rim,
      );
    } else if (border > 0) {
      canvas.drawDRRect(outer, outer.deflate(border), outline);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_RaisedPainter old) =>
      isMoving ||
      old.isMoving ||
      c != old.c ||
      primary != old.primary ||
      work != old.work ||
      colors != old.colors;
}
