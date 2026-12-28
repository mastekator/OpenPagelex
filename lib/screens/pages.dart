import 'dart:async';
import 'dart:math';

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart' show Bidi;

import '../app_scope.dart';
import '../data/draft_photos.dart';
import '../data/pdf.dart';
import '../l10n/app_localizations.dart';
import '../speech/sounds.dart';
import '../theme/theme.dart';
import '../widgets/app_button.dart';
import '../widgets/app_icon.dart';
import '../widgets/app_page.dart';
import '../widgets/app_page_route.dart';
import '../widgets/dashed_border.dart';
import '../widgets/drawn_mark.dart';
import '../widgets/file_face.dart';
import '../widgets/ink_bars.dart';
import '../widgets/nav_bar.dart';
import '../widgets/pressable.dart';
import '../widgets/status_page.dart';
import '../widgets/try_save.dart';
import 'photos.dart';

/// Opens a PDF, shows its pages and adds the marked ones to a draft. The draft is made only then:
/// closing the screen before that changes nothing.
///
/// Returns true if the user wants to take a photo instead.
class PagesScreen extends StatefulWidget {
  const PagesScreen(
    this.file, {
    super.key,
    this.draftId,
    this.lessonId,
    this.onSaved,
  });

  /// Not opened yet. The screen closes it. Null if the phone could not even give a file.
  final PdfFile? file;

  /// Null for a new draft, which may belong to [lessonId].
  final int? draftId;
  final int? lessonId;

  /// See [openDraft].
  final ValueChanged<int>? onSaved;

  /// Shows the window of the system. Null if the user chose nothing.
  static Future<({PdfFile? file})?> pickFile() async {
    try {
      final file = await PdfFile.pick();
      return file == null ? null : (file: file);
    } on PdfException catch (_) {
      return (file: null);
    }
  }

  @override
  State<PagesScreen> createState() => _PagesScreenState();
}

class _PagesScreenState extends State<PagesScreen>
    with SingleTickerProviderStateMixin {
  late PdfFile? _file = widget.file;

  /// The number of pages. Null until the file is open.
  int? _count;
  bool _isFailed = false;

  /// Whether the file has been opening for so long that it has to be explained.
  bool _isSlow = false;
  Timer? _slow;

  /// Counted from 0.
  final _marked = <int>{};

  /// The file belongs to the draft now.
  bool _isAdded = false;
  bool _isPicking = false;

  final _grid = GlobalKey();
  late final _shake = AnimationController(vsync: this, duration: Motion.shake);
  static final _shift = TweenSequence([
    for (final (from, to) in [
      (0.0, -7.0),
      (-7.0, 6.0),
      (6.0, -3.0),
      (-3.0, 0.0),
    ])
      TweenSequenceItem(
        tween: Tween(begin: from, end: to),
        weight: 1,
      ),
  ]);

  @override
  void initState() {
    super.initState();
    _open();
  }

  @override
  void dispose() {
    _slow?.cancel();
    _shake.dispose();
    _close();
    super.dispose();
  }

  void _close() {
    if (!_isAdded) unawaited(_file?.close());
  }

  Future<void> _open() async {
    final file = _file;
    _slow?.cancel();
    _isFailed = file == null;
    _isSlow = false;
    if (file == null) return;
    _slow = Timer(Motion.openFile, () => setState(() => _isSlow = true));
    int? count;
    try {
      count = await file.open();
      // Closed meanwhile, together with the screen.
      if (count == null) return;
    } on PdfException catch (_) {
      unawaited(file.close());
    }
    if (!mounted) return;
    _slow!.cancel();
    setState(() {
      _count = count;
      _isFailed = count == null;
    });
  }

  Future<void> _chooseAnother() async {
    if (_isPicking) return;
    _isPicking = true;
    final choice = await PagesScreen.pickFile();
    _isPicking = false;
    if (choice == null) return;
    // The screen may have been closed under the window of the system.
    if (!mounted || !ModalRoute.of(context)!.isCurrent) {
      unawaited(choice.file?.close());
      return;
    }
    setState(() {
      _file = choice.file;
      unawaited(_open());
    });
  }

  /// [_inDraft] when the pages were added: they are not counted twice while the screen closes.
  int? _before;

  int get _inDraft =>
      _before ??
      switch (widget.draftId) {
        null => 0,
        final id => AppScope.of(context).photos.of(id).length,
      };

  void _tap(int page) {
    final AppScopeData(:haptics, :reduceMotion) = AppScope.of(context);
    if (!_marked.contains(page) && _marked.length >= maxPhotos - _inDraft) {
      haptics.play(Moment.mistake, reduceMotion: reduceMotion);
      if (!reduceMotion) unawaited(_shake.forward(from: 0));
      return;
    }
    haptics.play(Moment.mark, reduceMotion: reduceMotion);
    setState(() {
      if (!_marked.remove(page)) _marked.add(page);
    });
  }

  /// Puts [page] right under the bar.
  void _show(int page) {
    final grid = _grid.currentContext?.findRenderObject();
    if (grid is! RenderSliverGrid) return;
    final constraints = grid.constraints;
    final layout = grid.gridDelegate.getLayout(constraints);
    final position = PrimaryScrollController.of(context).position;
    final to =
        constraints.precedingScrollExtent +
        layout.getGeometryForChildIndex(page).scrollOffset -
        (MediaQuery.paddingOf(context).top + Sizes.navBar + Space.s12);
    final offset = min(max(0.0, to), position.maxScrollExtent);
    if (AppScope.of(context).reduceMotion) {
      position.jumpTo(offset);
    } else {
      position.animateTo(
        offset,
        duration: Motion.scroll,
        curve: Curves.easeInOut,
      );
    }
  }

  void _add() {
    // A second tap, or a tap while the screen is closing.
    if (_isAdded || !ModalRoute.of(context)!.isCurrent) return;
    _before = _inDraft;
    _isAdded = true;
    late int id;
    final isAdded = trySave(
      context,
      () => id = AppScope.of(context).photos
          .addPages(
            _file!,
            _marked,
            draftId: widget.draftId,
            lessonId: widget.lessonId,
          )
          .draftId,
      // The file is closed by now.
      onClosed: () => Navigator.pop(context),
    );
    if (!isAdded) return;
    if (widget.draftId != null) {
      Navigator.pop(context);
    } else {
      Navigator.pushReplacement(
        context,
        AppPageRoute<void>(
          fullscreenDialog: true,
          builder: (_) => PhotosScreen(id, onSaved: widget.onSaved),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    onPopInvokedWithResult: (didPop, _) {
      if (didPop) _close();
    },
    child: ListenableBuilder(
      listenable: AppScope.of(context).photos,
      builder: (context, _) => _isFailed
          ? _failure(context)
          : _count == null && _isSlow
          ? _waiting(context)
          : _pages(context),
    ),
  );

  Widget _waiting(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return StatusPage(
      preview: const FileFace(),
      barTitle: l10n.pages,
      title: l10n.openingFile,
      name: _FileName(_file!.name, isCentered: true),
      text: l10n.openingFileText,
      leading: _cancel(context),
      child: const WaitBar(),
    );
  }

  Widget _failure(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return StatusPage(
      preview: const FileFace(isBad: true),
      title: l10n.fileNotOpened,
      name: switch (_file) {
        null => null,
        final file => _FileName(file.name, isCentered: true),
      },
      text: [
        l10n.fileNotOpenedText,
        if (_inDraft > 0) l10n.photosAreSafe,
      ].join(' '),
      leading: NavButton(l10n.close, onTap: () => Navigator.maybePop(context)),
      footer: Column(
        children: [
          AppButton(l10n.chooseAnotherFile, work: true, onTap: _chooseAnother),
          AppButton(
            l10n.takePhoto,
            icon: 'cam',
            kind: AppButtonKind.quiet,
            onTap: () {
              if (ModalRoute.of(context)!.isCurrent) {
                Navigator.pop(context, true);
              }
            },
          ),
        ],
      ),
    );
  }

  NavButton _cancel(BuildContext context) => NavButton(
    AppLocalizations.of(context).cancel,
    onTap: () => Navigator.maybePop(context),
  );

  /// Only the bar until the file is open.
  Widget _pages(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final count = _count;
    final inDraft = _inDraft;
    final isFull = _marked.length >= maxPhotos - inDraft;
    return AppPage(
      work: true,
      bar: NavBar(
        leading: _cancel(context),
        title: l10n.pages,
        showTitle: true,
        readAloud: true,
      ),
      footer: count == null
          ? null
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AnimatedBuilder(
                  animation: _shake,
                  builder: (context, child) => Transform.translate(
                    offset: Offset(_shift.evaluate(_shake), 0),
                    child: child,
                  ),
                  child: _Choice(
                    _marked.toList()..sort(),
                    inDraft: inDraft,
                    onShow: _show,
                  ),
                ),
                const SizedBox(height: Space.s8),
                AppButton(
                  l10n.addPagesCount(_marked.length),
                  work: true,
                  onTap: _marked.isEmpty ? null : _add,
                ),
              ],
            ),
      sliver: count == null
          ? null
          : SliverLayoutBuilder(
              builder: (context, constraints) {
                final width = constraints.crossAxisExtent;
                final isOne = count == 1;
                final cell = isOne
                    ? width * Sizes.onePage
                    : (width - Space.s20) / 2;
                return SliverPadding(
                  padding: EdgeInsets.symmetric(
                    horizontal: isOne ? (width - cell) / 2 : 0,
                  ),
                  sliver: SliverGrid.builder(
                    key: _grid,
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: isOne ? 1 : 2,
                      mainAxisSpacing: Space.s20,
                      crossAxisSpacing: Space.s20,
                      mainAxisExtent:
                          cell / Sizes.photoTile + _PageTile.under(context),
                    ),
                    itemCount: count,
                    itemBuilder: (context, page) => _PageTile(
                      _file!,
                      page,
                      count: count,
                      isMarked: _marked.contains(page),
                      isFull: isFull,
                      onTap: () => _tap(page),
                    ),
                  ),
                );
              },
            ),
      children: [
        if (count != null) ...[
          _FileName(_file!.name),
          if (count > 1) ...[
            const SizedBox(height: Space.s4),
            Text(
              l10n.pagesInFile(count),
              style: AppText.foot.copyWith(color: AppTheme.of(context).ink2),
            ),
          ],
          const SizedBox(height: Space.s16),
        ],
      ],
    );
  }
}

/// The name may be in any language, whatever the language of the app is.
class _FileName extends StatelessWidget {
  const _FileName(this.name, {this.isCentered = false});

  final String name;
  final bool isCentered;

  @override
  Widget build(BuildContext context) => DisplayTextScale(
    child: Text(
      name,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      textAlign: isCentered ? TextAlign.center : null,
      textDirection: Bidi.detectRtlDirectionality(name)
          ? TextDirection.rtl
          : TextDirection.ltr,
      style: AppText.headline.copyWith(
        color: isCentered ? AppTheme.of(context).ink2 : null,
      ),
    ),
  );
}

/// A page of the file with its number. Cannot be marked until its picture is there.
class _PageTile extends StatelessWidget {
  const _PageTile(
    this.file,
    this.page, {
    required this.count,
    required this.isMarked,
    required this.isFull,
    required this.onTap,
  });

  final PdfFile file;
  final int page;
  final int count;
  final bool isMarked;

  /// Whether no more pages can be marked.
  final bool isFull;
  final VoidCallback onTap;

  static const _number = AppText.buttonSmall;

  /// The height that is left for the number.
  static double under(BuildContext context) =>
      Space.s8 +
      2 * Space.s4 +
      MediaQuery.textScalerOf(context)
              .clamp(maxScaleFactor: DisplayTextScale.max)
              .scale(_number.fontSize!) *
          _number.height!;

  @override
  Widget build(BuildContext context) => Image(
    image: PdfPageImage(file, page),
    excludeFromSemantics: true,
    frameBuilder: (context, picture, frame, isReady) =>
        _tile(context, isReady || frame != null ? picture : null),
    // shortcut: looks as if it were still loading, say that it did not open in OPL-187.
    errorBuilder: (context, _, _) => _tile(context, null, isLoading: false),
  );

  Widget _tile(BuildContext context, Widget? picture, {bool isLoading = true}) {
    final c = AppTheme.of(context);
    final l10n = AppLocalizations.of(context);
    final label = l10n.pageOf(page + 1, count);
    return Pressable(
      checked: isMarked,
      label: picture == null ? l10n.pageLoading(label) : label,
      // The same words are under the pages, but nobody would look for them there.
      hint: isFull && !isMarked && picture != null ? l10n.noMorePages : null,
      onTap: picture == null ? null : onTap,
      child: ExcludeSemantics(
        child: Column(
          children: [
            Expanded(
              child: picture == null
                  ? _Blank(isLoading: isLoading)
                  : Center(child: _picture(c, picture)),
            ),
            const SizedBox(height: Space.s8),
            Container(
              constraints: const BoxConstraints(minWidth: Sizes.touch),
              padding: const EdgeInsets.symmetric(
                horizontal: Space.s12,
                vertical: Space.s4,
              ),
              decoration: BoxDecoration(
                color: isMarked ? c.link : null,
                borderRadius: BorderRadius.circular(Radii.work),
              ),
              child: MediaQuery.withClampedTextScaling(
                maxScaleFactor: DisplayTextScale.max,
                child: Text(
                  '${page + 1}',
                  textAlign: TextAlign.center,
                  style: _number.copyWith(color: isMarked ? c.onLink : null),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _picture(AppColors c, Widget picture) {
    const frame = Sizes.pageGap + Sizes.pageFrame;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        // As on paper in both themes.
        DecoratedBox(
          position: DecorationPosition.foreground,
          decoration: BoxDecoration(
            border: Border.all(color: c.hair),
            borderRadius: BorderRadius.circular(Radii.page),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(Radii.page),
            child: picture,
          ),
        ),
        if (isMarked)
          Positioned.fill(
            left: -frame,
            top: -frame,
            right: -frame,
            bottom: -frame,
            child: DecoratedBox(
              decoration: BoxDecoration(
                border: Border.all(color: c.link, width: Sizes.pageFrame),
                borderRadius: BorderRadius.circular(Radii.page + frame),
              ),
            ),
          ),
        if (isMarked || !isFull)
          Positioned(
            // The frame comes and goes before it.
            key: const ValueKey('check'),
            right: -Sizes.checkOver - Sizes.checkGap,
            bottom: -Sizes.checkOver - Sizes.checkGap,
            child: _Pop(
              isOn: isMarked,
              from: .4,
              over: 1.25,
              duration: Motion.stroke,
              child: _check(c),
            ),
          ),
      ],
    );
  }

  Widget _check(AppColors c) => DecoratedBox(
    decoration: BoxDecoration(color: c.bgWork, borderRadius: Radii.check),
    child: Padding(
      padding: const EdgeInsets.all(Sizes.checkGap),
      child: Container(
        width: Sizes.check,
        height: Sizes.check,
        padding: const EdgeInsets.all(Space.s4),
        decoration: BoxDecoration(
          color: isMarked ? c.link : FaceColors.shine,
          border: isMarked
              ? null
              : Border.all(color: c.blot, width: Sizes.checkLine),
          borderRadius: Radii.check,
        ),
        child: isMarked
            ? CustomPaint(
                painter: MarkStroke(
                  kAlwaysCompleteAnimation,
                  color: c.onLink,
                  width: 3,
                ),
              )
            : null,
      ),
    ),
  );
}

/// The place of a page that is not ready.
class _Blank extends StatefulWidget {
  const _Blank({required this.isLoading});

  final bool isLoading;

  @override
  State<_Blank> createState() => _BlankState();
}

class _BlankState extends State<_Blank> with SingleTickerProviderStateMixin {
  late final _breath = AnimationController(vsync: this, duration: Motion.blank);

  void _move() {
    if (!widget.isLoading || AppScope.of(context).reduceMotion) {
      _breath.value = 0;
    } else if (!_breath.isAnimating) {
      _breath.repeat(reverse: true);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _move();
  }

  @override
  void didUpdateWidget(_Blank old) {
    super.didUpdateWidget(old);
    _move();
  }

  @override
  void dispose() {
    _breath.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = AppTheme.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: c.surf,
        border: Border.all(color: c.hair, width: 1.5),
        borderRadius: BorderRadius.circular(Radii.page),
      ),
      child: FadeTransition(
        opacity: _breath.drive(
          Tween(
            begin: 1.0,
            end: Motion.blankDim,
          ).chain(CurveTween(curve: Curves.easeInOut)),
        ),
        child: CustomPaint(size: Size.infinite, painter: _LinesPainter(c.hair)),
      ),
    );
  }
}

/// A title and lines of text that cannot be read yet.
class _LinesPainter extends CustomPainter {
  _LinesPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    final box = Rect.fromLTRB(
      size.width * .12,
      size.height * .12,
      size.width * .88,
      size.height * .76,
    );
    canvas.drawRect(
      box.topLeft & Size(box.width * .62, box.height * .12),
      paint,
    );
    for (var y = box.top + box.height * .26; y + 4 < box.bottom; y += 13) {
      canvas.drawRect(Rect.fromLTWH(box.left, y, box.width, 4), paint);
    }
  }

  @override
  bool shouldRepaint(_LinesPainter old) => color != old.color;
}

/// Jumps when it gets on, not when it is met already on.
class _Pop extends StatefulWidget {
  const _Pop({
    required this.isOn,
    required this.from,
    required this.over,
    required this.duration,
    required this.child,
  });

  final bool isOn;

  /// The scale at first and in the middle.
  final double from, over;
  final Duration duration;
  final Widget child;

  @override
  State<_Pop> createState() => _PopState();
}

class _PopState extends State<_Pop> with SingleTickerProviderStateMixin {
  late final _time = AnimationController(
    vsync: this,
    duration: widget.duration,
    value: 1,
  );
  late final _scale = _time.drive(
    TweenSequence([
      TweenSequenceItem(
        tween: Tween(begin: widget.from, end: widget.over),
        weight: 1,
      ),
      TweenSequenceItem(tween: Tween(begin: widget.over, end: 1.0), weight: 1),
    ]),
  );

  @override
  void didUpdateWidget(_Pop old) {
    super.didUpdateWidget(old);
    if (widget.isOn && !old.isOn && !AppScope.of(context).reduceMotion) {
      _time.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      ScaleTransition(scale: _scale, child: widget.child);
}

/// How many pages are marked and the four places that go to the AI at once: what is in the draft
/// already, the marked pages, what is free.
class _Choice extends StatelessWidget {
  const _Choice(this.marked, {required this.inDraft, required this.onShow});

  /// In the order of the file.
  final List<int> marked;
  final int inDraft;
  final ValueChanged<int> onShow;

  @override
  Widget build(BuildContext context) {
    final isLow =
        MediaQuery.widthOf(context) < Sizes.narrow ||
        MediaQuery.textScalerOf(context).scale(1) > DisplayTextScale.large;
    final places = Row(
      mainAxisSize: isLow ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      spacing: isLow ? 0 : 2,
      children: [
        for (var i = 0; i < maxPhotos; i++)
          _Place(
            i,
            page: i < inDraft ? null : marked.elementAtOrNull(i - inDraft),
            isPhoto: i < inDraft,
            isLow: isLow,
            onShow: onShow,
          ),
      ],
    );
    final words = _words(context);
    return isLow
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: Space.s4,
            children: [words, places],
          )
        : Row(
            spacing: Space.s12,
            children: [
              Expanded(child: words),
              places,
            ],
          );
  }

  Widget _words(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final all = maxPhotos - inDraft;
    final left = all - marked.length;
    String more(String text) =>
        inDraft == 0 ? text : l10n.alreadyInDraft(text, inDraft);
    final (title, text) = marked.isEmpty
        ? (l10n.markPages, more(l10n.markUpTo(all)))
        : left > 0
        ? (l10n.pagesMarked(marked.length), more(l10n.canMarkMore(left)))
        : (l10n.allPagesMarked(all), l10n.noMorePages);
    return MergeSemantics(
      child: Semantics(
        liveRegion: true,
        child: MediaQuery.withClampedTextScaling(
          maxScaleFactor: DisplayTextScale.max,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: AppText.speaker),
              Text(
                text,
                style: AppText.foot.copyWith(color: AppTheme.of(context).ink2),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One of the four places.
class _Place extends StatelessWidget {
  const _Place(
    this.index, {
    required this.page,
    required this.isPhoto,
    required this.isLow,
    required this.onShow,
  });

  final int index;

  /// Null if no page has taken it.
  final int? page;

  /// Whether a picture of the draft has taken it.
  final bool isPhoto;
  final bool isLow;
  final ValueChanged<int> onShow;

  @override
  Widget build(BuildContext context) {
    final c = AppTheme.of(context);
    final radius = Radii.places[index % 2];
    final page = this.page;
    final place = ExcludeSemantics(
      child: SizedBox.fromSize(
        size: isLow ? Sizes.placeLow : Sizes.place,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 1),
          child: page == null && !isPhoto
              ? CustomPaint(painter: DashedBorder(c.line, radius: radius))
              : Container(
                  alignment: Alignment.center,
                  padding: const EdgeInsets.all(Space.s4),
                  decoration: BoxDecoration(
                    color: page == null ? c.surf : c.link,
                    border: page == null
                        ? Border.all(color: c.line, width: 1.5)
                        : null,
                    borderRadius: radius,
                  ),
                  child: page == null
                      ? AppIcon('pic', color: c.ink2, size: 22)
                      : FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            '${page + 1}',
                            // The place does not grow.
                            textScaler: TextScaler.noScaling,
                            style: (isLow ? AppText.button : AppText.dropNumber)
                                .copyWith(color: c.onLink),
                          ),
                        ),
                ),
        ),
      ),
    );
    return _Pop(
      isOn: page != null,
      from: .6,
      over: 1.12,
      duration: Motion.place,
      child: page == null
          ? place
          : Pressable(
              label: AppLocalizations.of(context).showMarkedPage(page + 1),
              onTap: () => onShow(page),
              child: place,
            ),
    );
  }
}
