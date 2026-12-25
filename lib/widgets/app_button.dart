import 'dart:async';
import 'dart:math';

import 'package:flutter/cupertino.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/scheduler.dart';

import '../app_scope.dart';
import '../ink/ink_skin.dart';
import '../l10n/app_localizations.dart';
import '../theme/theme.dart';
import 'app_icon.dart';
import 'measure_text.dart';
import 'pressable.dart';

enum AppButtonKind { primary, secondary, quiet, danger }

/// Full-width button. Without [onTap] it is disabled. The edge of the main button
/// of the study screens gives way under the finger.
class AppButton extends StatefulWidget {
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
  State<AppButton> createState() => _AppButtonState();
}

class _AppButtonState extends State<AppButton>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  final _frame = _Frame();
  bool _still = false;

  /// Null at rest.
  InkSkin? _skin;
  Duration _last = Duration.zero;

  /// The finger that holds the button and where it came down.
  PointerDownEvent? _finger;

  bool get _isSoft =>
      widget.kind == AppButtonKind.primary &&
      !widget.work &&
      !widget.busy &&
      widget.onTap != null &&
      !_still;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_tick);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still = AppScope.of(context).reduceMotion;
    if (!_isSoft) _calm();
  }

  @override
  void didUpdateWidget(AppButton old) {
    super.didUpdateWidget(old);
    if (!_isSoft) _calm();
  }

  @override
  void dispose() {
    // The finger may still be down, and its events go on coming here.
    _calm();
    _ticker.dispose();
    _frame.dispose();
    super.dispose();
  }

  void _calm() {
    _ticker.stop();
    _finger = null;
    _skin = null;
  }

  void _wake() {
    if (_ticker.isActive) return;
    _last = Duration.zero;
    unawaited(_ticker.start());
  }

  void _tick(Duration now) {
    _skin!.advance(now - _last);
    _last = now;
    if (!_skin!.busy) {
      _ticker.stop();
      if (_finger == null) _skin = null;
    }
    _frame.next();
  }

  void _onDown(PointerDownEvent event) {
    if (!_isSoft || _finger != null) return;
    _finger = event;
    (_skin ??= InkSkin(context.size!)).press(event.localPosition);
    _wake();
  }

  /// Lets go exactly when the tap is canceled: the finger went away or scrolls.
  void _onMove(PointerMoveEvent event) {
    if (event.pointer != _finger?.pointer) return;
    final scrolls = Scrollable.maybeOf(context)?.position.isScrollingNotifier;
    if ((event.position - _finger!.position).distance > kTouchSlop ||
        (scrolls?.value ?? false)) {
      _onUp(event);
    }
  }

  void _onUp(PointerEvent event) {
    if (event.pointer != _finger?.pointer) return;
    _finger = null;
    _skin!.release();
    _wake();
  }

  @override
  Widget build(BuildContext context) {
    final AppButton(:label, :kind, :icon, :work, :busy, :colors) = widget;
    final onTap = busy ? null : widget.onTap;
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
        horizontal: AppButton.padding,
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
          else if (icon != null)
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
      sinks: !_isSoft,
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
          : Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: _onDown,
              onPointerMove: _onMove,
              onPointerUp: _onUp,
              onPointerCancel: _onUp,
              child: RepaintBoundary(
                child: ListenableBuilder(
                  listenable: _frame,
                  child: content,
                  builder: (context, content) {
                    final depth = _skin?.depth ?? 0;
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
                            skin: _skin,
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

class _Frame extends ChangeNotifier {
  void next() => notifyListeners();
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
    required this.skin,
  });

  final AppColors c;
  final bool primary, work;
  final ({Color face, Color text})? colors;

  /// Not null while the edge is moving.
  final InkSkin? skin;

  @override
  void paint(Canvas canvas, Size size) {
    final shape = Radii.blobby.toRRect(Offset.zero & size);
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
      ).createShader(shape.outerRect);
    } else {
      face.color = c.surf;
      lip.color = c.track;
    }
    final hasRim = primary && !work && colors == null;
    final rim = Paint()..color = c.rim;
    if (skin case final skin?) {
      skin.fit(size);
      final top = skin.face;
      canvas
        ..drawPath(skin.body, lip)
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
      ..clipRRect(shape)
      ..drawRRect(shape, lip)
      ..drawRRect(shape.shift(Offset(0, work ? -4 : -InkSkin.lip)), face);
    if (hasRim) {
      canvas.drawDRRect(
        shape.inflate(8),
        shape.shift(const Offset(0, InkSkin.rim)),
        rim,
      );
    } else if (!primary && colors == null && c.edge.a > 0) {
      canvas.drawDRRect(shape, shape.deflate(2), Paint()..color = c.edge);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_RaisedPainter old) =>
      skin != null ||
      skin != old.skin ||
      c != old.c ||
      primary != old.primary ||
      work != old.work ||
      colors != old.colors;
}
