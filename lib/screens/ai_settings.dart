import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';

import '../ai/providers.dart';
import '../app_scope.dart';
import '../data/models.dart';
import '../l10n/app_localizations.dart';
import '../open_url.dart';
import '../theme/theme.dart';
import '../widgets/app_button.dart';
import '../widgets/app_page.dart';
import '../widgets/dialogs.dart';
import '../widgets/key_editor.dart';
import '../widgets/nav_bar.dart';
import '../widgets/note.dart';
import '../widgets/row_group.dart';

class AiSettingsScreen extends StatelessWidget {
  const AiSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AiForm(
      builder: (context, editor, form) => AppPage(
        title: l10n.aiTitle,
        work: true,
        leading: NavButton.back(l10n.settings),
        footer: editor.hasSaved ?? true ? null : editor.saveButton(),
        children: [
          ...form,
          const SizedBox(height: Space.s16),
          if (editor.hasSaved ?? false) ...[
            ...editor.savedButtons(deleteText: l10n.deleteAiKeyText),
            const SizedBox(height: Space.s16),
          ],
          Text(
            keyStays(l10n),
            style: AppText.foot.copyWith(color: AppTheme.of(context).ink2),
          ),
        ],
      ),
    );
  }
}

/// Where the phone keeps the keys.
String keyStays(AppLocalizations l10n) =>
    defaultTargetPlatform == TargetPlatform.iOS
    ? l10n.keyStaysIphone
    : l10n.keyStaysAndroid;

/// Provider, model and key for photos and texts. [builder] puts the form and the buttons of the
/// key on a page.
class AiForm extends StatelessWidget {
  const AiForm({super.key, required this.builder});

  final Widget Function(
    BuildContext context,
    KeyEditorState editor,
    List<Widget> form,
  )
  builder;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final store = AppScope.of(context).store;
    void open(Widget screen) => Navigator.push(
      context,
      CupertinoPageRoute<void>(builder: (_) => screen),
    );
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final (:provider, :model) = chosenAi(store);
        final isGoogle = provider == AiProvider.google;
        return KeyEditor(
          key: ValueKey(provider),
          provider: provider,
          slot: provider.keySlot,
          label: isGoogle ? l10n.googleKey : l10n.apiKey,
          builder: (context, editor) => builder(context, editor, [
            RowGroup(
              children: [
                AppRow(
                  l10n.provider,
                  value: provider.title,
                  onTap: () => open(const _ProviderScreen()),
                ),
                AppRow(
                  l10n.model,
                  value: model,
                  onTap: () => open(const _ModelScreen()),
                ),
              ],
            ),
            const SizedBox(height: Space.s16),
            editor.field,
            if (isGoogle) ...[
              const SizedBox(height: Space.s8),
              Note.warning(l10n.googleFreeNotice),
              const SizedBox(height: Space.s8),
              RowGroup(
                children: [
                  AppRow(
                    l10n.whereFreeKey,
                    icon: 'find',
                    onTap: () => open(const FreeKeyScreen()),
                  ),
                ],
              ),
            ],
          ]),
        );
      },
    );
  }
}

class _ProviderScreen extends StatelessWidget {
  const _ProviderScreen();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return _ChoiceScreen(
      title: l10n.provider,
      setting: Setting.provider,
      selected: chosenAi(AppScope.of(context).store).provider.name,
      choices: {
        for (final provider in AiProvider.values)
          provider.name: (
            title: provider.title,
            subtitle: provider == AiProvider.google
                ? l10n.freeKeyEnough
                : l10n.needsKey(provider.title),
          ),
      },
    );
  }
}

class _ModelScreen extends StatelessWidget {
  const _ModelScreen();

  @override
  Widget build(BuildContext context) {
    final (:provider, :model) = chosenAi(AppScope.of(context).store);
    return _ChoiceScreen(
      title: AppLocalizations.of(context).model,
      setting: Setting.model,
      selected: model,
      choices: {
        for (final model in provider.models)
          model: (title: model, subtitle: null),
      },
    );
  }
}

/// A tap saves the choice and closes the screen.
class _ChoiceScreen extends StatelessWidget {
  const _ChoiceScreen({
    required this.title,
    required this.setting,
    required this.selected,
    required this.choices,
  });

  final String title;
  final Setting setting;
  final String selected;
  final Map<String, ({String title, String? subtitle})> choices;

  @override
  Widget build(BuildContext context) => AppPage(
    title: title,
    work: true,
    leading: NavButton.back(AppLocalizations.of(context).back),
    children: [
      RowGroup(
        children: [
          for (final MapEntry(key: value, value: choice) in choices.entries)
            AppRow(
              choice.title,
              subtitle: choice.subtitle,
              selected: value == selected,
              onTap: () {
                // A second tap while the screen is closing must not close another one.
                if (!ModalRoute.of(context)!.isCurrent) return;
                AppScope.of(context).store.setSetting(setting, value);
                Navigator.pop(context);
              },
            ),
        ],
      ),
    ],
  );
}

class FreeKeyScreen extends StatelessWidget {
  const FreeKeyScreen({super.key});

  static const _address = 'aistudio.google.com/apikey';

  Future<void> _open(BuildContext context) async {
    if (await openUrl('https://$_address') || !context.mounted) return;
    final l10n = AppLocalizations.of(context);
    await showAppAlert<void>(
      context,
      title: l10n.pageNotOpened,
      text: l10n.openYourself(_address),
      buttons: (context) => [
        AppButton(
          l10n.ok,
          kind: AppButtonKind.quiet,
          onTap: () => Navigator.pop(context),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final steps = [l10n.freeKeyStep1, l10n.freeKeyStep2, l10n.freeKeyStep3];
    return AppPage(
      title: l10n.freeKeyTitle,
      work: true,
      leading: NavButton.back(l10n.back),
      footer: AppButton(
        l10n.openAiStudio,
        icon: 'out',
        work: true,
        onTap: () => _open(context),
      ),
      children: [
        Text(l10n.freeKeyIntro, style: AppText.body),
        for (final (i, step) in steps.indexed)
          Padding(
            padding: const EdgeInsets.only(top: Space.s8),
            child: MergeSemantics(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: Space.s8,
                children: [
                  Text('${i + 1}.', style: AppText.body),
                  Expanded(
                    child: Text.rich(
                      TextSpan(
                        children: [
                          for (final (j, part) in step.split('*').indexed)
                            TextSpan(
                              text: part,
                              style: j.isOdd ? AppText.headline : null,
                            ),
                        ],
                      ),
                      style: AppText.body,
                    ),
                  ),
                ],
              ),
            ),
          ),
        const SizedBox(height: Space.s16),
        Note.warning(l10n.googleFreeNotice),
        const SizedBox(height: Space.s8),
        Text(
          l10n.freeKeyLimit,
          style: AppText.foot.copyWith(color: AppTheme.of(context).ink2),
        ),
      ],
    );
  }
}
