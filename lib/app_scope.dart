import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'ai/ai_client.dart';
import 'ai/ai_keys.dart';
import 'data/backup.dart';
import 'data/draft_photos.dart';
import 'data/languages.dart';
import 'data/store.dart';
import 'speech/haptics.dart';
import 'speech/sounds.dart';
import 'speech/speech.dart';
import 'study/schedule.dart';

/// What the whole app depends on. Tests pass fakes here.
class AppScope extends StatefulWidget {
  const AppScope({
    super.key,
    this.now = DateTime.now,
    required this.store,
    required this.photos,
    required this.backup,
    required this.languages,
    required this.keys,
    required this.ai,
    required this.speech,
    required this.sounds,
    required this.haptics,
    this.tellOnlyInApp,
    this.whyNotRecorded,
    required this.child,
  });

  /// The only source of the current time: "today" is never read from anywhere else.
  final DateTime Function() now;
  final Store store;
  final DraftPhotos photos;
  final Backup backup;
  final Languages languages;
  final AiKeys keys;
  final AiClient ai;
  final Speech speech;
  final Sounds sounds;
  final Haptics haptics;

  /// Only in the demo, see [ifInApp].
  final void Function(BuildContext context)? tellOnlyInApp;

  /// Only in the demo, which has no voice for other words: what to say about a [word] without a
  /// recording. Null if there is one.
  final String? Function(BuildContext context, String word)? whyNotRecorded;
  final Widget child;

  static AppScopeData of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppScopeData>()!;

  /// Does [action], which needs files, the AI or settings of the phone. The demo has none of them
  /// and tells that instead.
  static void ifInApp(BuildContext context, VoidCallback action) {
    final tell = of(context).tellOnlyInApp;
    tell == null ? action() : tell(context);
  }

  @override
  State<AppScope> createState() => _AppScopeState();
}

class _AppScopeState extends State<AppScope> with WidgetsBindingObserver {
  static const _transparency = EventChannel('openpagelex/reduce_transparency');

  StreamSubscription<Object?>? _subscription;
  // The blur of the panels is too slow for a browser of an iPhone.
  bool _reduceTransparency = kIsWeb;
  late bool _reduceMotion;

  void _rebuild() => setState(() {});

  /// Not after every write: one may come while the screens below are being built or closed.
  void _onStoreChange() {
    final reduceMotion = widget.store.reduceMotion;
    if (reduceMotion != _reduceMotion) {
      setState(() => _reduceMotion = reduceMotion);
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.speech.addListener(_rebuild);
    _reduceMotion = widget.store.reduceMotion;
    widget.store.addListener(_onStoreChange);
    // Android has no such system setting.
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      _subscription = _transparency.receiveBroadcastStream().listen(
        (value) => setState(() => _reduceTransparency = value == true),
      );
    }
  }

  @override
  void dispose() {
    unawaited(_subscription?.cancel());
    widget.speech.removeListener(_rebuild);
    widget.sounds.cancel();
    widget.haptics.cancel();
    widget.store.removeListener(_onStoreChange);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAccessibilityFeatures() => _rebuild();

  /// The day may have changed in the background.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _rebuild();
  }

  @override
  Widget build(BuildContext context) {
    final system = View.of(context).platformDispatcher.accessibilityFeatures;
    // iPhone sets the first flag, Android the second.
    final phoneReducesMotion = system.reduceMotion || system.disableAnimations;
    return AppScopeData(
      now: widget.now,
      day: dayNumber(widget.now()),
      store: widget.store,
      photos: widget.photos,
      backup: widget.backup,
      languages: widget.languages,
      keys: widget.keys,
      ai: widget.ai,
      speech: widget.speech,
      sounds: widget.sounds,
      haptics: widget.haptics,
      tellOnlyInApp: widget.tellOnlyInApp,
      whyNotRecorded: widget.whyNotRecorded,
      hasVoice: widget.speech.hasVoice,
      postponedBecause: widget.speech.postponedBecause,
      hasSystemVoice: widget.speech.hasSystemVoice,
      phoneReducesMotion: phoneReducesMotion,
      reduceMotion: phoneReducesMotion || _reduceMotion,
      reduceTransparency: _reduceTransparency,
      child: widget.child,
    );
  }
}

class AppScopeData extends InheritedWidget {
  const AppScopeData({
    super.key,
    required this.now,
    required this.day,
    required this.store,
    required this.photos,
    required this.backup,
    required this.languages,
    required this.keys,
    required this.ai,
    required this.speech,
    required this.sounds,
    required this.haptics,
    this.tellOnlyInApp,
    this.whyNotRecorded,
    required this.hasVoice,
    required this.postponedBecause,
    required this.hasSystemVoice,
    required this.phoneReducesMotion,
    required this.reduceMotion,
    required this.reduceTransparency,
    required super.child,
  });

  final DateTime Function() now;

  /// See [dayNumber]. Screens that depend on it are built again on a new day.
  final int day;

  /// A screen that shows data from here listens to it with a `StoreBuilder`.
  final Store store;

  /// Also to be listened to.
  final DraftPhotos photos;
  final Backup backup;
  final Languages languages;
  final AiKeys keys;
  final AiClient ai;
  final Speech speech;
  final Sounds sounds;
  final Haptics haptics;

  /// See [AppScope.ifInApp].
  final void Function(BuildContext context)? tellOnlyInApp;

  /// See [AppScope.whyNotRecorded].
  final String? Function(BuildContext context, String word)? whyNotRecorded;

  /// See [Speech.hasVoice].
  final bool? hasVoice;

  /// See [Speech.postponedBecause].
  final SpeechResult? postponedBecause;

  /// See [Speech.hasSystemVoice].
  final bool? hasSystemVoice;
  final bool phoneReducesMotion;

  /// Because of the phone or of the switch in the app.
  final bool reduceMotion;
  final bool reduceTransparency;

  @override
  bool updateShouldNotify(AppScopeData oldWidget) =>
      now != oldWidget.now ||
      day != oldWidget.day ||
      store != oldWidget.store ||
      photos != oldWidget.photos ||
      backup != oldWidget.backup ||
      languages != oldWidget.languages ||
      keys != oldWidget.keys ||
      ai != oldWidget.ai ||
      speech != oldWidget.speech ||
      sounds != oldWidget.sounds ||
      haptics != oldWidget.haptics ||
      tellOnlyInApp != oldWidget.tellOnlyInApp ||
      whyNotRecorded != oldWidget.whyNotRecorded ||
      hasVoice != oldWidget.hasVoice ||
      postponedBecause != oldWidget.postponedBecause ||
      hasSystemVoice != oldWidget.hasSystemVoice ||
      phoneReducesMotion != oldWidget.phoneReducesMotion ||
      reduceMotion != oldWidget.reduceMotion ||
      reduceTransparency != oldWidget.reduceTransparency;
}
