import 'package:flutter/widgets.dart';

import '../app_scope.dart';
import '../data/languages.dart';
import '../data/models.dart';
import '../l10n/app_localizations.dart';
import '../theme/theme.dart';
import '../widgets/app_button.dart';
import '../widgets/app_page.dart';
import '../widgets/app_page_route.dart';
import '../widgets/dialogs.dart';
import '../widgets/language_list.dart';
import '../widgets/nav_bar.dart';
import '../widgets/row_group.dart';
import '../widgets/try_save.dart';

/// Opened only while there are no lessons; closes if one has appeared since.
class LearningLanguageScreen extends StatelessWidget {
  const LearningLanguageScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final store = AppScope.of(context).store;
    return ListenableBuilder(
      listenable: store,
      builder: (_, _) => AppPage(
        title: l10n.learning,
        work: true,
        leading: NavButton.back(l10n.settings),
        children: [
          LanguageList(
            selected: store.learningLanguage,
            hidden: store.hintLanguages,
            // A lesson may appear while this list stays open on its tab.
            onPick: (code) => store.canChangeLearningLanguage
                ? trySave(context, () => store.setLearningLanguage(code))
                : Navigator.pop(context),
          ),
        ],
      ),
    );
  }
}

class HintLanguagesScreen extends StatelessWidget {
  const HintLanguagesScreen({super.key});

  Future<void> _remove(BuildContext context, Language language) async {
    final l10n = AppLocalizations.of(context);
    final store = AppScope.of(context).store;
    final name = language.nameIn(l10n.localeName);
    final confirmed = await confirmDelete(
      context,
      title: l10n.removeQuestion(name),
      text: l10n.removeText(name),
      action: l10n.remove,
    );
    if (!confirmed || !context.mounted) return;
    trySave(context, () => store.removeHintLanguage(language.code));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final store = AppScope.of(context).store;
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final hints = store.hintLanguages;
        return AppPage(
          title: l10n.translations,
          work: true,
          leading: NavButton.back(l10n.settings),
          children: [
            HintLanguageRows(
              codes: hints,
              onReorder: (codes) =>
                  trySave(context, () => store.reorderHintLanguages(codes)),
              onRemove: (language) => _remove(context, language),
            ),
            const SizedBox(height: Space.s8),
            Text(
              l10n.hintsNote,
              style: AppText.foot.copyWith(color: AppTheme.of(context).ink2),
            ),
            AddLanguageButton(
              taken: [?store.learningLanguage, ...hints],
              onPick: (code) =>
                  trySave(context, () => store.addHintLanguage(code)),
            ),
          ],
        );
      },
    );
  }
}

/// Opens the list of languages that are not [taken] yet.
class AddLanguageButton extends StatelessWidget {
  const AddLanguageButton({
    super.key,
    required this.taken,
    required this.onPick,
  });

  final List<String> taken;

  /// Returns whether it worked. If not, the list stays open.
  final bool Function(String code) onPick;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AppButton(
      l10n.addLanguage,
      kind: AppButtonKind.quiet,
      icon: 'plus',
      onTap: () => Navigator.push(
        context,
        AppPageRoute<void>(
          builder: (context) => AppPage(
            title: l10n.addLanguage,
            work: true,
            leading: NavButton(
              l10n.cancel,
              onTap: () => Navigator.maybePop(context),
            ),
            children: [
              LanguageList(
                hidden: taken,
                onPick: (code) {
                  // A second tap while the screen is closing must not add another one.
                  if (!ModalRoute.of(context)!.isCurrent) return;
                  if (onPick(code)) Navigator.pop(context);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class AppLanguageScreen extends StatelessWidget {
  const AppLanguageScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final AppScopeData(:store, :languages) = AppScope.of(context);
    return ListenableBuilder(
      listenable: store,
      builder: (_, _) => AppPage(
        title: l10n.appLanguage,
        work: true,
        leading: NavButton.back(l10n.settings),
        children: [
          RowGroup(
            children: [
              for (final code in [
                null,
                for (final locale in AppLocalizations.supportedLocales)
                  locale.languageCode,
              ])
                AppRow(
                  code == null ? l10n.asInSystem : languages[code].label,
                  selected: code == store.setting(Setting.interfaceLanguage),
                  onTap: () => trySave(
                    context,
                    () => store.setSetting(Setting.interfaceLanguage, code),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
