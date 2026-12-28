import 'dart:math';

import 'package:flutter/widgets.dart';

import '../ink/ink_level.dart';
import '../l10n/app_localizations.dart';
import '../study/word_level.dart';
import '../theme/theme.dart';
import 'measure_text.dart';
import 'word_levels.dart';

/// A new level of a word after an answer. It [hasGrown] when a right answer has made it higher.
typedef NewLevel = ({WordLevel from, WordLevel to, bool hasGrown});

/// The new level right after an answer. Is not read aloud: the title of the answer tells it.
class LevelTag extends StatelessWidget {
  const LevelTag(
    this.level, {
    super.key,
    required this.clock,
    required this.markKey,
    this.isInTitle = false,
  });

  final NewLevel level;

  /// Runs for [Motion.scene] from the answer on.
  final Animation<double> clock;

  /// The place where the drop lands.
  final GlobalKey markKey;

  /// A little higher in the title of the panel.
  final bool isInTitle;

  static const _padding = EdgeInsets.only(left: Sizes.level + 2, right: 10);
  static final _style = AppText.foot.copyWith(
    fontWeight: FontWeight.w600,
    height: 1,
  );

  static final _maxScale = Sizes.levelText / _style.fontSize!;

  static String _textOf(BuildContext context, NewLevel level) {
    final l10n = AppLocalizations.of(context);
    final name = levelName(l10n, level.to);
    return level.hasGrown ? name : l10n.levelIs(name);
  }

  /// To find a place for it before it is seen.
  static Size sizeOf(BuildContext context, NewLevel level) {
    final size = MediaQuery.textScalerOf(context).scale(_style.fontSize!);
    final text = measureText(context, _textOf(context, level), _style).line;
    return Size(
      _padding.horizontal + text * min(1, Sizes.levelText / size),
      Sizes.level,
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = AppTheme.of(context);
    return ExcludeSemantics(
      child: MediaQuery.withClampedTextScaling(
        maxScaleFactor: _maxScale,
        child: Builder(
          builder: (context) {
            final text = MediaQuery.textScalerOf(context)
                .scale(_style.fontSize!);
            final plate = isInTitle
                ? max(Sizes.levelTagInTitle, 1.5 * text)
                : Sizes.levelTag;
            return SizedBox(
              height: Sizes.level,
              child: Stack(
                children: [
                  Positioned.fill(
                    top: (Sizes.level - plate) / 2,
                    bottom: (Sizes.level - plate) / 2,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: c.linkSoft,
                        borderRadius: Radii.tag,
                        border: Border.all(
                          color: c.line,
                          width: 1.5,
                          strokeAlign: BorderSide.strokeAlignOutside,
                        ),
                      ),
                    ),
                  ),
                  Padding(
                    padding: _padding,
                    child: Center(
                      widthFactor: 1,
                      child: Text(
                        _textOf(context, level),
                        style: _style.copyWith(color: c.ink),
                        softWrap: false,
                      ),
                    ),
                  ),
                  // Does not grow with the text: the options are near.
                  MediaQuery.withNoTextScaling(
                    child: AnimatedBuilder(
                      animation: clock,
                      builder: (_, _) {
                        final wait = level.hasGrown
                            ? Motion.hopWait + Motion.hop
                            : Motion.levelWait;
                        return LevelMark(
                          clock.value * Motion.scene.inMicroseconds <
                                  wait.inMicroseconds
                              ? level.from
                              : level.to,
                          key: markKey,
                          line: c.ink2,
                          isCalm: !level.hasGrown,
                        );
                      },
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
