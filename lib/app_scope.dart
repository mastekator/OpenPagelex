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
  final Widget child;

  static AppScopeData of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppScopeData>()!;

  @override
  State<AppScope> createState() => _AppScopeState();
}

class _AppScopeState extends State<AppScope> with WidgetsBindingObserver {
  static const _transparency = EventChannel('openpagelex/reduce_transparency');

  StreamSubscription<Object?>? _subscription;
  bool _reduceTransparency = false;

  void _rebuild() => setState(() {});

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.speech.addListener(_rebuild);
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
      hasVoice: widget.speech.hasVoice,
      speechFailed: widget.speech.hasFailed,
      hasSystemVoice: widget.speech.hasSystemVoice,
      // iPhone sets the first flag, Android the second.
      reduceMotion: system.reduceMotion || system.disableAnimations,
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
    required this.hasVoice,
    required this.speechFailed,
    required this.hasSystemVoice,
    required this.reduceMotion,
    required this.reduceTransparency,
    required super.child,
  });

  final DateTime Function() now;

  /// See [dayNumber]. Screens that depend on it are built again on a new day.
  final int day;

  /// A screen that shows data from here listens to it with a `ListenableBuilder`.
  final Store store;

  /// Also to be listened to.
  final DraftPhotos photos;
  final Backup backup;
  final Languages languages;
  final AiKeys keys;
  final AiClient ai;
  final Speech speech;

  /// See [Speech.hasVoice].
  final bool? hasVoice;

  /// See [Speech.hasFailed].
  final bool speechFailed;

  /// See [Speech.hasSystemVoice].
  final bool? hasSystemVoice;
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
      hasVoice != oldWidget.hasVoice ||
      speechFailed != oldWidget.speechFailed ||
      hasSystemVoice != oldWidget.hasSystemVoice ||
      reduceMotion != oldWidget.reduceMotion ||
      reduceTransparency != oldWidget.reduceTransparency;
}
