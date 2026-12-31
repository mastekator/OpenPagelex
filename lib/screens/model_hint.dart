import 'package:flutter/widgets.dart';

import '../ai/providers.dart';
import '../app_scope.dart';
import '../l10n/app_localizations.dart';
import '../theme/theme.dart';
import '../widgets/app_icon.dart';
import '../widgets/app_page_route.dart';
import '../widgets/measure_text.dart';
import '../widgets/pressable.dart';
import '../widgets/store_builder.dart';
import 'model.dart';

/// Tells that a model outside the recommended ones may write worse texts, and leads to the choice.
/// Follows the choice by itself.
class ModelHint extends StatelessWidget {
  /// Before a text is written.
  const ModelHint({super.key, required Widget this.otherwise})
    : author = null,
      heard = null;

  /// Over a text of [author] that is not saved.
  const ModelHint.draft(AiChoice this.author, {super.key, this.heard})
    : otherwise = null;

  final AiChoice? author;

  /// The choice that a screen reader has told already.
  final AiChoice? heard;

  /// Shown when there is nothing to tell.
  final Widget? otherwise;

  @override
  Widget build(BuildContext context) => StoreBuilder((context) {
    final l10n = AppLocalizations.of(context);
    final now = chosenAi(AppScope.of(context).store);
    final model = now.model;
    final best = now.provider.models.first;
    final isRecommended = now.provider.models.contains(model);
    final author = this.author;
    if (author == null) {
      return isRecommended
          ? otherwise!
          : HintPlate(l10n.modelMayWriteWorse(model, best));
    }
    if (author == now && isRecommended) return const SizedBox();
    return Padding(
      padding: const EdgeInsets.only(top: Space.s12),
      child: author == now
          ? HintPlate(l10n.modelWroteText(model, best))
          : HintPlate(
              l10n.modelChosenNow(model),
              canChoose: false,
              isNews: now != heard,
            ),
    );
  });
}

/// The hint as it looks. Tests of long names need it: the recommended models are fixed.
class HintPlate extends StatelessWidget {
  const HintPlate(
    this.text, {
    super.key,
    this.canChoose = true,
    this.isNews = false,
  });

  /// Names of models stand between asterisks.
  final String text;
  final bool canChoose;

  /// Read aloud as soon as it appears.
  final bool isNews;

  /// Longer names go on in the next line, as any name does in a larger text.
  static const _maxWhole = 24, _maxWholeScale = 1.3;

  static final _style = AppText.sub.copyWith(fontWeight: FontWeight.w600);

  /// Goes from left to right in any language, and stays in one line of [width] if it may.
  static String _shown(BuildContext context, String name, double width) {
    final whole = name.replaceAll('-', '\u2011');
    final isWhole =
        name.length <= _maxWhole &&
        MediaQuery.textScalerOf(context).scale(1) <= _maxWholeScale &&
        // With the mark that may stand after it.
        measureText(context, '$whole,', _style).line <= width;
    // By itself a line does not end between a hyphen and a digit.
    final shown = isWhole ? whole : name.replaceAll('-', '-\u200B');
    return '\u2066$shown\u2069';
  }

  @override
  Widget build(BuildContext context) {
    final c = AppTheme.of(context);
    final icon = AppIcon('pen', color: c.link);
    final isLarge = MediaQuery.textScalerOf(context).scale(1) > 1.6;
    final parts = text.split('*');
    final words = LayoutBuilder(
      builder: (context, box) => MediaQuery.withClampedTextScaling(
        // Names do not make the text smaller.
        maxScaleFactor: FittingText.maxScale(
          context,
          [
            for (final (i, part) in parts.indexed)
              if (i.isEven) (part, AppText.sub),
          ],
          size: AppText.sub.fontSize!,
          width: box.maxWidth,
        ),
        child: Text.rich(
          TextSpan(
            children: [
              for (final (i, part) in parts.indexed)
                i.isEven
                    ? TextSpan(text: part)
                    : TextSpan(
                        text: _shown(context, part, box.maxWidth),
                        style: _style,
                      ),
            ],
          ),
          semanticsLabel: parts.join(),
          style: AppText.sub.copyWith(color: c.ink),
        ),
      ),
    );
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(container: true, liveRegion: isNews, child: words),
        if (canChoose)
          Pressable(
            onTap: () => Navigator.push(
              context,
              AppPageRoute<void>(builder: (_) => const ModelScreen()),
            ),
            focusLine: const FocusLine.row(),
            child: DisplayTextScale(
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: Sizes.quietButton),
                child: Padding(
                  // Two lines of a larger text do not touch the edge.
                  padding: const EdgeInsets.symmetric(vertical: Space.s8),
                  child: Row(
                    spacing: Space.s4,
                    children: [
                      Flexible(
                        child: Text(
                          AppLocalizations.of(context).chooseModel,
                          style: AppText.headline.copyWith(color: c.link),
                        ),
                      ),
                      AppIcon('chevron_right', color: c.link),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
    return Container(
      padding: const EdgeInsets.all(Space.s12)
          .copyWith(bottom: canChoose ? 0 : null),
      decoration: BoxDecoration(
        color: c.hint,
        borderRadius: BorderRadius.circular(Radii.work),
      ),
      child: isLarge
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: Space.s8,
              children: [
                Align(alignment: AlignmentDirectional.centerStart, child: icon),
                content,
              ],
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: Space.s8,
              children: [
                icon,
                Expanded(child: content),
              ],
            ),
    );
  }
}
