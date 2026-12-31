import 'dart:async';
import 'dart:math';

import 'package:flutter/widgets.dart';
import 'package:flutter/rendering.dart';

import '../app_scope.dart';
import '../data/languages.dart';
import '../data/models.dart';
import '../ink/ink_body.dart';
import '../ink/ink_flight.dart';
import '../ink/ink_hop.dart';
import '../ink/ink_puddle.dart';
import '../ink/ink_scene.dart';
import '../ink/ink_stage.dart';
import '../l10n/app_localizations.dart';
import '../speech/sounds.dart';
import '../speech/speech.dart';
import '../study/answer_check.dart';
import '../study/exercise.dart';
import '../study/review_queue.dart';
import '../study/sentence_question.dart';
import '../theme/theme.dart';
import '../widgets/app_button.dart';
import '../widgets/app_field.dart';
import '../widgets/app_icon.dart';
import '../widgets/app_page.dart';
import '../widgets/app_page_route.dart';
import '../widgets/drawn_mark.dart';
import '../widgets/ink_bars.dart';
import '../widgets/language_text.dart';
import '../widgets/level_tag.dart';
import '../widgets/measure_text.dart';
import '../widgets/nav_bar.dart';
import '../widgets/pressable.dart';
import '../widgets/note.dart';
import '../widgets/reader_focus.dart';
import '../widgets/sentence_card.dart';
import '../widgets/soft_edge.dart';
import '../widgets/speak_button.dart';
import '../widgets/try_save.dart';
import '../widgets/typed_answer.dart';
import '../widgets/voice_reason.dart';
import '../widgets/wait_ring.dart';
import '../widgets/word_levels.dart';
import 'exercise_result.dart';

/// Reviews the cards of today, all or of one lesson, over the tabs. Ends when the screen has gone
/// from sight.
Future<void> startReview(BuildContext context, {int? lessonId}) {
  final route = AppPageRoute<void>(
    fullscreenDialog: true,
    builder: (_) => ReviewScreen(lessonId: lessonId),
  );
  // Its own future ends when the screen only starts to close.
  unawaited(Navigator.of(context, rootNavigator: true).push(route));
  return route.completed;
}

enum _Result { correct, typo, wrong, unknown, postponed }

/// Where the new level of the word stands: on the lower edge of the card of the question, in the
/// title of the panel, over "Next".
enum _LevelPlace { card, title, footer }

/// One session. An answer is saved as soon as it is given, so closing loses nothing.
///
/// An exercise looks the same, but its answers do not touch the review and it ends with a result.
class ReviewScreen extends StatefulWidget {
  const ReviewScreen({super.key, this.lessonId})
    : exercise = null,
      cards = null,
      isFix = false;

  const ReviewScreen.exercise(
    this.exercise, {
    super.key,
    required int this.lessonId,
    required List<StudyCard> this.cards,
    this.isFix = false,
  });

  /// Null means all lessons.
  final int? lessonId;

  /// Null in a review and for the words to fix: each of those is asked by its own exercise.
  final Exercise? exercise;

  /// The questions of the exercise or about the words to fix. A review finds its own.
  final List<StudyCard>? cards;

  bool get _isReview => cards == null;

  /// Whether [cards] are the mistakes of the round before.
  final bool isFix;

  @override
  State<ReviewScreen> createState() => _ReviewScreenState();
}

class _ReviewScreenState extends State<ReviewScreen>
    with SingleTickerProviderStateMixin {
  final _random = Random();
  final _question = GlobalKey(), _title = GlobalKey(), _panel = GlobalKey();

  /// The options that are marked by an answer: in one column or under a sentence.
  final _right = GlobalKey(), _wrong = GlobalKey();

  /// The word of the question, or its sentence, and the first line under the title of the panel.
  final _word = GlobalKey(), _line = GlobalKey();

  /// What the bar must not cut over a sentence: the button that plays the word, or the label of the
  /// question with the translations if there is no button.
  final _cue = GlobalKey();

  /// Whether the panel under a grid is as low as under a column, to keep the sentence in sight.
  bool _isLow = false;

  /// Whether the panel repeats what has left the screen.
  bool _isFull = false;

  /// Whether the panel has what the question shows at [_cue], because that has left the screen.
  bool _isCueGone = false;

  /// Whether the button of a full panel is at the title, because the line of the word has no room.
  bool _isSayUp = false;

  /// Whether the options leave no room for the blot before the answer.
  bool _isPeekHidden = false;

  /// How high the text fades over the button. Null until it is known where the page will stand.
  double? _fade;

  /// Whether the page has come to the answer, or the user has taken it on the way.
  bool _isStanding = false;

  /// How much more room there is over that panel than it needs.
  double _spare = 0;

  /// The new level of the word. Null when the answer has not changed it, and in an exercise.
  NewLevel? _level;
  bool _isFixed = false;

  /// Null until it is known where the page will stand.
  _LevelPlace? _levelPlace;

  /// The card of the question, the line of the title of the panel, the mark of the first option.
  final _bubble = GlobalKey(),
      _titleLine = GlobalKey(),
      _firstMark = GlobalKey();

  /// The way of the drop to the new level: where it is drawn, the blot, the mark.
  final _air = GlobalKey(), _blot = GlobalKey(), _levelMark = GlobalKey();

  /// The translation under ink, and where its ink flies to the blot after the answer.
  final _translation = GlobalKey(), _inkAir = GlobalKey();
  InkFlight? _flight;

  /// The way of the page to the answer, and how far the panel was when it began.
  ({double from, double to, double start})? _slide;

  /// Reads the word of the answer.
  final _say = GlobalKey<SpeakButtonState>();

  /// Reads the word of this question. Gone together with it.
  late GlobalKey<SpeakButtonState> _ask;
  final _input = FocusNode();
  final _nextFocus = FocusNode();
  final _backdrop = GlobalKey();
  ReviewQueue? _queue;

  /// Moves everything but the blots: the panel, its wave, the card and the options. Every answer
  /// and every new question starts it again. The first question comes together with the screen.
  late final _clock =
      AnimationController(vsync: this, duration: Motion.scene, value: 1)
        ..addListener(_slidePage)
        ..addListener(_drink);
  InkScene? _blueScene, _pinkScene;
  _LeavingPanel? _leaving;

  /// Whether the button at the bottom has just changed, so that a tap was meant for the one before.
  bool _isFooterNew = false;
  Timer? _footerTimer;

  /// Cards of the session without the postponed ones.
  int _total = 0;

  // The card on the screen. It stays while the screen is closing after the last one.
  late StudyCard _card;
  late List<Item> _options;

  /// Of this question: the same card may come again, and its options start anew.
  late Key _asked;

  /// Null for a question without a sentence. An exercise never has one.
  AskedSentence? _sentence;
  late int _number;

  /// How many cards are behind, with the one on the screen when it is answered for good.
  int get _done {
    final isDone =
        _result != null && _result != _Result.postponed && _again == null;
    return _number - (isDone ? 0 : 1);
  }

  _Result? _result;
  Item? _picked;

  /// What the user typed and what is wrong in it.
  String? _typed;
  AnswerWithTypo? _typo;

  /// The last answer that was also right, but not the word asked for.
  String? _another;
  late final _field = LanguageEditingController(
    AppScope.of(context).languages[AppScope.of(context)
        .store
        .learningLanguage!],
  );

  /// What `Store.answer` returned.
  StudyCard? _again;

  /// Cards that go away together with this one because they cannot be played.
  List<StudyCard> _postponed = const [];
  SpeechResult? _postponedBecause;

  /// Whether the cloud voice keeps the user waiting for the word of the question.
  bool _isWaiting = false;

  /// Why the word was not heard this time, at the button that plays it.
  Widget? _reason;

  // The questions of an exercise without a right answer.
  final _mistakes = <StudyCard>[];
  final _skipped = <SkippedCard>[];

  /// The word of a dictation has sounded at least once, so it can be answered.
  bool _isHeard = false;

  bool get _canSpeak => AppScope.of(context).hasVoice ?? false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (AppScope.of(context).reduceMotion) {
      _flight = null;
      _clock.value = 1;
    }
    if (_queue != null) return;
    final cards =
        widget.cards ??
        AppScope.of(context).store
            .today(canSpeak: _canSpeak, lessonId: widget.lessonId)
            .cards;
    _queue = ReviewQueue(cards, _random);
    _total = cards.length;
    _show();
  }

  @override
  void dispose() {
    _footerTimer?.cancel();
    _clock.dispose();
    _field.dispose();
    _input.dispose();
    _nextFocus.dispose();
    super.dispose();
  }

  void _move({InkScene? blue, InkScene? pink, _LeavingPanel? leaving}) {
    _blueScene = blue;
    _pinkScene = pink;
    _leaving = leaving;
    if (AppScope.of(context).reduceMotion) return;
    _clock.value = 0;
    // The first frame is slow: the movement begins when that frame is already on the screen.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !AppScope.of(context).reduceMotion) _clock.forward();
    });
  }

  /// The answer panel where the user sees it now. Null when there is none.
  _LeavingPanel? _panelNow() {
    final panel = _panel.currentContext?.findRenderObject() as RenderBox?;
    final page = _backdrop.currentContext?.findRenderObject() as RenderBox?;
    if (panel == null || page == null) return null;
    final top = page.globalToLocal(panel.localToGlobal(Offset.zero)).dy;
    final (room, waveHeight) = switch (_panel.currentWidget) {
      final _ShortPanel panel => (panel.top, panel.waveHeight),
      _ => (_panelTop, Sizes.wave),
    };
    return (
      top: top + room + _riseOf(_clock).dy,
      height: page.size.height,
      wave: _waveOf(_clock),
      waveHeight: waveHeight,
      color: _colors.face,
    );
  }

  void _renewFooter() {
    _isFooterNew = true;
    _footerTimer?.cancel();
    // Not from now: the first frame is slow, and until then the old button is on the screen.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _footerTimer?.cancel();
      _footerTimer = Timer(Motion.secondTap, () => _isFooterNew = false);
    });
  }

  void _show() {
    _renewFooter();
    _card = _queue!.current!;
    _options = _card.isTyped
        ? const []
        : AppScope.of(context).store.options(_card, _random);
    _sentence = widget._isReview
        ? AppScope.of(context).store.sentenceFor(_card)
        : null;
    _flight = null;
    _asked = UniqueKey();
    _number = _total - _queue!.length + 1;
    _result = null;
    _picked = null;
    _typed = null;
    _typo = null;
    _another = null;
    _field.clear();
    _again = null;
    _postponed = const [];
    _isHeard = false;
    _isWaiting = false;
    _reason = null;
    _isLow = false;
    _isFull = false;
    _isCueGone = false;
    _isSayUp = false;
    _isPeekHidden = false;
    _fade = null;
    _isStanding = false;
    _spare = 0;
    _level = null;
    _isFixed = false;
    _levelPlace = null;
    _slide = null;
    final ask = _ask = GlobalKey();
    if (_card.direction == Direction.listen) _play();
    if (_card.direction == Direction.recognize) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _sayItself(ask));
    }
  }

  Future<void> _play() async {
    if (_isWaiting) return;
    final card = _card;
    final speech = AppScope.of(context).speech;
    final result = await speech.speak(
      card.item.term,
      itemId: card.item.id,
      owner: ModalRoute.of(context),
      onWait: (isWaiting) {
        if (mounted) setState(() => _isWaiting = isWaiting);
      },
    );
    if (!mounted || card != _card) return;
    if (_isWaiting || _reason != null) {
      setState(() {
        _isWaiting = false;
        _reason = null;
      });
    }
    // Also when it is heard after the answer.
    if (result == SpeechResult.spoken &&
        widget._isReview &&
        _postponedBecause == null) {
      speech.postponedBecause = null;
    }
    if (_result != null) return;
    if (result == SpeechResult.spoken) _isHeard = true;
    if (result == SpeechResult.spoken || result == SpeechResult.interrupted) {
      return;
    }
    if (!widget._isReview) {
      // Nothing may replace the screen under an exercise that is closing.
      if (!ModalRoute.of(context)!.isCurrent) return;
      if (_isHeard) {
        return setState(
          () => _reason = VoiceReason(
            result,
            key: UniqueKey(),
            word: card.item.term,
            isBelow: true,
            onDone: () => setState(() => _reason = null),
          ),
        );
      }
      _skipped.add((card: card, reason: result));
      _result = _Result.postponed;
      _postponed = [card];
      return _next();
    }
    // These do not pass by the next card.
    final isForAll = const {
      SpeechResult.noVoice,
      SpeechResult.noNetwork,
      SpeechResult.limit,
      SpeechResult.wrongKey,
      SpeechResult.unfitModel,
    }.contains(result);
    bool canPlay(Item item) =>
        result != SpeechResult.noVoice &&
        speech.hasRecording(item.id, item.term);
    speech.postponedBecause = result;
    setState(() {
      _result = _Result.postponed;
      _postponedBecause = result;
      _postponed = [
        for (final other in _queue!.cards)
          if (other == card ||
              isForAll &&
                  other.direction == Direction.listen &&
                  !canPlay(other.item))
            other,
      ];
      _move(blue: InkScene.nod());
    });
    _onAnswerShown();
  }

  void _pick(Item option) {
    if (_result != null) return;
    _picked = option;
    _answer(option.id == _card.item.id ? _Result.correct : _Result.wrong);
  }

  void _check() {
    // Checked, shown and saved the same, so that the place of a typo is right everywhere.
    final typed = _field.text.trim();
    if (_result != null || normalizeAnswer(typed).isEmpty) return;
    final check = AppScope.of(context).store.check(_card, typed);
    if (check is AnotherCorrectWord) {
      setState(() => _another = typed);
      _field.clear();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        // The message moves the field, which is the last on the page. With a hint of several lines
        // it may not fit: then its first line stays in sight.
        final line = _input.context!;
        final box = line.findRenderObject()!;
        final top = RenderAbstractViewport.of(box).getOffsetToReveal(box, 0);
        final position = PrimaryScrollController.of(context).position;
        position.jumpTo(
          min(
            position.maxScrollExtent,
            top.offset - MediaQuery.paddingOf(line).top - Space.s20,
          ),
        );
      });
      return;
    }
    _typed = typed;
    if (check is AnswerWithTypo) _typo = check;
    _answer(switch (check) {
      CorrectAnswer() => _Result.correct,
      AnswerWithTypo() => _Result.typo,
      _ => _Result.wrong,
    });
  }

  void _answer(_Result result) {
    if (_result != null) return;
    final isCorrect = result == _Result.correct || result == _Result.typo;
    StudyCard? again;
    NewLevel? level;
    var isFixed = false;
    final store = AppScope.of(context).store;
    final isSaved = trySave(context, () {
      if (!widget._isReview) {
        final exercise = exerciseOf(_card);
        isFixed = store.answerExercise(
          _card.item.id,
          exercise,
          correct: isCorrect,
        );
        return;
      }
      final saved = store.answer(
        _card,
        correct: isCorrect,
        canSpeak: _canSpeak,
        typed: _typed,
      );
      again = saved.again;
      isFixed = saved.isFixed;
      final (again: _, :before, :after, isFixed: _) = saved;
      if (after != before) {
        level = (
          from: before,
          to: after,
          // A mistake in the first answer also starts the word.
          hasGrown: isCorrect && after.index > before.index,
        );
      }
    });
    if (!isSaved) {
      // The same question again, with the typed text in the field.
      setState(() {
        _picked = null;
        _typed = null;
        _typo = null;
      });
      return;
    }
    if (!widget._isReview && !isCorrect) _mistakes.add(_card);
    setState(() {
      // The answer ends the waiting that is seen, but the voice still comes.
      if (_sentence != null) _ask = GlobalKey();
      _again = again;
      _level = level;
      _isFixed = isFixed;
      _result = result;
      final ink = AppScope.of(context).reduceMotion
          ? null
          : _translation.currentContext?.findRenderObject();
      if (ink != null) _flight = InkFlight(ink as RenderParagraph, _blot);
      _move(
        blue: switch (result) {
          _Result.correct => InkScene.good(),
          _Result.typo => InkScene.typo(),
          _Result.wrong => InkScene.bad(),
          _Result.unknown || _Result.postponed => InkScene.nod(),
        },
        pink: result == _Result.correct ? InkScene.goodAsker() : null,
      );
    });
    final AppScopeData(:speech, :sounds, :haptics, :reduceMotion) = AppScope.of(
      context,
    );
    // Otherwise the sound of the answer would give way to it.
    speech.stopUnasked();
    final moment = switch (result) {
      _Result.correct => Moment.correct,
      _Result.typo => Moment.typo,
      _Result.wrong => Moment.mistake,
      _Result.unknown || _Result.postponed => Moment.skip,
    };
    sounds.play(
      moment,
      reduceMotion: reduceMotion,
      then: _card.direction == Direction.recall ? () => _sayItself(_say) : null,
    );
    haptics.play(
      moment,
      reduceMotion: reduceMotion,
      hasGrown: _level?.hasGrown ?? false,
    );
    _onAnswerShown();
  }

  /// The word sounds without a tap on its [button].
  void _sayItself(GlobalKey<SpeakButtonState> button) {
    // A screen reader is reading the question or the answer.
    if (!mounted || MediaQuery.accessibleNavigationOf(context)) return;
    button.currentState?.speak(isAsked: false);
  }

  /// A tap on the word in the sentence is a tap on the button that is seen now: over the sentence
  /// or in the answer panel.
  Future<void> _sayMarked() async {
    final ask = _ask.currentState, inPanel = _say.currentState;
    final isAskGone =
        ask?.context.findAncestorStateOfType<_CueState>()?._isGone ?? true;
    await (isAskGone ? inPanel ?? ask : ask)?.tap();
  }

  void _next() {
    final route = ModalRoute.of(context)!;
    // A second tap while the screen is closing.
    if (!route.isCurrent) return;
    final AppScopeData(:speech, :sounds, :haptics) = AppScope.of(context);
    speech.stop(owner: route);
    sounds.cancel();
    haptics.cancel();
    final queue = _queue!;
    if (_result == _Result.postponed) {
      queue.postpone(_postponed);
    } else {
      queue.next(_again);
    }
    // The bar of the closing screen still divides by the total.
    if (queue.current == null) return _finish();
    _total -= _postponed.length;
    final leaving = _panelNow();
    setState(() {
      _show();
      _move(pink: InkScene.ask(), leaving: leaving);
    });
    PrimaryScrollController.of(context).jumpTo(0);
    moveReaderFocus(_question);
  }

  void _finish() {
    if (widget._isReview) return Navigator.pop(context);
    final AppScopeData(:sounds, :haptics, :reduceMotion) = AppScope.of(context);
    final result = ExerciseResultScreen(
      widget.exercise,
      lessonId: widget.lessonId!,
      cards: widget.cards!,
      wrong: _mistakes,
      skipped: _skipped,
      isFix: widget.isFix,
    );
    final route = AppPageRoute<void>(
      fullscreenDialog: true,
      builder: (_) => result,
    );
    Navigator.pushReplacement<void, void>(context, route);
    result.focusWhenOpen(route);
    // After that: a new screen cancels the sounds and touches of the previous one.
    if (result.moment case final moment?) {
      sounds.play(moment, reduceMotion: reduceMotion);
      haptics.play(moment, reduceMotion: reduceMotion);
    }
  }

  void _onAnswerShown() {
    _renewFooter();
    moveReaderFocus(_title);
    void scroll(Duration _) {
      final panel = _panel.currentContext;
      if (panel == null) return;
      final box = panel.findRenderObject()!;
      final top = RenderAbstractViewport.of(box).getOffsetToReveal(box, 0);
      final position = Scrollable.of(panel).position;
      // The whole panel if it fits, or its beginning together with the blot above it.
      final offset = min(
        position.maxScrollExtent,
        top.offset - MediaQuery.paddingOf(panel).top - Sizes.answerBlot / 2,
      );
      position.jumpTo(max(0, offset));
      if (_placeLevel(position, max(0, offset))) {
        WidgetsBinding.instance
          ..addPostFrameCallback(scroll)
          ..scheduleFrame();
      }
    }

    final binding = WidgetsBinding.instance;
    binding.addPostFrameCallback((time) {
      // What was pressed is not a button any more.
      if (isKeyboardUsed) _nextFocus.requestFocus();
      if (_right.currentContext != null) return _settle();
      if (!_card.isTyped) return scroll(time);
      // The buttons of a typed card have another height, which the page knows one frame later.
      binding
        ..addPostFrameCallback(scroll)
        ..scheduleFrame();
    });
  }

  /// Finds the place of the new level on a page that will stand at [offset]. Whether the page has to
  /// be laid out once more: over "Next" the panel gets a line for it.
  bool _placeLevel(ScrollPosition position, double offset) {
    final level = _level;
    if (level == null || _levelPlace != null) return false;
    RenderBox boxOf(GlobalKey key) =>
        key.currentContext!.findRenderObject()! as RenderBox;
    double topOf(RenderBox box) =>
        RenderAbstractViewport.of(box).getOffsetToReveal(box, 0).offset -
        offset;
    double rightOf(RenderBox box) =>
        box.localToGlobal(box.size.topRight(Offset.zero)).dx;
    final padding = MediaQuery.paddingOf(_bubble.currentContext!);
    final foot = position.viewportDimension - padding.bottom;
    final tag = LevelTag.sizeOf(context, level);

    final card = boxOf(_bubble);
    final edge = topOf(card) + card.size.height;
    final room =
        rightOf(card) -
        Sizes.levelSide -
        (_firstMark.currentContext == null
            ? rightOf(card) - card.size.width
            : rightOf(boxOf(_firstMark)) + Space.s8);
    final isOnCard =
        edge - Sizes.level > padding.top &&
        edge + Sizes.level / 2 < foot &&
        tag.width <= room;

    final title = boxOf(_title);
    final titleTop = topOf(title) - _riseOf(_clock).dy;
    final line = _titleLine.currentContext?.size;
    // What comes after the title may already be under it. The level stands after "Fixed".
    final isOneLine =
        line != null && line.height < title.size.height + Space.s4;
    final taken = isOneLine ? line.width : title.size.width;
    final isInTitle =
        (isOneLine || !_isFixed) &&
        taken + Space.s8 + tag.width + 1 <= title.constraints.maxWidth &&
        tag.height <= title.size.height &&
        titleTop > padding.top &&
        titleTop + title.size.height < foot;

    final place = isOnCard
        ? _LevelPlace.card
        : isInTitle
        ? _LevelPlace.title
        : _LevelPlace.footer;
    setState(() => _levelPlace = place);
    return place == _LevelPlace.footer;
  }

  /// With the options in one column or with a sentence the page moves only as far as the end of the
  /// panel needs, and the word of the question or the sentence stays. If that is not enough, the
  /// panel repeats everything.
  void _settle({bool isLast = false}) {
    final right = _right.currentContext;
    if (right == null) return;
    final position = Scrollable.of(right).position;
    final padding = MediaQuery.paddingOf(right);
    double topOf(BuildContext context) {
      final box = context.findRenderObject()!;
      return RenderAbstractViewport.of(box).getOffsetToReveal(box, 0).offset -
          padding.top;
    }

    /// How far to scroll to see the end of it [gap] above the button.
    double show(BuildContext context, double gap) =>
        topOf(context) +
        context.size!.height +
        gap -
        (position.viewportDimension - padding.vertical);
    final word = topOf(_word.currentContext!);
    // "Fixed" may be under the title.
    final title = (_isFixed ? _titleLine : _title).currentContext!;
    final hasSentence = _sentence != null;
    final isColumn = (_panel.currentWidget! as _ShortPanel).isColumn;
    var offset = position.maxScrollExtent;
    if (offset > word - Space.s12) {
      final wanted = [
        0.0,
        word - Space.s12,
        for (final key in [_right, _wrong])
          if (key.currentContext case final row?) show(row, Space.s8),
        // Without the way that the panel still has to rise.
        (hasSentence && !_isFull
                ? show(
                    title,
                    _levelPlace == _LevelPlace.footer ? Space.s32 : Space.s16,
                  )
                : show(_line.currentContext ?? title, Space.s32)) -
            _riseOf(_clock).dy,
      ].reduce(max);
      // The tag of the right answer stays in sight.
      var limit = topOf(right) + (isColumn ? _Tag.topOf(right) : 0) - Space.s8;
      final hasFooter = _levelPlace == _LevelPlace.footer;
      if (hasFooter || _isFixed) {
        // A little further, if that is enough to keep the title clear of the new level, and "Fixed"
        // clear of the button. If not, at least the title.
        final most = limit + (hasFooter ? Space.s12 : Space.s16);
        for (final end in {title, _title.currentContext!}) {
          final clear =
              show(end, hasFooter ? Sizes.levelLine : 0) - _riseOf(_clock).dy;
          if (clear > most) continue;
          limit = max(limit, clear);
          break;
        }
      }
      offset = [offset, wanted, max(0.0, limit)].reduce(min);
    }
    final panel = _panel.currentContext!.findRenderObject()!;
    // The page aligns the panel to the end of the room under the options.
    final spare = (panel.parentData! as BoxParentData).offset.dy;
    final isCueGone =
        _isCueGone || hasSentence && offset > topOf(_cue.currentContext!);
    // One step at a time: after each the page may stand in another place.
    final isLost = isCueGone == _isCueGone && offset > word;
    final isLow = _isLow || !isColumn && isLost;
    final isFull = _isFull || isLow == _isLow && isLost;
    // The page goes on below, and there the line of the word is under the button or under "More".
    bool isSayLost() {
      final say = _say.currentContext;
      if (say == null || offset >= position.maxScrollExtent - 1) return false;
      final box = say.findRenderObject()! as RenderBox;
      final right = box.localToGlobal(box.size.topRight(Offset.zero)).dx;
      final edge = MediaQuery.widthOf(context) - Space.s16 - _More.room;
      final needed = max(
        show(_line.currentContext!, Space.s32),
        right > edge ? show(say, Sizes.touch) : 0,
      );
      return offset < needed - _riseOf(_clock).dy - .5;
    }

    final isSayUp =
        _isSayUp || _isFull && isCueGone == _isCueGone && isSayLost();
    final isChanged =
        isCueGone != _isCueGone ||
        isLow != _isLow ||
        isFull != _isFull ||
        isSayUp != _isSayUp;
    if (isChanged || spare != _spare) {
      setState(() {
        _isLow = isLow;
        _isFull = isFull;
        _isCueGone = isCueGone;
        _isSayUp = isSayUp;
        _spare = spare;
      });
    }
    if (!isChanged) {
      _slide = (
        from: position.pixels,
        to: offset,
        start: _progress(_clock, Motion.rise),
      );
      _slidePage();
    }
    if (isLast && !isChanged && !_placeLevel(position, offset)) {
      final room = offset - show(title, 0) + _riseOf(_clock).dy;
      // A title that is itself under the button fades with the text: a low fade would cut it.
      _fade = room < 0 ? Sizes.fade : room.clamp(Sizes.fadeLow, Sizes.fade);
      if (_flight case final flight?) {
        final blot = _blot.currentContext!;
        final y = topOf(blot) + blot.size!.height / 2 - offset;
        final text = _translation.currentContext!;
        final canFly =
            _inkTime <= seconds(Motion.drinkWait) &&
            topOf(text) + text.size!.height > offset + Space.s4 &&
            y > 0 &&
            y < position.viewportDimension - padding.vertical;
        canFly ? flight.begin(_inkTime) : setState(() => _flight = null);
      }
      if (_slide == null) setState(() => _isStanding = true);
      return;
    }
    // Once more: "Next" may be lower than "I don't know" in several lines.
    WidgetsBinding.instance
      ..addPostFrameCallback((_) {
        if (mounted) _settle(isLast: true);
      })
      ..scheduleFrame();
  }

  /// Since the answer.
  double get _inkTime => _clock.value * seconds(Motion.scene);

  /// The blot gets the drops of the ink that covered the translation.
  void _drink() {
    final flight = _flight;
    // On another screen the blot is busy.
    if (flight == null || !ModalRoute.of(context)!.isCurrent) return;
    for (final (:angle, :r) in flight.takeLanded(_inkTime)) {
      InkStage.of(context).gulp(Ink.blot, angle, r);
    }
  }

  /// The page goes to the answer together with the rising panel, until the user takes it.
  void _slidePage() {
    final slide = _slide;
    if (slide == null) return;
    final position = PrimaryScrollController.of(context).position;
    final done = _progress(_clock, Motion.rise);
    final isTaken = position.userScrollDirection != ScrollDirection.idle;
    if (isTaken || done == 1) {
      _slide = null;
      if (_fade != null) setState(() => _isStanding = true);
    }
    if (isTaken) return;
    final (:from, :to, :start) = slide;
    final share = start == 1 ? 1 : (done - start) / (1 - start);
    position.jumpTo(from + (to - from) * share);
  }

  void _scrollToEnd() {
    final position = PrimaryScrollController.of(context).position;
    if (AppScope.of(context).reduceMotion) {
      position.jumpTo(position.maxScrollExtent);
    } else {
      position.animateTo(
        position.maxScrollExtent,
        duration: Motion.scroll,
        curve: Curves.easeOutCubic,
      );
    }
  }

  /// The question scrolls with the blot under it: until the next one the blot is behind the button.
  bool _onMetrics(ScrollMetricsNotification notification) {
    if (notification.depth == 0 &&
        _result == null &&
        !_isPeekHidden &&
        notification.metrics.maxScrollExtent > 0) {
      setState(() => _isPeekHidden = true);
    }
    return false;
  }

  ({Color face, Color text}) get _colors {
    final c = AppTheme.of(context);
    return switch (_result) {
      _Result.correct || _Result.typo => (face: c.good, text: c.onGood),
      _Result.wrong => (face: c.bad, text: c.onBad),
      _ => (face: c.surf, text: c.ink),
    };
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    // An exercise skips the word at once. After the last one its closing screen stays as it was.
    final isSkipped = !widget._isReview && _result == _Result.postponed;
    final result = isSkipped ? null : _result;
    final colors = _colors;
    // An answer leaves the question where it is.
    final coming = result == null ? _clock : kAlwaysCompleteAnimation;
    final width = MediaQuery.widthOf(context) - 2 * Space.s16;
    final scale = MediaQuery.textScalerOf(context).scale(1);
    // One option in a row takes the place of two.
    final isNarrow = width < 2 * Sizes.optionWidth * scale + Space.s12;
    final isTyping = _card.isTyped && result == null;
    final isLong =
        !_card.isTyped &&
        _Options.isLongOf(context, _options, _card, isNarrow: isNarrow);
    final isColumn = !_card.isTyped && (isNarrow || isLong);
    final sentence = _sentence;
    final isShort = isColumn || sentence != null && !_card.isTyped;
    final isPeekHidden = isShort && (isNarrow || _isPeekHidden);
    void dontKnow() {
      if (!_isFooterNew) _answer(_Result.unknown);
    }

    final level = _level;
    Widget? levelAt(_LevelPlace place) => level == null || place != _levelPlace
        ? null
        : LevelTag(
            level,
            clock: _clock,
            markKey: _levelMark,
            isInTitle: place == _LevelPlace.title,
          );
    final under = _levelPlace == _LevelPlace.footer ? Sizes.levelLine : 0.0;
    final media = MediaQuery.of(context);
    final page = AppPage(
      bar: _Bar(number: _number, done: _done, total: _total),
      footer: isTyping
          ? TypingButtons(_field, onDontKnow: dontKnow, onCheck: _check)
          : result == null
          ? AppButton(
              l10n.dontKnow,
              kind: AppButtonKind.secondary,
              onTap: dontKnow,
            )
          : Stack(
              clipBehavior: Clip.none,
              fit: StackFit.passthrough,
              children: [
                AppButton(
                  l10n.next,
                  focusNode: _nextFocus,
                  colors: (face: colors.text, text: colors.face),
                  onTap: () {
                    if (!_isFooterNew) _next();
                  },
                ),
                if (levelAt(_LevelPlace.footer) case final tag?)
                  Positioned(
                    left: 0,
                    // The footer has 8 over its button.
                    top:
                        -Space.s8 -
                        Sizes.levelLine -
                        (Sizes.level - Sizes.levelTag) / 2,
                    child: tag,
                  ),
              ],
            ),
      footerColor: result == null ? null : colors.face,
      more: _isStanding
          ? (fade: _fade!, tag: _More(colors: colors, onTap: _scrollToEnd))
          : null,
      backdrop: CustomPaint(
        key: _backdrop,
        painter: _LeavingPainter(_clock, _leaving),
        child: result == null && isPeekHidden ? const _HiddenPeek() : null,
      ),
      bottom: result != null && result != _Result.postponed && isShort
          ? _ShortPanel(
              key: _panel,
              clock: _clock,
              scene: _blueScene,
              blotKey: _blot,
              titleKey: _title,
              titleLineKey: _titleLine,
              isFixed: _isFixed,
              level: level,
              levelTag: levelAt(_LevelPlace.title),
              under: under,
              lineKey: _line,
              sayKey: _say,
              card: _card,
              result: result,
              isComingBack: _again != null,
              isColumn: isColumn,
              isLow: isColumn || _isLow,
              sentence: sentence,
              isCueGone: _isCueGone,
              isFull: _isFull,
              isSayUp: _isSayUp,
              spare: _spare,
              colors: colors,
            )
          : result != null
          ? _AnswerPanel(
              key: _panel,
              clock: _clock,
              scene: _blueScene,
              blotKey: _blot,
              titleKey: _title,
              titleLineKey: _titleLine,
              isFixed: _isFixed,
              level: level,
              levelTag: levelAt(_LevelPlace.title),
              under: under,
              sayKey: _say,
              card: _card,
              result: result,
              postponedCount: _postponed.length,
              again: _again,
              typed: _typed,
              typo: _typo,
              sentence: sentence,
              colors: colors,
              isNarrow: isNarrow,
            )
          : isTyping || isPeekHidden
          ? null
          : const _Peek(),
      children: [
        // One child: the list builds only what is near the screen, and the field has to open the
        // keyboard also from below a long question.
        // The flying ink scrolls with the page, under its bar and over the answer panel. It is always
        // here: the options would lose their state.
        CustomPaint(
          key: _inkAir,
          foregroundPainter: InkFlightPainter(
            _clock,
            _flight,
            _inkAir,
            AppTheme.of(context),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (sentence != null)
                _SentenceQuestion(
                  sentence,
                  textKey: _question,
                  askKey: _ask,
                  sentenceKey: _word,
                  translationKey: _translation,
                  cueKey: _cue,
                  cardKey: _bubble,
                  levelTag: levelAt(_LevelPlace.card),
                  coming: coming,
                  clock: _clock,
                  scene: _pinkScene,
                  card: _card,
                  result: result,
                  isSayInPanel: _isCueGone || _isFull,
                  onSay: _sayMarked,
                )
              else
                _Question(
                  textKey: _question,
                  askKey: _ask,
                  wordKey: _word,
                  cardKey: _bubble,
                  levelTag: levelAt(_LevelPlace.card),
                  coming: coming,
                  scene: _pinkScene,
                  card: _card,
                  result: result,
                  postponedBecause: _postponedBecause,
                  isNarrow: isNarrow,
                  isColumn: isColumn,
                  isWaiting: _isWaiting,
                  reason: _reason,
                  onPlay: _play,
                ),
              SizedBox(
                height: isColumn
                    ? Space.s16
                    : sentence != null
                    ? Space.s20
                    : Space.s24,
              ),
              if (isTyping) ...[
                if (_another case final word?) ...[
                  Note.good(l10n.alsoCorrect(word)),
                  const SizedBox(height: Space.s16),
                ],
                _Coming(
                  coming,
                  from: Motion.optionsFrom,
                  duration: Motion.options,
                  child: AppField(
                    focusNode: _input,
                    label: l10n.yourAnswer,
                    placeholder: l10n.wordOrPhrase,
                    controller: _field,
                    language: _field.language,
                    strong: true,
                    singleLine: true,
                    autocorrect: false,
                    autofocus: true,
                    onSubmit: _check,
                  ),
                ),
              ] else if (!_card.isTyped)
                _Coming(
                  coming,
                  from: Motion.optionsFrom,
                  duration: Motion.options,
                  child: _Options(
                    _options,
                    key: _asked,
                    card: _card,
                    result: result,
                    picked: _picked,
                    isNarrow: isNarrow,
                    isLong: isLong,
                    clock: _clock,
                    rightKey: isShort ? _right : null,
                    wrongKey: isShort ? _wrong : null,
                    firstMarkKey: _firstMark,
                    onTap: _pick,
                  ),
                )
              else if (_typed case final typed?)
                TypedText(typed, _field.language, colors: colors, typo: _typo),
            ],
          ),
        ),
      ],
    );
    return MediaQuery(
      // An answer takes the whole screen at once: the question would jump if the page grew together
      // with the keyboard leaving.
      data: result == null
          ? media
          : media.copyWith(
              viewInsets: media.viewInsets.copyWith(bottom: 0),
              padding: media.padding.copyWith(bottom: media.viewPadding.bottom),
            ),
      child: NotificationListener<ScrollMetricsNotification>(
        onNotification: _onMetrics,
        child: Stack(
          fit: StackFit.expand,
          children: [
            page,
            if (level != null && level.hasGrown)
              IgnorePointer(
                child: CustomPaint(
                  key: _air,
                  painter: HopPainter(
                    _clock,
                    air: _air,
                    from: _blot,
                    to: _levelMark,
                    color: AppTheme.of(context).spark,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// How far a movement of [duration] is when [clock] is running, 0..1.
double _progress(
  Animation<double> clock,
  Duration duration, [
  Curve curve = Motion.ease,
]) => curve.transform(
  min(1, clock.value * Motion.scene.inMicroseconds / duration.inMicroseconds),
);

/// How far the answer panel still is from its place.
Offset _riseOf(Animation<double> clock) =>
    Motion.riseFrom * (1 - _progress(clock, Motion.rise));

/// How far the wave has to roll, in widths of the panel.
double _waveOf(Animation<double> clock) => 1 - _progress(clock, Motion.scene);

/// A part of the question that comes to its place. It can be tapped from the first frame.
class _Coming extends AnimatedWidget {
  const _Coming(
    this.clock, {
    required this.from,
    required this.duration,
    required this.child,
  }) : super(listenable: clock);

  final Animation<double> clock;
  final Offset from;
  final Duration duration;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final done = _progress(clock, duration);
    return Opacity(
      opacity: Motion.comeOpacity + (1 - Motion.comeOpacity) * done,
      child: Transform.translate(offset: from * (1 - done), child: child),
    );
  }
}

/// Closes the session and shows how far it is.
class _Bar extends StatelessWidget {
  const _Bar({required this.number, required this.done, required this.total});

  final int number;

  /// Cards that will not come back in this session.
  final int done;
  final int total;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final c = AppTheme.of(context);
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.5,
      child: SizedBox(
        height: Sizes.navBar,
        child: Padding(
          padding: const EdgeInsetsDirectional.only(
            start: Space.s8,
            end: Space.s16,
          ),
          child: Row(
            spacing: Space.s8,
            children: [
              NavButton.icon(
                'close',
                l10n.endSession,
                onTap: () => Navigator.maybePop(context),
              ),
              Expanded(
                child: FillBar(done: done, of: total, track: c.track),
              ),
              Text(l10n.sessionProgress(number, total), style: AppText.sub),
            ],
          ),
        ),
      ),
    );
  }
}

/// The blue blot looks out from behind the button, under its place in the answer.
class _Peek extends StatelessWidget {
  const _Peek();

  @override
  Widget build(BuildContext context) => Container(
    alignment: Alignment.bottomRight,
    padding: EdgeInsets.only(
      top: Space.s16,
      right: Space.s32,
      bottom: max(0, MediaQuery.paddingOf(context).bottom - Space.s8),
    ),
    // Most of the lower half is behind the button. The part over it gets touches down to its edge.
    child: const SizedBox(
      width: Sizes.answerBlot,
      height: .6 * Sizes.answerBlot + Space.s8,
      child: OverflowBox(
        alignment: Alignment.topCenter,
        maxHeight: Sizes.answerBlot,
        child: Blot(
          Ink.blot,
          pose: InkPose.calm,
          width: Sizes.answerBlot,
          tiltShare: Tilt.ask,
        ),
      ),
    ),
  );
}

/// No room for the blot over the button: it waits behind it, whatever the page is scrolled to.
class _HiddenPeek extends StatelessWidget {
  const _HiddenPeek();

  @override
  Widget build(BuildContext context) => Container(
    alignment: Alignment.bottomRight,
    padding: EdgeInsets.only(
      right: Space.s24,
      bottom:
          MediaQuery.paddingOf(context).bottom +
          Space.s8 +
          (Sizes.button - Sizes.hiddenBlot) / 2,
    ),
    child: const Blot(
      Ink.blot,
      pose: InkPose.calm,
      width: Sizes.hiddenBlot,
      tiltShare: Tilt.ask,
    ),
  );
}

/// All translations that the question about a word shows, the asked one first.
List<({String text, Language language})> _meaningsOf(
  BuildContext context,
  StudyCard card,
) {
  final AppScopeData(:store, :languages) = AppScope.of(context);
  return [
    for (final code in {card.language, ...store.hintLanguages})
      if (card.item.translations[code] case final text?)
        (text: text, language: languages[code]),
  ];
}

/// The pink blot asks.
class _Question extends StatelessWidget {
  const _Question({
    required this.textKey,
    required this.askKey,
    required this.wordKey,
    required this.cardKey,
    required this.levelTag,
    required this.coming,
    required this.scene,
    required this.card,
    required this.result,
    required this.postponedBecause,
    required this.isNarrow,
    required this.isColumn,
    required this.isWaiting,
    required this.reason,
    required this.onPlay,
  });

  final GlobalKey textKey, wordKey, cardKey;

  /// See [_ReviewScreenState._ask].
  final GlobalKey<SpeakButtonState> askKey;

  /// Stands on the edge of the card.
  final Widget? levelTag;
  final Animation<double> coming;
  final InkScene? scene;
  final StudyCard card;
  final _Result? result;
  final SpeechResult? postponedBecause;
  final bool isNarrow;

  /// Whether the options stand in one column: the bubble has the same height before and after the
  /// answer.
  final bool isColumn;

  /// See [_PlayButton].
  final bool isWaiting;
  final Widget? reason;
  final VoidCallback onPlay;

  static const _padding = EdgeInsets.fromLTRB(
    Space.s16,
    Space.s16,
    Space.s12,
    Space.s16,
  );

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final c = AppTheme.of(context);
    final AppScopeData(:store, :languages, :hasVoice) = AppScope.of(context);
    final item = card.item;
    final sub = AppText.sub.copyWith(color: c.ink2);
    final isSteady = isColumn && card.direction == Direction.listen;
    final hasSpeakButton =
        (card.direction == Direction.recognize || isSteady) &&
        (hasVoice ?? false);
    TextStyle wordStyle(String text) => AppText.word(text, isLow: isColumn);
    // The word itself is in the answer below, except when it has no translation at all.
    final meanings = [
      if (card.direction == Direction.recall || card.isTyped)
        ..._meaningsOf(context, card),
    ];
    final room =
        MediaQuery.widthOf(context) -
        2 * Space.s16 -
        Sizes.askBlot -
        Space.s16 -
        _padding.horizontal -
        (hasSpeakButton ? Sizes.touch : 0);
    // A word is not split while it fits under the blot. A heard one takes its place from the
    // beginning, so that nothing jumps after the answer.
    final isBelow =
        isNarrow ||
        [
          for (final (i, (:text, language: _)) in meanings.indexed)
            (text, i == 0 ? wordStyle(text) : sub),
          if (meanings.isEmpty) (item.term, wordStyle(item.term)),
        ].any((text) => measureText(context, text.$1, text.$2).word > room);
    final width = isBelow ? room + Sizes.askBlot + Space.s16 : room;
    final blot = Blot(
      Ink.pink,
      pose: result == _Result.correct ? InkPose.good : InkPose.calm,
      width: isBelow ? Sizes.askBlotSmall : Sizes.askBlot,
      scene: scene,
      tiltShare: Tilt.ask,
    );
    // The heard word is a secret until the answer, and a postponed one is asked again.
    bool isSecret(_Result? result) =>
        card.direction == Direction.listen &&
        (result == null || result == _Result.postponed);
    Widget cue(String label) {
      final cue = FittingText(label, style: sub, width: width);
      return isColumn ? _Cue((_) => cue) : cue;
    }

    Widget word(String text, Language language) => _WholeWord(
      text,
      language,
      key: wordKey,
      style: wordStyle(text),
      usual: AppText.word(text).fontSize!,
      width: width,
    );

    Widget text(_Result? result) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        cue(switch (card.direction) {
          Direction.recognize => l10n.whatDoesItMean,
          Direction.recall when card.isTyped => l10n.typeIn(
            languages[store.learningLanguage!].nameIn(l10n.localeName),
          ),
          Direction.recall => l10n.howDoYouSay,
          Direction.listen when card.isTyped => l10n.typeWhatYouHear,
          Direction.listen => l10n.whatDoesWordMean,
        }),
        if (!isSecret(result)) ...[
          for (final (i, (:text, :language)) in meanings.indexed)
            i == 0
                ? word(text, language)
                : LanguageText(text, language, style: sub),
          if (meanings.isEmpty)
            word(item.term, languages[store.learningLanguage!]),
        ] else if (result == _Result.postponed)
          Row(
            spacing: Space.s8,
            children: [
              AppIcon('mute', color: c.ink),
              Expanded(
                child: Text(switch (postponedBecause!) {
                  SpeechResult.noVoice => l10n.voiceGone,
                  SpeechResult.failed => l10n.voiceFailed,
                  final reason => l10n.notHeard(reason.name),
                }, style: AppText.headline),
              ),
            ],
          ),
      ],
    );
    Widget content(_Result? result, {Key? key}) => Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Space.s8,
      children: [
        Row(
          children: [
            Expanded(
              child: Semantics(key: key, container: true, child: text(result)),
            ),
            if (hasSpeakButton && !isSecret(result))
              SpeakButton(
                item.term,
                // The answer ends the waiting that is seen, but the voice still comes.
                key: result == null ? askKey : ValueKey(item.id),
                itemId: item.id,
                reasonUnder: context,
              ),
          ],
        ),
        if (result == null && card.direction == Direction.listen)
          _PlayButton(
            height: isColumn ? Sizes.playButtonLow : Sizes.playButton,
            isWaiting: isWaiting,
            reason: reason,
            onTap: onPlay,
          ),
      ],
    );
    final bubble = Container(
      constraints: const BoxConstraints(minHeight: Sizes.bubble),
      padding: _padding,
      decoration: BoxDecoration(
        color: c.surf,
        borderRadius: isBelow ? Radii.bubbleBelow : Radii.bubble,
      ),
      child: isSteady
          // All take their place at once: the options below do not move after the answer.
          ? IndexedStack(
              index: switch (result) {
                null => 0,
                _Result.postponed => 2,
                _ => 1,
              },
              alignment: AlignmentDirectional.centerStart,
              children: [
                content(null, key: result == null ? textKey : null),
                content(
                  _Result.correct,
                  key: result == null || result == _Result.postponed
                      ? null
                      : textKey,
                ),
                if (result == _Result.postponed) content(result, key: textKey),
              ],
            )
          : content(result, key: textKey),
    );
    Widget come(Widget child) => _Coming(
      coming,
      from: Motion.cardFrom,
      duration: Motion.card,
      child: BlotObstacle(child: _withLevel(cardKey, child, levelTag)),
    );
    return isBelow
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: Space.s4,
            children: [
              blot,
              SizedBox(width: double.infinity, child: come(bubble)),
            ],
          )
        : Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            spacing: Space.s16,
            children: [
              blot,
              Expanded(
                child: come(
                  CustomPaint(painter: _TailPainter(c.surf), child: bubble),
                ),
              ),
            ],
          );
  }
}

/// The pink blot asks about the highlighted word of a sentence, or which word is missing there. The
/// sentence has the whole width, so it takes fewer lines.
class _SentenceQuestion extends StatelessWidget {
  const _SentenceQuestion(
    this.sentence, {
    required this.textKey,
    required this.askKey,
    required this.sentenceKey,
    required this.translationKey,
    required this.cueKey,
    required this.cardKey,
    required this.levelTag,
    required this.coming,
    required this.clock,
    required this.scene,
    required this.card,
    required this.result,
    required this.isSayInPanel,
    required this.onSay,
  });

  final AskedSentence sentence;
  final GlobalKey textKey, sentenceKey, translationKey, cueKey, cardKey;

  /// See [_ReviewScreenState._ask].
  final GlobalKey<SpeakButtonState> askKey;

  /// Stands on the edge of the card.
  final Widget? levelTag;
  final Animation<double> coming, clock;
  final InkScene? scene;
  final StudyCard card;
  final _Result? result;

  /// Whether the answer panel has a button of its own.
  final bool isSayInPanel;

  /// See [SentenceCard.onSay].
  final Future<void> Function() onSay;

  static final _space = RegExp(r'\s');

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final term = card.item.term;
    final isRecall = card.direction == Direction.recall;
    final hasVoice = AppScope.of(context).hasVoice ?? false;
    // The missing word is played by the answer panel.
    final hasSay = !isRecall && hasVoice;
    // The translation of the missing word is the question itself. With a typed answer nothing moves
    // the page by itself, and the keyboard may leave no other room for it.
    final canFade = !isRecall || result != null && !card.isTyped;
    // How many letters of the usual size fit on the screen, in points.
    final room =
        MediaQuery.widthOf(context) / MediaQuery.textScalerOf(context).scale(1);
    final blotWidth = room > 289
        ? Sizes.sentenceBlot
        : room > 187
        ? Sizes.sentenceBlotSmall
        : null;
    final width =
        MediaQuery.widthOf(context) -
        2 * Space.s16 -
        (blotWidth == null ? 0 : blotWidth + Space.s16) -
        (hasSay ? Sizes.touch + Space.s16 : 0);
    final sub = AppText.sub.copyWith(color: AppTheme.of(context).ink2);
    final label = isRecall
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              FittingText(
                card.isTyped ? l10n.typeWhatIsMissing : l10n.whatIsMissing,
                style: sub,
                width: width,
              ),
              for (final (i, (:text, :language)) in _meaningsOf(
                context,
                card,
              ).indexed)
                FittingText(
                  text,
                  language: language,
                  style: i == 0 ? AppText.wordOver(text) : sub,
                  width: width,
                ),
            ],
          )
        : FittingText(
            term.contains(_space)
                ? l10n.whatDoesMarkedPhraseMean
                : l10n.whatDoesMarkedWordMean,
            style: AppText.headline,
            width: width,
          );
    Animation<double> during(Duration duration) => result == null
        ? kAlwaysDismissedAnimation
        : clock.drive(
            CurveTween(
              curve: Interval(
                0,
                duration.inMilliseconds / Motion.scene.inMilliseconds,
                curve: Motion.ease,
              ),
            ),
          );
    return Semantics(
      key: textKey,
      container: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: Sizes.sentenceGap,
        children: [
          _Cue(
            edge: cueKey,
            canFade: canFade,
            (isGone) => Row(
              spacing: Space.s16,
              children: [
                if (blotWidth != null)
                  Blot(
                    Ink.pink,
                    pose: result == _Result.correct
                        ? InkPose.good
                        : InkPose.calm,
                    width: blotWidth,
                    scene: scene,
                    tiltShare: Tilt.ask,
                  ),
                Expanded(
                  child: hasSay
                      ? label
                      : KeyedSubtree(key: cueKey, child: label),
                ),
                if (hasSay)
                  KeyedSubtree(
                    key: cueKey,
                    // Not a second button that nobody sees.
                    child: ExcludeFocus(
                      excluding: isGone && isSayInPanel,
                      child: ExcludeSemantics(
                        excluding: isGone && isSayInPanel,
                        child: IgnorePointer(
                          ignoring: isGone && isSayInPanel,
                          child: SpeakButton(
                            term,
                            key: askKey,
                            itemId: card.item.id,
                            reasonUnder: context,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          _Coming(
            coming,
            from: Motion.cardFrom,
            duration: Motion.card,
            child: Stack(
              clipBehavior: Clip.none,
              fit: StackFit.passthrough,
              children: [
                BlotObstacle(
                  child: _withLevel(
                    cardKey,
                    SentenceCard(
                      sentence,
                      paragraph: sentenceKey,
                      isAnswered: result != null,
                      translationKey: card.isTyped ? null : translationKey,
                      wordComing: isRecall ? during(Motion.found) : null,
                      onSay: hasVoice ? onSay : null,
                    ),
                    levelTag,
                  ),
                ),
                // It points at the blot, so it fades together with it.
                _Cue(
                  edge: cueKey,
                  canFade: canFade,
                  (_) => CustomPaint(
                    painter: SentenceTailPainter(AppTheme.of(context).surf),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The [tag] of a new level is half on the card and half in the empty room under it, so nothing moves.
Widget _withLevel(GlobalKey cardKey, Widget card, Widget? tag) => Stack(
  key: cardKey,
  clipBehavior: Clip.none,
  fit: StackFit.passthrough,
  children: [
    card,
    if (tag != null)
      Positioned(right: Sizes.levelSide, bottom: -Sizes.level / 2, child: tag),
  ],
);

/// The title of an answer for a screen reader, with what has changed for the word. Null when nothing
/// has: then the title is read as it is.
String? _titleLabel(
  AppLocalizations l10n,
  String title,
  NewLevel? level, {
  required bool isFixed,
}) {
  final news = [
    if (isFixed) l10n.fixed,
    if (level != null) l10n.wordLevelIs(levelName(l10n, level.to)),
  ];
  return news.isEmpty
      ? null
      : '$title${title.endsWith('!') ? '' : '.'} ${news.join('. ')}';
}

/// The word has left the list of words to fix. Is not read aloud: the title of the answer tells it.
class _Fixed extends StatelessWidget {
  const _Fixed({required this.color, required this.width});

  final Color color;

  /// What the line with the title has.
  final double width;

  @override
  Widget build(BuildContext context) {
    // Small enough to stand beside "Correct!" on a phone 375 wide.
    final icon = MediaQuery.textScalerOf(context)
        .clamp(maxScaleFactor: 1.6)
        .scale(AppText.foot.fontSize! * 1.2);
    return ExcludeSemantics(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: Space.s4,
        children: [
          AppIcon('ok', color: color, size: icon),
          Flexible(
            child: FittingText(
              AppLocalizations.of(context).fixed,
              style: AppText.foot.copyWith(fontWeight: FontWeight.w600),
              width: width - icon - Space.s4,
            ),
          ),
        ],
      ),
    );
  }
}

/// What the question asks. It is not cut by the top bar: it fades when the page takes it there.
class _Cue extends StatefulWidget {
  const _Cue(this.builder, {this.edge, this.canFade = true});

  final Widget Function(bool isGone) builder;

  /// The part of the child that the bar must not cut. Null for all of it.
  final GlobalKey? edge;
  final bool canFade;

  @override
  State<_Cue> createState() => _CueState();
}

class _CueState extends State<_Cue> {
  ScrollPosition? _position;
  bool _isGone = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _position?.removeListener(_onScroll);
    _position = Scrollable.of(context).position..addListener(_onScroll);
  }

  @override
  void dispose() {
    _position?.removeListener(_onScroll);
    super.dispose();
  }

  void _onScroll() {
    final box = (widget.edge?.currentContext ?? context).findRenderObject()!;
    final top = RenderAbstractViewport.of(box).getOffsetToReveal(box, 0).offset;
    // The soft edge of the bar covers a text a little before the bar itself does.
    final edge = widget.edge == null ? Sizes.softEdge / 3 : 0;
    final isGone =
        _position!.pixels > top - MediaQuery.paddingOf(context).top - edge;
    if (isGone != _isGone) setState(() => _isGone = isGone);
  }

  @override
  Widget build(BuildContext context) => AnimatedOpacity(
    opacity: _isGone && widget.canFade ? 0 : 1,
    duration: AppScope.of(context).reduceMotion ? Duration.zero : Motion.cue,
    alwaysIncludeSemantics: true,
    child: widget.builder(_isGone),
  );
}

/// Its label does not tell the word.
class _PlayButton extends StatelessWidget {
  const _PlayButton({
    required this.height,
    required this.isWaiting,
    required this.reason,
    required this.onTap,
  });

  final double height;
  final bool isWaiting;

  /// A [VoiceReason] to show.
  final Widget? reason;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final c = AppTheme.of(context);
    final icon = AppIcon('say', color: c.onLink);
    final plate = BoxDecoration(color: c.link, borderRadius: Radii.blobbyCard);
    return Stack(
      fit: StackFit.passthrough,
      children: [
        Pressable(
          label: isWaiting ? l10n.loadingVoice : l10n.playAgain,
          onTap: onTap,
          sinks: isWaiting || !SoftEdge.isAllowed(context),
          focusLine: FocusLine.around(Radii.blobbyCard),
          child: ExcludeSemantics(
            child: SoftEdge(
              shape: SoftPlate.shapeOf(plate),
              isEnabled: !isWaiting,
              builder: (context, edge) => SoftPlate(
                edge,
                decoration: plate,
                child: Container(
                  constraints: BoxConstraints(minHeight: height),
                  padding: const EdgeInsets.all(Space.s8),
                  alignment: Alignment.center,
                  // Both take their place at once, so that nothing jumps when the waiting starts.
                  child: IndexedStack(
                    index: isWaiting ? 1 : 0,
                    alignment: Alignment.center,
                    children: [
                      icon,
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final style = AppText.card.copyWith(color: c.onLink);
                          final word =
                              measureText(
                                context,
                                l10n.loadingVoice,
                                style,
                              ).word +
                              1;
                          final room = constraints.maxWidth;
                          final isStacked =
                              word > room - Sizes.ringLarge - Space.s8;
                          final size = style.fontSize!;
                          final scaler = MediaQuery.textScalerOf(context);
                          return Flex(
                            direction: isStacked
                                ? Axis.vertical
                                : Axis.horizontal,
                            mainAxisSize: MainAxisSize.min,
                            spacing: Space.s8,
                            children: [
                              SizedBox.square(
                                dimension: Sizes.ringLarge,
                                child: isWaiting
                                    ? WaitRing(
                                        size: Sizes.ringLarge,
                                        color: c.onLink,
                                        child: icon,
                                      )
                                    : null,
                              ),
                              Flexible(
                                flex: isStacked ? 0 : 1,
                                child: Text(
                                  l10n.loadingVoice,
                                  textAlign: isStacked
                                      ? TextAlign.center
                                      : null,
                                  style: style,
                                  // Smaller only when a word does not fit even in the whole width.
                                  textScaler: scaler.clamp(
                                    maxScaleFactor:
                                        scaler.scale(size) /
                                        size *
                                        min(1, room / word),
                                  ),
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        if (reason case final reason?) Positioned.fill(child: reason),
      ],
    );
  }
}

/// The corner of the bubble that points at the blot.
class _TailPainter extends CustomPainter {
  _TailPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) => canvas.drawPath(
    (Path()
          ..moveTo(28, 0)
          ..cubicTo(24, 14, 14, 22, 0, 23)
          ..cubicTo(10, 26, 24, 26, 28, 24)
          ..close())
        .shift(Offset(-13, size.height - 36)),
    Paint()..color = color,
  );

  @override
  bool shouldRepaint(_TailPainter old) => color != old.color;
}

/// Large system text makes it smaller while that keeps its longest word whole and not below the
/// [usual] size. A word that is split anyway is not smaller than the hint above the question.
class _WholeWord extends StatelessWidget {
  const _WholeWord(
    this.text,
    this.language, {
    super.key,
    required this.style,
    required this.usual,
    required this.width,
  });

  final String text;
  final Language language;
  final TextStyle style;
  final double usual, width;

  @override
  Widget build(BuildContext context) {
    final size = style.fontSize!;
    final scaler = MediaQuery.textScalerOf(context);
    final fit =
        scaler.scale(size) *
        (width - 1) /
        measureText(context, text, style).word;
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor:
          (fit < usual
              ? max(usual, scaler.scale(AppText.sub.fontSize!))
              : fit) /
          size,
      child: LanguageText(text, language, style: style),
    );
  }
}

class _Options extends StatelessWidget {
  const _Options(
    this.items, {
    super.key,
    required this.card,
    required this.result,
    required this.picked,
    required this.isNarrow,
    required this.isLong,
    required this.clock,
    required this.rightKey,
    required this.wrongKey,
    required this.firstMarkKey,
    required this.onTap,
  });

  final List<Item> items;
  final StudyCard card;
  final _Result? result;
  final Item? picked;
  final bool isNarrow;

  /// See [isLongOf].
  final bool isLong;
  final Animation<double> clock;

  /// Of the options that are marked by an answer.
  final GlobalKey? rightKey, wrongKey;

  /// Of the [_Tag] of the first one in a column, if it is marked.
  final GlobalKey firstMarkKey;
  final ValueChanged<Item> onTap;

  static String _textOf(Item item, StudyCard card) =>
      card.direction == Direction.recall
      ? item.term
      : item.translations[card.language]!;

  /// Whether [items] need one column at any width: a word is not split while it fits there.
  static bool isLongOf(
    BuildContext context,
    List<Item> items,
    StudyCard card, {
    required bool isNarrow,
  }) {
    final room = _Option._gridRoomOf(context);
    return items
        .map((item) => _textOf(item, card))
        .any(
          (text) =>
              text.characters.length > 24 ||
              !isNarrow &&
                  measureText(context, text, AppText.answer).word > room,
        );
  }

  @override
  Widget build(BuildContext context) {
    final AppScopeData(:store, :languages) = AppScope.of(context);
    final language =
        languages[card.direction == Direction.recall
            ? store.learningLanguage!
            : card.language];
    final isColumn = isLong || isNarrow;
    _OptionLook lookOf(Item item) => switch (result) {
      null => _OptionLook.open,
      _Result.postponed => _OptionLook.dim,
      _ when item.id == card.item.id => _OptionLook.right,
      _ when item.id == picked?.id => _OptionLook.wrong,
      _ => _OptionLook.dim,
    };
    final options = [
      for (final (i, item) in items.indexed)
        _Option(
          _WholeWord(
            _textOf(item, card),
            language,
            style: AppText.answer,
            usual: AppText.answer.fontSize!,
            width: isColumn
                ? _Option._columnRoomOf(context)
                : _Option._gridRoomOf(context),
          ),
          measureKey: switch (lookOf(item)) {
            _OptionLook.right => rightKey,
            _OptionLook.wrong => wrongKey,
            _ => null,
          },
          look: lookOf(item),
          tagClock: isColumn ? clock : null,
          tagKey: i == 0 ? firstMarkKey : null,
          isExplained: result != _Result.correct,
          radius: Radii.options[i % 2],
          minHeight: isLong
              ? Sizes.optionLong
              : isNarrow
              ? Sizes.optionLow
              : Sizes.option,
          onTap: () => onTap(item),
        ),
    ];
    if (isColumn) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: max(Space.s16, _Tag.heightOf(context) / 2 + Space.s4),
        children: options,
      );
    }
    return Column(
      spacing: Space.s12,
      children: [
        for (var i = 0; i < options.length; i += 2)
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: Space.s12,
              children: [
                Expanded(child: options[i]),
                Expanded(
                  child: i + 1 < options.length
                      ? options[i + 1]
                      : const SizedBox(),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

enum _OptionLook { open, right, wrong, dim }

class _Option extends StatelessWidget {
  const _Option(
    this.text, {
    required this.measureKey,
    required this.look,
    required this.tagClock,
    required this.tagKey,
    required this.isExplained,
    required this.radius,
    required this.minHeight,
    required this.onTap,
  });

  final Widget text;

  /// Appears together with the answer. It is under [SoftEdge], which has to go on moving.
  final GlobalKey? measureKey;
  final _OptionLook look;

  /// Draws the mark of a row, which is a [_Tag] on its border: the row keeps its height. Null in
  /// the grid, where the mark is under the text.
  final Animation<double>? tagClock;
  final GlobalKey? tagKey;

  /// Whether the right one is called so in words.
  final bool isExplained;
  final BorderRadius radius;
  final double minHeight;
  final VoidCallback onTap;

  static const _padding = EdgeInsets.symmetric(
    horizontal: Space.s16,
    vertical: Space.s12,
  );

  /// Width of the text in one column.
  static double _columnRoomOf(BuildContext context) =>
      MediaQuery.widthOf(context) -
      2 * Space.s16 -
      _padding.horizontal -
      2 * answerSide;

  /// Width of the text in the grid.
  static double _gridRoomOf(BuildContext context) =>
      (MediaQuery.widthOf(context) - 2 * Space.s16 - Space.s12) / 2 -
      _padding.horizontal -
      2 * answerSide;

  /// What the mark in the grid leaves free over the text and under itself. The tallest mark has its
  /// room before the answer too, so the option keeps its height.
  double _freeOf(BuildContext context, String? mark, {required bool isShort}) {
    final l10n = AppLocalizations.of(context);
    double heightOf(String mark) => measureText(
      context,
      mark,
      AppText.foot,
      maxWidth: _gridRoomOf(context),
    ).height;
    final words = max(heightOf(l10n.correctAnswer), heightOf(l10n.yourAnswer));
    if (mark == null) return (words + AppIcon.sizeOf(context)) / 2;
    return (words - (isShort ? 0 : heightOf(mark))) / 2;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final c = AppTheme.of(context);
    final (back, color, border) = switch (look) {
      _OptionLook.open => (c.surf, c.ink, c.line),
      _OptionLook.right => (c.good, c.onGood, c.onGood),
      _OptionLook.wrong => (c.bad, c.onBad, c.onBad),
      _OptionLook.dim => (null, c.ink2, c.line),
    };
    final mark = switch (look) {
      _OptionLook.right => l10n.correctAnswer,
      _OptionLook.wrong => l10n.yourAnswer,
      _ => null,
    };
    final isShort = look == _OptionLook.right && !isExplained;
    final isOpen = look == _OptionLook.open;
    final tagClock = this.tagClock;
    final plate = answerDecoration(
      color: back,
      border: border,
      radius: radius,
      isRaised: look != _OptionLook.dim,
    );
    final (top, bottom) = switch (tagClock) {
      null => switch (_freeOf(context, mark, isShort: isShort)) {
        final free => (_padding.top + free, _padding.bottom + free),
      },
      _ => (
        max(_padding.top, _Tag.heightOf(context) / 2 + Space.s4),
        Sizes.optionUnder,
      ),
    };
    final content = Container(
      constraints: BoxConstraints(minHeight: minHeight),
      padding: plate.padding.add(
        _padding.copyWith(
          top: top,
          // The pale border below is thinner by as much.
          bottom: bottom + (look == _OptionLook.dim ? 4 : 0),
        ),
      ),
      child: DefaultTextStyle.merge(
        textAlign: TextAlign.center,
        style: TextStyle(color: color),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            text,
            if (tagClock == null && mark != null) ...[
              if (!isShort) Text(mark, style: AppText.foot),
              AppIcon(look == _OptionLook.right ? 'ok' : 'close', color: color),
            ],
          ],
        ),
      ),
    );
    Widget build(SoftEdgeState edge) {
      final card = SoftPlate(
        edge,
        decoration: plate,
        under: c.surf,
        sinksChild: isOpen,
        child: content,
      );
      return isOpen
          ? Pressable(
              onTap: onTap,
              sinks: !SoftEdge.isAllowed(context),
              focusLine: FocusLine.around(radius),
              child: card,
            )
          : Semantics(
              container: true,
              child: tagClock == null || mark == null
                  ? card
                  : Stack(
                      clipBehavior: Clip.none,
                      children: [
                        SizedBox(width: double.infinity, child: card),
                        PositionedDirectional(
                          start: _Tag.start,
                          top: _Tag.topOf(context),
                          child: _Tag(
                            mark,
                            key: tagKey,
                            isShort: isShort,
                            isRight: look == _OptionLook.right,
                            colors: (face: color, text: back!),
                            clock: tagClock,
                          ),
                        ),
                      ],
                    ),
            );
    }

    return SoftEdge(
      shape: SoftPlate.shapeOf(plate),
      isEnabled: isOpen,
      isColored: mark != null,
      builder: (context, edge) =>
          KeyedSubtree(key: measureKey, child: build(edge)),
    );
  }
}

/// "Your answer" or "Correct answer" on the upper border of an option.
class _Tag extends StatelessWidget {
  const _Tag(
    this.text, {
    super.key,
    required this.isShort,
    required this.isRight,
    required this.colors,
    required this.clock,
  });

  final String text;

  /// The words are only read aloud.
  final bool isShort;
  final bool isRight;
  final ({Color face, Color text}) colors;
  final Animation<double> clock;

  /// From the beginning of the option.
  static const start = Space.s20;

  static final _style = AppText.foot.copyWith(
    fontWeight: FontWeight.w600,
    height: 1.3,
  );
  static final _maxScale = Sizes.tagText / _style.fontSize!;

  static final _stroke = CurveTween(
    curve: Interval(
      0,
      Motion.stroke.inMicroseconds / Motion.scene.inMicroseconds,
      curve: Curves.easeOut,
    ),
  );

  static double _textSizeOf(BuildContext context) =>
      MediaQuery.textScalerOf(context)
          .clamp(maxScaleFactor: _maxScale)
          .scale(_style.fontSize!);

  static double heightOf(BuildContext context) =>
      _textSizeOf(context) * _style.height! + 4;

  /// From the top of the option: the middle is on its border.
  static double topOf(BuildContext context) =>
      answerSide - heightOf(context) / 2;

  @override
  Widget build(BuildContext context) => MediaQuery.withClampedTextScaling(
    maxScaleFactor: _maxScale,
    child: Builder(
      builder: (context) {
        const padding = EdgeInsetsDirectional.only(start: 7, end: 10);
        final icon = _textSizeOf(context) * 1.15;
        final room = MediaQuery.widthOf(context) - 2 * Space.s16 - 2 * start;
        final isWordless =
            isShort ||
            padding.horizontal +
                    icon +
                    Space.s4 +
                    measureText(context, text, _style).line >
                room;
        return Semantics(
          label: text,
          excludeSemantics: true,
          child: Container(
            height: heightOf(context),
            padding: isWordless
                ? const EdgeInsets.symmetric(horizontal: Space.s8)
                : padding,
            decoration: BoxDecoration(
              color: colors.face,
              borderRadius: Radii.tag,
            ),
            child: Row(
              spacing: Space.s4,
              children: [
                CustomPaint(
                  size: Size.square(icon),
                  painter: MarkStroke(
                    clock.drive(_stroke),
                    isTick: isRight,
                    color: colors.text,
                    width: 3.2,
                  ),
                ),
                if (!isWordless)
                  Text(
                    text,
                    style: _style.copyWith(color: colors.text),
                    softWrap: false,
                  ),
              ],
            ),
          ),
        );
      },
    ),
  );
}

/// Leads to the rest of the answer, which is under the button. Looks like [_Tag].
class _More extends StatelessWidget {
  const _More({required this.colors, required this.onTap});

  /// Of the panel.
  final ({Color face, Color text}) colors;
  final VoidCallback onTap;

  /// Free of text at the right of the title: for the blot, and for this.
  static const room = Sizes.columnBlot + Space.s4;

  @override
  Widget build(BuildContext context) => MediaQuery.withClampedTextScaling(
    maxScaleFactor: _Tag._maxScale,
    child: Builder(
      builder: (context) {
        const padding = EdgeInsets.only(left: 10, right: 7);
        final text = AppLocalizations.of(context).more;
        final icon = _Tag._textSizeOf(context) * 1.15;
        final isWordless =
            padding.horizontal +
                icon +
                Space.s4 +
                measureText(context, text, _Tag._style).line >
            room;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(
              minWidth: Sizes.touch,
              minHeight: Sizes.touch,
            ),
            // The footer has 8 more over its button.
            padding: const EdgeInsets.only(bottom: Space.s4),
            child: Align(
              alignment: Alignment.bottomRight,
              widthFactor: 1,
              heightFactor: 1,
              child: Container(
                height: _Tag.heightOf(context),
                padding: isWordless
                    ? const EdgeInsets.symmetric(horizontal: Space.s8)
                    : padding,
                decoration: BoxDecoration(
                  color: colors.text,
                  borderRadius: Radii.tag,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: Space.s4,
                  children: [
                    if (!isWordless)
                      Text(
                        text,
                        style: _Tag._style.copyWith(color: colors.face),
                        softWrap: false,
                      ),
                    CustomPaint(
                      size: Size.square(icon),
                      painter: _DownPainter(colors.face),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    ),
  );
}

/// As bold as the marks of the tags.
class _DownPainter extends CustomPainter {
  _DownPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) => canvas
    ..scale(size.width / 24)
    ..drawPath(
      Path()
        ..moveTo(6, 9.5)
        ..lineTo(12, 15.5)
        ..lineTo(18, 9.5),
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.2
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );

  @override
  bool shouldRepaint(_DownPainter old) => color != old.color;
}

/// Everything about the word after an answer, or why it is postponed.
class _AnswerPanel extends StatelessWidget {
  const _AnswerPanel({
    super.key,
    required this.clock,
    required this.scene,
    required this.blotKey,
    required this.titleKey,
    required this.titleLineKey,
    required this.isFixed,
    required this.level,
    required this.levelTag,
    required this.under,
    required this.sayKey,
    required this.card,
    required this.result,
    required this.postponedCount,
    required this.again,
    required this.typed,
    required this.typo,
    required this.sentence,
    required this.colors,
    required this.isNarrow,
  });

  final Animation<double> clock;
  final InkScene? scene;
  final GlobalKey blotKey, titleKey;

  /// The title with what stands beside it.
  final GlobalKey titleLineKey;

  /// This answer made up for the last mistake of the word.
  final bool isFixed;

  /// Read aloud with the title. The tag stands beside it when there is no room on the question.
  final NewLevel? level;
  final Widget? levelTag;

  /// See [_Panel.under].
  final double under;
  final GlobalKey<SpeakButtonState> sayKey;
  final StudyCard card;
  final _Result result;
  final int postponedCount;

  /// The same card if it comes back in this session.
  final StudyCard? again;

  /// What the user typed and what is wrong in it.
  final String? typed;
  final AnswerWithTypo? typo;
  final AskedSentence? sentence;
  final ({Color face, Color text}) colors;
  final bool isNarrow;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final AppScopeData(:store, :languages, :hasVoice) = AppScope.of(context);
    final item = card.item;
    final blotWidth = Sizes.answerBlot * (isNarrow ? .72 : 1);
    final language = languages[store.learningLanguage!];
    final title = switch (result) {
      _Result.correct => l10n.correct,
      _Result.typo => l10n.correctWithTypo,
      _Result.wrong => l10n.incorrect,
      _Result.unknown => l10n.hereItIs,
      _Result.postponed when postponedCount == 1 => l10n.postponed,
      _Result.postponed => l10n.postponedMany(postponedCount),
    };
    final label = _titleLabel(l10n, title, level, isFixed: isFixed);
    final titleWidth =
        MediaQuery.widthOf(context) - 2 * Space.s16 - blotWidth - Space.s12;
    final spot = switch (typo) {
      final typo? when !typo.highlightTyped => typo.inRight,
      _ => null,
    };
    return _Panel(
      clock: clock,
      scene: scene,
      blotKey: blotKey,
      result: result,
      colors: colors,
      top: _panelTop,
      under: under,
      waveHeight: Sizes.wave,
      blot: _gridBlot(blotWidth, isNarrow: isNarrow),
      padding: Space.s16,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: Space.s4,
        children: [
          Padding(
            padding: EdgeInsets.only(right: blotWidth + Space.s12),
            child: BlotObstacle(
              child: Wrap(
                key: titleLineKey,
                spacing: Space.s8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Semantics(
                    key: titleKey,
                    container: true,
                    header: true,
                    label: label,
                    excludeSemantics: label != null,
                    child: DisplayTextScale(
                      child: FittingText(
                        title,
                        style: AppText.largeTitle,
                        width: titleWidth,
                      ),
                    ),
                  ),
                  if (isFixed) _Fixed(color: colors.text, width: titleWidth),
                  ?levelTag,
                ],
              ),
            ),
          ),
          BlotObstacle(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: Space.s4,
              children: [
                if (result == _Result.postponed) ...[
                  Text(l10n.postponedText(postponedCount)),
                  Text(l10n.notMistake, style: AppText.sub),
                ] else ...[
                  if (typo case final typo?)
                    Text(
                      typoReason(l10n, typo, right: item.term, typed: typed!),
                    )
                  else if (card.isTyped && result == _Result.wrong)
                    Text(l10n.correctSpelling)
                  else if (again != null && !card.isTyped)
                    Text(l10n.comesBack),
                  if (card.direction != Direction.recognize)
                    _AnswerWord(
                      item.term,
                      language,
                      spot: spot,
                      word: HighlightedText(
                        item.term,
                        language,
                        spot: spot,
                        colors: colors,
                        style: AppText.word(item.term),
                      ),
                      say: (hasVoice ?? false)
                          ? SpeakButton(
                              item.term,
                              key: sayKey,
                              itemId: item.id,
                              color: colors.text,
                            )
                          : null,
                    ),
                  Translations(item, color: colors.text),
                  if (!SentenceCard.hasTranslation(context))
                    ?_sentenceTranslation(context, sentence),
                  if (item.note.isNotEmpty)
                    Text(l10n.noteText(item.note), style: AppText.sub),
                  if (again case final again? when card.isTyped)
                    Text(
                      again.isTyped
                          ? l10n.comesBack
                          : l10n.comesBackWithOptions,
                      style: AppText.sub,
                    ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The [word] that shows [term], with [say] next to it. Where its longest part would be split,
/// [say] goes under it, and then the word gets smaller, but not below its translations.
class _AnswerWord extends StatelessWidget {
  const _AnswerWord(
    this.term,
    this.language, {
    this.spot,
    required this.word,
    this.say,
  });

  final String term;
  final Language language;

  /// Of a typo: see [HighlightedText].
  final TextSpot? spot;
  final Widget word;
  final Widget? say;

  @override
  Widget build(BuildContext context) {
    final style = AppText.word(term);
    final size = style.fontSize!;
    final shown = [
      for (final (i, char) in term.characters.indexed)
        if (spot case final spot?
            when i >= spot.start &&
                i < spot.start + spot.length &&
                char.trim().isEmpty)
          // The line does not break here, unlike at a space.
          '⎵'
        else
          char,
    ].join();
    final longest = measureText(context, shown, style).word;
    final width = MediaQuery.widthOf(context) - 2 * Space.s16;
    final scaler = MediaQuery.textScalerOf(context);
    final scale = scaler.scale(size) / size;
    final least = scaler.scale(AppText.sub.fontSize!) / size;
    final fitting = MediaQuery.withClampedTextScaling(
      maxScaleFactor: max(
        scale * min(1, (width - 1) / longest),
        min(scale, least),
      ),
      child: word,
    );
    final say = this.say;
    if (say != null && longest > width - Sizes.touch) {
      return Column(
        textDirection: language.direction,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [fitting, say],
      );
    }
    return Row(
      children: [
        Flexible(child: fitting),
        ?say,
      ],
    );
  }
}

/// Null without a sentence or without its translation.
Widget? _sentenceTranslation(BuildContext context, AskedSentence? sentence) {
  final translation = sentence?.translation;
  if (translation == null) return null;
  final locale = AppScope.of(context)
      .languages[sentence!.translationLanguage]
      .locale;
  return Text.rich(
    TextSpan(
      children: [
        TextSpan(text: '${AppLocalizations.of(context).sentenceTranslation} '),
        TextSpan(
          text: '\u2068$translation\u2069',
          locale: locale,
          style: TextStyle(locale: locale),
        ),
      ],
    ),
  );
}

/// The same after an answer with the options in one column or with a sentence: only what is not seen
/// above it. The question keeps the word or its translations, the green row of a column has the
/// rest. A screen reader reads everything.
class _ShortPanel extends StatelessWidget {
  const _ShortPanel({
    super.key,
    required this.clock,
    required this.scene,
    required this.blotKey,
    required this.titleKey,
    required this.titleLineKey,
    required this.isFixed,
    required this.level,
    required this.levelTag,
    required this.under,
    required this.lineKey,
    required this.sayKey,
    required this.card,
    required this.result,
    required this.isComingBack,
    required this.isColumn,
    required this.isLow,
    required this.sentence,
    required this.isCueGone,
    required this.isFull,
    required this.isSayUp,
    required this.spare,
    required this.colors,
  });

  final Animation<double> clock;
  final InkScene? scene;
  final GlobalKey blotKey, titleKey, lineKey;

  /// The title with what stands beside it, except its button.
  final GlobalKey titleLineKey;

  /// This answer made up for the last mistake of the word.
  final bool isFixed;

  /// Read aloud with the title. The tag stands beside it when there is no room on the question.
  final NewLevel? level;
  final Widget? levelTag;

  /// See [_Panel.under].
  final double under;
  final GlobalKey<SpeakButtonState> sayKey;
  final StudyCard card;
  final _Result result;

  /// In this session.
  final bool isComingBack;

  /// Otherwise the options are a grid.
  final bool isColumn;

  /// Always in a column.
  final bool isLow;
  final AskedSentence? sentence;

  /// The row over the sentence is out of sight, so its button or its translations are here.
  final bool isCueGone;

  /// The question is out of sight, so everything is here.
  final bool isFull;

  /// The line of the word is out of sight there, so its button is at the title.
  final bool isSayUp;

  /// How much more room there is above than [top]. The blot and the wave of a low panel take it.
  final double spare;
  final ({Color face, Color text}) colors;

  /// Room above the panel at least.
  double get top => isLow ? Space.s20 : _panelTop;

  double get waveHeight =>
      isLow ? min(Sizes.wave, Sizes.waveLow + spare) : Sizes.wave;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final AppScopeData(:store, :languages, :hasVoice) = AppScope.of(context);
    final item = card.item;
    final language = languages[store.learningLanguage!];
    final isRecall = card.direction == Direction.recall;
    final blotWidth = isLow
        ? min(Sizes.columnBlot, Sizes.columnBlotLow + spare)
        : Sizes.answerBlot;
    final blotRoom = isLow ? _More.room : Sizes.answerBlot + Space.s12;
    final word = inOrder(
      2,
      LanguageText(item.term, language, style: AppText.word(item.term)),
    );
    final say = (hasVoice ?? false) && (isRecall || isCueGone || isFull)
        ? inOrder(
            3,
            // The same button in both places: a voice on its way goes on.
            SpeakButton(
              item.term,
              key: sayKey,
              itemId: item.id,
              color: colors.text,
            ),
          )
        : null;
    final translations = inOrder(4, Translations(item, color: colors.text));
    final sentenceTranslation = switch (_sentenceTranslation(
      context,
      sentence,
    )) {
      final text? => inOrder(5, text),
      null => null,
    };
    final isInCard = SentenceCard.hasTranslation(context);
    // The row over a sentence has them until it leaves the screen.
    final hasTranslations =
        isFull || !isColumn || isRecall && sentence != null && isCueGone;
    final onlyRead = [
      if (!isFull) word,
      if (!hasTranslations) translations,
      if (isInCard) ?sentenceTranslation,
    ];
    final isSayInTitle = say != null && (!isFull || isSayUp);
    final titleText = switch (result) {
      _Result.correct => l10n.correct,
      _Result.wrong => l10n.incorrect,
      _ => l10n.hereItIs,
    };
    final label = _titleLabel(l10n, titleText, level, isFixed: isFixed);
    final titleWidth =
        MediaQuery.widthOf(context) -
        2 * Space.s16 -
        blotRoom -
        (isSayInTitle ? Sizes.touch + Space.s8 : 0);
    final title = inOrder(
      0,
      Semantics(
        key: titleKey,
        container: true,
        header: true,
        label: label,
        excludeSemantics: label != null,
        child: DisplayTextScale(
          child: FittingText(
            titleText,
            style: AppText.largeTitle,
            width: titleWidth,
          ),
        ),
      ),
    );
    final comesBack = isComingBack
        ? inOrder(
            1,
            Text(
              isColumn ? l10n.comesBackSoon : l10n.comesBack,
              semanticsLabel: l10n.comesBack,
              style: AppText.sub,
            ),
          )
        : null;
    final isBackUnder = isRecall && sentence == null;
    final isBackLast = !isColumn || isSayInTitle && !isBackUnder;
    final header = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: Sizes.touch),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            spacing: Space.s8,
            children: [
              Flexible(
                child: Wrap(
                  key: titleLineKey,
                  spacing: Space.s8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    title,
                    if (isFixed) _Fixed(color: colors.text, width: titleWidth),
                    ?levelTag,
                    if (!isBackLast && !isBackUnder) ?comesBack,
                  ],
                ),
              ),
              if (isSayInTitle) say,
            ],
          ),
          if (isBackUnder) ?comesBack,
        ],
      ),
    );
    return _Panel(
      clock: clock,
      scene: scene,
      blotKey: blotKey,
      result: result,
      colors: colors,
      top: top,
      under: under,
      waveHeight: waveHeight,
      blot: isLow
          ? Rect.fromLTWH(
              Space.s16,
              top + Sizes.columnBlotDip - blotWidth,
              blotWidth,
              blotWidth,
            )
          : _gridBlot(blotWidth, isNarrow: false),
      // The title stands in the middle of a line as high as the button.
      padding: isLow ? Space.s8 : Space.s12,
      child: Semantics(
        container: true,
        explicitChildNodes: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: Space.s4,
          children: [
            Padding(
              padding: EdgeInsets.only(right: blotRoom),
              child: BlotObstacle(
                child: onlyRead.isEmpty
                    ? header
                    : Stack(
                        children: [
                          Positioned.fill(
                            child: Column(
                              children: [
                                for (final text in onlyRead)
                                  Expanded(child: _OnlyRead(text)),
                              ],
                            ),
                          ),
                          SizedBox(width: double.infinity, child: header),
                        ],
                      ),
              ),
            ),
            if (isFull) ...[
              BlotObstacle(
                key: lineKey,
                child: _AnswerWord(
                  item.term,
                  language,
                  word: word,
                  say: isSayInTitle ? null : say,
                ),
              ),
            ],
            if (hasTranslations)
              BlotObstacle(child: translations)
            else if (!isRecall)
              BlotObstacle(
                child: ExcludeSemantics(
                  child: Translations(
                    item,
                    color: colors.text,
                    except: card.language,
                    firstKey: lineKey,
                  ),
                ),
              ),
            if (!isInCard && sentenceTranslation != null)
              BlotObstacle(child: sentenceTranslation),
            if (item.note.isNotEmpty)
              BlotObstacle(
                child: inOrder(
                  6,
                  Text(l10n.noteText(item.note), style: AppText.sub),
                ),
              ),
            if (isBackLast && comesBack != null) BlotObstacle(child: comesBack),
          ],
        ),
      ),
    );
  }
}

/// Is not seen, and a screen reader finds it in the place given to it, whatever size it has.
class _OnlyRead extends StatelessWidget {
  const _OnlyRead(this.child);

  final Widget child;

  @override
  Widget build(BuildContext context) => Opacity(
    opacity: 0,
    alwaysIncludeSemantics: true,
    child: SizedBox.expand(
      child: FittedBox(
        alignment: AlignmentDirectional.topStart,
        child: SizedBox(
          width: MediaQuery.widthOf(context) - 2 * Space.s16,
          child: child,
        ),
      ),
    ),
  );
}

/// Rises with its text, and the blot flies to it.
class _Panel extends StatelessWidget {
  const _Panel({
    required this.clock,
    required this.scene,
    required this.blotKey,
    required this.result,
    required this.colors,
    required this.top,
    required this.under,
    required this.waveHeight,
    required this.blot,
    required this.padding,
    required this.child,
  });

  final Animation<double> clock;
  final InkScene? scene;
  final GlobalKey blotKey;
  final _Result result;
  final ({Color face, Color text}) colors;

  /// Room above the panel.
  final double top;

  /// A free line at the end: a new level is over it, together with "Next".
  final double under;
  final double waveHeight;

  /// From the upper right corner.
  final Rect blot;

  /// From the edge of the panel to the [child].
  final double padding;
  final Widget child;

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _PanelPainter(clock, colors.face, top, waveHeight),
    child: Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned(
          top: blot.top,
          right: blot.left,
          child: Blot(
            key: blotKey,
            Ink.blot,
            pose: switch (result) {
              _Result.correct => InkPose.good,
              _Result.wrong => InkPose.bad,
              _ => InkPose.calm,
            },
            width: blot.width,
            scene: scene,
            tiltShare: Tilt.ask,
          ),
        ),
        // The blot does not rise with the text: it flies right to its place.
        AnimatedBuilder(
          animation: clock,
          builder: (_, child) =>
              Transform.translate(offset: _riseOf(clock), child: child),
          child: Container(
            width: double.infinity,
            padding: EdgeInsets.fromLTRB(
              Space.s16,
              top + padding,
              Space.s16,
              MediaQuery.paddingOf(context).bottom + Space.s8 + under,
            ),
            child: DefaultTextStyle.merge(
              style: AppText.body.copyWith(color: colors.text),
              child: child,
            ),
          ),
        ),
      ],
    ),
  );
}

/// Room above the panel: the blot stands out of it and stays clear of the options.
const _panelTop = Space.s24 + Space.s20 + Sizes.wave;

/// The place of the blot there, from the upper right corner.
Rect _gridBlot(double width, {required bool isNarrow}) => Rect.fromLTWH(
  isNarrow ? Space.s12 : Space.s32,
  _panelTop - width * .59,
  width,
  width,
);

/// A panel from [top] down with its wavy upper edge, moved to the left by [wave] widths.
void _paintPanel(
  Canvas canvas,
  Size size, {
  required double top,
  required double wave,
  required double waveHeight,
  required Color color,
}) {
  final x = size.width / 393;
  // One pixel over the panel, so that no gap shows between them.
  final y = top + 1 - waveHeight, k = waveHeight / Sizes.wave;
  var left = -wave * size.width;
  final path = Path()
    ..moveTo(left, size.height)
    ..lineTo(left, y + 8 * k);
  while (left < size.width) {
    path
      ..cubicTo(left + 30 * x, y, left + 60 * x, y, left + 95 * x, y + 12 * k)
      ..cubicTo(
        left + 130 * x,
        y + 24 * k,
        left + 165 * x,
        y + 26 * k,
        left + 205 * x,
        y + 12 * k,
      )
      ..cubicTo(
        left + 245 * x,
        y - 2 * k,
        left + 290 * x,
        y + 2 * k,
        left + 320 * x,
        y + 12 * k,
      )
      ..cubicTo(
        left + 350 * x,
        y + 22 * k,
        left + 370 * x,
        y + 20 * k,
        left += size.width,
        y + 8 * k,
      );
  }
  path
    ..lineTo(left, size.height)
    ..close();
  canvas.drawPath(path, Paint()..color = color);
}

class _PanelPainter extends CustomPainter {
  _PanelPainter(this.clock, this.color, this.top, this.waveHeight)
    : super(repaint: clock);

  final Animation<double> clock;
  final Color color;
  final double top, waveHeight;

  @override
  void paint(Canvas canvas, Size size) => _paintPanel(
    canvas,
    size,
    top: top + _riseOf(clock).dy,
    wave: _waveOf(clock),
    waveHeight: waveHeight,
    color: color,
  );

  @override
  bool shouldRepaint(_PanelPainter old) =>
      clock != old.clock ||
      color != old.color ||
      top != old.top ||
      waveHeight != old.waveHeight;
}

/// The answer panel at the moment it was closed, on a page of [height].
typedef _LeavingPanel = ({
  double top,
  double height,
  double wave,
  double waveHeight,
  Color color,
});

/// The old answer panel runs down behind the new question.
class _LeavingPainter extends CustomPainter {
  _LeavingPainter(this.clock, this.panel) : super(repaint: clock);

  final Animation<double> clock;
  final _LeavingPanel? panel;

  @override
  void paint(Canvas canvas, Size size) {
    final done = _progress(clock, Motion.leave, Motion.leaveEase);
    if (panel
        case (
          :final top,
          :final height,
          :final wave,
          :final waveHeight,
          :final color,
        )
        when done < 1) {
      _paintPanel(
        canvas,
        // The keyboard may already be shortening the page.
        Size(size.width, height + Sizes.wave),
        top: top + (height + Sizes.wave - top) * done,
        wave: wave,
        waveHeight: waveHeight,
        color: color,
      );
    }
  }

  @override
  bool shouldRepaint(_LeavingPainter old) => panel != old.panel;
}
