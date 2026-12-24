import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// What the whole app depends on. Tests pass fakes here.
class AppScope extends StatefulWidget {
  const AppScope({super.key, this.now = DateTime.now, required this.child});

  /// The only source of the current time: "today" is never read from anywhere else.
  final DateTime Function() now;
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

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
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
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAccessibilityFeatures() => setState(() {});

  @override
  Widget build(BuildContext context) {
    final system = View.of(context).platformDispatcher.accessibilityFeatures;
    return AppScopeData(
      now: widget.now,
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
    required this.reduceMotion,
    required this.reduceTransparency,
    required super.child,
  });

  final DateTime Function() now;
  final bool reduceMotion;
  final bool reduceTransparency;

  @override
  bool updateShouldNotify(AppScopeData oldWidget) =>
      now != oldWidget.now ||
      reduceMotion != oldWidget.reduceMotion ||
      reduceTransparency != oldWidget.reduceTransparency;
}
