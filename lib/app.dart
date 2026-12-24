import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';

import 'l10n/app_localizations.dart';
import 'screens/lessons.dart';
import 'screens/settings.dart';
import 'screens/today.dart';
import 'theme/theme.dart';
import 'widgets/tab_shell.dart';

class OpenPagelexApp extends StatelessWidget {
  const OpenPagelexApp({super.key, this.home = const HomeTabs()});

  final Widget home;

  @override
  Widget build(BuildContext context) {
    final dark = MediaQuery.platformBrightnessOf(context) == Brightness.dark;
    final colors = dark ? darkColors : lightColors;
    final bars = dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark;
    return CupertinoApp(
      title: 'OpenPagelex',
      debugShowCheckedModeBanner: false,
      theme: cupertinoTheme(colors),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      builder: (context, child) => AppTheme(
        colors: colors,
        child: AnnotatedRegion<SystemUiOverlayStyle>(
          value: bars.copyWith(
            statusBarColor: colors.bg.withValues(alpha: 0),
            systemNavigationBarColor: colors.bg.withValues(alpha: 0),
            systemNavigationBarIconBrightness: bars.statusBarIconBrightness,
            systemNavigationBarContrastEnforced: false,
          ),
          child: child!,
        ),
      ),
      home: home,
    );
  }
}

class HomeTabs extends StatelessWidget {
  const HomeTabs({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return TabShell(
      label: l10n.tabs,
      tabs: [
        AppTab('sun', l10n.today, const TodayScreen()),
        AppTab('book', l10n.lessons, const LessonsScreen()),
        AppTab('gear', l10n.settings, const SettingsScreen()),
      ],
    );
  }
}
