import 'dart:async';
import 'dart:math';
import 'dart:ui';

import 'package:flutter/widgets.dart';

import '../app_scope.dart';
import '../ink/ink_body.dart';
import '../ink/ink_motion.dart';
import '../l10n/app_localizations.dart';
import '../speech/speech.dart';
import '../theme/theme.dart';
import '../widgets/app_button.dart';
import '../widgets/app_card.dart';
import '../widgets/app_icon.dart';
import '../widgets/date_text.dart';
import '../widgets/measure_text.dart';
import '../widgets/nav_bar.dart';
import '../widgets/waiting_ink.dart';
import 'texts_consent.dart';

/// The recording of a text is being prepared, or why it is not the cloud voice that reads, or why
/// nobody does.
class TextVoiceCard extends StatefulWidget {
  /// Give it a key with the [failure]: only a new card is read aloud.
  const TextVoiceCard({
    super.key,
    required this.failure,
    required this.onPhone,
    required this.onCancel,
    required this.onHide,
    required this.onSettings,
  });

  /// Null while the recording is being prepared.
  final CloudFailure? failure;
  final VoidCallback onPhone, onCancel, onHide, onSettings;

  @override
  State<TextVoiceCard> createState() => _TextVoiceCardState();
}

/// What has happened and what comes next. The second text may have [FittingText.iconMark].
({String title, String text}) _wordsOf(
  BuildContext context,
  CloudFailure? failure,
) {
  final l10n = AppLocalizations.of(context);
  if (failure == null) {
    return (title: l10n.preparingRecording, text: l10n.preparingRecordingText);
  }
  final CloudFailure(:reason, :at) = failure;
  String nextTry() => timeText(context, at.add(Speech.limitPause));
  const button = FittingText.iconMark;
  final hasPhone = AppScope.of(context).hasSystemVoice ?? false;
  return (
    title: l10n.textNotRead(reason.name),
    text: switch (reason) {
      SpeechResult.noSpace => l10n.googleReadsOnce,
      SpeechResult.limit when hasPhone =>
        '${l10n.phoneReads} ${l10n.tryGoogleAfter(nextTry())}',
      _ when hasPhone => l10n.phoneReads,
      SpeechResult.limit => l10n.pressAgainAfter(button, nextTry()),
      SpeechResult.noNetwork => l10n.connectAndPress(button),
      SpeechResult.wrongKey || SpeechResult.unfitModel => '',
      _ => l10n.pressAgain(button),
    },
  );
}

/// How long a screen reader needs for the card about [failure]. The system does not tell when it
/// has finished, so this is a guess by the number of letters.
Duration timeToAnnounce(BuildContext context, CloudFailure failure) {
  final (:title, :text) = _wordsOf(context, failure);
  final time = Duration(milliseconds: 500 + 70 * (title.length + text.length));
  const longest = Duration(seconds: 8);
  return time < longest ? time : longest;
}

class _TextVoiceCardState extends State<TextVoiceCard> {
  /// Reads the card aloud. Not all the time: it would be read again whenever a panel over it
  /// closes.
  bool _isNews = true;
  late final Timer _news;

  @override
  void initState() {
    super.initState();
    _news = Timer(
      const Duration(seconds: 2),
      () => setState(() => _isNews = false),
    );
  }

  @override
  void dispose() {
    _news.cancel();
    super.dispose();
  }

  /// The words are a node of their own: the buttons are not read together with them.
  Widget _aloud(Widget child) =>
      Semantics(container: true, liveRegion: _isNews, child: child);

  Widget _waiting() {
    final l10n = AppLocalizations.of(context);
    final (:title, :text) = _wordsOf(context, null);
    final cancel = OutlinedAppButton(l10n.cancel, onTap: widget.onCancel);
    return AppCard(
      child: LayoutBuilder(
        builder: (context, box) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _aloud(
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: Space.s4,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: Space.s8,
                    children: [
                      const _VoiceDrop(),
                      Expanded(
                        child: FittingText(
                          title,
                          style: AppText.headline,
                          width:
                              box.maxWidth -
                              _VoiceDrop.sizeOf(context) -
                              Space.s8,
                        ),
                      ),
                    ],
                  ),
                  FittingText(
                    text,
                    style: AppText.sub.copyWith(
                      color: AppTheme.of(context).ink2,
                    ),
                    width: box.maxWidth,
                  ),
                ],
              ),
            ),
            const SizedBox(height: Space.s12),
            if (AppScope.of(context).hasSystemVoice ?? false)
              ButtonPair(
                labels: [l10n.usePhoneVoice, l10n.cancel],
                style: AppText.headline,
                canStack: true,
                shares: const [17, 10],
                children: [
                  OutlinedAppButton(l10n.usePhoneVoice, onTap: widget.onPhone),
                  cancel,
                ],
              )
            else
              cancel,
          ],
        ),
      ),
    );
  }

  Widget _failed(CloudFailure failure) {
    final l10n = AppLocalizations.of(context);
    final c = AppTheme.of(context);
    final (:title, :text) = _wordsOf(context, failure);
    final isLarge = MediaQuery.textScalerOf(context).scale(1) > 1.6;
    final icon = AppIcon('warn', color: c.warn);
    final hide = NavButton.icon(
      'close',
      l10n.hideMessage,
      color: c.warn,
      onTap: widget.onHide,
    );
    final words = LayoutBuilder(
      builder: (context, box) => _aloud(
        FittingText(
          text,
          lead: title,
          icon: readTextIcon(l10n),
          iconColor: c.warn,
          style: AppText.sub.copyWith(color: c.warn),
          width: box.maxWidth,
        ),
      ),
    );
    return Container(
      padding: const EdgeInsetsDirectional.fromSTEB(
        Space.s16,
        Space.s8,
        Space.s4,
        Space.s8,
      ),
      decoration: BoxDecoration(
        color: c.warnSoft,
        borderRadius: Radii.blobbyCard,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (isLarge) ...[
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [icon, hide],
            ),
            Padding(
              padding: const EdgeInsetsDirectional.only(end: Space.s12),
              child: words,
            ),
          ] else
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // In line with the cross.
                SizedBox(
                  height: Sizes.touch,
                  child: Center(child: icon),
                ),
                const SizedBox(width: Space.s8),
                Expanded(
                  child: Container(
                    constraints: const BoxConstraints(minHeight: Sizes.touch),
                    alignment: AlignmentDirectional.centerStart,
                    child: words,
                  ),
                ),
                hide,
              ],
            ),
          if (failure.reason == SpeechResult.wrongKey ||
              failure.reason == SpeechResult.unfitModel)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: Space.s12),
              child: AppButton(
                l10n.openVoiceScreen,
                kind: AppButtonKind.quiet,
                colors: (face: c.warnSoft, text: c.warn),
                onTap: widget.onSettings,
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => switch (widget.failure) {
    null => _waiting(),
    final failure => _failed(failure),
  };
}

/// A drop of ink that jumps as if it were talking. With reduced motion it changes its brightness.
class _VoiceDrop extends StatefulWidget {
  const _VoiceDrop();

  static double sizeOf(BuildContext context) => min(
    Sizes.voiceDropMax,
    MediaQuery.textScalerOf(context).scale(Sizes.voiceDrop),
  );

  @override
  State<_VoiceDrop> createState() => _VoiceDropState();
}

class _VoiceDropState extends State<_VoiceDrop>
    with TickerProviderStateMixin, WaitingInk {
  @override
  final _Talk ink = _Talk();

  @override
  double get dim => Motion.dimRing;

  @override
  Widget build(BuildContext context) {
    final c = AppTheme.of(context);
    return RepaintBoundary(
      child: CustomPaint(
        size: Size.square(_VoiceDrop.sizeOf(context)),
        painter: _DropPainter(
          ink,
          c.brightness == Brightness.dark ? c.spark : c.blot,
          brightness,
          repaint,
        ),
      ),
    );
  }
}

class _Talk extends InkMotion {
  static final _round = Motion.talk.inMilliseconds / 1000;

  /// How much of the round has passed.
  double _share = 0;

  /// How high the drop is, and its width and height.
  ({double up, Size shape}) get pose {
    const rest = (0.0, Size(1, 1));
    const poses = [
      rest,
      (Motion.talkHop, Motion.talkUp),
      (0.0, Motion.talkDown),
      rest,
    ];
    final move = _share ~/ Motion.talkMove;
    if (move >= poses.length - 1) return (up: rest.$1, shape: rest.$2);
    final t = Motion.ease.transform(_share / Motion.talkMove - move);
    final (from, to) = (poses[move], poses[move + 1]);
    return (
      up: lerpDouble(from.$1, to.$1, t)!,
      shape: Size.lerp(from.$2, to.$2, t)!,
    );
  }

  @override
  bool get busy => true;

  @override
  void step() => _share = (_share + inkStep / _round) % 1;
}

class _DropPainter extends CustomPainter {
  _DropPainter(this.ink, this.color, this.brightness, Listenable repaint)
    : super(repaint: repaint);

  final _Talk ink;
  final Color color;
  final Animation<double> brightness;

  /// In a square of 24.
  static final _drop = Path()
    ..moveTo(12, 2)
    ..cubicTo(16, 7, 20, 10, 20, 15)
    ..arcToPoint(const Offset(4, 15), radius: const Radius.elliptical(8, 7.5))
    ..cubicTo(4, 10, 8, 7, 12, 2)
    ..close();

  @override
  void paint(Canvas canvas, Size size) {
    final (:up, :shape) = ink.pose;
    canvas
      ..translate(size.width / 2, size.height / 2 - up)
      ..scale(shape.width * size.width / 24, shape.height * size.height / 24)
      ..translate(-12, -12)
      ..drawPath(
        _drop,
        Paint()..color = color.withValues(alpha: color.a * brightness.value),
      );
  }

  @override
  bool shouldRepaint(_DropPainter old) => color != old.color;
}
