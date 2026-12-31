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
import 'widgets/pressable.dart';
import 'widgets/tab_shell.dart';

class OpenPagelexApp extends StatelessWidget {
  const OpenPagelexApp({
    super.key,
    this.home = const Home(),
    this.scrollBehavior,
  });

  final Widget home;

  /// Null for that of the platform.
  final ScrollBehavior? scrollBehavior;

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
    return _StoreValue(
      read: () => store.setting(Setting.interfaceLanguage),
      builder: () => CupertinoApp(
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
            child: Listener(
              behavior: HitTestBehavior.translucent,
              onPointerDown: hideFocusFromMouse,
              child: InkStage(child: child!),
            ),
          ),
        ),
        navigatorObservers: observers,
        scrollBehavior: scrollBehavior,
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
    bool isSetUp() =>
        store.learningLanguage != null && store.hintLanguages.isNotEmpty;
    return _StoreValue(
      read: () => (isSetUp(), store.replacements),
      builder: () {
        if (isSetUp()) return HomeTabs(epoch: store.replacements);
        // The blots do not gather on Today after that.
        InkStage.of(context).takeLaunch();
        return const FirstRun();
      },
    );
  }
}

/// Builds again only when what it [read]s from the store has changed: an answer in a review must not
/// build the whole app.
class _StoreValue extends StatefulWidget {
  const _StoreValue({required this.read, required this.builder});

  final Object? Function() read;

  /// Without a context: what it depends on is looked up by the parent.
  final Widget Function() builder;

  @override
  State<_StoreValue> createState() => _StoreValueState();
}

class _StoreValueState extends State<_StoreValue> {
  Object? _value;
  Widget? _last;

  @override
  Widget build(BuildContext context) {
    _last = null;
    return ListenableBuilder(
      listenable: AppScope.of(context).store,
      builder: (_, _) {
        final value = widget.read();
        final last = _last;
        if (last != null && value == _value) return last;
        _value = value;
        return _last = widget.builder();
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
