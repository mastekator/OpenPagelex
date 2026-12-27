import 'dart:async';

import 'package:flutter/widgets.dart';

import '../app_scope.dart';
import '../data/models.dart';
import '../data/store.dart';
import '../ink/ink_body.dart';
import '../ink/ink_scene.dart';
import '../ink/ink_stage.dart';
import '../l10n/app_localizations.dart';
import '../speech/speech.dart';
import '../speech/voice_download.dart';
import '../speech/voice_request.dart';
import '../theme/theme.dart';
import '../widgets/app_button.dart';
import '../widgets/app_card.dart';
import '../widgets/app_icon.dart';
import '../widgets/app_page_route.dart';
import '../widgets/contents_list.dart';
import '../widgets/dialogs.dart';
import '../widgets/nav_bar.dart';
import '../widgets/note.dart';
import 'voice.dart';

enum _Look { none, idle, other, running, waiting, stopped, part, done }

/// Downloads the recordings of a lesson and shows how it goes. Not there if there is nothing to
/// download.
class VoiceDownloadCard extends StatefulWidget {
  const VoiceDownloadCard(
    this.lessonId, {
    super.key,
    required this.onOpenLesson,
  });

  final int lessonId;
  final ValueChanged<int> onOpenLesson;

  @override
  State<VoiceDownloadCard> createState() => _VoiceDownloadCardState();
}

class _VoiceDownloadCardState extends State<VoiceDownloadCard> {
  /// How long a new state is news: time enough for the panel to close and for the screen reader
  /// to notice.
  static const _newsTime = Duration(seconds: 2);

  Store? _store;
  Speech? _speech;

  /// Everything below is read when something changes and not in [build]: that looks for the file
  /// of every word.
  _Look? _look;
  VoiceDownload? _download;
  int _all = 0, _recorded = 0, _requested = 0;
  List<String> _failed = const [];

  /// Reads the new state aloud. Not all the time: the same words would be read again whenever a
  /// panel over the card closes.
  Timer? _news;

  /// The joy of the blot, if the download has ended in front of the user.
  InkScene? _joy;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final AppScopeData(:store, :speech) = AppScope.of(context);
    if (store != _store || speech != _speech) {
      _stopListening();
      _store = store..addListener(_onChange);
      _speech = speech..addListener(_onChange);
    }
    _read();
  }

  @override
  void dispose() {
    _stopListening();
    _news?.cancel();
    super.dispose();
  }

  void _stopListening() {
    _store?.removeListener(_onChange);
    _speech?.removeListener(_onChange);
  }

  void _onChange() => setState(_read);

  void _read() {
    final store = _store!, speech = _speech!;
    final items = store.items(widget.lessonId);
    final missing = _missing(items, speech);
    final before = (_look, _download);
    final download = _download = speech.download;
    _all = items.length;
    _recorded = _all - missing.length;
    _requested = missing
        .where((item) => download?.requested.contains(item.id) ?? false)
        .length;
    _failed = speech.failedWords;

    final look = _look = _lookNow();
    if (before == (look, download)) return;
    _news?.cancel();
    _news = null;
    // Behind another screen nobody sees it, and later it is no news.
    final isSeen = before.$1 != null && TickerMode.valuesOf(context).enabled;
    _joy = isSeen && look == _Look.done ? InkScene.good() : null;
    final isNews = switch (look) {
      _Look.none || _Look.idle || _Look.other => false,
      _Look.running => before.$1 != _Look.waiting,
      _ => true,
    };
    if (isSeen && isNews) {
      _news = Timer(_newsTime, () => setState(() => _news = null));
    }
  }

  _Look _lookNow() {
    if (_speech!.hasCloudVoice != true || _all == 0) return _Look.none;
    final isWhole = _recorded == _all;
    final download = _download;
    if (download != null && download.lessonId == widget.lessonId) {
      if (download.waitsUntil != null) return _Look.waiting;
      if (download.isRunning) return _Look.running;
      if (download.stoppedBy == null) {
        if (isWhole) return _Look.done;
        if (_failed.isNotEmpty) return _Look.part;
      } else if (!isWhole) {
        return _Look.stopped;
      }
    } else if (!isWhole && (download?.isRunning ?? false)) {
      return _Look.other;
    }
    return isWhole ? _Look.none : _Look.idle;
  }

  void _ask() => showAppSheet<void>(
    context,
    title: AppLocalizations.of(context).sendWordsQuestion(_all - _recorded),
    builder: (_) => _Confirmation(widget.lessonId),
  );

  /// Of the page against its text.
  double get _width =>
      (MediaQuery.widthOf(context) - 2 * Space.s16) /
      MediaQuery.textScalerOf(context).scale(1);

  /// The blot and "Cancel" need lines of their own.
  bool get _isNarrow => _width < 272;

  /// Icons leave the whole width to the words.
  bool get _hidesIcons => _width < 176;

  /// Not read aloud together with the news.
  Widget _quiet(Widget child) =>
      ExcludeSemantics(excluding: _news != null, child: child);

  /// The bar is not read aloud by itself: the same number is written below it.
  Widget _bar() => ExcludeSemantics(
    child: _Bar(
      done: _recorded,
      requested: _requested,
      all: _all,
      isRunning: _look == _Look.running,
    ),
  );

  /// What has been downloaded in batches and one by one. Null if nothing.
  Widget? _stats() {
    final l10n = AppLocalizations.of(context);
    final VoiceDownload(:batches, :goodBatches, :fromBatches, :oneByOne) =
        _download!;
    if (fromBatches + oneByOne == 0) return null;
    return _quiet(
      Text(
        batches == 0
            ? l10n.downloadedSingle(oneByOne)
            : l10n.downloadedInBatches(
                fromBatches,
                goodBatches,
                batches,
                oneByOne,
              ),
        style: AppText.foot.copyWith(color: AppTheme.of(context).ink2),
      ),
    );
  }

  /// A card that is one button.
  Widget _button({
    required String title,
    required String text,
    Color? color,
    required VoidCallback onTap,
  }) {
    final c = AppTheme.of(context);
    return AppCard(
      onTap: onTap,
      child: Row(
        spacing: Space.s12,
        children: [
          if (!_hidesIcons) AppIcon('down', color: color ?? c.ink2),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: AppText.headline.copyWith(color: color)),
                Text(text, style: AppText.sub.copyWith(color: c.ink2)),
              ],
            ),
          ),
          if (!_hidesIcons) AppIcon('chevron_right', color: c.ink2),
        ],
      ),
    );
  }

  Widget _other() {
    final l10n = AppLocalizations.of(context);
    final id = _download!.lessonId;
    final (:recorded, :all) = _speech!.recordingsOf(id);
    final title = _store!.lessons().firstWhere((l) => l.id == id).title;
    return _button(
      title: l10n.otherDownload,
      text: l10n.otherDownloadText(
        // The title may be in any language.
        '\u2068$title\u2069',
        l10n.countOf(recorded, all),
      ),
      onTap: () => widget.onOpenLesson(id),
    );
  }

  /// While it goes on, while it waits and when all is done: the blot stays, only the words beside
  /// it change.
  Widget _withBlot() {
    final l10n = AppLocalizations.of(context);
    final c = AppTheme.of(context);
    final isDone = _look == _Look.done;
    final isWaiting = _look == _Look.waiting;
    final corner = isDone
        ? NavButton.icon('close', l10n.close, onTap: _speech!.closeDownload)
        : NavButton(l10n.cancel, onTap: _speech!.closeDownload);
    final isCornerFree = !isDone && _isNarrow;
    final count = l10n.countOf(_recorded, _all);
    final title = Text(
      isDone
          ? l10n.downloadDone
          : isWaiting
          ? l10n.waitingForGoogle
          : l10n.downloadingAudio,
      semanticsLabel: isWaiting ? l10n.waitingForGoogleAloud : null,
      style: AppText.headline,
    );
    final words = Semantics(
      container: true,
      liveRegion: _news != null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: isDone ? Space.s4 : Space.s8,
        children: [
          if (_isNarrow)
            title
          else
            Padding(
              // Clear of the button in the corner.
              padding: EdgeInsetsDirectional.only(
                end: corner.width(context) - Space.s12,
              ),
              child: title,
            ),
          if (isDone) ...[
            _quiet(
              Text(
                l10n.downloadDoneText,
                style: AppText.sub.copyWith(color: c.ink2),
              ),
            ),
            ?_stats(),
          ] else ...[
            if (isCornerFree)
              Align(
                alignment: AlignmentDirectional.centerStart,
                // In line with the title, without the margin of the button.
                child: Transform.translate(
                  offset: const Offset(-Space.s8, 0),
                  child: corner,
                ),
              ),
            _bar(),
            _quiet(
              isWaiting
                  ? _Countdown(count, until: _download!.waitsUntil!)
                  : Stack(
                      children: [
                        // Leaves room for the longer text, so that the card is as high while it
                        // waits.
                        if (!_isNarrow)
                          Visibility(
                            visible: false,
                            maintainSize: true,
                            maintainAnimation: true,
                            maintainState: true,
                            child: _WaitText(count, '0:00'),
                          ),
                        _CountText(count, [
                          TextSpan(text: l10n.downloadGoesOn),
                        ]),
                      ],
                    ),
            ),
          ],
        ],
      ),
    );
    final blot = Padding(
      padding: const EdgeInsetsDirectional.only(start: Space.s4, top: 6),
      child: Blot(
        Ink.amber,
        pose: _joy == null ? InkPose.calm : InkPose.good,
        width: Sizes.downloadBlot,
        scene: _joy,
      ),
    );
    return Stack(
      children: [
        AppCard(
          child: _isNarrow
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: Space.s8,
                  children: [
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: blot,
                    ),
                    words,
                  ],
                )
              : Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    blot,
                    // The drops of a joyful blot need more room.
                    SizedBox(width: isDone ? Space.s20 : Space.s12),
                    Expanded(child: words),
                  ],
                ),
        ),
        if (!isCornerFree)
          PositionedDirectional(top: 2, end: Space.s4, child: corner),
      ],
    );
  }

  /// It has ended without some of the words.
  Widget _ended() {
    final l10n = AppLocalizations.of(context);
    final AppScopeData(:languages) = AppScope.of(context);
    final learning = languages[_store!.learningLanguage!];
    final reason = _look == _Look.stopped ? _download!.stoppedBy : null;
    final needsSettings =
        reason == SpeechResult.wrongKey || reason == SpeechResult.unfitModel;
    final size = _sizeOf(l10n, _all - _recorded);
    return AppCard(
      child: Semantics(
        container: true,
        liveRegion: _news != null,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: Space.s8,
          children: [
            Row(
              spacing: Space.s8,
              children: [
                if (!_hidesIcons)
                  AppIcon('warn', color: AppTheme.of(context).warn),
                Expanded(
                  child: Text(
                    reason == null
                        ? l10n.downloadPart
                        : l10n.downloadStopped(reason.name),
                    style: AppText.headline,
                  ),
                ),
              ],
            ),
            _bar(),
            _quiet(
              _CountText(l10n.countOf(_recorded, _all), [
                if (reason != null)
                  TextSpan(text: l10n.downloadStoppedText(reason.name, size))
                else ...[
                  TextSpan(text: '${l10n.noAnswerFor} '),
                  for (final (i, word) in _failed.take(3).indexed) ...[
                    if (i > 0) const TextSpan(text: ', '),
                    TextSpan(
                      text: learning.isolate(word),
                      locale: learning.locale,
                    ),
                  ],
                  if (_failed.length > 3)
                    TextSpan(text: ' ${l10n.andMore(_failed.length - 3)}'),
                  const TextSpan(text: '.'),
                ],
              ]),
            ),
            if (needsSettings)
              _OutlinedButton(
                l10n.openVoiceScreen,
                onTap: () => Navigator.of(context, rootNavigator: true).push(
                  AppPageRoute<void>(
                    builder: (_) => VoiceScreen(back: l10n.lesson),
                  ),
                ),
              ),
            if (needsSettings)
              AppButton(
                l10n.continueDownload,
                kind: AppButtonKind.quiet,
                onTap: _ask,
              )
            else
              _OutlinedButton(
                reason == null ? l10n.downloadRest : l10n.continueDownload,
                onTap: _ask,
              ),
            ?_stats(),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    if (_look == _Look.none) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: Space.s20),
      child: switch (_look!) {
        _Look.other => _other(),
        _Look.running || _Look.waiting || _Look.done => _withBlot(),
        _Look.stopped || _Look.part => _ended(),
        _ => _button(
          title: l10n.downloadAudio,
          text: l10n.downloadAudioText(l10n.countOf(_recorded, _all)),
          color: AppTheme.of(context).link,
          onTap: _ask,
        ),
      },
    );
  }
}

/// The words that would be sent now.
List<Item> _missing(List<Item> items, Speech speech) => [
  for (final item in items)
    if (!speech.hasRecording(item.id, item.term)) item,
];

/// About 50 KB a word.
String _sizeOf(AppLocalizations l10n, int words) => words < 20
    ? l10n.kilobytes(words * 50)
    : l10n.megabytes((words / 20).round());

/// Quieter than the buttons of the page.
class _OutlinedButton extends StatelessWidget {
  const _OutlinedButton(this.label, {required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      borderRadius: Radii.blobby,
      border: Border.all(color: AppTheme.of(context).line, width: 1.5),
    ),
    child: AppButton(label, kind: AppButtonKind.quiet, onTap: onTap),
  );
}

/// [count] and what goes after it.
class _CountText extends StatelessWidget {
  const _CountText(this.count, this.rest);

  final String count;
  final List<InlineSpan> rest;

  static TextStyle numberStyle(BuildContext context) => TextStyle(
    color: AppTheme.of(context).ink,
    fontWeight: FontWeight.w600,
    fontFeatures: const [FontFeature.tabularFigures()],
  );

  @override
  Widget build(BuildContext context) => Text.rich(
    TextSpan(
      children: [
        TextSpan(text: '$count.', style: numberStyle(context)),
        const TextSpan(text: ' '),
        ...rest,
      ],
    ),
    style: AppText.sub.copyWith(color: AppTheme.of(context).ink2),
  );
}

/// How long to wait for the limit. Only this text is built again every second.
class _Countdown extends StatefulWidget {
  const _Countdown(this.count, {required this.until});

  final String count;
  final DateTime until;

  @override
  State<_Countdown> createState() => _CountdownState();
}

class _CountdownState extends State<_Countdown> {
  late final Timer _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final left = widget.until.difference(AppScope.of(context).now());
    // The clock of the phone may have gone back.
    final seconds = (left.inMilliseconds / 1000).ceil().clamp(0, 60);
    return _WaitText(
      widget.count,
      '${seconds ~/ 60}:${'${seconds % 60}'.padLeft(2, '0')}',
    );
  }
}

class _WaitText extends StatelessWidget {
  const _WaitText(this.count, this.clock);

  final String count, clock;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return _CountText(count, [
      TextSpan(text: '${l10n.minuteLimit} '),
      TextSpan(text: clock, style: _CountText.numberStyle(context)),
      TextSpan(text: '. ${l10n.keepAppOpen}'),
    ]);
  }
}

/// The dense part is [done], the pale one after it is [requested]. While an answer is on its way
/// the pale one flickers.
class _Bar extends StatefulWidget {
  const _Bar({
    required this.done,
    required this.requested,
    required this.all,
    required this.isRunning,
  });

  final int done, requested, all;
  final bool isRunning;

  @override
  State<_Bar> createState() => _BarState();
}

class _BarState extends State<_Bar> with SingleTickerProviderStateMixin {
  late final _pulse = AnimationController(vsync: this, duration: Motion.pulse);
  late final _opacity = _pulse.drive(
    Tween(
      begin: Motion.pulseFrom,
      end: Motion.pulseTo,
    ).chain(CurveTween(curve: Curves.easeInOut)),
  );

  void _run() =>
      widget.isRunning ? _pulse.repeat(reverse: true) : _pulse.reset();

  @override
  void initState() {
    super.initState();
    _run();
  }

  @override
  void didUpdateWidget(_Bar old) {
    super.didUpdateWidget(old);
    if (widget.isRunning != old.isRunning) _run();
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = AppTheme.of(context);
    Widget part(int count) => AnimatedFractionallySizedBox(
      duration: AppScope.of(context).reduceMotion ? Duration.zero : Motion.fill,
      curve: Motion.ease,
      alignment: AlignmentDirectional.centerStart,
      widthFactor: count / widget.all,
      child: ColoredBox(color: c.ink),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(Radii.mark),
      child: ColoredBox(
        color: c.trackCard,
        child: SizedBox(
          height: Sizes.progress,
          child: Stack(
            fit: StackFit.expand,
            children: [
              FadeTransition(
                opacity: _opacity,
                child: part(widget.done + widget.requested),
              ),
              part(widget.done),
            ],
          ),
        ),
      ),
    );
  }
}

/// What is about to be sent to the provider. Nothing is sent without its main button.
class _Confirmation extends StatefulWidget {
  const _Confirmation(this.lessonId);

  final int lessonId;

  @override
  State<_Confirmation> createState() => _ConfirmationState();
}

class _ConfirmationState extends State<_Confirmation> {
  Speech? _speech;

  /// A recording asked for by a tap may come meanwhile.
  late List<Item> _words;
  int _all = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_speech != null) return;
    _speech = AppScope.of(context).speech..addListener(_onChange);
    _words = _read();
  }

  @override
  void dispose() {
    _speech!.removeListener(_onChange);
    super.dispose();
  }

  List<Item> _read() {
    final items = AppScope.of(context).store.items(widget.lessonId);
    _all = items.length;
    return _missing(items, _speech!);
  }

  void _onChange() {
    final words = _read();
    if (words.isNotEmpty) return setState(() => _words = words);
    // Nothing is left to send.
    if (ModalRoute.of(context)!.isCurrent) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final AppScopeData(:store, :languages) = AppScope.of(context);
    final count = _words.length;
    return AppSheet(
      title: l10n.sendWordsQuestion(count),
      children: [
        ContentsList(l10n.sent, included: true, [
          if (count == 1)
            SentWord(_words.single.term)
          else
            Text(l10n.sentWords(count, voiceBatchSize)),
          Text(l10n.sentLanguage(languages[store.learningLanguage!].label)),
          Text(l10n.sentInstructionShort),
        ]),
        const SizedBox(height: Space.s4),
        ContentsList(l10n.notSent, included: false, [
          Text(l10n.notSentNotes),
          Text(l10n.notSentLessonProgress),
          if (count < _all) Text(l10n.notSentRecorded),
        ]),
        Text(l10n.recordingsSize(_sizeOf(l10n, count)), style: AppText.body),
        Note.warning(l10n.googleVoiceNotice),
        // They scroll with the text: nobody agrees before the last line is on the screen.
        const SizedBox(height: Space.s4),
        AppButton(
          l10n.sendAndDownload,
          work: true,
          onTap: () {
            _speech!.downloadLesson(widget.lessonId);
            Navigator.pop(context);
          },
        ),
        AppButton(
          l10n.cancel,
          kind: AppButtonKind.quiet,
          onTap: () => Navigator.pop(context),
        ),
      ],
    );
  }
}
