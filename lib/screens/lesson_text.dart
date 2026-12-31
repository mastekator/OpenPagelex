import 'dart:async';
import 'dart:math';
import 'dart:ui' show lerpDouble;

import 'package:flutter/foundation.dart' show clampDouble;
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../ai/providers.dart';
import '../app_scope.dart';
import '../data/disk_full.dart';
import '../data/languages.dart';
import '../data/models.dart';
import '../data/store.dart';
import '../keep_screen_on.dart';
import '../l10n/app_localizations.dart';
import '../speech/speech.dart';
import '../study/find_words.dart';
import '../theme/theme.dart';
import '../widgets/app_button.dart';
import '../widgets/app_card.dart';
import '../widgets/app_icon.dart';
import '../widgets/app_page.dart';
import '../widgets/app_page_route.dart';
import '../widgets/dialogs.dart';
import '../widgets/language_text.dart';
import '../widgets/line_button.dart';
import '../widgets/mark_painter.dart';
import '../widgets/nav_bar.dart';
import '../widgets/number_drop.dart';
import '../widgets/part_summary.dart';
import '../widgets/reader_focus.dart';
import '../widgets/speak_button.dart';
import '../widgets/talk_drop.dart';
import '../widgets/try_save.dart';
import 'batches_question.dart';
import 'line_place.dart';
import 'model_hint.dart';
import 'new_text.dart';
import 'text_voice_card.dart';
import 'texts_consent.dart';
import 'voice.dart';

/// A word in one of the texts on the screen.
typedef _Place = ({
  int part,
  FoundWords found,

  /// All words of the part by their ids, see [TappedIn].
  List<int> words,

  /// The first button of the panel. Every word has its own, so the next one does not get its waiting.
  GlobalKey<SpeakButtonState> say,
});

/// The panel of a word and the place it shows, which changes while the panel is open.
typedef _OpenPanel = ({GlobalKey key, ValueNotifier<_Place> place});

/// What the voice does. Until [waiting] is worth showing it is only [starting].
enum _Voice { quiet, starting, waiting, reading }

/// The card about the voice: a null [failure] means that the recording is being prepared. The same
/// failure of another [reading] is a new card.
typedef _Card = ({CloudFailure? failure, int? reading});

/// Where a card is: over the bottom buttons, or under the title if they would take too much of the
/// screen together.
typedef _PlacedCard = ({_Card card, bool isUnderTitle, double height});

/// What is read, and how much its translation adds to the height of the page. A hidden translation
/// has its height too.
typedef _Translated = ({RenderBox text, double translation});

/// Whether the page has still to go to the line that sounds: only if it is seen, or anyway.
enum _Pull { no, ifSeen, yes }

Span _spanOf(RenderBox box) {
  final top = box.localToGlobal(Offset.zero).dy;
  return (top: top, bottom: top + box.size.height);
}

RenderBox _boxOf(GlobalKey key) =>
    key.currentContext!.findRenderObject()! as RenderBox;

/// [hasOthers] tells whether the series of [text] has more parts.
Future<bool> confirmDeleteText(
  BuildContext context,
  LessonText text, {
  required bool hasOthers,
}) {
  final l10n = AppLocalizations.of(context);
  final AppScopeData(:store, :speech) = AppScope.of(context);
  final part = text.part;
  return confirmDelete(
    context,
    title: part == null
        ? l10n.deleteTextQuestion
        : l10n.deletePartQuestion(part.number),
    text: [
      if (store.isInReview(text.id!))
        part == null ? l10n.textLeavesReview : l10n.partLeavesReview,
      if (speech.hasTextRecording(text.id!)) l10n.recordingDeletedToo,
      hasOthers ? l10n.otherPartsStay : l10n.deleteTextText,
    ].join(' '),
    action: l10n.delete,
  );
}

/// A text of the AI to read, saved or not saved yet, or a series that is not saved. What is not
/// saved lives only here.
class LessonTextScreen extends StatefulWidget {
  const LessonTextScreen(
    this.lessonId,
    this.texts, {
    super.key,
    this.askedParts = 1,
    this.author,
  });

  final int lessonId;

  /// Several are the parts of a series.
  final List<LessonText> texts;

  /// How many parts the AI was asked for: it may have written another number.
  final int askedParts;

  /// Who has written the text. Null if it is a saved one: this is not kept.
  final AiChoice? author;

  @override
  State<LessonTextScreen> createState() => _LessonTextScreenState();
}

class _LessonTextScreenState extends State<LessonTextScreen> {
  late final List<LessonText> _texts = [...widget.texts];

  /// The screen of a saved series closes at once.
  bool _isSeriesSaved = false;
  bool _isTranslated = false;

  _Voice _voice = _Voice.quiet;

  /// The line of a dialogue that sounds, also in the pause after it. Null if nobody knows it.
  ({int part, int line})? _sounding;

  /// Where "Continue" reads on from. Stays while it does, until another end of the reading. Null if
  /// there is nothing to continue.
  final _stopped = ValueNotifier<TextPlace?>(null);

  /// The last line that [_lead] has met in this reading.
  ({int part, int line})? _led;

  /// Whether the user has scrolled since the voice was asked to read. Decides only about the first
  /// line: from then on the page follows while the line is seen.
  bool _isScrolled = false;

  /// Whether the page still rolls from before that.
  bool _isOldRoll = false;
  _Pull _pull = _Pull.no;

  /// Where the line that sounds is, if nobody sees it: over the page or under it.
  bool? _isLineAbove;

  /// The same before the line was seen again.
  bool _wasLineAbove = false;

  /// Where the page goes by itself, and whether to the line that sounds. Null when it stands or is
  /// moved by the user.
  double? _goal;
  bool _isToLine = false;
  int _lastMove = 0;

  /// The fingers on the screen, but not those over a panel.
  final _fingers = <int>{};

  /// Whether [_lead] is called after this frame, and whether it waits for the buttons to settle.
  bool _isLeadPlanned = false, _isSettling = false;

  /// The number of the last reading: an older one may end later.
  int _lastReading = 0;

  /// Why the cloud voice has not read the text the last time, until the user hides it.
  CloudFailure? _failure;

  /// What is seen of [_card]. A frame late: how high the card is decides where it goes.
  _PlacedCard? _placed;

  /// The same card where nobody sees it.
  final _measured = GlobalKey();
  final _buttons = GlobalKey();
  final _lineButton = GlobalKey();
  final _translateButton = GlobalKey();

  /// The button of the voice in the top line, whatever it does now.
  final _voiceButton = GlobalKey();

  /// Which of the two buttons over the footer is shown, or was the last.
  bool _isContinueLast = false;

  /// For one frame after a card has changed under a panel. Flutter keeps the old places of
  /// everything it moved for screen readers, until they are made anew.
  bool _isRereading = false;

  /// Between the title and the text.
  final _aboveText = GlobalKey();

  /// What only a text that is not saved has there.
  final _hints = GlobalKey();

  /// The choice of the model when a panel opened last. Its hint has been read aloud by then, and
  /// would be again whenever a panel closes.
  AiChoice? _heard;

  /// Null as soon as the panel starts to leave.
  _OpenPanel? _open;

  /// Whether the last touch above the panel has met the text on its way.
  bool _metMotion = false;

  /// Empty space under the text, so its last lines can move above the panel.
  double _room = 0;

  late final _bodies = [for (final _ in _texts) GlobalKey<_BodyState>()];

  /// The titles of the parts.
  late final _titles = [for (final _ in _texts) GlobalKey()];

  /// Only of stories: a dialogue has its translation inside.
  late final _translations = [for (final _ in _texts) GlobalKey()];

  @override
  void dispose() {
    _stopped.dispose();
    super.dispose();
  }

  bool get _isSeries => _texts.length > 1;
  bool get _isDialogue => _texts.first.dialogue != null;

  /// The line that sounds, or the one "Continue" begins with. Null if nobody knows it.
  ({int part, int line})? get _line => switch (_stopped.value) {
    _ when _sounding != null => _sounding,
    (:final part, :final reply?, time: _, starts: _) when _isDialogue => (
      part: part,
      line: reply,
    ),
    _ => null,
  };

  /// Whether the voice was asked to go on and is about to begin with a known line.
  bool get _isContinuing =>
      _voice == _Voice.reading && _sounding == null && _line != null;

  /// Whether anything can read the texts.
  bool get _isReadable {
    final AppScopeData(:speech, :hasSystemVoice) = AppScope.of(context);
    return (hasSystemVoice ?? false) ||
        _texts.first.id != null &&
            (speech.hasCloudVoice ?? false) &&
            speech.readsTexts != false;
  }

  /// Whether the page has "Continue", maybe under a panel, which has its own.
  bool get _canContinue =>
      _voice == _Voice.quiet && _stopped.value != null && _isReadable;

  /// Only for a single text.
  LessonText get _text => _texts.single;

  /// The saved parts of the same series, this one too.
  Iterable<LessonText> _partsOf(SeriesPart part, Store store) => store
      .texts(widget.lessonId)
      .where((text) => text.part?.series == part.series);

  /// Any place inside the list.
  BuildContext get _listContext => _bodies.first.currentContext!;

  /// Where the bottom buttons start on the screen.
  double get _footerTop =>
      MediaQuery.sizeOf(context).height -
      MediaQuery.paddingOf(_listContext).bottom;

  Future<void> _scrollTo(double offset, {bool isToLine = false}) async {
    final position = PrimaryScrollController.of(context).position;
    final target = clampDouble(offset, 0, position.maxScrollExtent);
    if (target == position.pixels) return;
    final move = ++_lastMove;
    _goal = target;
    _isToLine = isToLine;
    if (AppScope.of(context).reduceMotion) {
      position.jumpTo(target);
    } else {
      // Ends also when a finger or another movement stops it.
      await position.animateTo(
        target,
        duration: isToLine ? Motion.toLine : Motion.scroll,
        curve: isToLine ? Curves.easeInOutCubic : Curves.easeOutCubic,
      );
    }
    if (move != _lastMove) return;
    _goal = null;
    _isToLine = false;
    if (mounted) _leadSoon();
  }

  /// What the bars leave of the screen.
  Span get _free =>
      (top: MediaQuery.paddingOf(_listContext).top, bottom: _footerTop);

  /// The bubbles of all parts.
  List<Span> get _lines => [
    for (final body in _bodies) ...body.currentState!.bubbles.map(_spanOf),
  ];

  int _indexOf(({int part, int line}) line) =>
      line.line +
      _texts
          .take(line.part)
          .fold(0, (sum, text) => sum + text.dialogue!.speakers.length);

  /// Whether the user moves the page or reads a panel over it.
  bool get _isTaken =>
      _fingers.isNotEmpty ||
      _open != null ||
      _goal == null &&
          !_isOldRoll &&
          PrimaryScrollController.of(context)
              .position
              .isScrollingNotifier
              .value;

  /// The voice was asked to read. What the user did with the page before does not matter.
  void _startLeading() {
    _isScrolled = false;
    _isOldRoll = PrimaryScrollController.of(context)
        .position
        .isScrollingNotifier
        .value;
  }

  bool _onScroll(Notification notification) {
    switch (notification) {
      case ScrollUpdateNotification(depth: 0):
        if (_goal == null && !_isOldRoll) _isScrolled = true;
      case ScrollEndNotification(depth: 0):
        _isOldRoll = false;
      case ScrollMetricsNotification(depth: 0):
        break;
      default:
        return false;
    }
    _leadSoon();
    return false;
  }

  void _onFinger(PointerEvent event) {
    if (event is! PointerDownEvent) {
      _fingers.remove(event.pointer);
      _leadSoon();
    } else if (_open == null) {
      _fingers.add(event.pointer);
    }
  }

  /// Calls [_lead] when everything has its place on the screen.
  void _leadSoon() {
    if (_isLeadPlanned) return;
    _isLeadPlanned = true;
    WidgetsBinding.instance
      ..addPostFrameCallback((_) {
        _isLeadPlanned = false;
        if (mounted) _lead();
      })
      ..scheduleFrame();
  }

  /// How much of the page the button over the footer and the soft edge above it cover, without the
  /// room that every page has at its end.
  double get _lineButtonRoom =>
      Space.s8 +
      (_lineButton.currentContext?.size?.height ?? Sizes.touch) +
      Sizes.lineButtonFade -
      Space.s20;

  /// Keeps the line that sounds on the screen while the user is there, and shows the way back to it
  /// otherwise. Keeps room under the text for the button over the footer.
  void _lead() {
    final position = PrimaryScrollController.of(context).position;
    // A card comes or leaves now, and the page learns the new height of the buttons a frame later.
    final isChanging = _card != _placed?.card;
    if (isChanging || _isSettling) {
      _isSettling = isChanging;
      return _leadSoon();
    }
    final sounding = _sounding;
    // In very large text the titles above may leave no room for the dialogue.
    final isBuilt = _bodies.first.currentContext != null;
    bool? isAbove;
    var goes = false;
    if (sounding == null) {
      _pull = _Pull.no;
      if (_isToLine && !_isContinuing) position.jumpTo(position.pixels);
    } else {
      final line = isBuilt ? _lines[_indexOf(sounding)] : null;
      final isLineSeen = line != null && isSeen(line, _free);
      if (sounding != _led) {
        final follows = _led == null
            ? !_isScrolled
            : _isLineAbove == null || isLineSeen;
        _pull = follows ? _Pull.yes : _Pull.no;
        _led = sounding;
      }
      if (MediaQuery.accessibleNavigationOf(context)) _pull = _Pull.no;
      if (_pull != _Pull.no && _isTaken) {
        _pull = _Pull.ifSeen;
      } else if (_pull != _Pull.no) {
        final follows = _pull == _Pull.yes || isLineSeen;
        _pull = _Pull.no;
        final left = (_goal ?? position.pixels) - position.pixels;
        final willBeWhole =
            line != null &&
            isWhole((top: line.top - left, bottom: line.bottom - left), _free);
        goes = follows && !willBeWhole;
        if (goes) {
          unawaited(_goToLine());
        } else if (follows && _isOldRoll) {
          // It would roll away from the line.
          position.jumpTo(position.pixels);
        }
      }
      if (!isLineSeen && !goes && _goal == null) {
        isAbove = line != null && line.top <= _free.top;
      }
    }
    var room = _room;
    if (isBuilt && _open == null) {
      final button = isAbove == null && !_canContinue ? 0.0 : _lineButtonRoom;
      // It is taken away only when nobody sees that.
      final seen = position.pixels - (position.maxScrollExtent - room);
      if (_goal == null && !_isTaken && !_isOldRoll) room = min(room, seen);
      room = max(room, button);
    }
    if (isAbove == _isLineAbove && room == _room) return;
    setState(() {
      _wasLineAbove = isAbove ?? _wasLineAbove;
      _isLineAbove = isAbove;
      _room = room;
    });
    // The button may be higher than expected.
    if (isAbove != null || _canContinue) _leadSoon();
  }

  /// Scrolls to the line that sounds or is about to.
  Future<void> _goToLine() async {
    final position = PrimaryScrollController.of(context).position;
    final sounding = _line!;
    // Far below the screen nothing is built.
    while (_bodies.first.currentContext == null) {
      await _scrollTo(
        position.pixels + position.viewportDimension,
        isToLine: true,
      );
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted || _line != sounding || _isTaken) return;
    }
    final lines = _lines, index = _indexOf(sounding);
    final way = wayTo(
      lines[index],
      _free,
      next: lines.elementAtOrNull(index + 1),
      title: _isSeries && sounding.line == 0
          ? _spanOf(_boxOf(_titles[sounding.part]))
          : null,
    );
    // Not into the empty space under the text.
    await _scrollTo(
      min(position.pixels + way, max(0, position.maxScrollExtent - _room)),
      isToLine: true,
    );
  }

  /// The button: the page goes to the voice and follows it again.
  Future<void> _goBackToLine() async {
    // The voice may end while the button is still there.
    if (_sounding == null && !_isContinuing) return;
    _pull = _Pull.no;
    await _goToLine();
    final sounding = _line;
    if (!mounted || sounding == null) return;
    if (_bodies[sounding.part].currentState case final body?) {
      moveReaderFocus(body.names[sounding.line]);
    }
  }

  /// To be called when the page changes on the way to the line: it goes on from the new place.
  void _restartWayToLine() {
    if (!_isToLine) return;
    final position = PrimaryScrollController.of(context).position;
    position.jumpTo(position.pixels);
    _pull = _Pull.yes;
    _leadSoon();
  }

  /// Shows or hides the translations of all parts, in a dialogue of all lines. What is read stays
  /// where it is: the part in the middle of the screen, or the line that sounds, or the first line
  /// that is seen.
  void _toggleTranslations() {
    // In very large text the titles above may leave no room for the parts.
    if (_bodies.first.currentContext == null) {
      return setState(() => _isTranslated = !_isTranslated);
    }
    _restartWayToLine();
    double topOf(RenderBox box) => box.localToGlobal(Offset.zero).dy;
    final barBottom = MediaQuery.paddingOf(_listContext).top;
    final middle = (barBottom + _footerTop) / 2;
    final blocks = [
      for (final (i, body) in _bodies.indexed)
        if (_texts[i].dialogue != null)
          ...body.currentState!.replies
        else
          (
            text: _boxOf(body),
            translation: Space.s8 + _boxOf(_translations[i]).size.height,
          ),
    ];
    var read = _isDialogue
        ? 0
        : max(0, blocks.lastIndexWhere((block) => topOf(block.text) < middle));
    // Only its translation may be seen, and it is about to leave.
    while (read < blocks.length - 1 &&
        topOf(blocks[read].text) + blocks[read].text.size.height <= barBottom) {
      read++;
    }
    final sounding = _sounding;
    if (sounding != null && isSeen(_lines[_indexOf(sounding)], _free)) {
      read = _indexOf(sounding);
      if (_isTranslated) {
        // The page would spring back from its new end. What is not seen of this room leaves later.
        _room += blocks.fold(
          _boxOf(_buttons).size.height,
          (sum, block) => sum + block.translation,
        );
      }
    }
    final above = blocks
        .take(read)
        .fold(0.0, (sum, block) => sum + block.translation);
    setState(() => _isTranslated = !_isTranslated);
    _leadSoon();
    if (above == 0) return;
    final position = PrimaryScrollController.of(context).position;
    // Before the layout, so that no frame shows the part in another place.
    final offset = max(0.0, position.pixels + (_isTranslated ? above : -above));
    _lastMove++;
    _goal = offset;
    position.jumpTo(offset);
    _goal = null;
    _isToLine = false;
  }

  Future<void> _toggleTranslation() async {
    setState(() => _isTranslated = !_isTranslated);
    if (!_isTranslated) return;
    await WidgetsBinding.instance.endOfFrame;
    // The new label may change the height of the buttons, which the page learns a frame later.
    await WidgetsBinding.instance.endOfFrame;
    final box =
        _translations.single.currentContext?.findRenderObject() as RenderBox?;
    if (!mounted || box == null) return;
    final top = box.localToGlobal(Offset.zero).dy;
    final line =
        MediaQuery.textScalerOf(context).scale(AppText.body.fontSize!) *
        AppText.body.height!;
    // The start of the translation is high enough here to show two lines.
    final lowest = _footerTop - min(box.size.height, line * 2);
    if (top <= lowest) return;
    final barBottom = MediaQuery.paddingOf(_listContext).top;
    final goal = max(barBottom, min(lowest, (barBottom + _footerTop) / 2));
    await _scrollTo(PrimaryScrollController.of(context).offset + top - goal);
  }

  _Card? get _card => _failure != null
      ? (failure: _failure, reading: _lastReading)
      : _voice == _Voice.waiting
      ? (failure: null, reading: null)
      : null;

  bool get _isPreparing =>
      _voice == _Voice.starting || _voice == _Voice.waiting;

  String get _backTitle =>
      kindName(AppLocalizations.of(context), _texts.first.kind);

  /// Only after a tap: a saved text may go to the cloud voice.
  Future<void> _read() async {
    if (_voice != _Voice.quiet) return;
    _startLeading();
    if (_texts.first.id == null) return _readByPhone();
    final speech = AppScope.of(context).speech;
    if (speech.hasCloudVoice == true && speech.readsTexts == null) {
      final answer = await askAboutTexts(context, back: _backTitle);
      if (answer == null || !mounted) return;
    }
    return _readSaved();
  }

  Future<void> _readByPhone() {
    _startLeading();
    final speech = AppScope.of(context).speech;
    final owner = ModalRoute.of(context);
    return _follow(
      _Voice.reading,
      (change, onStop) => speech.speakParts(
        [for (final text in _texts) text.lines],
        owner: owner,
        onReply: (part, line) =>
            change(() => _sounding = (part: part, line: line)),
        onStop: onStop,
      ),
    );
  }

  /// Reads on from where the voice was stopped, which never asks the cloud voice. The [panel] with
  /// the button closes first.
  Future<void> _continue([ModalRoute<void>? panel]) async {
    final from = _stopped.value;
    if (from == null || _voice != _Voice.quiet) return;
    if (panel?.isCurrent ?? false) {
      Navigator.of(context, rootNavigator: true).pop();
    }
    _startLeading();
    final AppScopeData(:speech) = AppScope.of(context);
    final owner = ModalRoute.of(context);
    unawaited(
      _follow(
        _Voice.reading,
        from: from,
        (change, onStop) => _texts.first.id == null
            ? speech.speakParts(
                [for (final text in _texts) text.lines],
                owner: owner,
                onReply: (part, line) =>
                    change(() => _sounding = (part: part, line: line)),
                from: from,
                onStop: onStop,
              )
            : speech.speakText(
                _text.id!,
                _text.lines,
                owner: owner,
                onReply: (line) =>
                    change(() => _sounding = (part: 0, line: line)),
                from: from,
                onStop: onStop,
              ),
      ),
    );
    if (!MediaQuery.accessibleNavigationOf(context)) return;
    // The button with the focus has left, and the page does not follow a screen reader by itself.
    await panel?.completed;
    if (!mounted || _voice != _Voice.reading) return;
    if (_line == null) return moveReaderFocus(_voiceButton);
    return _goBackToLine();
  }

  /// Also goes on with the waiting that a panel has stopped: the request is still the same.
  Future<void> _readSaved() {
    final AppScopeData(:speech, :hasSystemVoice) = AppScope.of(context);
    final owner = ModalRoute.of(context);
    final id = _text.id!;
    final isAsked =
        speech.hasCloudVoice == true &&
        speech.readsTexts == true &&
        !speech.hasTextRecording(id);
    final voice = _voice == _Voice.waiting
        ? _Voice.waiting
        : isAsked
        ? _Voice.starting
        : _Voice.reading;
    return _follow(
      voice,
      (change, onStop) => speech.speakText(
        id,
        _text.lines,
        owner: owner,
        onWait: (isWaiting) =>
            change(() => _voice = isWaiting ? _Voice.waiting : _Voice.reading),
        onFailure: (failure) {
          final isRead =
              (hasSystemVoice ?? false) ||
              failure.reason == SpeechResult.noSpace;
          change(() {
            _failure = failure;
            // The phone begins anew, but does not take the page from who has left the line.
            if (_led != null) _isScrolled = _isLineAbove != null;
            _led = _sounding = null;
            _voice = isRead ? _Voice.reading : _Voice.quiet;
          });
          // Otherwise the voice of the text and the screen reader would talk at once.
          return isRead && mounted && MediaQuery.accessibleNavigationOf(context)
              ? Future<void>.delayed(timeToAnnounce(context, failure))
              : null;
        },
        onReply: (line) => change(() => _sounding = (part: 0, line: line)),
        onStop: onStop,
      ),
    );
  }

  /// Shows what [read] does, from [voice] to the end, and keeps the screen of the phone on
  /// meanwhile. The change that [read] gets does nothing after another reading has begun. It also
  /// gets what to tell the place to where it was stopped; [from] is that of the last reading.
  Future<void> _follow(
    _Voice voice,
    Future<void> Function(
      void Function(VoidCallback) change,
      ValueChanged<TextPlace> onStop,
    )
    read, {
    TextPlace? from,
  }) async {
    final reading = ++_lastReading;
    TextPlace? stopped;
    void change(VoidCallback change) {
      if (!mounted || reading != _lastReading) return;
      setState(change);
      _leadSoon();
    }

    change(() {
      _voice = voice;
      _failure = null;
      _led = _sounding = null;
      _stopped.value = from;
    });
    keepScreenOn(true);
    try {
      await read(change, (place) => stopped = place);
    } finally {
      // Also after the screen has been closed.
      keepScreenOn(false);
    }
    change(() {
      _voice = _Voice.quiet;
      _sounding = null;
      _stopped.value = stopped;
      // Another word in an open panel has stopped the text, and the panel gets higher.
      if (_open case final open?
          when stopped != null && open.key.currentContext != null) {
        unawaited(_showAbovePanel(open));
      }
    });
  }

  void _stop() =>
      AppScope.of(context).speech.stop(owner: ModalRoute.of(context));

  void _hideFailure() => setState(() => _failure = null);

  void _openVoiceSettings() {
    _hideFailure();
    Navigator.of(
      context,
      rootNavigator: true,
    ).push(AppPageRoute<void>(builder: (_) => VoiceScreen(back: _backTitle)));
  }

  Widget _cardView(_Card card, {Key? key}) => TextVoiceCard(
    key: key ?? ValueKey(card),
    failure: card.failure,
    isDialogue: _isDialogue,
    onPhone: _readByPhone,
    onCancel: _stop,
    onHide: _hideFailure,
    onSettings: _openVoiceSettings,
  );

  /// Shows, moves or removes the card after a frame in which its height was measured. The text
  /// stays where it is, except under a card that [_showCard] shows.
  void _placeCard() {
    if (!mounted) return;
    final card = _card, placed = _placed;
    _PlacedCard? next;
    if (card != null) {
      final height = _measured.currentContext!.size!.height;
      final footer =
          height +
          Space.s12 +
          _buttons.currentContext!.size!.height +
          2 * Space.s8 +
          MediaQuery.paddingOf(context).bottom;
      next = (
        card: card,
        isUnderTitle:
            footer > MediaQuery.sizeOf(context).height * Sizes.footerShare,
        height: height,
      );
    }
    if (next == placed) return;
    // With the gap after it.
    double heightAt(_PlacedCard? card, {required bool isUnderTitle}) =>
        card?.isUnderTitle == isUnderTitle ? card!.height + Space.s12 : 0;
    double growth({required bool isUnderTitle}) =>
        heightAt(next, isUnderTitle: isUnderTitle) -
        heightAt(placed, isUnderTitle: isUnderTitle);
    final lost = -growth(isUnderTitle: false);
    if (lost > 0) {
      // The end of the text would go down after the buttons.
      final position = PrimaryScrollController.of(context).position;
      _room += _open != null
          ? lost
          : max(0, position.pixels - (position.maxScrollExtent - lost));
    }
    setState(() => _placed = next);
    final isNew = next?.card != placed?.card;
    final comes =
        next != null &&
        next.isUnderTitle &&
        (isNew || !(placed?.isUnderTitle ?? false));
    // Nothing else explains the silence.
    final isSilent = comes && isNew && _voice == _Voice.quiet;
    // At the beginning the card opens in its place, and the text goes down.
    if (!comes || !_isAtStart || _isMovedByFinger) {
      _keepText(growth(isUnderTitle: true));
    }
    if (comes) unawaited(_showCard(next.card, isSilent: isSilent));
  }

  /// Whether nothing of the text has gone under the top bar yet. A text under an open panel is
  /// being read.
  bool get _isAtStart {
    if (_open != null) return false;
    final text = _bodies.first.currentContext;
    // Only what is far below the screen is not built.
    return text == null ||
        (text.findRenderObject()! as RenderBox).localToGlobal(Offset.zero).dy >=
            MediaQuery.paddingOf(text).top;
  }

  bool get _isMovedByFinger =>
      PrimaryScrollController.of(context).position.userScrollDirection !=
      ScrollDirection.idle;

  /// Scrolls to the start of the [card] that has come under the title, if it is not seen whole.
  /// Who is already in the text stays there, unless it [isSilent].
  Future<void> _showCard(_Card card, {required bool isSilent}) async {
    final position = PrimaryScrollController.of(context).position;
    // The line that sounds is more important, and the page goes to it.
    bool isOver() =>
        _placed?.card != card || _sounding != null && _isLineAbove == null;
    do {
      // The page learns the new height of the buttons a frame later.
      await WidgetsBinding.instance.endOfFrame;
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted || isOver()) return;
    } while (_isMovedByFinger);
    if (!isSilent && !_isAtStart) return;
    // The list builds only what is near the screen: the card may be far above it, or below a title
    // in very large text.
    while (_aboveText.currentContext == null) {
      await _scrollTo(
        _bodies.first.currentContext != null
            ? 0
            : position.pixels + position.viewportDimension,
      );
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted || isOver() || _isMovedByFinger) return;
    }
    final box = _aboveText.currentContext!.findRenderObject()! as RenderBox;
    final bottom =
        box.localToGlobal(box.size.bottomLeft(Offset.zero)).dy - Space.s12;
    final top = bottom - _placed!.height;
    final screen = MediaQuery.paddingOf(_aboveText.currentContext!);
    if (top >= screen.top &&
        bottom <= MediaQuery.sizeOf(context).height - screen.bottom) {
      return;
    }
    await _scrollTo(position.pixels + top - screen.top - Space.s8);
  }

  /// To be called when something above the text gets higher by [growth], before the layout. The
  /// text stays where it is on the screen, also under a finger.
  void _keepText(double growth) {
    final text = _bodies.first.currentContext?.findRenderObject() as RenderBox?;
    // What is not built is not counted in the scroll offset, a text below the screen cannot jump.
    if (growth == 0 ||
        text == null ||
        _aboveText.currentContext == null ||
        text.localToGlobal(Offset.zero).dy >= _footerTop) {
      return;
    }
    _restartWayToLine();
    final position = PrimaryScrollController.of(context).position;
    position.correctBy(max(growth, -position.pixels));
  }

  Future<void> _openWords(_Place place, List<Item> items) async {
    if (_open case final open?) {
      if (_isSame(place, open.place.value)) return _say(open);
      // Otherwise the new word interrupts the last one itself, and a text goes on waiting for it.
      if (MediaQuery.accessibleNavigationOf(context)) {
        final isPreparing = _isPreparing;
        AppScope.of(context).speech.stop();
        if (isPreparing) unawaited(_readSaved());
      }
      setState(() => open.place.value = place);
      unawaited(_say(open));
      return _showAbovePanel(open);
    }
    final open = (key: GlobalKey(), place: ValueNotifier(place));
    setState(() {
      _open = open;
      _heard = chosenAi(AppScope.of(context).store);
    });
    final isPreparing = _isPreparing;
    final placed = _placed;
    ModalRoute<void>? panel;
    final closed = showAppSheet<void>(
      context,
      title: items[place.found.words.first].term,
      under: GestureDetector(
        excludeFromSemantics: true,
        onTap: _closePanel,
        child: Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: _touchPage,
        ),
      ),
      builder: (context) {
        panel = ModalRoute.of(context);
        final words = ListenableBuilder(
          key: open.key,
          // Another word may stop the text while the panel is open.
          listenable: Listenable.merge([open.place, _stopped]),
          builder: (_, _) {
            final place = open.place.value;
            // With the key a new word does not get the waiting or the failure of the last one.
            return _WordPanel(
              key: ValueKey((place.part, place.found.spot)),
              [for (final i in place.found.words) items[i]],
              sayKey: place.say,
              tappedIn: (lessonId: widget.lessonId, words: place.words),
              onQuestion: _askAboutBatches,
              onContinue: _stopped.value != null && _isReadable
                  ? () => _continue(panel)
                  : null,
            );
          },
        );
        return AppScope.of(context).reduceMotion
            ? words
            : AnimatedSize(
                duration: Motion.scroll,
                curve: Curves.easeOutCubic,
                alignment: Alignment.topCenter,
                child: words,
              );
      },
    );
    // The observer has just stopped the voice, but words may be looked up while it is prepared.
    if (isPreparing) unawaited(_readSaved());
    unawaited(_say(open));
    unawaited(_showAbovePanel(open));
    await closed;
    if (!mounted) return;
    setState(() => _open = null);
    unawaited(_rereadAfter(panel, placed));
    _leadSoon();
    // The page stands still under the voice, see _lead.
    if (_sounding != null || _isContinuing) return;
    final rest = _canContinue ? _lineButtonRoom : 0.0;
    if (_room <= rest) return;
    final position = PrimaryScrollController.of(context).position;
    await _scrollTo(
      min(position.pixels, position.maxScrollExtent - (_room - rest)),
    );
    // The next panel may be open already.
    if (mounted && _open == null && _sounding == null && !_isContinuing) {
      setState(() => _room = rest);
    }
  }

  /// The word of the panel sounds as after a tap on its button, once the button is there.
  Future<void> _say(_OpenPanel open) async {
    // A screen reader is reading the panel.
    if (MediaQuery.accessibleNavigationOf(context)) return;
    final place = open.place.value;
    await WidgetsBinding.instance.endOfFrame;
    // The button of a closed panel is still there while the panel leaves.
    if (!mounted || _open != open || open.place.value != place) return;
    await place.say.currentState?.tap();
  }

  /// Over the panel of a word.
  Future<bool?> _askAboutBatches() {
    final isPreparing = _isPreparing;
    final answer = askAboutBatches(context);
    // The same as when a panel opens, see [_openWords].
    if (isPreparing) unawaited(_readSaved());
    return answer;
  }

  /// See [_isRereading]. The card was [placed] when the [panel] opened.
  Future<void> _rereadAfter(
    ModalRoute<void>? panel,
    _PlacedCard? placed,
  ) async {
    await panel?.completed;
    if (!mounted || placed == _placed) return;
    setState(() => _isRereading = true);
    await WidgetsBinding.instance.endOfFrame;
    if (mounted) setState(() => _isRereading = false);
  }

  bool _isSame(_Place a, _Place? b) =>
      a.part == b?.part && a.found.spot == b?.found.spot;

  /// A tap above the panel that has not chosen a word. If it has stopped the text, that is all.
  void _closePanel() {
    if (_open == null || _metMotion) return;
    Navigator.of(context, rootNavigator: true).maybePop();
  }

  /// Passes a touch above the panel on to the text, which scrolls and finds the word by itself.
  /// The buttons of the page get nothing.
  void _touchPage(PointerDownEvent event) {
    final scrollable = Scrollable.of(_listContext);
    final list = scrollable.context.findRenderObject();
    final page = context.findRenderObject()! as RenderBox;
    List<HitTestEntry> hits([double dy = 0]) {
      final result = BoxHitTestResult();
      result.addWithPaintTransform(
        transform: page.getTransformTo(null),
        position: event.position.translate(0, dy),
        hitTest: (result, position) => page.hitTest(result, position: position),
      );
      final path = result.path.toList();
      return path.any((hit) => hit.target == list) ? path : [];
    }

    void touch(Iterable<HitTestEntry> hits) {
      for (final hit in hits) {
        // Like GestureBinding: every target gets the touch in its own coordinates.
        final original = event.original ?? event;
        hit.target.handleEvent(
          (original as PointerDownEvent).transformed(hit.transform),
          hit,
        );
      }
    }

    _metMotion = scrollable.position.isScrollingNotifier.value;
    final path = hits();
    touch(path);
    if (path.isEmpty || path.any((hit) => hit.target is TextSpan)) return;
    // The space between two lines belongs to no word. Fonts leave no more than this on each side.
    final style = _isDialogue ? AppText.reply : AppText.reading;
    final reach =
        MediaQuery.textScalerOf(context).scale(style.fontSize!) *
        (style.height! - 1) /
        2;
    // While the text moves, its words cannot be hit. This touch has just stopped it.
    for (final dy in [if (_metMotion) 0.0, -reach, reach]) {
      final words = hits(dy).where(
        (hit) => switch (hit.target) {
          TextSpan(:final recognizer) => recognizer != null,
          _ => false,
        },
      );
      if (words.isNotEmpty) return touch(words);
    }
  }

  /// Makes room to scroll the whole text above the panel, and moves the text if the panel hides
  /// the end of the chosen place.
  Future<void> _showAbovePanel(_OpenPanel open) async {
    final place = open.place.value;
    bool isCurrent() => _open == open && open.place.value == place;
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted || !isCurrent()) return;
    // The final height, even if the panel is still growing.
    final height = open.key.currentContext?.size?.height;
    if (height == null) return;
    final footerTop = _footerTop;
    final screen = MediaQuery.sizeOf(context).height;
    // Never less than before: the text would jump.
    final room = max(_room, height - (screen - footerTop));
    if (room > _room) {
      setState(() => _room = room);
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted || !isCurrent()) return;
    }
    // A low panel leaves a part of the bottom buttons above it.
    final top = min(screen - height, footerTop);
    final bottom = _bodies[place.part].currentState!.bottomOf(place.found);
    if (bottom <= top) return;
    final position = PrimaryScrollController.of(context).position;
    await _scrollTo(position.pixels + bottom - (top - Space.s12));
  }

  /// Returns false if the text could not be saved and the user went on reading.
  Future<bool> _save() async {
    final store = AppScope.of(context).store;
    // Saved already after a second tap in a row.
    while (!_isSeriesSaved && _texts.first.id == null) {
      final bool isFull;
      try {
        if (_isSeries) {
          store.addSeries(widget.lessonId, _texts);
          _isSeriesSaved = true;
        } else {
          final id = store.addText(widget.lessonId, _text);
          setState(() => _texts[0] = _text.withId(id));
          _keepText(-(_hints.currentContext?.size?.height ?? 0));
        }
        return true;
      } on Exception catch (error, stack) {
        isFull = isDiskFullFor('a text of the AI', error, stack);
      }
      final again = await _askToRetry(isFull: isFull);
      if (!again || !mounted) return false;
    }
    return true;
  }

  Future<void> _saveSeries() async {
    if (_isSeriesSaved || !await _save() || !mounted) return;
    Navigator.pop(context);
  }

  Future<bool> _askToRetry({required bool isFull}) async {
    final l10n = AppLocalizations.of(context);
    final again = await showAppAlert<bool>(
      context,
      title: isFull ? l10n.noSpace : l10n.textNotSaved,
      text: isFull
          ? '${l10n.noSpaceText} ${l10n.textStaysHere}'
          : l10n.textStaysHere,
      buttons: (context) => [
        AppButton(
          l10n.tryAgain,
          work: true,
          onTap: () => Navigator.pop(context, true),
        ),
        AppButton(
          l10n.keepReading,
          kind: AppButtonKind.quiet,
          onTap: () => Navigator.pop(context),
        ),
      ],
    );
    return again ?? false;
  }

  Future<void> _leave() async {
    final l10n = AppLocalizations.of(context);
    final save = await askToSave(
      context,
      title: _isSeries ? l10n.saveSeriesQuestion : l10n.saveTextQuestion,
      text: _isSeries ? l10n.saveSeriesText(_texts.length) : l10n.saveTextText,
      canSave: true,
      stay: l10n.keepReading,
    );
    // Meanwhile the text could be saved and closed, or the question asked again.
    if (save == null || !mounted || !ModalRoute.of(context)!.isCurrent) return;
    if (save && !await _save() || !mounted) return;
    Navigator.pop(context);
  }

  Future<void> _delete() async {
    final store = AppScope.of(context).store;
    final part = _text.part;
    final hasOthers = part != null && _partsOf(part, store).length > 1;
    if (_isPreparing) {
      // The question ends the waiting anyway, but the page must not change under it.
      _stop();
      while (mounted && (_card != null || _placed != null)) {
        await WidgetsBinding.instance.endOfFrame;
      }
      // The buttons go down in the next frame, and the page learns their new height a frame later.
      await WidgetsBinding.instance.endOfFrame;
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
    }
    if (!await confirmDeleteText(context, _text, hasOthers: hasOthers) ||
        !mounted) {
      return;
    }
    if (trySave(context, () => store.deleteText(_text.id!))) {
      Navigator.pop(context);
    }
  }

  /// In place of this part: "back" leads to the lesson from any of them.
  void _openPart(LessonText part) => Navigator.pushReplacement(
    context,
    AppPageRoute<void>(
      builder: (_) => LessonTextScreen(widget.lessonId, [part]),
    ),
  );

  void _rewrite() => Navigator.push(
    context,
    AppPageRoute<void>(
      builder: (_) => SendWordsScreen(
        widget.lessonId,
        _texts.first.length,
        kind: _texts.first.kind,
        parts: widget.askedParts,
        isRewrite: true,
      ),
    ),
  );

  /// Which voice reads texts may change behind this screen.
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: AppScope.of(context).speech,
    builder: (_, _) => _page(),
  );

  Widget _page() {
    final l10n = AppLocalizations.of(context);
    final AppScopeData(:store, :languages, :speech) = AppScope.of(context);
    final hasCloudVoice = speech.hasCloudVoice ?? false;
    final learning = languages[store.learningLanguage!];
    final items = store.items(widget.lessonId);
    final isSaved = _texts.first.id != null;
    final part = _texts.first.part;
    // Deleted parts are skipped.
    final next = part == null
        ? null
        : _partsOf(
            part,
            store,
          ).where((text) => text.part!.number > part.number).firstOrNull;
    final terms = [for (final item in items) item.term];
    final open = _open?.place.value;
    final places = [
      for (final text in _texts) findWords(text.body, terms, names: text.names),
    ];
    final canContinue = _canContinue, isLineAbove = _isLineAbove;
    final hasLineButton = _open == null && (canContinue || isLineAbove != null);
    // On the way out it looks as before.
    if (hasLineButton) _isContinueLast = canContinue;
    final isPlaced = _stopped.value != null;
    final line = _line;
    final card = _card, placed = _placed;
    if (card != null || placed != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _placeCard());
    }
    final title = _isSeries ? l10n.seriesTitle(_texts.length) : _text.name;
    final translate = _isTranslated ? l10n.hideTranslation : l10n.translation;
    final last = isSaved ? l10n.delete : l10n.rewrite;
    final buttons = ButtonPair(
      labels: [translate, last],
      canStack: true,
      children: [
        AppButton(
          translate,
          // The longer label may put the buttons one under the other.
          key: _translateButton,
          kind: AppButtonKind.secondary,
          work: true,
          onTap: _isSeries || _isDialogue
              ? _toggleTranslations
              : _toggleTranslation,
        ),
        AppButton(
          last,
          kind: isSaved ? AppButtonKind.danger : AppButtonKind.secondary,
          work: true,
          onTap: isSaved ? _delete : () => AppScope.ifInApp(context, _rewrite),
        ),
      ],
    );
    return NotificationListener<Notification>(
      onNotification: _onScroll,
      child: Listener(
        onPointerDown: _onFinger,
        onPointerUp: _onFinger,
        onPointerCancel: _onFinger,
        child: ExcludeSemantics(
          excluding: _isRereading,
          child: PopScope(
            canPop: isSaved,
            onPopInvokedWithResult: (didPop, _) {
              if (!didPop) _leave();
            },
            child: AppPage(
              over: (
                isShown: hasLineButton,
                button: _isContinueLast
                    ? LineButton.play(key: _lineButton, onTap: _continue)
                    : LineButton(
                        key: _lineButton,
                        isUp: isLineAbove ?? _wasLineAbove,
                        onTap: _goBackToLine,
                      ),
              ),
              title: title,
              heading: _isSeries
                  ? DisplayTextScale(child: Text(title, style: AppText.title))
                  : LanguageText(title, learning, style: AppText.wordL),
              work: true,
              leading: NavButton.back(l10n.texts),
              trailing: switch (_voice) {
                _Voice.reading => NavButton(
                  l10n.stopReading,
                  key: _voiceButton,
                  onTap: _stop,
                ),
                _Voice.waiting => NavButton.icon(
                  key: _voiceButton,
                  'say',
                  l10n.preparingRecording,
                  isWaiting: true,
                  onTap: _read,
                ),
                _ when _isReadable => NavButton.icon(
                  key: _voiceButton,
                  'say',
                  isPlaced ? l10n.readFromStart : l10n.readText,
                  text: isPlaced ? l10n.fromStart : null,
                  onTap: _read,
                ),
                _ => null,
              },
              footer: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ExcludeFocus(
                    child: Offstage(
                      child: card == null
                          ? null
                          : _cardView(card, key: _measured),
                    ),
                  ),
                  if (placed != null && !placed.isUnderTitle)
                    Padding(
                      padding: const EdgeInsets.only(bottom: Space.s12),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: Radii.blobbyCard,
                          boxShadow: [AppTheme.of(context).shadow],
                        ),
                        child: _cardView(placed.card),
                      ),
                    ),
                  Column(
                    key: _buttons,
                    spacing: Space.s12,
                    children: [
                      if (!isSaved)
                        _isSeries
                            ? AppButton(
                                l10n.saveSeries,
                                work: true,
                                onTap: _saveSeries,
                              )
                            : AppButton(
                                l10n.saveToLesson,
                                work: true,
                                onTap: _save,
                              ),
                      buttons,
                    ],
                  ),
                ],
              ),
              children: [
                Text(
                  [
                    if (part != null)
                      l10n.kindPart(
                        kindName(l10n, _texts.first.kind),
                        part.number,
                        part.count,
                      ),
                    l10n.wordsUsed(
                      _isSeries ? usedWords(places) : _text.used,
                      _texts.first.total,
                    ),
                  ].join('\n'),
                  style: AppText.sub.copyWith(color: AppTheme.of(context).ink2),
                ),
                // Always there: the text after it keeps its place in the list.
                Column(
                  key: _aboveText,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (!isSaved)
                      Column(
                        key: _hints,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (widget.author case final author?)
                            // See the card of the next part.
                            IgnorePointer(
                              ignoring: _open != null,
                              child: ModelHint.draft(author, heard: _heard),
                            ),
                          if (hasCloudVoice && speech.readsTexts == true)
                            // Read in its place, after the hint above.
                            Semantics(
                              container: true,
                              child: _SaveHint(
                                _isSeries
                                    ? l10n.saveSeriesForGoogle
                                    : l10n.saveForGoogle,
                              ),
                            ),
                        ],
                      ),
                    const SizedBox(height: Space.s16),
                    if (placed != null && placed.isUnderTitle)
                      Padding(
                        padding: const EdgeInsets.only(bottom: Space.s12),
                        // See the card of the next part.
                        child: IgnorePointer(
                          ignoring: _open != null,
                          child: _cardView(placed.card),
                        ),
                      ),
                  ],
                ),
                // One child of the list: the end of a long text is laid out together with its start.
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final (i, text) in _texts.indexed) ...[
                      if (_isSeries)
                        _PartTitle(
                          text.name,
                          learning,
                          key: _titles[i],
                          part: i,
                          parts: _texts.length,
                        ),
                      _Body(
                        key: _bodies[i],
                        text,
                        learning,
                        isTranslated: _isTranslated,
                        current: line?.part == i ? line!.line : null,
                        isSounding: _sounding != null,
                        places: places[i],
                        open: open?.part == i ? open!.found : null,
                        onTap: (found) => _openWords((
                          part: i,
                          found: found,
                          words: [
                            for (final place in places[i])
                              for (final word in place.words) items[word].id,
                          ],
                          say: GlobalKey(),
                        ), items),
                      ),
                      // Laid out while it is hidden too, see _toggleTranslations.
                      if (text.dialogue == null)
                        Offstage(
                          offstage: !_isTranslated,
                          child: Padding(
                            padding: EdgeInsets.only(
                              top: _isSeries ? Space.s8 : Space.s24,
                            ),
                            // See _BodyState._paragraph.
                            child: Semantics(
                              container: true,
                              child: LanguageText(
                                key: _translations[i],
                                text.translation,
                                languages[text.translationLanguage],
                                style: _isSeries
                                    ? AppText.body.copyWith(
                                        color: AppTheme.of(context).ink2,
                                      )
                                    : AppText.body,
                              ),
                            ),
                          ),
                        ),
                    ],
                    if (next != null)
                      Padding(
                        padding: const EdgeInsets.only(top: Space.s24),
                        // While a panel is open, a tap here only closes it, see _touchPage.
                        child: IgnorePointer(
                          ignoring: _open != null,
                          child: AppCard(
                            onTap: () => _openPart(next),
                            child: PartSummary(next, isNext: true),
                          ),
                        ),
                      ),
                    SizedBox(height: _room),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// How to have the text read by the cloud voice.
class _SaveHint extends StatelessWidget {
  const _SaveHint(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final c = AppTheme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: Space.s8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: Space.s8,
        children: [
          AppIcon('say', color: c.link),
          Expanded(
            child: Text(text, style: AppText.sub.copyWith(color: c.ink2)),
          ),
        ],
      ),
    );
  }
}

/// The number and the title of a part of a series.
class _PartTitle extends StatelessWidget {
  const _PartTitle(
    this.title,
    this.language, {
    super.key,
    required this.part,
    required this.parts,
  });

  final String title;
  final Language language;

  /// From 0.
  final int part;
  final int parts;

  @override
  Widget build(BuildContext context) {
    final number = AppLocalizations.of(context).partOf(part + 1, parts);
    final name = LanguageText(title, language, style: AppText.answer);
    // In very large text the title needs the whole width.
    final isLarge = MediaQuery.textScalerOf(context).scale(1) > 1.6;
    return Padding(
      padding: EdgeInsets.only(
        top: part == 0 ? Space.s8 : Space.s24,
        bottom: Space.s8,
      ),
      child: MergeSemantics(
        child: Semantics(
          header: true,
          child: isLarge
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  textDirection: language.direction,
                  children: [
                    Text(
                      number,
                      style: AppText.sub.copyWith(
                        color: AppTheme.of(context).ink2,
                      ),
                    ),
                    name,
                  ],
                )
              : Row(
                  textDirection: language.direction,
                  spacing: Space.s8,
                  children: [
                    Semantics(label: number, child: NumberDrop(part + 1)),
                    Expanded(child: name),
                  ],
                ),
        ),
      ),
    );
  }
}

/// The text with a colored mark under every word of the lesson. In a dialogue every line is a bubble
/// with the name over it and the translation under it.
class _Body extends StatefulWidget {
  const _Body(
    this.text,
    this.language, {
    super.key,
    required this.isTranslated,
    required this.current,
    required this.isSounding,
    required this.places,
    required this.open,
    required this.onTap,
  });

  final LessonText text;
  final Language language;

  /// Only for a dialogue.
  final bool isTranslated;

  /// The line of a dialogue that sounds, or was stopped if not [isSounding].
  final int? current;
  final bool isSounding;
  final List<FoundWords> places;
  final FoundWords? open;
  final ValueChanged<FoundWords> onTap;

  @override
  State<_Body> createState() => _BodyState();
}

class _BodyState extends State<_Body> {
  /// One for each line of a dialogue, only the first one for a story.
  late final _paragraphs = [
    for (final _ in widget.text.dialogue?.speakers ?? const [null]) GlobalKey(),
  ];
  late final _translations = [for (final _ in _paragraphs) GlobalKey()];
  late final _bubbles = [for (final _ in _paragraphs) GlobalKey()];

  /// Who says each line of a dialogue.
  late final names = [for (final _ in _paragraphs) GlobalKey()];

  /// One for each place, by its number.
  final _taps = <TapGestureRecognizer>[];

  /// Where each place is: the number of its paragraph and the range there.
  final _ranges = <(int, TextRange)>[];

  @override
  void dispose() {
    for (final tap in _taps) {
      tap.dispose();
    }
    super.dispose();
  }

  /// Where the mark of [place] ends on the screen.
  double bottomOf(FoundWords place) {
    final (line, range) =
        _ranges[widget.places.indexWhere((other) => other.spot == place.spot)];
    final text =
        _paragraphs[line].currentContext!.findRenderObject()!
            as RenderParagraph;
    return text.localToGlobal(textLines(text, range).last.bottomLeft).dy +
        MarkPainter.edge;
  }

  /// The lines of a dialogue with everything in them.
  Iterable<RenderBox> get bubbles => _bubbles.map(_boxOf);

  /// The lines of a dialogue.
  List<_Translated> get replies => [
    for (final (i, translation) in _translations.indexed)
      (
        text: _boxOf(_paragraphs[i]),
        translation: Space.s4 + _boxOf(translation).size.height,
      ),
  ];

  TapGestureRecognizer _tap(int index) {
    while (_taps.length <= index) {
      final i = _taps.length;
      _taps.add(
        TapGestureRecognizer()..onTap = () => widget.onTap(widget.places[i]),
      );
    }
    return _taps[index];
  }

  /// The [line] of the text, which has the characters [chars] and starts at [start] in the text.
  Widget _paragraph(
    int line,
    List<String> chars, {
    required int start,
    required Color mark,
    required TextStyle style,
  }) {
    final c = AppTheme.of(context);
    final spans = <TextSpan>[];
    final marks = <TextMark>[];
    var next = 0, offset = 0;
    void add(int end, {Color? color, Color? mark, TapGestureRecognizer? tap}) {
      final text = chars.sublist(next, end).join();
      spans.add(
        TextSpan(
          text: text,
          style: color == null ? null : TextStyle(color: color),
          recognizer: tap,
        ),
      );
      if (mark != null) {
        final range = TextRange(start: offset, end: offset + text.length);
        marks.add((range: range, color: mark));
        _ranges.add((line, range));
      }
      next = end;
      offset += text.length;
    }

    // No place goes on in the next line of a dialogue, see `findWords`.
    for (final (i, place) in widget.places.indexed) {
      final from = place.spot.start - start;
      if (from < 0 || from >= chars.length) continue;
      final isOpen = place.spot == widget.open?.spot;
      add(from);
      add(
        from + place.spot.length,
        color: isOpen ? c.onLink : c.onMark,
        mark: isOpen ? c.link : mark,
        tap: _tap(i),
      );
    }
    add(chars.length);
    // Without a node of its own a screen reader joins the plain texts of all parts and reads them
    // first. Text with words has nodes already, and one more breaks Flutter when a word is chosen.
    return Semantics(
      container: marks.isEmpty,
      child: CustomPaint(
        painter: MarkPainter(_paragraphs[line], marks),
        child: Text.rich(
          key: _paragraphs[line],
          TextSpan(locale: widget.language.locale, children: spans),
          locale: widget.language.locale,
          textDirection: widget.language.direction,
          style: style,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = AppTheme.of(context);
    final text = widget.text;
    final chars = text.body.characters.toList();
    _ranges.clear();
    final dialogue = text.dialogue;
    if (dialogue == null) {
      return _paragraph(
        0,
        chars,
        start: 0,
        mark: c.mark,
        style: AppText.reading,
      );
    }
    final translations = text.translation.split('\n');
    final language = AppScope.of(context).languages[text.translationLanguage];
    final replies = <_Reply>[];
    var start = 0;
    for (final (i, speaker) in dialogue.speakers.indexed) {
      final end = chars.indexOf('\n', start);
      final line = chars.sublist(start, end < 0 ? null : end);
      replies.add(
        _Reply(
          key: _bubbles[i],
          speaker: speaker == dialogue.speakers.first ? 0 : 1,
          name: Semantics(
            key: names[i],
            container: true,
            child: LanguageText(
              text.speakerOf(i)!,
              widget.language,
              style: AppText.speaker,
            ),
          ),
          text: _paragraph(
            i,
            line,
            start: start,
            mark: c.talkMark,
            style: AppText.reply,
          ),
          translation: LanguageText(
            key: _translations[i],
            translations[i],
            language,
            style: AppText.replyTranslation.copyWith(color: c.ink2),
          ),
          isTranslated: widget.isTranslated,
          isCurrent: i == widget.current,
          isSounding: i == widget.current && widget.isSounding,
        ),
      );
      start += line.length + 1;
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Space.s12,
      children: replies,
    );
  }
}

/// A line of a dialogue. Who talks first is at the start of the line in the language of the
/// interface, the other one is at its end.
class _Reply extends StatelessWidget {
  const _Reply({
    super.key,
    required this.speaker,
    required this.name,
    required this.text,
    required this.translation,
    required this.isTranslated,
    required this.isCurrent,
    required this.isSounding,
  });

  /// 0 or 1.
  final int speaker;
  final Widget name, text, translation;
  final bool isTranslated;

  /// Has an outline. The drop talks only while the line [isSounding].
  final bool isCurrent, isSounding;

  @override
  Widget build(BuildContext context) {
    final c = AppTheme.of(context);
    final scaler = MediaQuery.textScalerOf(context);
    final isNarrow =
        MediaQuery.widthOf(context) <=
        Sizes.talkNarrow * scaler.scale(AppText.body.fontSize!);
    final side = isNarrow ? Space.s12 : Space.s16;
    final radius = speaker == 0 ? Radii.talk1 : Radii.talk2;
    return LayoutBuilder(
      builder: (context, page) {
        final width = page.maxWidth;
        final most = isNarrow ? width : width - Space.s24;
        return Align(
          alignment: speaker == 0
              ? AlignmentDirectional.centerStart
              : AlignmentDirectional.centerEnd,
          heightFactor: 1,
          child: Container(
            constraints: BoxConstraints(
              minWidth: isNarrow ? width : width * Sizes.talkShare,
              maxWidth: most,
            ),
            decoration: BoxDecoration(
              color: speaker == 0 ? c.talk1 : c.talk2,
              borderRadius: radius,
            ),
            // The outline is under the drop, which grows over it, and takes no room.
            child: TweenAnimationBuilder(
              tween: Tween(end: isCurrent ? 1.0 : 0.0),
              duration: AppScope.of(context).reduceMotion
                  ? Duration.zero
                  : Motion.talkEdge,
              builder: (_, now, child) => DecoratedBox(
                decoration: BoxDecoration(
                  border: Border.all(
                    color: Color.lerp(c.edge, c.talkNow, now)!,
                    width: lerpDouble(Sizes.talkEdge, Sizes.talkNowEdge, now)!,
                  ),
                  borderRadius: radius,
                ),
                child: child,
              ),
              child: Padding(
                padding: EdgeInsets.fromLTRB(side, Space.s8, side, Space.s12),
                // As wide as its longest line, and each text starts at its own side.
                child: IntrinsicWidth(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: Space.s8,
                        children: [
                          Padding(
                            padding: EdgeInsets.only(
                              top:
                                  scaler.scale(AppText.speaker.fontSize!) *
                                  Sizes.talkDropTop,
                            ),
                            child: TalkDrop(speaker, isSounding: isSounding),
                          ),
                          Flexible(child: name),
                        ],
                      ),
                      text,
                      if (isTranslated)
                        Padding(
                          padding: const EdgeInsets.only(top: Space.s4),
                          child: Semantics(container: true, child: translation),
                        )
                      else
                        // Laid out as if it were shown, see _toggleTranslations: the bubble may be
                        // too narrow for it now.
                        Offstage(
                          child: OverflowBox(
                            minWidth: 0,
                            maxWidth: most - 2 * side,
                            fit: OverflowBoxFit.deferToChild,
                            child: translation,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// The words behind one mark: usually one, more if they are spelled the same.
class _WordPanel extends StatelessWidget {
  const _WordPanel(
    this.items, {
    super.key,
    required this.sayKey,
    required this.tappedIn,
    required this.onQuestion,
    required this.onContinue,
  });

  final List<Item> items;

  /// Of the button of the first word.
  final GlobalKey<SpeakButtonState> sayKey;
  final TappedIn tappedIn;
  final Future<bool?> Function() onQuestion;

  /// Reads the text on. Null if there is nothing to continue.
  final VoidCallback? onContinue;

  @override
  Widget build(BuildContext context) {
    final AppScopeData(:store, :languages, :hasVoice) = AppScope.of(context);
    final l10n = AppLocalizations.of(context);
    return AppSheet(
      children: [
        for (final (i, item) in items.indexed) ...[
          Row(
            children: [
              Expanded(
                child: LanguageText(
                  item.term,
                  languages[store.learningLanguage!],
                  style: AppText.wordL,
                ),
              ),
              if (hasVoice ?? false)
                SpeakButton(
                  key: i == 0 ? sayKey : null,
                  item.term,
                  itemId: item.id,
                  tappedIn: tappedIn,
                  onQuestion: onQuestion,
                ),
              if (i == 0)
                NavButton.icon(
                  'close',
                  l10n.close,
                  onTap: () => Navigator.maybePop(context),
                ),
            ],
          ),
          Translations(item, color: AppTheme.of(context).ink),
        ],
        if (onContinue != null)
          Padding(
            padding: const EdgeInsets.only(top: Space.s8),
            child: AppButton(
              l10n.continueReading,
              semanticsLabel: l10n.continueReadingLabel,
              icon: 'play',
              work: true,
              onTap: onContinue,
            ),
          ),
      ],
    );
  }
}
