import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../app_scope.dart';
import '../theme/theme.dart';
import 'glass.dart';
import 'nav_bar.dart';

/// A screen: one scrolling list under a floating top bar and floating bottom buttons.
class AppPage extends StatefulWidget {
  const AppPage({
    super.key,
    required this.title,
    this.work = false,
    this.navBar = true,
    this.leading,
    this.trailing,
    this.footer,
    required this.children,
  });

  final String title;

  /// Pale background of the work screens instead of the study one.
  final bool work;
  final bool navBar;
  final Widget? leading;
  final Widget? trailing;

  /// Buttons fixed at the bottom.
  final Widget? footer;
  final List<Widget> children;

  @override
  State<AppPage> createState() => _AppPageState();
}

class _AppPageState extends State<AppPage> with WidgetsBindingObserver {
  bool _above = false;
  bool _below = false;
  double _footerHeight = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Only iPhone sends this, and to every live page at once.
  @override
  void handleStatusBarTap() {
    final scroll = PrimaryScrollController.of(context);
    if (!scroll.hasClients || !_isOnTop()) return;
    if (AppScope.of(context).reduceMotion) {
      scroll.jumpTo(0);
    } else {
      // The same motion as in CupertinoPageScaffold.
      scroll.animateTo(
        0,
        duration: const Duration(milliseconds: 500),
        curve: Curves.linearToEaseOut,
      );
    }
  }

  /// Whether a touch in the screen corner would reach this page: not on a
  /// hidden tab and not under another screen.
  bool _isOnTop() {
    final page = context.findRenderObject();
    final hits = HitTestResult();
    WidgetsBinding.instance.hitTestInView(
      hits,
      Offset.zero,
      View.of(context).viewId,
    );
    return hits.path.any((hit) => hit.target == page);
  }

  bool _onMetrics(ScrollMetrics metrics) {
    if (metrics.axis != Axis.vertical) return false;
    final above = metrics.extentBefore > 0;
    final below = metrics.extentAfter > 0;
    if (above != _above || below != _below) {
      setState(() {
        _above = above;
        _below = below;
      });
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final c = AppTheme.of(context);
    final page = widget.work ? c.bgWork : c.bg;
    final media = MediaQuery.of(context);
    final footer = widget.footer;
    final top = media.padding.top + (widget.navBar ? Sizes.navBar : 0);
    final bottom = footer == null ? media.padding.bottom : _footerHeight;
    return ColoredBox(
      color: page,
      child: Padding(
        // The keyboard shortens the page, so the buttons stay above it.
        padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
        child: Stack(
          children: [
            Positioned.fill(
              child: MediaQuery(
                data: media
                    .removeViewInsets(removeBottom: true)
                    .copyWith(
                      padding: media.padding.copyWith(top: top, bottom: bottom),
                    ),
                child: NotificationListener<ScrollMetricsNotification>(
                  onNotification: (n) => n.depth == 0 && _onMetrics(n.metrics),
                  child: NotificationListener<ScrollUpdateNotification>(
                    onNotification: (n) =>
                        n.depth == 0 && _onMetrics(n.metrics),
                    child: ListView(
                      padding: EdgeInsets.fromLTRB(
                        Space.s16,
                        top + Space.s12,
                        Space.s16,
                        bottom + Space.s20,
                      ),
                      children: [
                        Semantics(
                          header: true,
                          child: DisplayTextScale(
                            child: Text(
                              widget.title,
                              style: AppText.largeTitle,
                            ),
                          ),
                        ),
                        const SizedBox(height: Space.s16),
                        ...widget.children,
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: top + Sizes.softEdge,
              child: Glass(
                visible: _above,
                softTop: false,
                tint: page.withValues(alpha: .8),
                solid: page,
              ),
            ),
            if (widget.navBar)
              Positioned(
                top: media.padding.top,
                left: 0,
                right: 0,
                child: NavBar(
                  leading: widget.leading,
                  title: widget.title,
                  showTitle: _above,
                  trailing: widget.trailing,
                ),
              ),
            if (footer != null) ...[
              Positioned(
                bottom: 0,
                left: 0,
                right: 0,
                height: _footerHeight + Sizes.softEdge,
                child: Glass(
                  visible: _below,
                  softTop: true,
                  tint: page.withValues(alpha: .8),
                  solid: page,
                ),
              ),
              Positioned(
                bottom: 0,
                left: 0,
                right: 0,
                child: _ReportHeight(
                  onChange: (height) => setState(() => _footerHeight = height),
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      Space.s16,
                      Space.s8,
                      Space.s16,
                      media.padding.bottom + Space.s8,
                    ),
                    child: footer,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Tells the height of [child] after layout, so the list can end above it.
class _ReportHeight extends SingleChildRenderObjectWidget {
  const _ReportHeight({required this.onChange, required super.child});

  final ValueChanged<double> onChange;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderReportHeight(onChange);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderReportHeight renderObject,
  ) => renderObject.onChange = onChange;
}

class _RenderReportHeight extends RenderProxyBox {
  _RenderReportHeight(this.onChange);

  ValueChanged<double> onChange;
  double? _last;

  @override
  void performLayout() {
    super.performLayout();
    if (size.height == _last) return;
    _last = size.height;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (attached) onChange(size.height);
    });
  }
}
