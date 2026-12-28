import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../app_scope.dart';
import '../data/disk_full.dart';
import '../data/draft_photos.dart';
import '../l10n/app_localizations.dart';
import '../open_url.dart';
import '../theme/theme.dart';
import '../widgets/app_button.dart';
import '../widgets/app_icon.dart';
import '../widgets/app_page.dart';
import '../widgets/app_page_route.dart';
import '../widgets/dialogs.dart';
import '../widgets/nav_bar.dart';
import '../widgets/pressable.dart';
import '../widgets/row_group.dart';
import '../widgets/wait_ring.dart';
import 'check.dart';
import 'crop.dart';
import 'lesson_manual.dart';
import 'send_photos.dart';

/// Asks where to take photos from. [byHand] adds the way without them.
Future<void> _choosePhotoSource(
  BuildContext context, {
  required String title,
  required ValueChanged<ImageSource> onSource,
  VoidCallback? byHand,
}) async {
  // The panel closes with what to do next.
  final action = await showAppSheet<VoidCallback>(
    context,
    title: title,
    builder: (context) {
      final l10n = AppLocalizations.of(context);
      Widget row(String title, String icon, VoidCallback action) => AppRow(
        title,
        icon: icon,
        onTap: () => Navigator.pop(context, action),
      );
      return AppSheet(
        title: title,
        children: [
          Column(
            children: [
              row(l10n.takePhoto, 'cam', () => onSource(ImageSource.camera)),
              const Hairline(),
              row(
                l10n.chooseFromLibrary,
                'pic',
                () => onSource(ImageSource.gallery),
              ),
              if (byHand != null) ...[
                const Hairline(),
                row(l10n.enterByHand, 'pen', byHand),
              ],
            ],
          ),
        ],
      );
    },
  );
  if (context.mounted) action?.call();
}

/// Asks for photos in a panel with [title], adds them to a new draft, which may belong to a lesson,
/// and opens it, see [openDraft]. [byHand] adds the way without photos to the panel.
Future<void> startDraft(
  BuildContext context, {
  required String title,
  int? lessonId,
  ValueChanged<int>? onSaved,
  VoidCallback? byHand,
}) => _choosePhotoSource(
  context,
  title: title,
  onSource: (source) async {
    final id = await _pick(context, source, lessonId: lessonId);
    if (id != null && context.mounted) {
      await openDraft(context, id, onSaved: onSaved);
    }
  },
  byHand: byHand,
);

/// Over the tabs. The words that are already found open instead of the photos.
///
/// [onSaved] gets the id of the lesson when the words are saved. It is not the result of the
/// screen: the answer of the AI closes the screen of photos long before that.
Future<void> openDraft(
  BuildContext context,
  int id, {
  ValueChanged<int>? onSaved,
}) async {
  final store = AppScope.of(context).store;
  if (store.manualDraft(id) != null) {
    final lessonId = await createLessonByHand(context, draftId: id);
    if (lessonId != null && context.mounted) onSaved?.call(lessonId);
    return;
  }
  final hasWords = store.draftWords(id)?.words.isNotEmpty ?? false;
  await Navigator.of(context, rootNavigator: true).push(
    AppPageRoute<void>(
      fullscreenDialog: true,
      builder: (_) => hasWords
          ? CheckScreen(id, onSaved: onSaved)
          : PhotosScreen(id, onSaved: onSaved),
    ),
  );
}

/// [DraftPhotos.pick] that explains to the user what went wrong.
Future<int?> _pick(
  BuildContext context,
  ImageSource source, {
  int? draftId,
  int? lessonId,
}) async {
  try {
    return await AppScope.of(context).photos
        .pick(source, draftId: draftId, lessonId: lessonId);
  } on Exception catch (error) {
    if (!context.mounted) return null;
    if (isDiskFull(error)) {
      await _showProblem(context, PhotoProblem.noSpace);
      return null;
    }
    if (source == ImageSource.gallery) {
      await _showProblem(context, PhotoProblem.cannotOpen);
      return null;
    }
    // Any other error means that there is no camera at all.
    final isDenied =
        error is PlatformException && error.code.startsWith('camera_access');
    final useGallery = await _showNoCamera(context, canAllow: isDenied);
    if (!useGallery || !context.mounted) return null;
    return _pick(
      context,
      ImageSource.gallery,
      draftId: draftId,
      lessonId: lessonId,
    );
  }
}

/// True if the user wants to choose from the gallery instead.
Future<bool> _showNoCamera(
  BuildContext context, {
  required bool canAllow,
}) async {
  final l10n = AppLocalizations.of(context);
  final useGallery = await showAppAlert<bool>(
    context,
    title: l10n.noCamera,
    text: canAllow ? l10n.noCameraText : null,
    buttons: (context) => [
      if (canAllow)
        AppButton(
          l10n.openSettings,
          work: true,
          onTap: () {
            Navigator.pop(context);
            unawaited(openUrl('app-settings:'));
          },
        ),
      AppButton(
        l10n.chooseFromLibrary,
        kind: AppButtonKind.quiet,
        onTap: () => Navigator.pop(context, true),
      ),
      AppButton(
        l10n.cancel,
        kind: AppButtonKind.quiet,
        onTap: () => Navigator.pop(context),
      ),
    ],
  );
  return useGallery ?? false;
}

Future<void> _showProblem(BuildContext context, PhotoProblem problem) {
  final l10n = AppLocalizations.of(context);
  final (title, text) = switch (problem) {
    PhotoProblem.cannotOpen => (l10n.badPhoto, null),
    PhotoProblem.noSpace => (l10n.noSpace, l10n.noSpaceText),
  };
  return showAppAlert<void>(
    context,
    title: title,
    text: text,
    buttons: (context) => [
      AppButton(
        l10n.ok,
        kind: AppButtonKind.quiet,
        onTap: () => Navigator.pop(context),
      ),
    ],
  );
}

/// The photos of a draft. Everything is saved right away, so closing asks nothing.
class PhotosScreen extends StatefulWidget {
  const PhotosScreen(this.draftId, {super.key, this.onSaved});

  final int draftId;

  /// See [openDraft].
  final ValueChanged<int>? onSaved;

  @override
  State<PhotosScreen> createState() => _PhotosScreenState();
}

class _PhotosScreenState extends State<PhotosScreen> {
  late final DraftPhotos _photos = AppScope.of(context).photos;
  bool _isStarted = false;

  /// The user may be back from freeing up space.
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _prepare);
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_isStarted) return;
    _isStarted = true;
    // After the frame: it notifies the listeners.
    WidgetsBinding.instance.addPostFrameCallback((_) => _prepare());
  }

  Future<void> _prepare() async {
    for (final problem in await _photos.prepare(widget.draftId)) {
      if (!mounted) return;
      // The first message about space may still be open, a second one would lie over it.
      if (problem == PhotoProblem.noSpace &&
          !ModalRoute.of(context)!.isCurrent) {
        continue;
      }
      await _showProblem(context, problem);
    }
  }

  void _add() => _choosePhotoSource(
    context,
    title: AppLocalizations.of(context).addPhoto,
    onSource: (source) async {
      await _pick(context, source, draftId: widget.draftId);
      await _prepare();
    },
  );

  Future<void> _crop(DraftPhoto photo) async {
    final crop = await Navigator.push(
      context,
      // Without the swipe from the edge: it is where the left corners are.
      AppPageRoute<Rect>(
        fullscreenDialog: true,
        hasEdgeSwipe: false,
        builder: (_) => CropScreen(photo),
      ),
    );
    if (crop == null) return;
    final problem = await _photos.crop(photo, crop);
    if (problem != null && mounted) await _showProblem(context, problem);
  }

  void _next() {
    // A second tap must not open the screen twice.
    if (!ModalRoute.of(context)!.isCurrent) return;
    Navigator.push(
      context,
      AppPageRoute<void>(
        builder: (_) =>
            SendPhotosScreen(widget.draftId, onSaved: widget.onSaved),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) _photos.deleteIfEmpty(widget.draftId);
      },
      child: ListenableBuilder(
        listenable: _photos,
        builder: (context, _) {
          final photos = _photos.of(widget.draftId);
          return AppPage(
            title: l10n.photos,
            work: true,
            leading: NavButton(
              l10n.close,
              onTap: () => Navigator.maybePop(context),
            ),
            footer: AppButton(
              l10n.next,
              work: true,
              // Everything on the screen is sent, so all of it has to be ready.
              onTap:
                  photos.isNotEmpty &&
                      photos.every((p) => p.isReady && !_photos.isBusy(p))
                  ? _next
                  : null,
            ),
            children: [
              Text(
                l10n.photosIntro,
                style: AppText.sub.copyWith(color: AppTheme.of(context).ink2),
              ),
              const SizedBox(height: Space.s16),
              LayoutBuilder(
                builder: (context, box) => Wrap(
                  spacing: Space.s16,
                  runSpacing: Space.s16,
                  children: [
                    for (final (i, photo) in photos.indexed)
                      SizedBox(
                        key: ValueKey(photo),
                        width: (box.maxWidth - Space.s16) / 2,
                        child: _PhotoTile(
                          photo,
                          number: i + 1,
                          isBusy: _photos.isBusy(photo),
                          onCrop: () => _crop(photo),
                          onDelete: () => _photos.delete(photo),
                        ),
                      ),
                    if (photos.length < maxPhotos)
                      SizedBox(
                        width: (box.maxWidth - Space.s16) / 2,
                        child: _AddTile(onTap: _add),
                      ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _PhotoTile extends StatelessWidget {
  const _PhotoTile(
    this.photo, {
    required this.number,
    required this.isBusy,
    required this.onCrop,
    required this.onDelete,
  });

  final DraftPhoto photo;
  final int number;
  final bool isBusy;
  final VoidCallback onCrop, onDelete;

  @override
  Widget build(BuildContext context) {
    final c = AppTheme.of(context);
    final l10n = AppLocalizations.of(context);
    final isReady = photo.isReady;
    return Column(
      children: [
        AspectRatio(
          aspectRatio: Sizes.photoTile,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: c.surf,
              borderRadius: BorderRadius.circular(Radii.mark),
              border: Border.all(color: c.hair),
            ),
            child: isBusy
                ? Semantics(
                    label: l10n.wait,
                    liveRegion: true,
                    child: Center(child: WaitRing.small(color: c.ink)),
                  )
                : isReady
                ? Image(
                    // A new crop is in the same file.
                    key: ValueKey(photo.file.lastModifiedSync()),
                    image: photo.thumbnail,
                    excludeFromSemantics: true,
                  )
                : Center(child: AppIcon('warn', color: c.warn)),
          ),
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            NavButton.icon(
              'crop',
              l10n.cropPhoto(number),
              onTap: isReady && !isBusy ? onCrop : null,
            ),
            NavButton.icon('bin', l10n.deletePhoto(number), onTap: onDelete),
          ],
        ),
      ],
    );
  }
}

class _AddTile extends StatelessWidget {
  const _AddTile({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = AppTheme.of(context);
    return Pressable(
      onTap: onTap,
      child: AspectRatio(
        aspectRatio: Sizes.photoTile,
        child: CustomPaint(
          painter: _DashedBorder(c.line),
          child: Padding(
            padding: const EdgeInsets.all(Space.s8),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              spacing: Space.s8,
              children: [
                AppIcon('plus', color: c.link),
                Flexible(
                  child: DisplayTextScale(
                    child: Text(
                      AppLocalizations.of(context).addPhoto,
                      textAlign: TextAlign.center,
                      style: AppText.headline.copyWith(color: c.link),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DashedBorder extends CustomPainter {
  _DashedBorder(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final border = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          (Offset.zero & size).deflate(1),
          const Radius.circular(Radii.work),
        ),
      );
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    for (final line in border.computeMetrics()) {
      for (var at = 0.0; at < line.length; at += Space.s12) {
        canvas.drawPath(line.extractPath(at, at + Space.s8), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBorder old) => color != old.color;
}
