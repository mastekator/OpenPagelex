import 'dart:async';

import 'package:flutter/widgets.dart';

import '../ai/ai_client.dart';
import '../ai/ai_keys.dart';
import '../ai/providers.dart';
import '../app_scope.dart';
import '../l10n/app_localizations.dart';
import '../theme/theme.dart';
import 'app_button.dart';
import 'app_field.dart';
import 'dialogs.dart';
import 'note.dart';

/// Enters, checks, saves and deletes the key of one [slot]. The page around it is made by
/// [builder], because the parts stand in different places on different screens.
///
/// Give it another [key] for another slot. When it leaves the screen, a running check stops and
/// its key is not saved.
class KeyEditor extends StatefulWidget {
  const KeyEditor({
    super.key,
    required this.provider,
    required this.slot,
    required this.label,
    required this.builder,
  });

  final AiProvider provider;
  final KeySlot slot;

  /// Name of the field.
  final String label;
  final Widget Function(BuildContext context, KeyEditorState editor) builder;

  @override
  State<KeyEditor> createState() => KeyEditorState();
}

class KeyEditorState extends State<KeyEditor> {
  final _text = TextEditingController();
  final _focus = FocusNode();
  final _closed = Completer<void>();

  AiKeys get _keys => AppScope.of(context).keys;

  bool _loaded = false;
  bool _busy = false;
  String? _saved;

  /// The key the field shows as "•••• 4f7Q": the saved one or one that was not saved.
  String? _masked;
  bool _works = false;
  String? _error;

  /// Why the key is saved but not checked.
  String? _warning;

  /// Null until the storage has answered.
  bool? get hasSaved => _loaded ? _saved != null : null;

  /// Whether the field has a key that is not the saved one.
  bool get hasNew {
    final key = _masked ?? _text.text.trim();
    return key.isNotEmpty && key != _saved;
  }

  @override
  void initState() {
    super.initState();
    _text.addListener(() => setState(() {}));
    _focus.addListener(_onFocus);
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    _closed.complete();
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final saved = await _keys.read(widget.slot);
    if (!mounted) return;
    _loaded = true;
    _saved = saved;
    _mask(saved);
  }

  void _mask(String? key) => setState(() {
    _masked = key;
    _text.text = switch (key) {
      null => '',
      // The end of a short text would give most of it away.
      final key when key.length < 8 => '••••',
      final key => '•••• ${key.substring(key.length - 4)}',
    };
  });

  /// A tap clears the field; leaving it empty brings the saved key back.
  void _onFocus() {
    if (_focus.hasFocus) {
      if (_masked == null) return;
      _works = false;
      _error = null;
      _warning = null;
      _mask(null);
      WidgetsBinding.instance.addPostFrameCallback((_) => _stopSpring());
    } else if (_masked == null && _text.text.trim().isEmpty) {
      _mask(_saved);
    }
  }

  /// Without the text below the field the page may be scrolled past its end. On iPhone it would
  /// spring back and carry the field under the buttons while the keyboard opens.
  void _stopSpring() {
    final field = _focus.context;
    if (field == null) return;
    final position = Scrollable.of(field).position;
    if (position.pixels > position.maxScrollExtent) {
      position.jumpTo(position.maxScrollExtent);
    }
  }

  /// Checks the entered key, or the saved one if nothing is entered. True if it works and is
  /// saved. A key is not saved only if the provider rejects it: without internet or with the
  /// limit used up it could not be entered otherwise.
  Future<bool> check() async {
    final key = hasNew ? _masked ?? _text.text.trim() : _saved;
    if (key == null || _busy) return false;
    final AppScopeData(:ai, :keys) = AppScope.of(context);
    final l10n = AppLocalizations.of(context);
    final provider = widget.provider.title;
    _busy = true;
    _works = false;
    _error = null;
    _warning = null;
    _mask(key);
    _focus.unfocus();

    AiFailure? failure;
    try {
      await ai.checkKey(widget.provider, key, cancel: _closed.future);
    } on AiException catch (error) {
      failure = error.failure;
    }
    // The answer may still come after the screen has closed.
    if (!mounted) return false;

    var error = failure == AiFailure.wrongKey
        ? l10n.keyRejected(provider)
        : null;
    var warning = switch (failure) {
      null || AiFailure.wrongKey => null,
      AiFailure.noNetwork => l10n.keyOffline,
      AiFailure.limit => l10n.keyLimit(provider),
      _ => l10n.keyNoAnswer(provider),
    };
    if (failure != AiFailure.wrongKey && key != _saved) {
      try {
        await keys.write(widget.slot, key);
        _saved = key;
      } on Exception {
        error = l10n.keyNotSaved;
        warning = null;
      }
      if (!mounted) return false;
    }
    setState(() {
      _busy = false;
      _works = error == null && warning == null;
      _error = error;
      _warning = warning;
    });
    return _works;
  }

  Future<void> _delete(String text) async {
    _focus.unfocus();
    final l10n = AppLocalizations.of(context);
    final keys = _keys;
    final confirmed = await showAppAlert<bool>(
      context,
      title: l10n.deleteKeyQuestion,
      text: text,
      buttons: (context) => [
        AppButton(
          l10n.delete,
          kind: AppButtonKind.danger,
          onTap: () => Navigator.pop(context, true),
        ),
        AppButton(
          l10n.cancel,
          kind: AppButtonKind.quiet,
          onTap: () => Navigator.pop(context),
        ),
      ],
    );
    if (!(confirmed ?? false)) return;
    String? error;
    try {
      await keys.delete(widget.slot);
      _saved = null;
    } on Exception {
      error = l10n.keyNotDeleted;
    }
    if (!mounted) return;
    _works = false;
    _error = error;
    _warning = null;
    _mask(_saved);
  }

  /// The field and the result of the check.
  Widget get field => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: Space.s8,
    children: [
      IgnorePointer(
        ignoring: _busy || !_loaded,
        child: AppField(
          label: widget.label,
          controller: _text,
          focusNode: _focus,
          placeholder: AppLocalizations.of(context).pasteKey,
          error: _error,
          warning: _warning,
          autocorrect: false,
          singleLine: true,
        ),
      ),
      if (_works) Note.good(AppLocalizations.of(context).keyWorks),
    ],
  );

  /// The main button while there is a new key to save or no key at all.
  Widget saveButton({VoidCallback? onWorks}) => AppButton(
    AppLocalizations.of(context).checkAndSave,
    work: true,
    busy: _busy,
    onTap: !hasNew
        ? null
        : () async {
            if (await check()) onWorks?.call();
          },
  );

  /// The buttons for a saved key. [deleteText] tells what stops working without it.
  List<Widget> savedButtons({required String deleteText}) {
    final l10n = AppLocalizations.of(context);
    return [
      AppButton(
        hasNew ? l10n.checkAndSave : l10n.checkKey,
        kind: AppButtonKind.secondary,
        work: true,
        busy: _busy,
        onTap: check,
      ),
      AppButton(
        l10n.deleteKey,
        kind: AppButtonKind.danger,
        onTap: _busy ? null : () => _delete(deleteText),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, this);
}
