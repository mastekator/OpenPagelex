import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:intl/intl.dart';

import '../app_scope.dart';
import '../data/backup.dart';
import '../data/disk_full.dart';
import '../data/models.dart';
import '../data/schema.dart';
import '../l10n/app_localizations.dart';
import '../study/schedule.dart';
import '../theme/theme.dart';
import '../widgets/app_button.dart';
import '../widgets/app_icon.dart';
import '../widgets/dialogs.dart';
import '../widgets/note.dart';
import '../widgets/row_group.dart';

/// The group of the settings that saves a copy of all data and brings it back.
class BackupSettings extends StatefulWidget {
  const BackupSettings({super.key});

  @override
  State<BackupSettings> createState() => _BackupSettingsState();
}

class _BackupSettingsState extends State<BackupSettings> {
  _Done? _done;

  /// Shows what is [done] and the date under it, which the bottom menu would cover otherwise.
  void _show(_Done done) {
    setState(() => _done = done);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      // This group is the last one on the page.
      final position = Scrollable.of(context).position;
      if (AppScope.of(context).reduceMotion) {
        position.jumpTo(position.maxScrollExtent);
      } else {
        position.animateTo(
          position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOutCubic,
        );
      }
    });
  }

  /// Until a copy is saved, which is true, or the user leaves the panel.
  Future<bool> _save() async {
    setState(() => _done = null);
    final backup = AppScope.of(context).backup;
    final screen = Offset.zero & MediaQuery.sizeOf(context);
    final share = await _showExport(context);
    if (share == null || !mounted) return false;
    try {
      final saved = await _wait(
        context,
        share ? backup.share(screen) : backup.save(),
      );
      if (saved && mounted) _show(_Done.saved);
      return saved;
    } catch (error, stack) {
      _report(error, stack, 'while saving a backup');
      if (!mounted) return false;
      final l10n = AppLocalizations.of(context);
      final again = await _showError(
        context,
        title: l10n.copyNotSaved,
        text: l10n.freeUpSpace,
        retry: l10n.tryAgain,
      );
      return again && mounted && await _save();
    }
  }

  /// Until everything is replaced or the user gives up.
  Future<void> _restore() async {
    setState(() => _done = null);
    final backup = AppScope.of(context).backup;
    try {
      final chosen = await _wait(context, backup.choose());
      if (chosen == null) return;
      if (await _confirm(chosen)) {
        backup.restore(chosen);
        if (mounted) _show(_Done.restored);
      } else {
        backup.discard();
      }
    } catch (error, stack) {
      _report(error, stack, 'while restoring a backup');
      if (!mounted) return;
      final l10n = AppLocalizations.of(context);
      final isNewer = error is NewerDatabaseException;
      final again = await _showError(
        context,
        title: isNewer ? l10n.newerCopy : l10n.cannotOpenFile,
        text: isNewer
            ? l10n.newerCopyText
            : error is UnsupportedDatabaseException
            ? l10n.cannotOpenFileText
            : isDiskFull(error)
            ? l10n.freeUpSpace
            : l10n.cannotReadFileText,
        retry: isNewer ? null : l10n.chooseAnotherFile,
      );
      if (again && mounted) await _restore();
    }
  }

  /// Saving a copy first leads back to the question, which tells if the copy is [saved].
  Future<bool> _confirm(CheckedBackup chosen, {bool saved = false}) async {
    if (!mounted) return false;
    final replace = await _showReplace(context, chosen, saved: saved);
    if (replace == null || replace || !mounted) return replace ?? false;
    return _confirm(chosen, saved: await _save());
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final AppScopeData(:store, :day) = AppScope.of(context);
    final exportedAt = int.tryParse(store.setting(Setting.exportedAt) ?? '');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Both texts on their own: a screen reader would join them and read them first.
        Semantics(container: true, child: GroupTitle(l10n.backup)),
        RowGroup(
          children: [
            AppRow(l10n.saveCopy, icon: 'up', onTap: _save),
            AppRow(l10n.restoreFromFile, icon: 'down', onTap: _restore),
          ],
        ),
        const SizedBox(height: Space.s8),
        if (_done case final done?) ...[
          Note.good(switch (done) {
            _Done.saved => l10n.copySaved,
            _Done.restored => l10n.dataRestored,
          }),
          const SizedBox(height: Space.s8),
        ],
        Semantics(
          container: true,
          child: Text(
            exportedAt == null
                ? l10n.noCopyYet
                : _lastCopy(
                    context,
                    DateTime.fromMillisecondsSinceEpoch(exportedAt),
                    day,
                  ),
            style: AppText.foot.copyWith(color: AppTheme.of(context).ink2),
          ),
        ),
      ],
    );
  }
}

enum _Done { saved, restored }

/// Lets the user tap nothing until [work] is done: a review that they start meanwhile would go on
/// with words that are not there any more.
Future<T> _wait<T>(BuildContext context, Future<T> work) async {
  final navigator = Navigator.of(context, rootNavigator: true);
  final route = RawDialogRoute<void>(
    barrierDismissible: false,
    barrierColor: AppTheme.of(context).scrim,
    pageBuilder: (context, _, _) => PopScope(
      canPop: false,
      child: Center(
        child: Semantics(
          label: AppLocalizations.of(context).wait,
          liveRegion: true,
          // White in both themes, because the scrim is dark in both.
          child: CupertinoActivityIndicator(color: AppTheme.of(context).onBlot),
        ),
      ),
    ),
  );
  unawaited(navigator.push(route));
  try {
    return await work;
  } finally {
    navigator.removeRoute(route);
  }
}

String _lastCopy(BuildContext context, DateTime at, int today) {
  final l10n = AppLocalizations.of(context);
  if (dayNumber(at) != today) return l10n.lastCopy(_date(context, at));
  final time = MediaQuery.alwaysUse24HourFormatOf(context)
      ? DateFormat.Hm(l10n.localeName)
      : DateFormat.jm(l10n.localeName);
  return l10n.lastCopyToday(time.format(at));
}

/// Without the Russian "г." after the year: a sentence may end here.
String _date(BuildContext context, DateTime at) =>
    DateFormat.yMMMMd(AppLocalizations.of(context).localeName)
        .format(at)
        .replaceFirst(RegExp(r'\sг\.$'), '');

/// Says what is in the file. True is to share it, false is to save it, null is neither.
Future<bool?> _showExport(BuildContext context) {
  final l10n = AppLocalizations.of(context);
  return showAppSheet<bool>(
    context,
    title: l10n.saveCopy,
    builder: (context) => AppSheet(
      title: l10n.saveCopy,
      children: [
        _Contents(l10n.inFile, included: true, [
          l10n.inFileLessons,
          l10n.inFileProgress,
          l10n.inFileSettings,
        ]),
        _Contents(l10n.notInFile, included: false, [
          l10n.notInFileKeys,
          l10n.notInFilePhotos,
        ]),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: Space.s8),
          child: Text(
            l10n.fileOpensOnBoth,
            style: AppText.foot.copyWith(color: AppTheme.of(context).ink2),
          ),
        ),
        AppButton(
          l10n.saveToFiles,
          icon: 'down',
          work: true,
          onTap: () => Navigator.pop(context, false),
        ),
        AppButton(
          l10n.share,
          kind: AppButtonKind.secondary,
          icon: 'up',
          work: true,
          onTap: () => Navigator.pop(context, true),
        ),
        AppButton(
          l10n.cancel,
          kind: AppButtonKind.quiet,
          onTap: () => Navigator.pop(context),
        ),
      ],
    ),
  );
}

class _Contents extends StatelessWidget {
  const _Contents(this.title, this.lines, {required this.included});

  final String title;
  final List<String> lines;
  final bool included;

  @override
  Widget build(BuildContext context) {
    final c = AppTheme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: Space.s4,
      children: [
        Semantics(header: true, child: Text(title, style: AppText.headline)),
        for (final line in lines)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: Space.s8,
            children: [
              AppIcon(
                included ? 'ok' : 'close',
                color: included ? c.link : c.ink2,
              ),
              Expanded(
                child: Text(
                  line,
                  style: AppText.body.copyWith(color: included ? null : c.ink2),
                ),
              ),
            ],
          ),
      ],
    );
  }
}

/// True is to replace, false is to save a copy first, null is neither.
Future<bool?> _showReplace(
  BuildContext context,
  CheckedBackup chosen, {
  required bool saved,
}) {
  final l10n = AppLocalizations.of(context);
  final AppScopeData(:store, :photos) = AppScope.of(context);
  final drafts = store.drafts();
  final lost = switch (drafts) {
    [] => l10n.replaceText,
    [final draft] => l10n.replaceTextDraft(photos.of(draft.id).length),
    _ => l10n.replaceTextDrafts,
  };
  return showAppSheet<bool>(
    context,
    title: l10n.replaceQuestion,
    builder: (context) => AppSheet(
      title: l10n.replaceQuestion,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppRow(
              l10n.copyMade,
              value: _date(context, chosen.createdAt.toLocal()),
            ),
            const Hairline(),
            AppRow(l10n.lessons, value: '${chosen.lessons}'),
            const Hairline(),
            AppRow(l10n.words, value: '${chosen.words}'),
          ],
        ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: Space.s8),
          child: Text(lost, style: AppText.body),
        ),
        if (saved)
          Note.good(l10n.copySaved)
        else
          AppButton(
            l10n.saveCopyFirst,
            kind: AppButtonKind.secondary,
            icon: 'up',
            work: true,
            onTap: () => Navigator.pop(context, false),
          ),
        AppButton(
          l10n.replace,
          kind: AppButtonKind.danger,
          onTap: () => Navigator.pop(context, true),
        ),
        AppButton(
          l10n.cancel,
          kind: AppButtonKind.quiet,
          onTap: () => Navigator.pop(context),
        ),
      ],
    ),
  );
}

/// True if the user wants to [retry]. Without it there is only "OK".
Future<bool> _showError(
  BuildContext context, {
  required String title,
  required String text,
  required String? retry,
}) async {
  final again = await showAppAlert<bool>(
    context,
    title: title,
    text: text,
    buttons: (context) {
      final l10n = AppLocalizations.of(context);
      return [
        if (retry != null)
          AppButton(
            retry,
            kind: AppButtonKind.quiet,
            onTap: () => Navigator.pop(context, true),
          ),
        AppButton(
          retry == null ? l10n.ok : l10n.close,
          kind: AppButtonKind.quiet,
          onTap: () => Navigator.pop(context),
        ),
      ];
    },
  );
  return again ?? false;
}

void _report(Object error, StackTrace stack, String context) =>
    FlutterError.reportError(
      FlutterErrorDetails(
        exception: error,
        stack: stack,
        library: 'openpagelex',
        context: ErrorDescription(context),
      ),
    );
