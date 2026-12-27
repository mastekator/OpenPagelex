import 'dart:async';

import 'package:flutter/cupertino.dart';

import '../ai/ai_client.dart';
import '../ai/model_list.dart';
import '../ai/providers.dart';
import '../app_scope.dart';
import '../data/models.dart';
import '../l10n/app_localizations.dart';
import '../speech/voice_request.dart';
import '../theme/theme.dart';
import '../widgets/app_button.dart';
import '../widgets/app_field.dart';
import '../widgets/app_page.dart';
import '../widgets/nav_bar.dart';
import '../widgets/note.dart';
import '../widgets/row_group.dart';
import '../widgets/try_save.dart';
import '../widgets/wait_ring.dart';

/// The model for photos and texts or for the cloud voice: recommended ones, then everything the
/// provider has. A tap saves the choice and closes the screen.
class ModelScreen extends StatefulWidget {
  const ModelScreen({super.key, this.isVoice = false});

  final bool isVoice;

  @override
  State<ModelScreen> createState() => _ModelScreenState();
}

class _ModelScreenState extends State<ModelScreen> {
  /// With more rows there is a search field.
  static const _maxWithoutSearch = 20;

  final _cancel = Completer<void>();
  final _query = TextEditingController();

  /// Both are null while the list is loading.
  ModelList? _list;
  AiFailure? _failure;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    _cancel.complete();
    _query.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (!mounted) return;
    final AppScopeData(:store, :ai, :speech) = AppScope.of(context);
    ModelList? list;
    AiFailure? failure;
    try {
      list = widget.isVoice
          ? await speech.listCloudModels(cancel: _cancel.future)
          : await ai.listModels(
              chosenAi(store).provider,
              cancel: _cancel.future,
            );
    } on AiException catch (error) {
      failure = error.failure;
    }
    if (!mounted) return;
    setState(() {
      _list = list;
      _failure = failure;
    });
  }

  void _retry() {
    setState(() => _failure = null);
    unawaited(_load());
  }

  void _choose(String model) {
    // A second tap while the screen is closing must not close another one.
    if (!ModalRoute.of(context)!.isCurrent) return;
    final store = AppScope.of(context).store;
    final setting = widget.isVoice ? Setting.voiceModel : Setting.model;
    if (trySave(context, () => store.setSetting(setting, model))) {
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final AppScopeData(:store, :speech) = AppScope.of(context);
    final ai = chosenAi(store);
    final (provider, models, model) = widget.isVoice
        ? (voiceCompany, voiceModels, speech.cloudModel)
        : (ai.provider.title, ai.provider.models, ai.model);
    final sub = AppText.sub.copyWith(color: AppTheme.of(context).ink2);
    final list = _list;
    bool isRemoved(String name) => list != null && isGone(list, name);
    Widget rows(Iterable<String> names) => RowGroup(
      children: [
        for (final name in names)
          AppRow(
            name,
            key: ValueKey(name),
            value: isRemoved(name)
                ? l10n.modelRemoved
                : name == models.first
                ? l10n.defaultModel
                : null,
            selected: name == model,
            onTap: () => _choose(name),
          ),
      ],
    );

    final others = [
      for (final name in list?.fit ?? const <String>[])
        if (name != model && !models.contains(name)) name,
    ];
    // The chosen model is always in sight, even without the list.
    final all = [if (!models.contains(model)) model, ...others];
    return AppPage(
      title: widget.isVoice ? l10n.voiceModel : l10n.model,
      work: true,
      leading: NavButton.back(widget.isVoice ? l10n.voice : l10n.back),
      children: [
        if (isRemoved(model)) ...[
          Note.failure(l10n.modelGone(model), l10n.modelGoneText(provider)),
          const SizedBox(height: Space.s16),
        ],
        if (widget.isVoice) ...[
          Text(l10n.voiceModelText, style: AppText.body),
          const SizedBox(height: Space.s16),
        ],
        GroupTitle(l10n.recommended, top: 0),
        rows(models),
        GroupTitle(l10n.allModels),
        if (list != null) ...[
          Semantics(
            container: true,
            liveRegion: true,
            child: Text(l10n.modelsFrom(provider), style: sub),
          ),
          const SizedBox(height: Space.s8),
        ],
        if (all.length > _maxWithoutSearch) ...[
          const SizedBox(height: Space.s4),
          AppField(
            label: l10n.searchModels,
            showLabel: false,
            placeholder: l10n.modelName,
            controller: _query,
            autocorrect: false,
            singleLine: true,
          ),
          const SizedBox(height: Space.s8),
        ],
        if (all.isNotEmpty) ...[
          ListenableBuilder(
            listenable: _query,
            builder: (context, _) {
              final query = _query.text.trim().toLowerCase();
              final found = all.where(
                (name) => name.toLowerCase().contains(query),
              );
              return found.isEmpty
                  ? Semantics(
                      liveRegion: true,
                      child: Text(l10n.nothingFound, style: sub),
                    )
                  : rows(found);
            },
          ),
          const SizedBox(height: Space.s8),
        ],
        if (list != null) ...[
          if (others.isEmpty) Text(l10n.noOtherModels, style: sub),
        ] else if (_failure case final failure?)
          ..._explanation(l10n, provider, failure, sub)
        else
          Semantics(
            container: true,
            liveRegion: true,
            child: Row(
              spacing: Space.s8,
              children: [
                WaitRing.small(color: sub.color!),
                Expanded(child: Text(l10n.loadingModels, style: sub)),
              ],
            ),
          ),
      ],
    );
  }

  List<Widget> _explanation(
    AppLocalizations l10n,
    String provider,
    AiFailure failure,
    TextStyle style,
  ) {
    if (failure == AiFailure.noKey) {
      return [
        Semantics(
          container: true,
          liveRegion: true,
          child: Text(l10n.modelsNeedKey(provider), style: style),
        ),
      ];
    }
    final (title, text) = switch (failure) {
      AiFailure.noNetwork => (l10n.modelsOffline, l10n.modelsOfflineText),
      AiFailure.wrongKey => (
        l10n.modelsWrongKey(provider),
        l10n.modelsWrongKeyText,
      ),
      _ => (l10n.modelsMissing, l10n.modelsMissingText),
    };
    return [
      Note.failure(title, text),
      AppButton(l10n.tryAgain, kind: AppButtonKind.quiet, onTap: _retry),
    ];
  }
}
