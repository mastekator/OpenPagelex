import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';

import 'app_scope.dart';
import 'data/models.dart';
import 'ink/ink_stage.dart';
import 'l10n/app_localizations.dart';
import 'screens/first_run.dart';
import 'screens/lessons.dart';
import 'screens/settings.dart';
import 'screens/today.dart';
import 'speech/speech.dart';
import 'theme/theme.dart';
import 'widgets/tab_shell.dart';

class OpenPagelexApp extends StatelessWidget {
  const OpenPagelexApp({super.key, this.home = const Home()});

  final Widget home;

  @override
  Widget build(BuildContext context) {
    final dark = MediaQuery.platformBrightnessOf(context) == Brightness.dark;
    final colors = dark ? darkColors : lightColors;
    final bars = dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark;
    final AppScopeData(:store, :speech, :sounds, :haptics) = AppScope.of(
      context,
    );
    final observers = <NavigatorObserver>[
      SpeechObserver(speech, sounds, haptics),
    ];
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) => CupertinoApp(
        title: 'OpenPagelex',
        debugShowCheckedModeBanner: false,
        theme: cupertinoTheme(colors),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        // Null means the system language.
        locale: AppLocalizations.supportedLocales
            .where(
              (l) => l.languageCode == store.setting(Setting.interfaceLanguage),
            )
            .firstOrNull,
        builder: (context, child) => AppTheme(
          colors: colors,
          child: AnnotatedRegion<SystemUiOverlayStyle>(
            value: bars.copyWith(
              statusBarColor: colors.bg.withValues(alpha: 0),
              systemNavigationBarColor: colors.bg.withValues(alpha: 0),
              systemNavigationBarIconBrightness: bars.statusBarIconBrightness,
              systemNavigationBarContrastEnforced: false,
            ),
            child: InkStage(child: child!),
          ),
        ),
        navigatorObservers: observers,
        home: home,
      ),
    );
  }
}

/// The first run until the languages are chosen, then the tabs.
class Home extends StatelessWidget {
  const Home({super.key});

  @override
  Widget build(BuildContext context) {
    final store = AppScope.of(context).store;
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        if (store.learningLanguage != null && store.hintLanguages.isNotEmpty) {
          return HomeTabs(epoch: store.replacements);
        }
        // The blots do not gather on Today after that.
        InkStage.of(context).takeLaunch();
        return const FirstRun();
      },
    );
  }
}

class HomeTabs extends StatelessWidget {
  const HomeTabs({super.key, this.epoch = 0});

  /// See [TabShell.epoch].
  final int epoch;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return TabShell(
      label: l10n.tabs,
      epoch: epoch,
      tabs: [
        AppTab('sun', l10n.today, const TodayScreen()),
        AppTab('book', l10n.lessons, const LessonsScreen()),
        AppTab('gear', l10n.settings, const SettingsScreen()),
      ],
    );
  }
}
