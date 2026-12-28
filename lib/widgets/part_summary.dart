import 'package:flutter/widgets.dart';

import '../app_scope.dart';
import '../data/models.dart';
import '../l10n/app_localizations.dart';
import '../theme/theme.dart';
import 'app_icon.dart';
import 'language_text.dart';
import 'number_drop.dart';

String lengthName(AppLocalizations l10n, TextLength length) => switch (length) {
  TextLength.short => l10n.shortText,
  TextLength.medium => l10n.mediumText,
};

String kindName(AppLocalizations l10n, TextKind kind) => switch (kind) {
  TextKind.story => l10n.story,
  TextKind.dialogue => l10n.dialogue,
};

/// A saved part of a series: its number in a drop, its title and which part of the story it is.
class PartSummary extends StatelessWidget {
  const PartSummary(this.text, {super.key, this.isNext = false});

  final LessonText text;

  /// The way here from the part before, not a row of the list.
  final bool isNext;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final AppScopeData(:store, :languages) = AppScope.of(context);
    final c = AppTheme.of(context);
    final sub = AppText.sub.copyWith(color: c.ink2);
    final (series: _, :number, :count) = text.part!;
    // In very large text the words need the whole width.
    final isLarge = MediaQuery.textScalerOf(context).scale(1) > 1.6;
    return Row(
      spacing: Space.s12,
      children: [
        if (!isLarge) NumberDrop(number),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (isNext) Text(l10n.nextPart(number, count), style: sub),
              LanguageText(
                text.name,
                languages[store.learningLanguage!],
                style: AppText.wordM,
              ),
              if (!isNext)
                Text(
                  '${l10n.kindPart(kindName(l10n, text.kind), number, count)}\n'
                  '${l10n.partWords(text.used, text.total)}',
                  style: sub,
                ),
            ],
          ),
        ),
        if (isNext && !isLarge) AppIcon('chevron_right', color: c.ink2),
      ],
    );
  }
}
