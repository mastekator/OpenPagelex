import 'package:flutter/widgets.dart';

import '../theme/theme.dart';
import 'app_icon.dart';

/// Colored plate with an icon. Good news is read aloud as soon as it appears.
class Note extends StatelessWidget {
  const Note.good(this.text, {super.key}) : _good = true;
  const Note.warning(this.text, {super.key}) : _good = false;

  final String text;
  final bool _good;

  @override
  Widget build(BuildContext context) {
    final c = AppTheme.of(context);
    final color = _good ? c.onGood : c.warn;
    return Semantics(
      container: true,
      liveRegion: _good,
      child: Container(
        padding: const EdgeInsets.all(Space.s12),
        decoration: BoxDecoration(
          color: _good ? c.good : c.warnSoft,
          borderRadius: BorderRadius.circular(Radii.work),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: Space.s8,
          children: [
            AppIcon(_good ? 'ok' : 'warn', color: color),
            Expanded(
              child: Text(text, style: AppText.sub.copyWith(color: color)),
            ),
          ],
        ),
      ),
    );
  }
}
