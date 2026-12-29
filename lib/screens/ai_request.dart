import 'dart:async';
import 'dart:math';

import 'package:flutter/widgets.dart';

import '../ai/ai_client.dart';
import '../ai/providers.dart';
import '../app_scope.dart';
import '../data/disk_full.dart';
import '../data/models.dart';
import '../keep_screen_on.dart';
import '../l10n/app_localizations.dart';
import '../speech/haptics.dart';
import '../speech/sounds.dart';
import '../theme/theme.dart';
import '../widgets/app_button.dart';
import '../widgets/app_page.dart';
import '../widgets/app_page_route.dart';
import '../widgets/dialogs.dart';
import '../widgets/ink_bars.dart';
import '../widgets/nav_bar.dart';
import '../widgets/note.dart';
import '../widgets/status_page.dart';
import '../widgets/steps.dart';
import '../widgets/try_save.dart';
import 'ai_settings.dart';
import 'model.dart';

enum _Problem {
  noKey,
  wrongKey,
  offline,
  connectionLost,
  limit,
  noAnswer,
  brokenText,
  mixedSpeakers,
  unfitModel,
  timedOut,
  nothingFound,

  /// The answer has come, but it could not be saved.
  noSpace,
  notSaved,
}

/// One request to the AI: shows everything that will be sent, sends it after a tap on "Send",
/// waits, and saves the answer or explains what went wrong. Nothing is ever sent again without
/// showing it again.
class AiRequestScreen<T extends Object> extends StatefulWidget {
  const AiRequestScreen({
    super.key,
    required this.data,
    this.preview,
    required this.waiting,
    required this.waitingText,
    required this.noKeyText,
    required this.unfitModelText,
    this.sendLessText,
    this.kept,
    this.hasNotice = false,
    this.isText = false,
    required this.request,
    this.save,
    required this.next,
    this.byHand,
    this.writeStory,
    this.closesAll = true,
  });

  /// What will be sent. The provider and the model are added here.
  final List<Widget> data;

  /// Stands above the texts while waiting and after a failure.
  final Widget? preview;

  /// Title and text while waiting.
  final String waiting, waitingText;

  /// What to do without a key.
  final String noKeyText;

  /// Says that the given model cannot do this.
  final String Function(String model) unfitModelText;

  /// What to do if the answer took too long and less can be sent from the previous screen.
  final String? sendLessText;

  /// Added to the text of a failure: what is not lost.
  final String? kept;

  /// Whether to explain once, before the first request, what the provider does with photos.
  final bool hasNotice;

  /// Whether a text is asked for: some models make it in the background.
  final bool isText;

  /// Sends the request. Null means that the AI has found nothing.
  final Future<T?> Function(
    AiProvider provider,
    String model,
    Future<void> cancel,
  )
  request;

  /// Null if the next screen does it.
  final ValueChanged<T>? save;

  /// The screen to show with the answer, right over the tabs.
  final Widget Function(T answer) next;

  /// Goes on without the AI.
  final VoidCallback? byHand;

  /// For a dialogue: offered when it did not work out.
  final VoidCallback? writeStory;

  /// Whether "Close" after a failure leads to the tabs, not to the previous screen.
  final bool closesAll;

  @override
  State<AiRequestScreen<T>> createState() => _AiRequestScreenState<T>();
}

class _AiRequestScreenState<T extends Object>
    extends State<AiRequestScreen<T>> {
  /// Null until the key is read.
  bool? _hasKey;

  /// Set while the request is going on.
  Completer<void>? _cancel;
  _Problem? _failure;

  /// How long the last request took.
  Duration _waited = Duration.zero;

  /// Whether the app was in the background during the last request.
  bool _wasHidden = false;
  late final AppLifecycleListener _lifecycle;

  /// Kept until it is saved, so as not to spend the limit twice.
  T? _answer;

  bool _isInBackground(AiProvider provider, String model) =>
      widget.isText && provider.writesInBackground(model);

  _Problem? get _problem => _hasKey == false ? _Problem.noKey : _failure;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onHide: () {
        if (_cancel != null) _wasHidden = true;
      },
    );
    WidgetsBinding.instance.addPostFrameCallback((_) => _readKey());
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _stop();
    super.dispose();
  }

  void _stop() {
    if (_cancel case final cancel? when !cancel.isCompleted) cancel.complete();
  }

  Future<void> _readKey() async {
    final AppScopeData(:store, :keys) = AppScope.of(context);
    final key = await keys.read(chosenAi(store).provider.keySlot);
    if (!mounted) return;
    setState(() => _hasKey = key != null);
    if (key == null ||
        !widget.hasNotice ||
        store.setting(Setting.aiNoticeSeen) != null) {
      return;
    }
    final agreed = await _showNotice();
    if (!mounted) return;
    if (agreed) {
      // If it is not saved, the notice only comes again next time.
      trySave(context, () => store.setSetting(Setting.aiNoticeSeen, '1'));
    } else {
      Navigator.pop(context);
    }
  }

  /// Once, before the first request. True only after a tap on the button.
  Future<bool> _showNotice() async {
    final l10n = AppLocalizations.of(context);
    final isGoogle =
        chosenAi(AppScope.of(context).store).provider == AiProvider.google;
    final agreed = await showAppSheet<bool>(
      context,
      title: l10n.beforeSending,
      builder: (context) => AppSheet(
        title: l10n.beforeSending,
        children: [
          Text(l10n.providerKeeps, style: AppText.body),
          Text(l10n.shownEveryTime, style: AppText.body),
          if (isGoogle) Note.warning(l10n.googleFreeNotice),
          AppButton(
            l10n.ok,
            work: true,
            onTap: () => Navigator.pop(context, true),
          ),
        ],
      ),
    );
    return agreed ?? false;
  }

  Future<void> _send(AiProvider provider, String model) async {
    // A second tap, or a tap while the screen is closing.
    if (_cancel != null || !ModalRoute.of(context)!.isCurrent) return;
    final AppScopeData(:now, :haptics, :reduceMotion) = AppScope.of(context);
    final cancel = Completer<void>();
    final start = now();
    _wasHidden = false;
    setState(() => _cancel = cancel);
    keepScreenOn(true);
    _Problem? failure;
    T? answer;
    try {
      answer = await widget.request(provider, model, cancel.future);
      if (answer == null) failure = _Problem.nothingFound;
    } on AiException catch (error) {
      failure = switch (error.failure) {
        AiFailure.noKey => _Problem.noKey,
        AiFailure.wrongKey => _Problem.wrongKey,
        AiFailure.noNetwork => _Problem.offline,
        AiFailure.connectionLost => _Problem.connectionLost,
        AiFailure.limit => _Problem.limit,
        AiFailure.noAnswer => _Problem.noAnswer,
        AiFailure.brokenText => _Problem.brokenText,
        AiFailure.mixedSpeakers => _Problem.mixedSpeakers,
        AiFailure.unfitModel => _Problem.unfitModel,
        AiFailure.timedOut => _Problem.timedOut,
        AiFailure.cancelled => null,
      };
    } finally {
      keepScreenOn(false);
      // While the screen is closing, cancelled or with an answer, it stays as it was.
      if (mounted && !cancel.isCompleted && answer == null) {
        setState(() {
          _cancel = null;
          _failure = failure;
          _waited = now().difference(start);
        });
      }
    }
    if (cancel.isCompleted || !mounted) return;
    // Before saving, which opens the next screen over this one and cancels all touches.
    final isFelt = now().difference(start) >= longWait && isOnTop(context);
    if (answer != null) {
      _answer = answer;
      _save();
    }
    if (isFelt) haptics.play(Moment.waited, reduceMotion: reduceMotion);
  }

  void _save() {
    final answer = _answer!;
    try {
      widget.save?.call(answer);
    } on Exception catch (error, stack) {
      final isFull = isDiskFullFor('the words of the AI', error, stack);
      setState(() {
        _cancel = null;
        _failure = isFull ? _Problem.noSpace : _Problem.notSaved;
      });
      return;
    }
    Navigator.pushAndRemoveUntil(
      context,
      AppPageRoute<void>(builder: (_) => widget.next(answer)),
      (route) => route.isFirst,
    );
  }

  Future<void> _openSettings() async {
    await Navigator.push(
      context,
      AppPageRoute<void>(
        builder: (context) =>
            AiSettingsScreen(back: AppLocalizations.of(context).back),
      ),
    );
    if (!mounted) return;
    // Another provider or another key: show what will be sent now.
    setState(() => _failure = null);
    await _readKey();
  }

  Future<void> _chooseModel() async {
    final store = AppScope.of(context).store;
    final failed = chosenAi(store).model;
    await Navigator.push(
      context,
      AppPageRoute<void>(builder: (_) => const ModelScreen()),
    );
    // Another model: show what will be sent now.
    if (mounted && chosenAi(store).model != failed) {
      setState(() => _failure = null);
    }
  }

  void _close() => widget.closesAll
      ? Navigator.popUntil(context, (route) => route.isFirst)
      : Navigator.pop(context);

  @override
  Widget build(BuildContext context) {
    final problem = _problem;
    return PopScope(
      // After a failure "back" is the same as "Close".
      canPop: problem == null,
      onPopInvokedWithResult: (didPop, _) => didPop ? _stop() : _close(),
      child: _cancel != null
          ? _waiting(context)
          : problem != null
          ? _explanation(context, problem)
          : _hasKey == null
          ? ColoredBox(color: AppTheme.of(context).bgWork)
          : _overview(context),
    );
  }

  Widget _overview(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final (:provider, :model) = chosenAi(AppScope.of(context).store);
    return AppPage(
      title: l10n.sendTitle,
      work: true,
      footer: Column(
        children: [
          AppButton(l10n.send, work: true, onTap: () => _send(provider, model)),
          AppButton(
            l10n.cancel,
            kind: AppButtonKind.quiet,
            onTap: () => Navigator.maybePop(context),
          ),
        ],
      ),
      children: [
        MarkedText(l10n.sendTo(provider.title, model)),
        ...widget.data,
        const SizedBox(height: Space.s24),
        Text(
          l10n.providerTerms,
          style: AppText.sub.copyWith(color: AppTheme.of(context).ink2),
        ),
        if (_isInBackground(provider, model)) ...[
          const SizedBox(height: Space.s8),
          Text(
            l10n.googleKeepsText,
            style: AppText.sub.copyWith(color: AppTheme.of(context).ink2),
          ),
        ],
      ],
    );
  }

  Widget _waiting(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return StatusPage(
      preview: widget.preview,
      title: widget.waiting,
      text: widget.waitingText,
      footer: AppButton(
        l10n.cancel,
        kind: AppButtonKind.quiet,
        onTap: () => Navigator.maybePop(context),
      ),
      child: const WaitBar(),
    );
  }

  Widget _explanation(BuildContext context, _Problem problem) {
    final l10n = AppLocalizations.of(context);
    final (:provider, :model) = chosenAi(AppScope.of(context).store);
    // Neither the time nor a hidden app explains why such an answer is lost.
    final isInBackground = _isInBackground(provider, model);
    final (title, text) = switch (problem) {
      _Problem.noKey => (l10n.noKey, widget.noKeyText),
      _Problem.wrongKey => (l10n.wrongKey, l10n.wrongKeyText(provider.title)),
      _Problem.offline => (l10n.offline, l10n.offlineText),
      _Problem.connectionLost => (
        l10n.connectionLost,
        _wasHidden && !isInBackground
            ? l10n.connectionLostHidden
            : l10n.connectionLostText(provider.title),
      ),
      _Problem.limit => (l10n.limitReached, l10n.limitReachedText),
      _Problem.noAnswer => (l10n.noAnswer, l10n.noAnswerText),
      _Problem.brokenText when widget.writeStory != null => (
        l10n.brokenDialogue,
        l10n.brokenDialogueHelp,
      ),
      _Problem.brokenText => (l10n.brokenText, l10n.brokenTextHelp),
      _Problem.mixedSpeakers => (l10n.brokenDialogue, l10n.mixedSpeakersHelp),
      _Problem.unfitModel => (l10n.unfitModel, widget.unfitModelText(model)),
      _Problem.timedOut => (
        l10n.timedOut,
        widget.sendLessText ?? l10n.timedOutText,
      ),
      _Problem.nothingFound => (l10n.noWords, l10n.noWordsText),
      _Problem.noSpace => (l10n.noSpace, l10n.noSpaceText),
      _Problem.notSaved => (l10n.wordsNotSaved, null),
    };
    // A refused connection fails at once, and "0 s" would look like a mistake.
    final seconds = max(1, _waited.inSeconds);
    final isAnswered = _answer != null;
    AppButton button(String label, VoidCallback onTap) =>
        AppButton(label, work: true, onTap: onTap);
    AppButton quiet(String label, VoidCallback onTap) =>
        AppButton(label, kind: AppButtonKind.quiet, onTap: onTap);
    void again() => setState(() => _failure = null);
    final byHand = [
      if (widget.byHand case final byHand?) quiet(l10n.byHand, byHand),
    ];
    return StatusPage(
      preview: widget.preview,
      title: title,
      text: [
        ?text,
        if (problem == _Problem.connectionLost && !isInBackground)
          l10n.lostAfter(seconds ~/ 60, seconds % 60),
        if (isAnswered) l10n.wordsStayHere else ?widget.kept,
      ].join(' '),
      leading: NavButton(l10n.close, onTap: _close),
      footer: Column(
        children: switch (problem) {
          _Problem.noKey => [button(l10n.addKey, _openSettings), ...byHand],
          _Problem.wrongKey => [
            button(l10n.openAiSettings, _openSettings),
            quiet(l10n.tryAgain, again),
          ],
          _Problem.limit => [
            button(l10n.tryAgain, again),
            quiet(l10n.chooseModel, _chooseModel),
            ...byHand,
          ],
          _Problem.unfitModel => [
            button(l10n.chooseModel, _chooseModel),
            ...byHand,
          ],
          _Problem.nothingFound => [
            button(l10n.toPhotos, () => Navigator.pop(context)),
            ...byHand,
          ],
          _Problem.timedOut when widget.sendLessText != null => [
            button(l10n.toPhotos, () => Navigator.pop(context)),
            quiet(l10n.tryAgain, again),
          ],
          _Problem.brokenText || _Problem.mixedSpeakers => [
            button(l10n.tryAgain, again),
            if (widget.writeStory case final writeStory?)
              quiet(l10n.writeStory, writeStory),
          ],
          _Problem.offline ||
          _Problem.connectionLost ||
          _Problem.noAnswer ||
          _Problem.timedOut => [button(l10n.tryAgain, again)],
          _Problem.noSpace ||
          _Problem.notSaved => [button(l10n.tryAgain, _save)],
        },
      ),
    );
  }
}

/// The [task] in short and, after a tap, the [full] text that is sent.
class Instruction extends StatefulWidget {
  const Instruction(this.task, {super.key, required this.full});

  final String task;
  final String full;

  @override
  State<Instruction> createState() => _InstructionState();
}

class _InstructionState extends State<Instruction> {
  bool _isOpen = false;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(widget.task, style: AppText.body),
        AppButton(
          _isOpen ? l10n.showLess : l10n.showInFull,
          kind: AppButtonKind.quiet,
          onTap: () => setState(() => _isOpen = !_isOpen),
        ),
        if (_isOpen)
          Text.rich(
            // Always in English, whatever the language of the app is.
            TextSpan(text: widget.full, locale: const Locale('en')),
            textDirection: TextDirection.ltr,
            style: AppText.sub.copyWith(color: AppTheme.of(context).ink2),
          ),
      ],
    );
  }
}
