import 'package:flutter/widgets.dart';

import '../theme/theme.dart';
import 'app_icon.dart';

/// Colored plate with an icon, which moves above the text when the text is very large. Good news
/// and failures are read aloud as soon as they appear.
class Note extends StatelessWidget {
  const Note.good(this.text, {super.key}) : _icon = 'ok', failure = null;
  const Note.warning(this.text, {super.key}) : _icon = 'warn', failure = null;
  const Note.failure(String this.failure, this.text, {super.key})
    : _icon = 'warn';
  const Note.calm(this.text, {super.key}) : _icon = 'calm', failure = null;

  const Note.book(this.text, {super.key}) : _icon = 'book', failure = null;

  /// What has happened, in bold before the [text].
  final String? failure;
  final String text;
  final String _icon;

  @override
  Widget build(BuildContext context) {
    final c = AppTheme.of(context);
    final (color, background) = switch (_icon) {
      'ok' => (c.onGood, c.good),
      'warn' => (c.warn, c.warnSoft),
      _ => (c.ink, c.linkSoft),
    };
    final icon = AppIcon(_icon, color: color);
    final content = Text.rich(
      TextSpan(
        children: [
          if (failure case final failure?)
            TextSpan(
              text: '$failure ',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          TextSpan(text: text),
        ],
      ),
      style: AppText.sub.copyWith(color: color),
    );
    return Semantics(
      container: true,
      liveRegion: _icon == 'ok' || failure != null,
      child: Container(
        padding: const EdgeInsets.all(Space.s12),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(Radii.work),
        ),
        child: MediaQuery.textScalerOf(context).scale(1) > 1.6
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: Space.s8,
                children: [icon, content],
              )
            : Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: Space.s8,
                children: [
                  icon,
                  Expanded(child: content),
                ],
              ),
      ),
    );
  }
}
