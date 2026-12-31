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
import '../widgets/dashed_border.dart';
import '../widgets/dialogs.dart';
import '../widgets/nav_bar.dart';
import '../widgets/pressable.dart';
import '../widgets/row_group.dart';
import '../widgets/wait_ring.dart';
import 'check.dart';
import 'crop.dart';
import 'lesson_manual.dart';
import 'pages.dart';
import 'send_photos.dart';

/// Asks where to take photos from. [onPdf] gets what opens the camera, the other way when the file
/// does not open. [byHand] adds the way without photos.
Future<void> _choosePhotoSource(
  BuildContext context, {
  required String title,
  required ValueChanged<ImageSource> onSource,
  required VoidCallback onPdf,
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
      Widget file(String title, String icon, VoidCallback action) => AppRow(
        title,
        icon: icon,
        onTap: () =>
            AppScope.ifInApp(context, () => Navigator.pop(context, action)),
      );
      return AppSheet(
        title: title,
        children: [
          Column(
            children: [
              file(l10n.takePhoto, 'cam', () => onSource(ImageSource.camera)),
              const Hairline(),
              file(
                l10n.chooseFromLibrary,
                'pic',
                () => onSource(ImageSource.gallery),
              ),
              const Hairline(),
              file(l10n.chooseFromPdf, 'pdf', onPdf),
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
}) {
  Future<void> pick(ImageSource source) async {
    final id = await _pick(context, source, lessonId: lessonId);
    if (id != null && context.mounted) {
      await openDraft(context, id, onSaved: onSaved);
    }
  }

  return _choosePhotoSource(
    context,
    title: title,
    onSource: pick,
    onPdf: () async {
      final wantsPhoto = await _choosePages(
        context,
        lessonId: lessonId,
        onSaved: onSaved,
      );
      if (wantsPhoto && context.mounted) await pick(ImageSource.camera);
    },
    byHand: byHand,
  );
}

/// Asks for a PDF and for its pages, which go to [draftId] or to a new draft, see [PagesScreen].
/// True if the user wants to take a photo instead.
Future<bool> _choosePages(
  BuildContext context, {
  int? draftId,
  int? lessonId,
  ValueChanged<int>? onSaved,
}) async {
  final choice = await PagesScreen.pickFile();
  if (choice == null) return false;
  if (!context.mounted) {
    unawaited(choice.file?.close());
    return false;
  }
  final wantsPhoto = await Navigator.of(context, rootNavigator: true).push(
    AppPageRoute<bool>(
      fullscreenDialog: true,
      builder: (_) => PagesScreen(
        choice.file,
        draftId: draftId,
        lessonId: lessonId,
        onSaved: onSaved,
      ),
    ),
  );
  return wantsPhoto ?? false;
}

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
  return switch (problem) {
    PhotoProblem.cannotOpen => _tell(context, l10n.badPhoto),
    PhotoProblem.noSpace => _tell(context, l10n.noSpace, l10n.noSpaceText),
  };
}

Future<void> _tell(BuildContext context, String title, [String? text]) =>
    showAppAlert<void>(
      context,
      title: title,
      text: text,
      buttons: (context) => [
        AppButton(
          AppLocalizations.of(context).ok,
          kind: AppButtonKind.quiet,
          onTap: () => Navigator.pop(context),
        ),
      ],
    );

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

  /// From the start of closing: the draft may be opened again before this screen is gone.
  bool _isLeft = false;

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
    // The answer of the AI removes the screen without closing it.
    if (!_isLeft) _photos.hide(widget.draftId);
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_isStarted) return;
    _isStarted = true;
    _photos.show(widget.draftId);
    // After the frame: it notifies the listeners.
    WidgetsBinding.instance.addPostFrameCallback((_) => _prepare());
  }

  void _leave() {
    _isLeft = true;
    _photos
      ..hide(widget.draftId)
      ..deleteIfEmpty(widget.draftId);
  }

  Future<void> _prepare() async {
    final problems = await _photos.prepare(widget.draftId);
    // What is not told now is told when the draft is opened again.
    if (!mounted || _isLeft) return;
    final failed = _photos.takeFailed(widget.draftId);
    if (failed.containsValue(PhotoProblem.noSpace)) {
      problems.add(PhotoProblem.noSpace);
    }
    final pages = [
      for (final MapEntry(key: page, value: problem) in failed.entries)
        if (problem == PhotoProblem.cannotOpen) page + 1,
    ];
    if (pages.isNotEmpty) await _showFailedPages(pages);
    for (final problem in problems) {
      if (!mounted || _isLeft) return;
      // The first message about space may still be open, a second one would lie over it.
      if (problem == PhotoProblem.noSpace &&
          !ModalRoute.of(context)!.isCurrent) {
        continue;
      }
      await _showProblem(context, problem);
    }
  }

  Future<void> _showFailedPages(List<int> pages) {
    final l10n = AppLocalizations.of(context);
    return _tell(
      context,
      l10n.pagesNotAdded(
        pages.length,
        pages.take(pages.length - 1).join(', '),
        pages.last,
      ),
      [
        l10n.pagesNotAddedText(pages.length),
        if (_photos.of(widget.draftId).isNotEmpty) l10n.restInDraft,
      ].join(' '),
    );
  }

  Future<void> _pickMore(ImageSource source) async {
    await _pick(context, source, draftId: widget.draftId);
    await _prepare();
  }

  void _add() => _choosePhotoSource(
    context,
    title: AppLocalizations.of(context).addMore,
    onSource: _pickMore,
    onPdf: () async {
      final wantsPhoto = await _choosePages(context, draftId: widget.draftId);
      if (!mounted) return;
      await (wantsPhoto ? _pickMore(ImageSource.camera) : _prepare());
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
    // With large text the photos would start below the screen.
    final isIntroLast =
        MediaQuery.textScalerOf(context).scale(1) > DisplayTextScale.large;
    final intro = Text(
      l10n.photosIntro,
      style: AppText.sub.copyWith(color: AppTheme.of(context).ink2),
    );
    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) _leave();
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
              if (!isIntroLast) ...[intro, const SizedBox(height: Space.s16)],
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
                        // One file at a time, and the camera would get in between the pages.
                        child: _AddTile(
                          onTap: _photos.isAdding(widget.draftId) ? null : _add,
                        ),
                      ),
                  ],
                ),
              ),
              if (isIntroLast) ...[const SizedBox(height: Space.s16), intro],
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

  /// Null means disabled.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = AppTheme.of(context);
    final color = onTap == null ? c.line : c.link;
    return Pressable(
      onTap: onTap,
      focusLine: FocusLine.around(BorderRadius.circular(Radii.work)),
      child: AspectRatio(
        aspectRatio: Sizes.photoTile,
        child: CustomPaint(
          painter: DashedBorder(
            c.line,
            radius: const BorderRadius.all(Radius.circular(Radii.work)),
          ),
          child: Padding(
            padding: const EdgeInsets.all(Space.s8),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              spacing: Space.s8,
              children: [
                AppIcon('plus', color: color),
                Flexible(
                  child: DisplayTextScale(
                    child: Text(
                      AppLocalizations.of(context).addMore,
                      textAlign: TextAlign.center,
                      style: AppText.headline.copyWith(color: color),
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
