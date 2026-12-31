import 'package:flutter/widgets.dart';

import '../app_scope.dart';
import '../l10n/app_localizations.dart';
import '../speech/speech.dart';
import 'nav_bar.dart';
import 'voice_reason.dart';

/// Reads [text] of the learning language aloud. Show it only if [AppScopeData.hasVoice] is true,
/// or [AppScopeData.hasSystemVoice] for a word without an [itemId].
class SpeakButton extends StatefulWidget {
  const SpeakButton(
    this.text, {
    super.key,
    this.itemId,
    this.color,
    this.reasonUnder,
    this.tappedIn,
    this.onQuestion,
  }) : assert((tappedIn == null) == (onQuestion == null));

  final String text;

  /// See [Speech.speak].
  final int? itemId;

  /// Of the icon on a colored panel.
  final Color? color;

  /// See [VoiceReason.card].
  final BuildContext? reasonUnder;

  /// See [Speech.speak].
  final TappedIn? tappedIn;

  /// Asks the user after [SpeechResult.needsAnswer]. Null is no answer: the phone reads the word.
  final Future<bool?> Function()? onQuestion;

  @override
  State<SpeakButton> createState() => SpeakButtonState();
}

class SpeakButtonState extends State<SpeakButton> {
  /// Whether the cloud voice keeps the user waiting.
  bool _isWaiting = false;

  /// Why the word was not heard the last time.
  Widget? _reason;

  /// Whether the user asked for the word that is being read. Only then a failure is shown.
  bool _isAsked = false;

  /// The word that is being read or waited for.
  Future<void>? _reading;

  /// Completes when the word is no longer read.
  Future<void> tap() {
    // The word would start once more after the sound of the answer.
    AppScope.of(context).sounds.cancel();
    return speak(isAsked: true);
  }

  /// The same as a tap, but if it is not [isAsked] for by the user, a failure is only silence, and
  /// so is the word in the silent mode of the phone.
  Future<void> speak({required bool isAsked}) {
    // Otherwise the voice would get its 4 seconds again.
    if (!_isWaiting) return _reading = _read(isAsked: isAsked);
    if (isAsked) {
      _isAsked = true;
      AppScope.of(context).speech.ask();
    }
    return _reading!;
  }

  Future<void> _read({required bool isAsked, bool isByPhone = false}) async {
    _isAsked = isAsked;
    final route = ModalRoute.of(context);
    final result = await AppScope.of(context).speech.speak(
      widget.text,
      isAsked: isAsked,
      itemId: widget.itemId,
      owner: route,
      tappedIn: widget.tappedIn,
      isByPhone: isByPhone,
      onWait: (isWaiting) {
        if (mounted) setState(() => _isWaiting = isWaiting);
      },
    );
    if (!mounted) return;
    setState(() {
      _isWaiting = false;
      _reason = switch (result) {
        SpeechResult.spoken ||
        SpeechResult.interrupted ||
        SpeechResult.needsAnswer => null,
        _ when !_isAsked => null,
        _ => VoiceReason(
          result,
          key: UniqueKey(),
          word: widget.text,
          isBelow: widget.reasonUnder != null,
          card: widget.reasonUnder,
          onDone: () => setState(() => _reason = null),
        ),
      };
    });
    // The question of a quick first tap may be open already, or the panel is closing.
    if (result != SpeechResult.needsAnswer || !route!.isCurrent) return;
    final answer = await widget.onQuestion!();
    if (!mounted || !route.isCurrent) return;
    return _read(isAsked: isAsked, isByPhone: answer == null);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Stack(
      fit: StackFit.passthrough,
      children: [
        NavButton.icon(
          'say',
          _isWaiting
              ? l10n.loadingWord(widget.text)
              : l10n.speakWord(widget.text),
          color: widget.color,
          isWaiting: _isWaiting,
          onTap: tap,
        ),
        if (_reason case final reason?) Positioned.fill(child: reason),
      ],
    );
  }
}
