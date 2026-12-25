import 'dart:async';
import 'dart:math';

import 'package:flutter/widgets.dart';

import '../l10n/app_localizations.dart';
import '../speech/speech.dart';
import '../theme/theme.dart';

/// Tells for a while why a word is not heard, over the page and next to the button that this
/// widget lies on. Any touch ends it and still does what it always does.
class VoiceReason extends StatefulWidget {
  const VoiceReason(
    this.result, {
    super.key,
    this.isBelow = false,
    required this.onDone,
  });

  final SpeechResult result;

  /// Where it is better, if there is room.
  final bool isBelow;
  final VoidCallback onDone;

  @override
  State<VoiceReason> createState() => _VoiceReasonState();
}

class _VoiceReasonState extends State<VoiceReason> {
  final _overlay = OverlayPortalController()..show();
  late final Timer _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer(Motion.reason, widget.onDone);
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => OverlayPortal.overlayChildLayoutBuilder(
    controller: _overlay,
    overlayChildBuilder: (context, info) {
      final c = AppTheme.of(context);
      final view = MediaQueryData.fromView(View.of(context));
      return TapRegion(
        onTapOutside: (_) => widget.onDone(),
        child: IgnorePointer(
          child: CustomMultiChildLayout(
            delegate: _Layout(
              MatrixUtils.transformRect(
                info.childPaintTransform,
                Offset.zero & info.childSize,
              ),
              isBelow: widget.isBelow,
              top: view.viewPadding.top,
              bottom: max(view.viewPadding.bottom, view.viewInsets.bottom),
              // Large words need more room to stay whole.
              share:
                  Sizes.reasonShare *
                  max(1, MediaQuery.textScalerOf(context).scale(1)),
            ),
            children: [
              LayoutId(
                id: _Part.tail,
                child: Transform.rotate(
                  angle: pi / 4,
                  child: ColoredBox(
                    color: c.ink,
                    child: const SizedBox.square(dimension: Sizes.reasonTail),
                  ),
                ),
              ),
              LayoutId(
                id: _Part.bubble,
                child: Semantics(
                  container: true,
                  liveRegion: true,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: Space.s12,
                      vertical: Space.s8,
                    ),
                    decoration: BoxDecoration(
                      color: c.ink,
                      borderRadius: BorderRadius.circular(Radii.work),
                    ),
                    child: Text(
                      AppLocalizations.of(context).notHeard(widget.result.name),
                      style: AppText.sub.copyWith(
                        color: c.bg,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    },
    child: const SizedBox.expand(),
  );
}

enum _Part { tail, bubble }

class _Layout extends MultiChildLayoutDelegate {
  _Layout(
    this.button, {
    required this.isBelow,
    required this.top,
    required this.bottom,
    required this.share,
  });

  final Rect button;
  final bool isBelow;

  /// Taken by the bars of the system and by the keyboard.
  final double top, bottom;

  /// Of the width, for the bubble.
  final double share;

  @override
  void performLayout(Size size) {
    final tail = layoutChild(_Part.tail, const BoxConstraints());
    final bubble = layoutChild(
      _Part.bubble,
      BoxConstraints(
        maxWidth: min(size.width * share, size.width - 2 * Space.s16),
      ),
    );
    final above = button.top + Sizes.reasonOver - bubble.height;
    final below = button.bottom - Sizes.reasonOver;
    final fitsAbove = above >= top;
    final fitsBelow = below + bubble.height <= size.height - bottom;
    final isBelow = this.isBelow ? fitsBelow || !fitsAbove : !fitsAbove;
    final x = button.center.dx;
    final right = min(button.right, x + bubble.width / 2);
    positionChild(
      _Part.bubble,
      Offset(max(Space.s16, right - bubble.width), isBelow ? below : above),
    );
    positionChild(
      _Part.tail,
      Offset(x, isBelow ? below : above + bubble.height) -
          tail.center(Offset.zero),
    );
  }

  @override
  bool shouldRelayout(_Layout old) =>
      button != old.button ||
      isBelow != old.isBelow ||
      top != old.top ||
      bottom != old.bottom ||
      share != old.share;
}
