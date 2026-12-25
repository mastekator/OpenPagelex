import 'dart:async';

import 'package:flutter/widgets.dart';

import '../ai/ai_client.dart';
import '../l10n/app_localizations.dart';
import '../theme/theme.dart';
import 'app_button.dart';
import 'app_field.dart';
import 'dialogs.dart';
import 'note.dart';

/// Where one key is kept.
typedef KeyStorage = ({
  Future<String?> Function() read,
  Future<void> Function(String key) write,
  Future<void> Function() delete,
});

/// Enters, checks, saves and deletes one key. The page around it is made by [builder], because
/// the parts stand in different places on different screens.
///
/// Give it another [key] for another [storage]. When it leaves the screen, a running check stops and
/// its key is not saved.
class KeyEditor extends StatefulWidget {
  const KeyEditor({
    super.key,
    required this.provider,
    required this.storage,
    required this.check,
    required this.label,
    this.savedError,
    required this.builder,
  });

  /// The name for messages.
  final String provider;

  /// Without it the key is only checked: it has to be accepted, and the next screen saves it.
  final KeyStorage? storage;

  /// Throws an [AiException] unless the provider accepts the key.
  final Future<void> Function(String key, Future<void> cancel) check;

  /// Name of the field.
  final String label;

  /// What is wrong with the saved key, shown while the field has it.
  final String? savedError;
  final Widget Function(BuildContext context, KeyEditorState editor) builder;

  @override
  State<KeyEditor> createState() => KeyEditorState();
}

class KeyEditorState extends State<KeyEditor> {
  final _text = TextEditingController();
  final _focus = FocusNode();
  final _closed = Completer<void>();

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

  /// The key in the field, empty if there is none.
  String get entered => _masked ?? _text.text.trim();

  /// Whether the field has a key that is not the saved one.
  bool get hasNew => entered.isNotEmpty && entered != _saved;

  @override
  void initState() {
    super.initState();
    _text.addListener(() => setState(() {}));
    _focus.addListener(_onFocus);
    WidgetsBinding.instance.addPostFrameCallback((_) => load());
  }

  /// The key has stopped working since the last check.
  @override
  void didUpdateWidget(KeyEditor old) {
    super.didUpdateWidget(old);
    if (widget.savedError == null || old.savedError != null) return;
    _works = false;
    _warning = null;
  }

  @override
  void dispose() {
    _closed.complete();
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  /// To be called again if another screen may have saved a key.
  Future<void> load() async {
    if (!mounted) return;
    final saved = await widget.storage?.read();
    if (!mounted || (_loaded && saved == _saved)) return;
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
  ///
  /// Without a [KeyEditor.storage] true means that the key may be used: the limit does not tell
  /// that it is wrong.
  Future<bool> check() async {
    final key = hasNew ? entered : _saved;
    if (key == null || _busy) return false;
    final l10n = AppLocalizations.of(context);
    final KeyEditor(:provider, :storage) = widget;
    _busy = true;
    _works = false;
    _error = null;
    _warning = null;
    _mask(key);
    _focus.unfocus();

    AiFailure? failure;
    try {
      await widget.check(key, _closed.future);
    } on AiException catch (error) {
      failure = error.failure;
    }
    // The answer may still come after the screen has closed.
    if (!mounted) return false;

    if (storage == null) {
      setState(() {
        _busy = false;
        _works = failure == null;
        _error = switch (failure) {
          null || AiFailure.limit => null,
          AiFailure.wrongKey => l10n.keyRejected(provider),
          AiFailure.noNetwork => l10n.keyNotCheckedOffline,
          _ => l10n.keyNotCheckedNoAnswer(provider),
        };
      });
      return _error == null;
    }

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
        await storage.write(key);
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

  Future<void> _delete(String? title, String text) async {
    _focus.unfocus();
    final l10n = AppLocalizations.of(context);
    final storage = widget.storage!;
    ModalRoute<Object?>? alert;
    final confirmed = await showAppAlert<bool>(
      context,
      title: title ?? l10n.deleteKeyQuestion,
      text: text,
      buttons: (context) => [
        AppButton(
          l10n.delete,
          kind: AppButtonKind.danger,
          onTap: () {
            alert = ModalRoute.of(context);
            Navigator.pop(context, true);
          },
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
      await storage.delete();
      _saved = null;
    } on Exception {
      error = l10n.keyNotDeleted;
    }
    // Screen readers do not notice that a button has moved under an open alert.
    await alert?.completed;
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
          error:
              _error ??
              (_saved != null && _masked == _saved && !_busy && _warning == null
                  ? widget.savedError
                  : null),
          warning: _warning,
          autocorrect: false,
          singleLine: true,
        ),
      ),
      if (_works) Note.good(AppLocalizations.of(context).keyWorks),
    ],
  );

  /// The main button while there is a new key to save or no key at all.
  Widget saveButton({String? label, VoidCallback? onWorks}) => AppButton(
    label ?? AppLocalizations.of(context).checkAndSave,
    work: true,
    busy: _busy,
    onTap: !hasNew
        ? null
        : () async {
            if (await check()) onWorks?.call();
          },
  );

  /// Asks first. [text] tells what stops working without the key.
  Widget deleteButton({String? title, required String text}) => AppButton(
    AppLocalizations.of(context).deleteKey,
    kind: AppButtonKind.danger,
    onTap: _busy ? null : () => _delete(title, text),
  );

  /// The buttons for a saved key, see [deleteButton].
  List<Widget> savedButtons({String? deleteTitle, required String deleteText}) {
    final l10n = AppLocalizations.of(context);
    return [
      AppButton(
        hasNew ? l10n.checkAndSave : l10n.checkKey,
        kind: AppButtonKind.secondary,
        work: true,
        busy: _busy,
        onTap: check,
      ),
      deleteButton(title: deleteTitle, text: deleteText),
    ];
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, this);
}
