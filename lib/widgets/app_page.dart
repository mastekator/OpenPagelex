import 'dart:math';
import 'dart:ui' show lerpDouble;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../app_scope.dart';
import '../theme/theme.dart';
import 'glass.dart';
import 'nav_bar.dart';
import 'pressable.dart';

/// A screen: one scrolling list under a floating top bar and floating bottom buttons.
class AppPage extends StatefulWidget {
  const AppPage({
    super.key,
    this.title,
    this.heading,
    this.centerTitle = false,
    this.work = false,
    this.navBar = true,
    this.bar,
    this.leading,
    this.trailing,
    this.footer,
    this.footerColor,
    this.more,
    this.over,
    required this.children,
    this.sliver,
    this.bottom,
    this.backdrop,
  }) : assert(title != null || bar != null),
       assert(sliver == null || bottom == null),
       assert(over == null || footer != null);

  /// Null on a screen with its own [bar].
  final String? title;
  final bool centerTitle;

  /// Replaces the large [title] on the page: a text in another language has its own look.
  final Widget? heading;

  /// Pale background of the work screens instead of the study one.
  final bool work;
  final bool navBar;

  /// Replaces the navigation line. May be higher than it.
  final Widget? bar;
  final NavButton? leading;
  final NavButton? trailing;

  /// Buttons fixed at the bottom.
  final Widget? footer;

  /// Solid background of the [footer], when it continues [bottom].
  final Color? footerColor;

  /// While the page goes on under the [footer]: its text fades over this height, and the tag stands
  /// there on the right. Not read aloud.
  final ({double fade, Widget tag})? more;

  /// A button in the middle over the [footer], which comes and goes. The soft edge of the footer
  /// goes up behind it. Read aloud after the page.
  final ({bool isShown, Widget button})? over;
  final List<Widget> children;

  /// Goes on after the [children], for a long list that is not built whole.
  final Widget? sliver;

  /// As wide as the page and goes down to its end, even if there are few [children]. Has to leave
  /// room for the [footer], which is the bottom padding of [MediaQuery].
  final Widget? bottom;

  /// A picture under the list: takes no touches and is not read aloud. A screen has it always or
  /// never, otherwise the list would lose its state.
  final Widget? backdrop;

  @override
  State<AppPage> createState() => _AppPageState();
}

class _AppPageState extends State<AppPage> with WidgetsBindingObserver {
  bool _above = false;

  /// Of the panel at the top. Apart from the state: the page is not built again as it scrolls.
  final _topGlass = ValueNotifier<double>(0);
  bool _below = false;
  double _barHeight = Sizes.navBar;

  /// Without the room for the system under it: a height is told one frame late, and when the
  /// keyboard leaves, the list would spring back to an end that is too high.
  double _footerHeight = 0;

  /// Of the button in [AppPage.over].
  double _overHeight = Sizes.touch;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _topGlass.dispose();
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
    _topGlass.value = min(1, metrics.extentBefore / Sizes.topFade);
    final above = metrics.extentBefore > 0;
    // A smooth scroll may end a part of a point before the end.
    final below = metrics.extentAfter > 1;
    if (above != _above || below != _below) {
      setState(() {
        _above = above;
        _below = below;
      });
    }
    return false;
  }

  /// The [button] of [AppPage.over] and the soft [edge] behind it, on the way from 0 to 1.
  Widget _over(
    Widget button,
    double t,
    double bottom,
    Widget Function(double over, {bool isShown}) edge,
  ) {
    final way = Curves.easeOutCubic.transform(t);
    final top = Space.s8 + _overHeight + Sizes.lineButtonFade;
    return Stack(
      children: [
        edge(lerpDouble(Sizes.softEdge, top, way)!, isShown: t > 0),
        if (t > 0)
          Positioned(
            bottom: bottom + Space.s8 - Sizes.lineButtonRise * (1 - way),
            left: Space.s16,
            right: Space.s16,
            child: IgnorePointer(
              ignoring: !widget.over!.isShown,
              child: inOrder(
                1.5,
                Opacity(
                  opacity: min(
                    1,
                    t * Motion.comes.inMilliseconds / Motion.cue.inMilliseconds,
                  ),
                  child: ExcludeSemantics(
                    excluding: !widget.over!.isShown,
                    child: _ReportHeight(
                      onChange: (height) =>
                          setState(() => _overHeight = height),
                      child: Center(heightFactor: 1, child: button),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = AppTheme.of(context);
    final page = widget.work ? c.bgWork : c.bg;
    final media = MediaQuery.of(context);
    final footer = widget.footer;
    final footerColor = widget.footerColor ?? page;
    final title = widget.title;
    final bar =
        widget.bar ??
        (widget.navBar
            ? NavBar(
                leading: widget.leading,
                title: title!,
                showTitle: _above,
                trailing: widget.trailing,
              )
            : null);
    // Without buttons the line has only the title, which is not read aloud.
    final barIsRead =
        widget.bar != null || widget.leading != null || widget.trailing != null;
    final top = media.padding.top + (bar == null ? 0 : _barHeight);
    final bottom = media.padding.bottom + (footer == null ? 0 : _footerHeight);
    Widget edge(double over, {bool isShown = false}) => Positioned(
      bottom: 0,
      left: 0,
      right: 0,
      height: bottom + over,
      child: Glass(
        visible: _below || isShown,
        softTop: true,
        tint: footerColor.withValues(alpha: .8),
        solid: footerColor,
      ),
    );
    return ColoredBox(
      color: page,
      child: Padding(
        // The keyboard shortens the page, so the buttons stay above it.
        padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
        child: FocusTraversalGroup(
          policy: OrderedTraversalPolicy(),
          child: Stack(
            children: [
              if (widget.backdrop case final backdrop?)
                Positioned.fill(
                  child: IgnorePointer(
                    child: ExcludeSemantics(child: backdrop),
                  ),
                ),
              Positioned.fill(
                child: inOrder(
                  1,
                  MediaQuery(
                    data: media
                        .removeViewInsets(removeBottom: true)
                        .copyWith(
                          padding: media.padding.copyWith(
                            top: top,
                            bottom: bottom,
                          ),
                        ),
                    child: NotificationListener<ScrollMetricsNotification>(
                      onNotification: (n) =>
                          n.depth == 0 && _onMetrics(n.metrics),
                      child: NotificationListener<ScrollUpdateNotification>(
                        onNotification: (n) =>
                            n.depth == 0 && _onMetrics(n.metrics),
                        child: CoveredEnd(
                          widget.over?.isShown ?? false
                              ? Space.s8 +
                                    _overHeight +
                                    Sizes.lineButtonFade -
                                    Space.s20
                              : 0,
                          child: CustomScrollView(
                            // Tab finds only what is built. The demo has little on a page, so all of it
                            // is.
                            scrollCacheExtent: kIsWeb
                                ? const ScrollCacheExtent.pixels(1e5)
                                : null,
                            slivers: [
                              SliverPadding(
                                padding: EdgeInsets.fromLTRB(
                                  Space.s16,
                                  top + Space.s12,
                                  Space.s16,
                                  widget.bottom == null && widget.sliver == null
                                      ? bottom + Space.s20
                                      : 0,
                                ),
                                sliver: SliverList.list(
                                  children: [
                                    if (title != null) ...[
                                      Semantics(
                                        header: true,
                                        child:
                                            widget.heading ??
                                            DisplayTextScale(
                                              child: Text(
                                                title,
                                                textAlign: widget.centerTitle
                                                    ? TextAlign.center
                                                    : null,
                                                style: AppText.largeTitle,
                                              ),
                                            ),
                                      ),
                                      const SizedBox(height: Space.s16),
                                    ],
                                    ...widget.children,
                                  ],
                                ),
                              ),
                              if (widget.sliver case final sliver?)
                                SliverPadding(
                                  padding: EdgeInsets.fromLTRB(
                                    Space.s16,
                                    0,
                                    Space.s16,
                                    bottom + Space.s20,
                                  ),
                                  sliver: sliver,
                                ),
                              if (widget.bottom case final bottom?)
                                SliverFillRemaining(
                                  hasScrollBody: false,
                                  child: Align(
                                    alignment: Alignment.bottomCenter,
                                    child: bottom,
                                  ),
                                ),
                            ],
                          ),
                        ),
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
                  strength: _topGlass,
                  softTop: false,
                  tint: page.withValues(alpha: .8),
                  solid: page,
                ),
              ),
              if (bar != null)
                Positioned(
                  top: media.padding.top,
                  left: 0,
                  right: 0,
                  child: _ReportHeight(
                    onChange: (height) {
                      if (height != _barHeight) {
                        setState(() => _barHeight = height);
                      }
                    },
                    child: barIsRead ? inOrder(0, bar) : bar,
                  ),
                ),
              if (footer != null) ...[
                if (widget.over case final over?)
                  Positioned.fill(
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0, end: over.isShown ? 1 : 0),
                      duration: AppScope.of(context).reduceMotion
                          ? Duration.zero
                          : Motion.comes,
                      builder: (_, t, _) => _over(over.button, t, bottom, edge),
                    ),
                  )
                else
                  edge(Sizes.softEdge),
                if (widget.more case final more?)
                  Positioned(
                    bottom: bottom,
                    left: 0,
                    right: 0,
                    child: IgnorePointer(
                      ignoring: !_below,
                      child: ExcludeSemantics(
                        child: TweenAnimationBuilder<double>(
                          tween: Tween(begin: 0, end: _below ? 1 : 0),
                          duration: Motion.cue,
                          builder: (_, t, child) =>
                              Opacity(opacity: t, child: child),
                          child: Stack(
                            alignment: Alignment.bottomRight,
                            children: [
                              IgnorePointer(
                                child: Container(
                                  height: more.fade,
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      begin: Alignment.topCenter,
                                      end: Alignment.bottomCenter,
                                      stops: const [0, .72],
                                      colors: [
                                        footerColor.withValues(alpha: 0),
                                        footerColor,
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                              Padding(
                                padding: const EdgeInsets.only(
                                  right: Space.s16,
                                ),
                                child: more.tag,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                Positioned(
                  // The same buttons when [AppPage.more] comes: the focus stays on them.
                  key: const ValueKey('footer'),
                  bottom: 0,
                  left: 0,
                  right: 0,
                  child: inOrder(
                    2,
                    Container(
                      color: widget.footerColor,
                      padding: EdgeInsets.only(bottom: media.padding.bottom),
                      child: _ReportHeight(
                        onChange: (height) =>
                            setState(() => _footerHeight = height),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: Space.s16,
                            vertical: Space.s8,
                          ),
                          child: footer,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// A part of the page that a screen reader reads and Tab reaches as the [order]th one. The bar
/// lies over the list, so without this it would come after the whole list.
Widget inOrder(double order, Widget child) => Semantics(
  container: true,
  explicitChildNodes: true,
  sortKey: OrdinalSortKey(order),
  child: FocusTraversalOrder(
    order: NumericFocusOrder(order),
    child: FocusTraversalGroup(child: child),
  ),
);

/// Tells the height of [child] after layout, so the list can start or end next to it.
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
