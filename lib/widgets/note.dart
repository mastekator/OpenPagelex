import 'package:flutter/widgets.dart';

import '../theme/theme.dart';
import 'app_icon.dart';
import 'measure_text.dart';

/// Colored plate with an icon, which moves above the text when the text is very large. The text is
/// smaller where a word of it would be split. Good news and failures are read aloud as soon as they
/// appear.
class Note extends StatelessWidget {
  const Note.good(this.text, {super.key}) : _icon = 'ok', lead = null;
  const Note.warning(this.text, {super.key}) : _icon = 'warn', lead = null;
  const Note.failure(String this.lead, this.text, {super.key}) : _icon = 'warn';
  const Note.calm(this.text, {super.key}) : _icon = 'calm', lead = null;

  const Note.book(this.text, {super.key}) : _icon = 'book', lead = null;

  /// On a colored card.
  const Note.toFix(String this.lead, this.text, {super.key}) : _icon = 'redo';

  /// In bold before the [text].
  final String? lead;
  final String text;
  final String _icon;

  @override
  Widget build(BuildContext context) {
    final c = AppTheme.of(context);
    final (color, background) = switch (_icon) {
      'ok' => (c.onGood, c.good),
      'warn' => (c.warn, c.warnSoft),
      'redo' => (c.ink, c.sheet),
      _ => (c.ink, c.linkSoft),
    };
    final icon = AppIcon(_icon, color: color);
    final isLarge = MediaQuery.textScalerOf(context).scale(1) > 1.6;
    return Semantics(
      container: true,
      liveRegion: _icon == 'ok' || _icon == 'warn' && lead != null,
      child: Container(
        padding: const EdgeInsets.all(Space.s12),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(Radii.work),
        ),
        child: LayoutBuilder(
          builder: (context, box) {
            final content = FittingText(
              text,
              lead: lead,
              style: AppText.sub.copyWith(color: color),
              width:
                  box.maxWidth -
                  (isLarge ? 0 : AppIcon.sizeOf(context) + Space.s8),
            );
            return isLarge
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
                  );
          },
        ),
      ),
    );
  }
}
