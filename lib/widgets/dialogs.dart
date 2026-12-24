import 'dart:ui' show SemanticsRole;

import 'package:flutter/widgets.dart';

import '../app_scope.dart';
import '../l10n/app_localizations.dart';
import '../theme/theme.dart';

/// Question or notice in the middle of the screen. Closes only with its buttons or the
/// system "back"; a button passes the answer to [Navigator.pop].
Future<T?> showAppAlert<T>(
  BuildContext context, {
  required String title,
  required String text,
  required List<Widget> Function(BuildContext context) buttons,
}) => showGeneralDialog<T>(
  context: context,
  barrierColor: AppTheme.of(context).scrim,
  pageBuilder: (context, _, _) {
    final c = AppTheme.of(context);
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
            constraints: const BoxConstraints(maxWidth: Sizes.alert),
            decoration: BoxDecoration(
              color: c.sheet,
              borderRadius: BorderRadius.circular(Radii.study),
              boxShadow: [c.shadow],
            ),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(
                Space.s16,
                Space.s24,
                Space.s16,
                Space.s8,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    title,
                    textAlign: TextAlign.center,
                    style: AppText.headline,
                  ),
                  const SizedBox(height: Space.s8),
                  Text(
                    text,
                    textAlign: TextAlign.center,
                    style: AppText.sub.copyWith(color: c.ink2),
                  ),
                  const SizedBox(height: Space.s8),
                  ...buttons(context),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  },
);

/// Panel at the bottom. Also closes with a tap above it, a swipe down or the system "back".
Future<T?> showAppSheet<T>(
  BuildContext context, {
  required String title,
  required List<Widget> Function(BuildContext context) children,
}) {
  final reduceMotion = AppScope.of(context).reduceMotion;
  return showGeneralDialog<T>(
    context: context,
    barrierColor: AppTheme.of(context).scrim,
    barrierDismissible: true,
    barrierLabel: AppLocalizations.of(context).close,
    transitionDuration: const Duration(milliseconds: 300),
    transitionBuilder: (_, animation, _, child) => reduceMotion
        ? FadeTransition(opacity: animation, child: child)
        : SlideTransition(
            position: Tween(
              begin: const Offset(0, 1),
              end: Offset.zero,
            ).chain(CurveTween(curve: Curves.easeOutCubic)).animate(animation),
            child: child,
          ),
    pageBuilder: (context, _, _) {
      final c = AppTheme.of(context);
      final insets = MediaQuery.paddingOf(context);
      return Align(
        alignment: Alignment.bottomCenter,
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
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(
                  Space.s16,
                  Space.s8,
                  Space.s16,
                  insets.bottom + Space.s8,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: Space.s8,
                  children: [
                    Center(
                      child: Container(
                        width: 36,
                        height: 5,
                        decoration: BoxDecoration(
                          color: c.line,
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                    ),
                    Semantics(
                      header: true,
                      child: DisplayTextScale(
                        child: Text(title, style: AppText.title),
                      ),
                    ),
                    ...children(context),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}
