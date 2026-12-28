import 'dart:math';

import 'package:flutter/cupertino.dart';

import '../app_scope.dart';
import '../speech/speech.dart';
import '../theme/theme.dart';
import 'app_icon.dart';
import 'glass.dart';
import 'pressable.dart';
import 'running_drop.dart';

class AppTab {
  const AppTab(this.icon, this.label, this.screen);

  final String icon;
  final String label;
  final Widget screen;
}

/// Tabs with their own screen stacks and a translucent menu that stays over them.
class TabShell extends StatefulWidget {
  const TabShell({
    super.key,
    required this.label,
    required this.tabs,
    this.epoch = 0,
  });

  /// Read aloud as the name of the menu.
  final String label;
  final List<AppTab> tabs;

  /// A new number closes everything that is open in the other tabs. The current one stays: it is
  /// where the number has changed, and it tells the user about that.
  final int epoch;

  @override
  State<TabShell> createState() => _TabShellState();
}

class _TabShellState extends State<TabShell> {
  int _current = 0;
  late final _speech = AppScope.of(context).speech;
  late final _sounds = AppScope.of(context).sounds;
  late final _haptics = AppScope.of(context).haptics;
  late final _observers = [for (final _ in widget.tabs) _newObservers()];
  late final _epochs = [for (final _ in widget.tabs) widget.epoch];

  List<NavigatorObserver> _newObservers() => [
    SpeechObserver(_speech, _sounds, _haptics),
  ];

  @override
  void didUpdateWidget(TabShell old) {
    super.didUpdateWidget(old);
    if (widget.epoch == old.epoch) return;
    for (var i = 0; i < widget.tabs.length; i++) {
      if (i == _current) continue;
      _epochs[i] = widget.epoch;
      // An observer cannot move from one navigator to another.
      _observers[i] = _newObservers();
    }
  }

  void _show(int tab) {
    if (tab != _current) {
      _speech.stop();
      _sounds.cancel();
      _haptics.cancel();
    }
    setState(() => _current = tab);
  }

  @override
  Widget build(BuildContext context) {
    final c = AppTheme.of(context);
    final media = MediaQuery.of(context);
    final height = Sizes.menu + media.viewPadding.bottom;
    return Stack(
      children: [
        Positioned.fill(
          child: MediaQuery(
            // Screens treat the menu as part of the system inset.
            data: media.copyWith(
              padding: media.padding.copyWith(
                bottom: max(0, height - media.viewInsets.bottom),
              ),
            ),
            child: IndexedStack(
              index: _current,
              children: [
                for (final (i, tab) in widget.tabs.indexed)
                  // Without TickerMode a hidden tab would catch the system "back".
                  TickerMode(
                    enabled: i == _current,
                    child: ExcludeFocus(
                      excluding: i != _current,
                      child: CupertinoTabView(
                        key: ValueKey(_epochs[i]),
                        navigatorObservers: _observers[i],
                        builder: (_) => tab.screen,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          height: height + Sizes.softEdge,
          child: Glass(softTop: true, tint: c.glass, solid: c.sheet),
        ),
        Positioned(
          left: Space.s4,
          right: Space.s4,
          bottom: media.viewPadding.bottom,
          height: Sizes.menu,
          // The menu keeps its height, so its labels grow only up to 14 pt.
          child: MediaQuery.withClampedTextScaling(
            maxScaleFactor: 1.2,
            child: Semantics(
              container: true,
              explicitChildNodes: true,
              label: widget.label,
              child: RunningDrop(
                place: _current,
                places: widget.tabs.length,
                builder: (drop, repaint) => Stack(
                  fit: StackFit.expand,
                  children: [
                    // Laid out as a tab, so the drop is as high as the icons.
                    _column(
                      RepaintBoundary(
                        child: CustomPaint(
                          size: Size(double.infinity, Sizes.tabSpot.height),
                          painter: DropPainter(
                            drop,
                            places: widget.tabs.length,
                            spot: Sizes.tabSpot,
                            color: c.pri,
                            radius: Radii.work,
                            repaint: repaint,
                          ),
                        ),
                      ),
                      const ExcludeSemantics(
                        child: Text(' ', style: AppText.tab),
                      ),
                    ),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final (i, tab) in widget.tabs.indexed)
                          Expanded(
                            child: Pressable(
                              selected: i == _current,
                              onTap: () => _show(i),
                              child: _item(c, tab, drop.covers(i)),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _column(Widget icon, Widget label) => Column(
    mainAxisAlignment: MainAxisAlignment.center,
    spacing: 3,
    children: [icon, label],
  );

  Widget _item(AppColors c, AppTab tab, bool isOnDrop) => _column(
    // The drop has a fixed size, and so does the icon on it.
    SizedBox.fromSize(
      size: Sizes.tabSpot,
      child: Center(
        child: MediaQuery.withNoTextScaling(
          child: AppIcon(tab.icon, color: isOnDrop ? c.onPri : c.ink),
        ),
      ),
    ),
    Text(
      tab.label,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: AppText.tab.copyWith(color: c.ink),
    ),
  );
}
