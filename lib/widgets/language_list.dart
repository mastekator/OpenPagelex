import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

import '../app_scope.dart';
import '../data/languages.dart';
import '../l10n/app_localizations.dart';
import '../theme/theme.dart';
import 'app_field.dart';
import 'app_icon.dart';
import 'nav_bar.dart';
import 'row_group.dart';

/// Searchable list of all languages except [hidden].
class LanguageList extends StatefulWidget {
  const LanguageList({
    super.key,
    this.selected,
    this.hidden = const [],
    required this.onPick,
  });

  final String? selected;
  final List<String> hidden;
  final ValueChanged<String> onPick;

  @override
  State<LanguageList> createState() => _LanguageListState();
}

class _LanguageListState extends State<LanguageList> {
  final _query = TextEditingController();

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final languages = AppScope.of(context).languages;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Space.s8,
      children: [
        AppField(
          label: l10n.searchLanguages,
          showLabel: false,
          placeholder: l10n.nameOrCode,
          controller: _query,
          autocorrect: false,
          singleLine: true,
        ),
        ListenableBuilder(
          listenable: _query,
          builder: (context, _) {
            final found = [
              for (final language in languages.search(_query.text))
                if (!widget.hidden.contains(language.code)) language,
            ];
            if (found.isEmpty) {
              return Semantics(
                liveRegion: true,
                child: Text(
                  l10n.nothingFound,
                  style: AppText.sub.copyWith(color: AppTheme.of(context).ink2),
                ),
              );
            }
            return RowGroup(
              children: [
                for (final language in found)
                  AppRow(
                    language.label,
                    key: ValueKey(language.code),
                    value: language.code,
                    selected: language.code == widget.selected,
                    onTap: () => widget.onPick(language.code),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

/// Chosen hint languages: drag to reorder, the last one cannot be removed.
class HintLanguageRows extends StatelessWidget {
  const HintLanguageRows({
    super.key,
    required this.codes,
    required this.onReorder,
    required this.onRemove,
  });

  final List<String> codes;

  /// Gets all codes in the new order.
  final ValueChanged<List<String>> onReorder;
  final ValueChanged<Language> onRemove;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final languages = AppScope.of(context).languages;
    return RowSurface(
      child: ReorderableList(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: codes.length,
        onReorderItem: (from, to) {
          final next = [...codes];
          next.insert(to, next.removeAt(from));
          onReorder(next);
        },
        proxyDecorator: (row, _, _) => LiftedRow(child: row),
        itemBuilder: (context, i) {
          final language = languages[codes[i]];
          return Column(
            key: ValueKey(language.code),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (i > 0) const Hairline(),
              AppRow(
                language.label,
                subtitle: i == 0 ? l10n.mainHint : null,
                strong: true,
                trailing: codes.length == 1
                    ? null
                    : Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          NavButton.icon(
                            'bin',
                            l10n.removeLanguage(
                              language.nameIn(l10n.localeName),
                            ),
                            onTap: () => onRemove(language),
                          ),
                          _DragHandle(i),
                        ],
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Lifts the row [index] of the enclosing [ReorderableList].
class _DragHandle extends StatelessWidget {
  const _DragHandle(this.index);

  final int index;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    return MediaQuery(
      // With an equal threshold the page sometimes scrolls before the row lifts.
      data: media.copyWith(
        gestureSettings: DeviceGestureSettings(
          touchSlop: (media.gestureSettings.touchSlop ?? kTouchSlop) / 2,
        ),
      ),
      child: ReorderableDragStartListener(
        index: index,
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minWidth: Sizes.touch,
            minHeight: Sizes.touch,
          ),
          child: Center(
            widthFactor: 1,
            heightFactor: 1,
            child: AppIcon('drag', color: AppTheme.of(context).ink2),
          ),
        ),
      ),
    );
  }
}
