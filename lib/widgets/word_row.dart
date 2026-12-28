import 'package:flutter/widgets.dart';

import '../data/models.dart';
import '../theme/theme.dart';
import 'app_icon.dart';
import 'language_text.dart';
import 'measure_text.dart';
import 'pressable.dart';

/// A word in a `RowGroup`.
class WordRow extends StatelessWidget {
  const WordRow(
    this.word, {
    super.key,
    this.isOff = false,
    this.marks = const [],
    required this.onTap,
    this.trailing,
  });

  final ItemInput word;

  /// Pale, for a word that will not be added.
  final bool isOff;

  /// What the user should know about the word, under it.
  final List<WordMark> marks;
  final VoidCallback onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Pressable(
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: Sizes.row),
            padding: const EdgeInsets.symmetric(vertical: Space.s12),
            alignment: AlignmentDirectional.centerStart,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                WordSummary(
                  word,
                  style: isOff
                      ? AppText.answer.copyWith(
                          color: AppTheme.of(context).ink2,
                        )
                      : AppText.answer,
                ),
                ...marks,
              ],
            ),
          ),
        ),
      ),
      ?trailing,
    ],
  );
}

class WordMark extends StatelessWidget {
  /// The user has to look at the word.
  const WordMark.doubt(this.text, {super.key}) : _icon = 'warn';

  /// The word is already in a lesson.
  const WordMark.known(this.text, {super.key}) : _icon = 'book';

  /// The word was answered right today.
  const WordMark.checked(this.text, {super.key}) : _icon = 'ok';

  final String text;
  final String _icon;

  @override
  Widget build(BuildContext context) {
    final c = AppTheme.of(context);
    final color = _icon == 'warn' ? c.warn : c.ink;
    return Padding(
      padding: const EdgeInsets.only(top: Space.s4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: Space.s4,
        children: [
          AppIcon(_icon, color: color),
          Flexible(
            child: Container(
              // A single line may be lower than the icon and stands in the middle of it.
              constraints: BoxConstraints(minHeight: AppIcon.sizeOf(context)),
              alignment: AlignmentDirectional.centerStart,
              child: LayoutBuilder(
                builder: (context, box) => FittingText(
                  text,
                  style: AppText.foot.copyWith(
                    color: color,
                    fontWeight: FontWeight.w600,
                  ),
                  width: box.maxWidth,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
