import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';

import '../ai/providers.dart';
import '../app_scope.dart';
import '../l10n/app_localizations.dart';
import '../theme/theme.dart';
import '../widgets/app_button.dart';
import '../widgets/app_page.dart';
import '../widgets/app_page_route.dart';
import '../widgets/language_list.dart';
import '../widgets/nav_bar.dart';
import '../widgets/try_save.dart';
import 'ai_settings.dart';
import 'language_settings.dart';

/// The languages are saved on the last step, so an interrupted first run starts again.
class FirstRun extends StatelessWidget {
  const FirstRun({super.key});

  // A tab view without tabs: an own screen stack that also handles the system "back".
  @override
  Widget build(BuildContext context) =>
      CupertinoTabView(builder: (_) => const _StartLanguage());
}

class _StartLanguage extends StatefulWidget {
  const _StartLanguage();

  @override
  State<_StartLanguage> createState() => _StartLanguageState();
}

class _StartLanguageState extends State<_StartLanguage> {
  String? _learning;

  /// Lives here and is changed by the next step, so that going back keeps it.
  final _hints = <String>[];

  void _next(String learning) {
    _hints.remove(learning);
    if (_hints.isEmpty) {
      final system = AppScope.of(context).languages
          .forTag(View.of(context).platformDispatcher.locale.toLanguageTag());
      if (system != null && system.code != learning) _hints.add(system.code);
    }
    Navigator.push(
      context,
      AppPageRoute<void>(
        builder: (_) => _StartHints(learning: learning, hints: _hints),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final learning = _learning;
    return AppPage(
      title: l10n.learningQuestion,
      work: true,
      navBar: false,
      footer: AppButton(
        l10n.next,
        work: true,
        onTap: learning == null ? null : () => _next(learning),
      ),
      children: [
        LanguageList(
          selected: learning,
          onPick: (code) => setState(() => _learning = code),
        ),
      ],
    );
  }
}

class _StartHints extends StatefulWidget {
  const _StartHints({required this.learning, required this.hints});

  final String learning;
  final List<String> hints;

  @override
  State<_StartHints> createState() => _StartHintsState();
}

class _StartHintsState extends State<_StartHints> {
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final hints = widget.hints;
    return AppPage(
      title: l10n.hintsQuestion,
      work: true,
      leading: NavButton.back(l10n.back),
      footer: AppButton(
        l10n.next,
        work: true,
        onTap: hints.isEmpty
            ? null
            : () => Navigator.push(
                context,
                AppPageRoute<void>(
                  builder: (_) =>
                      _StartKey(learning: widget.learning, hints: hints),
                ),
              ),
      ),
      children: [
        Text(
          l10n.hintsOrder,
          style: AppText.sub.copyWith(color: AppTheme.of(context).ink2),
        ),
        const SizedBox(height: Space.s12),
        if (hints.isNotEmpty)
          HintLanguageRows(
            codes: hints,
            onReorder: (codes) => setState(() => hints.setAll(0, codes)),
            // No question here: there are no translations to lose yet.
            onRemove: (language) => setState(() => hints.remove(language.code)),
          ),
        AddLanguageButton(
          taken: [widget.learning, ...hints],
          onPick: (code) {
            setState(() => hints.add(code));
            return true;
          },
        ),
      ],
    );
  }
}

/// Can be skipped. Saving the languages replaces the first run with the tabs.
class _StartKey extends StatelessWidget {
  const _StartKey({required this.learning, required this.hints});

  final String learning;
  final List<String> hints;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final store = AppScope.of(context).store;
    void finish() => trySave(
      context,
      () => store.setUpLanguages(learning: learning, hints: hints),
    );
    return AiForm(
      builder: (context, editor, form) {
        // An iPhone keeps the key even after the app was deleted.
        final hasSaved = editor.hasSaved ?? false;
        final isReady = hasSaved && !editor.hasNew;
        return AppPage(
          title: l10n.startKeyTitle,
          work: true,
          leading: NavButton.back(l10n.back),
          footer: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (isReady)
                AppButton(l10n.next, work: true, onTap: finish)
              else ...[
                editor.saveButton(onWorks: finish),
                AppButton(
                  l10n.skipForNow,
                  kind: AppButtonKind.quiet,
                  onTap: finish,
                ),
              ],
            ],
          ),
          children: [
            Text(
              !hasSaved
                  ? chosenAi(store).provider == AiProvider.google
                        ? l10n.startKeyIntro
                        : l10n.startKeyIntroPaid
                  : defaultTargetPlatform == TargetPlatform.iOS
                  ? l10n.startKeySavedIphone
                  : l10n.startKeySavedAndroid,
              style: AppText.body,
            ),
            const SizedBox(height: Space.s16),
            ...form,
            if (hasSaved) ...[
              const SizedBox(height: Space.s16),
              editor.deleteButton(text: l10n.deleteAiKeyText),
              const SizedBox(height: Space.s16),
            ] else
              const SizedBox(height: Space.s8),
            Text(
              hasSaved
                  ? keyStays(l10n)
                  : '${keyStays(l10n)} ${l10n.startKeyByHand}',
              style: AppText.foot.copyWith(color: AppTheme.of(context).ink2),
            ),
          ],
        );
      },
    );
  }
}
