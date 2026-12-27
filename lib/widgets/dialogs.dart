import 'dart:ui' show SemanticsRole;

import 'package:flutter/widgets.dart';

import '../app_scope.dart';
import '../l10n/app_localizations.dart';
import '../theme/theme.dart';
import 'app_button.dart';
import 'soft_edge.dart';

/// Question or notice in the middle of the screen. Closes only with its buttons or the
/// system "back"; a button passes the answer to [Navigator.pop].
Future<T?> showAppAlert<T>(
  BuildContext context, {
  required String title,
  String? text,
  required List<Widget> Function(BuildContext context) buttons,
}) => showGeneralDialog<T>(
  context: context,
  barrierColor: AppTheme.of(context).scrim,
  pageBuilder: (context, _, _) {
    final c = AppTheme.of(context);
    final scale = MediaQuery.textScalerOf(context).scale(1);
    // At the largest text sizes a long word needs all the width there is.
    final large = scale > 1.6;
    final side = large ? Space.s12 : Space.s16;
    return SafeArea(
      minimum: const EdgeInsets.all(Space.s12),
      child: Center(
        child: Semantics(
          role: SemanticsRole.alertDialog,
          scopesRoute: true,
          namesRoute: true,
          explicitChildNodes: true,
          label: title,
          child: Container(
            constraints: BoxConstraints(
              maxWidth: large ? Sizes.alert * scale : Sizes.alert,
            ),
            decoration: BoxDecoration(
              color: c.sheet,
              borderRadius: BorderRadius.circular(Radii.study),
              boxShadow: [c.shadow],
            ),
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(side, Space.s24, side, Space.s8),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    title,
                    textAlign: TextAlign.center,
                    style: AppText.headline,
                  ),
                  if (text != null) ...[
                    const SizedBox(height: Space.s8),
                    Text(
                      text,
                      textAlign: TextAlign.center,
                      style: AppText.sub.copyWith(color: c.ink2),
                    ),
                  ],
                  const SizedBox(height: Space.s8),
                  FirmEdges(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: buttons(context),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  },
);

/// Asks before something is deleted. True only after a tap on [action].
Future<bool> confirmDelete(
  BuildContext context, {
  required String title,
  String? text,
  required String action,
}) async {
  final confirmed = await showAppAlert<bool>(
    context,
    title: title,
    text: text,
    buttons: (context) => [
      AppButton(
        action,
        kind: AppButtonKind.danger,
        onTap: () => Navigator.pop(context, true),
      ),
      AppButton(
        AppLocalizations.of(context).cancel,
        kind: AppButtonKind.quiet,
        onTap: () => Navigator.pop(context),
      ),
    ],
  );
  return confirmed ?? false;
}

/// Asks what to do with something unsaved: true is to save, false is to drop it, null is to go
/// on, which [stay] is the button for, "Keep editing" by default. Without [canSave] there is no
/// button to save.
Future<bool?> askToSave(
  BuildContext context, {
  required String title,
  required String text,
  required bool canSave,
  String? stay,
}) => showAppAlert<bool>(
  context,
  title: title,
  text: text,
  buttons: (context) {
    final l10n = AppLocalizations.of(context);
    return [
      if (canSave)
        AppButton(
          l10n.save,
          work: true,
          onTap: () => Navigator.pop(context, true),
        ),
      AppButton(
        l10n.dontSave,
        kind: AppButtonKind.danger,
        onTap: () => Navigator.pop(context, false),
      ),
      AppButton(
        stay ?? l10n.keepEditing,
        kind: AppButtonKind.quiet,
        onTap: () => Navigator.pop(context),
      ),
    ];
  },
);

/// Asks what to do with a draft on the way out: true is to keep it, false is to delete it, null
/// is to go on, which [stay] is the button for.
Future<bool?> askToKeepDraft(
  BuildContext context, {
  required String title,
  required String text,
  required String stay,
}) {
  final l10n = AppLocalizations.of(context);
  return showAppAlert<bool>(
    context,
    title: title,
    text: text,
    buttons: (context) => [
      AppButton(
        l10n.keepDraft,
        work: true,
        onTap: () => Navigator.pop(context, true),
      ),
      AppButton(
        l10n.deleteDraft,
        kind: AppButtonKind.danger,
        onTap: () => Navigator.pop(context, false),
      ),
      AppButton(
        stay,
        kind: AppButtonKind.quiet,
        onTap: () => Navigator.pop(context),
      ),
    ],
  );
}

/// Panel at the bottom, above the keyboard. Also closes with a tap above it, a swipe down or
/// the system "back". [title] is only read aloud; [builder] returns an [AppSheet].
///
/// With [under] the page above stays bright, to be read together with the panel. It covers the
/// whole page and gets the touches above the panel, also while that leaves.
Future<T?> showAppSheet<T>(
  BuildContext context, {
  required String title,
  Widget? under,
  required WidgetBuilder builder,
}) {
  final scrim = AppTheme.of(context).scrim;
  return showGeneralDialog<T>(
    context: context,
    barrierColor: under == null ? scrim : scrim.withValues(alpha: 0),
    barrierDismissible: true,
    barrierLabel: AppLocalizations.of(context).close,
    transitionDuration: const Duration(milliseconds: 300),
    transitionBuilder: (context, animation, _, child) {
      final panel = AppScope.of(context).reduceMotion
          ? FadeTransition(opacity: animation, child: child)
          : SlideTransition(
              position: Tween(begin: const Offset(0, 1), end: Offset.zero)
                  .chain(CurveTween(curve: Curves.easeOutCubic))
                  .animate(animation),
              child: child,
            );
      if (under == null) return panel;
      return Stack(fit: StackFit.expand, children: [under, panel]);
    },
    pageBuilder: (context, _, _) {
      final c = AppTheme.of(context);
      final insets = MediaQuery.paddingOf(context);
      return Container(
        alignment: Alignment.bottomCenter,
        padding: MediaQuery.viewInsetsOf(context),
        child: Semantics(
          role: SemanticsRole.dialog,
          scopesRoute: true,
          namesRoute: true,
          explicitChildNodes: true,
          label: title,
          child: GestureDetector(
            onVerticalDragEnd: (drag) {
              if (drag.primaryVelocity! > 0) Navigator.maybePop(context);
            },
            child: Container(
              margin: EdgeInsets.only(top: insets.top + Space.s12),
              decoration: BoxDecoration(
                color: c.sheet,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(Radii.study),
                ),
                boxShadow: [c.shadow],
              ),
              child: builder(context),
            ),
          ),
        ),
      );
    },
  );
}

/// Contents of [showAppSheet]: the handle and [bar] stay in place, the rest scrolls.
class AppSheet extends StatelessWidget {
  const AppSheet({super.key, this.title, this.bar, required this.children});

  final String? title;
  final Widget? bar;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Center(
        child: Container(
          width: 36,
          height: 5,
          margin: const EdgeInsets.symmetric(vertical: Space.s8),
          decoration: BoxDecoration(
            color: AppTheme.of(context).line,
            borderRadius: BorderRadius.circular(3),
          ),
        ),
      ),
      if (bar case final bar?)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Space.s8),
          child: bar,
        ),
      Flexible(
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            Space.s16,
            bar == null ? 0 : Space.s12,
            Space.s16,
            MediaQuery.paddingOf(context).bottom + Space.s8,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: bar == null ? Space.s8 : Space.s12,
            children: [
              if (title case final title?)
                Semantics(
                  header: true,
                  child: DisplayTextScale(
                    child: Text(title, style: AppText.title),
                  ),
                ),
              ...children,
            ],
          ),
        ),
      ),
    ],
  );
}
