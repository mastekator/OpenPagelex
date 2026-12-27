import 'dart:math';

import 'package:flutter/cupertino.dart';
import 'package:flutter/gestures.dart' show DragStartBehavior;
import 'package:flutter/semantics.dart';

import '../data/draft_photos.dart';
import '../data/prepare_photo.dart';
import '../l10n/app_localizations.dart';
import '../theme/theme.dart';
import '../widgets/nav_bar.dart';
import '../widgets/wait_ring.dart';

/// A frame over the whole photo. Closes with the part to keep, in shares of the photo.
class CropScreen extends StatefulWidget {
  const CropScreen(this.photo, {super.key});

  final DraftPhoto photo;

  @override
  State<CropScreen> createState() => _CropScreenState();
}

class _CropScreenState extends State<CropScreen> {
  late final ImageStream _stream;
  late final _listener = ImageStreamListener((info, _) {
    final size = Size(info.image.width * 1.0, info.image.height * 1.0);
    info.dispose();
    setState(() => _photo = size);
  });

  /// Known when the photo is decoded; only its proportions matter.
  Size? _photo;
  Rect _crop = wholePhoto;

  @override
  void initState() {
    super.initState();
    _stream = widget.photo.original.resolve(ImageConfiguration.empty)
      ..addListener(_listener);
  }

  @override
  void dispose() {
    _stream.removeListener(_listener);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = AppTheme.of(context);
    final l10n = AppLocalizations.of(context);
    final photo = _photo;
    return ColoredBox(
      color: c.bgWork,
      child: SafeArea(
        child: Column(
          children: [
            NavBar(
              leading: NavButton(
                l10n.cancel,
                onTap: () => Navigator.maybePop(context),
              ),
              title: l10n.crop,
              showTitle: true,
              readAloud: true,
              trailing: NavButton(
                l10n.done,
                strong: true,
                onTap: photo == null
                    ? null
                    : () => Navigator.maybePop(context, _crop),
              ),
            ),
            Expanded(
              child: photo == null
                  ? Center(
                      child: Semantics(
                        label: l10n.wait,
                        child: WaitRing.small(color: c.ink),
                      ),
                    )
                  // Android goes back with a swipe from either edge.
                  : Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal:
                            MediaQuery.systemGestureInsetsOf(context)
                                .horizontal /
                            2,
                      ),
                      child: LayoutBuilder(
                        builder: (context, box) => Center(
                          child: _CropFrame(
                            // The corners stick out by half of their touch area.
                            size: applyBoxFit(
                              BoxFit.contain,
                              photo,
                              Size(
                                max(1, box.maxWidth - Sizes.touch),
                                max(1, box.maxHeight - Sizes.touch),
                              ),
                            ).destination,
                            image: widget.photo.original,
                            crop: _crop,
                            onChanged: (crop) => setState(() => _crop = crop),
                          ),
                        ),
                      ),
                    ),
            ),
            Padding(
              padding: const EdgeInsets.all(Space.s16),
              child: Text(
                l10n.dragCorners,
                textAlign: TextAlign.center,
                style: AppText.sub.copyWith(color: c.ink2),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CropFrame extends StatefulWidget {
  const _CropFrame({
    required this.size,
    required this.image,
    required this.crop,
    required this.onChanged,
  });

  /// Of the photo on the screen.
  final Size size;
  final ImageProvider image;
  final Rect crop;
  final ValueChanged<Rect> onChanged;

  @override
  State<_CropFrame> createState() => _CropFrameState();
}

class _CropFrameState extends State<_CropFrame> {
  /// Where the finger has moved the corner to, maybe outside of the photo.
  Offset _finger = Offset.zero;

  Offset _corner({required bool left, required bool top}) => Offset(
    left ? widget.crop.left : widget.crop.right,
    top ? widget.crop.top : widget.crop.bottom,
  );

  void _move(Offset to, {required bool left, required bool top}) {
    final crop = widget.crop;
    // The touch areas of the corners must not cover each other.
    final minWidth = min(1.0, Sizes.touch / widget.size.width);
    final minHeight = min(1.0, Sizes.touch / widget.size.height);
    widget.onChanged(
      Rect.fromLTRB(
        left ? to.dx.clamp(0, max(0, crop.right - minWidth)) : crop.left,
        top ? to.dy.clamp(0, max(0, crop.bottom - minHeight)) : crop.top,
        left ? crop.right : to.dx.clamp(min(1, crop.left + minWidth), 1),
        top ? crop.bottom : to.dy.clamp(min(1, crop.top + minHeight), 1),
      ),
    );
  }

  Widget _handle(String label, {required bool left, required bool top}) {
    final l10n = AppLocalizations.of(context);
    final at = _corner(left: left, top: top);
    const step = .05;
    void nudge(double dx, double dy) =>
        _move(at + Offset(dx, dy), left: left, top: top);
    return Positioned(
      left: at.dx * widget.size.width,
      top: at.dy * widget.size.height,
      width: Sizes.touch,
      height: Sizes.touch,
      child: Semantics(
        container: true,
        label: label,
        value: l10n.cornerAt((at.dx * 100).round(), (at.dy * 100).round()),
        customSemanticsActions: {
          CustomSemanticsAction(label: l10n.moveLeft): () => nudge(-step, 0),
          CustomSemanticsAction(label: l10n.moveRight): () => nudge(step, 0),
          CustomSemanticsAction(label: l10n.moveUp): () => nudge(0, -step),
          CustomSemanticsAction(label: l10n.moveDown): () => nudge(0, step),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          dragStartBehavior: DragStartBehavior.down,
          onPanStart: (_) => _finger = at,
          onPanUpdate: (drag) {
            _finger += Offset(
              drag.delta.dx / widget.size.width,
              drag.delta.dy / widget.size.height,
            );
            _move(_finger, left: left, top: top);
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return SizedBox(
      width: widget.size.width + Sizes.touch,
      height: widget.size.height + Sizes.touch,
      child: Stack(
        children: [
          Positioned.fill(
            child: Padding(
              padding: const EdgeInsets.all(Sizes.touch / 2),
              child: CustomPaint(
                foregroundPainter: _FramePainter(
                  AppTheme.of(context),
                  widget.crop,
                ),
                child: Image(
                  image: widget.image,
                  fit: BoxFit.fill,
                  excludeFromSemantics: true,
                ),
              ),
            ),
          ),
          _handle(l10n.topLeft, left: true, top: true),
          _handle(l10n.topRight, left: false, top: true),
          _handle(l10n.bottomLeft, left: true, top: false),
          _handle(l10n.bottomRight, left: false, top: false),
        ],
      ),
    );
  }
}

class _FramePainter extends CustomPainter {
  _FramePainter(this.c, this.crop);

  final AppColors c;
  final Rect crop;

  @override
  void paint(Canvas canvas, Size size) {
    final frame = Rect.fromLTRB(
      crop.left * size.width,
      crop.top * size.height,
      crop.right * size.width,
      crop.bottom * size.height,
    );
    canvas
      ..drawPath(
        Path()
          ..fillType = PathFillType.evenOdd
          ..addRect(Offset.zero & size)
          ..addRect(frame),
        Paint()..color = c.scrim,
      )
      ..drawRect(
        frame,
        Paint()
          // Unlike `pri`, it is seen on white paper.
          ..color = c.lip
          ..style = PaintingStyle.stroke
          ..strokeWidth = Sizes.cropFrame,
      );
    for (final corner in [
      frame.topLeft,
      frame.topRight,
      frame.bottomLeft,
      frame.bottomRight,
    ]) {
      canvas
        ..drawCircle(corner, Sizes.cropDot / 2, Paint()..color = c.surf)
        ..drawCircle(
          corner,
          Sizes.cropDot / 2 - Sizes.cropFrame,
          Paint()..color = c.lip,
        );
    }
  }

  @override
  bool shouldRepaint(_FramePainter old) => crop != old.crop || c != old.c;
}
