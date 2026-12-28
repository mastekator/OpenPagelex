import 'package:flutter/widgets.dart';

import '../theme/theme.dart';
import 'measure_text.dart';
import 'nav_bar.dart';
import 'steps.dart';

/// What is happening, in the middle of the screen.
class StatusPage extends StatelessWidget {
  const StatusPage({
    super.key,
    required this.preview,
    this.barTitle,
    required this.title,
    this.name,
    required this.text,
    this.leading,
    this.footer,
    this.child,
  });

  final Widget? preview;

  /// Between the buttons of the bar.
  final String? barTitle;
  final String title;

  /// Under the [title]: what it is about.
  final Widget? name;

  /// The parts between asterisks are bold.
  final String text;
  final NavButton? leading;
  final Widget? footer;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final c = AppTheme.of(context);
    return ColoredBox(
      color: c.bgWork,
      child: SafeArea(
        child: Column(
          children: [
            NavBar(
              leading: leading,
              title: barTitle ?? '',
              showTitle: barTitle != null,
              readAloud: barTitle != null,
            ),
            Expanded(
              child: LayoutBuilder(
                builder: (context, box) => SingleChildScrollView(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: box.maxHeight),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: Space.s24,
                        vertical: Space.s16,
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          if (preview case final preview?) ...[
                            preview,
                            const SizedBox(height: Space.s24),
                          ],
                          Semantics(
                            header: true,
                            liveRegion: true,
                            child: DisplayTextScale(
                              child: FittingParagraph(
                                title,
                                textAlign: TextAlign.center,
                                style: AppText.title,
                              ),
                            ),
                          ),
                          if (name case final name?) ...[
                            const SizedBox(height: Space.s8),
                            name,
                          ],
                          const SizedBox(height: Space.s8),
                          MarkedText(
                            text,
                            textAlign: TextAlign.center,
                            style: AppText.sub.copyWith(color: c.ink2),
                          ),
                          if (child case final child?) ...[
                            const SizedBox(height: Space.s24),
                            child,
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            if (footer case final footer?)
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: Space.s16,
                  vertical: Space.s8,
                ),
                child: footer,
              ),
          ],
        ),
      ),
    );
  }
}
