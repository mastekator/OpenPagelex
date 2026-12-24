import 'package:flutter/widgets.dart';

import '../app_scope.dart';
import '../data/models.dart';
import '../l10n/app_localizations.dart';
import '../theme/theme.dart';
import '../widgets/app_page.dart';
import '../widgets/language_text.dart';
import '../widgets/nav_bar.dart';
import '../widgets/note.dart';
import '../widgets/row_group.dart';

/// The words the AI has found, as they are in the draft.
class CheckScreen extends StatefulWidget {
  const CheckScreen(this.draftId, {super.key});

  final int draftId;

  @override
  State<CheckScreen> createState() => _CheckScreenState();
}

class _CheckScreenState extends State<CheckScreen> {
  late final _store = AppScope.of(context).store;
  late final WordsAnswer _answer = _store.draftWords(widget.draftId)!;

  /// Words for a lesson that is already there do not rename it.
  late final String _title =
      _store
          .drafts()
          .firstWhere((draft) => draft.id == widget.draftId)
          .lesson
          ?.title ??
      _answer.title;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AppPage(
      title: l10n.checkWords,
      work: true,
      leading: NavButton(l10n.close, onTap: () => Navigator.maybePop(context)),
      children: [
        if (!_answer.isComplete) ...[
          Note.warning(l10n.notAllFound),
          const SizedBox(height: Space.s16),
        ],
        if (_title.isNotEmpty)
          RowGroup(children: [AppRow(l10n.lessonName, subtitle: _title)]),
        GroupTitle(l10n.wordCount(_answer.words.length)),
        RowGroup(
          children: [
            for (final word in _answer.words)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: Space.s12),
                child: MergeSemantics(
                  child: WordSummary(word, style: AppText.answer),
                ),
              ),
          ],
        ),
      ],
    );
  }
}
