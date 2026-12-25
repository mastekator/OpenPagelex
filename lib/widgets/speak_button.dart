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
  });

  final String text;

  /// See [Speech.speak].
  final int? itemId;

  /// Of the icon on a colored panel.
  final Color? color;

  /// See [VoiceReason.card].
  final BuildContext? reasonUnder;

  @override
  State<SpeakButton> createState() => _SpeakButtonState();
}

class _SpeakButtonState extends State<SpeakButton> {
  /// Whether the cloud voice keeps the user waiting.
  bool _isWaiting = false;

  /// Why the word was not heard the last time.
  Widget? _reason;

  Future<void> _speak() async {
    // Otherwise the voice would get its 4 seconds again.
    if (_isWaiting) return;
    final result = await AppScope.of(context).speech.speak(
      widget.text,
      itemId: widget.itemId,
      owner: ModalRoute.of(context),
      onWait: (isWaiting) {
        if (mounted) setState(() => _isWaiting = isWaiting);
      },
    );
    if (!mounted) return;
    setState(() {
      _isWaiting = false;
      _reason = switch (result) {
        SpeechResult.spoken || SpeechResult.interrupted => null,
        _ => VoiceReason(
          result,
          key: UniqueKey(),
          isBelow: widget.reasonUnder != null,
          card: widget.reasonUnder,
          onDone: () => setState(() => _reason = null),
        ),
      };
    });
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
          onTap: _speak,
        ),
        if (_reason case final reason?) Positioned.fill(child: reason),
      ],
    );
  }
}
