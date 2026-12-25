import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';

import '../data/languages.dart';
import '../data/models.dart';
import '../theme/theme.dart';

/// Text field with a label above and an error or a warning below. It grows to show the whole
/// text, but the text itself has no line breaks.
class AppField extends StatelessWidget {
  const AppField({
    super.key,
    required this.label,
    this.showLabel = true,
    this.controller,
    this.placeholder,
    this.error,
    this.warning,
    this.autocorrect = true,
    this.focusNode,
    this.language,
    this.strong = false,
    this.singleLine = false,
    this.autofocus = false,
    this.next = false,
    this.onSubmit,
  });

  final String label;

  /// Without it the label is only read aloud.
  final bool showLabel;
  final TextEditingController? controller;
  final String? placeholder;
  final String? error;

  /// Shown instead of an error when nothing has to be corrected.
  final String? warning;

  /// Also turns suggestions, automatic quotes and dashes, and learning from the text on or off.
  final bool autocorrect;
  final FocusNode? focusNode;

  /// Sets the writing direction; without it the text follows the interface.
  final Language? language;

  /// For the word being learned.
  final bool strong;

  /// Scrolls sideways instead of growing. Line breaks are removed, not replaced with spaces.
  final bool singleLine;
  final bool autofocus;

  /// The return key goes to the next field instead of closing the keyboard.
  final bool next;

  /// Called by the return key, which then leaves the keyboard open.
  final VoidCallback? onSubmit;

  @override
  Widget build(BuildContext context) {
    final c = AppTheme.of(context);
    final field = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Space.s4,
      children: [
        if (showLabel) Text(label, style: AppText.foot.copyWith(color: c.ink2)),
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: Sizes.input),
          child: CupertinoTextField(
            controller: controller,
            placeholder: placeholder,
            autofocus: autofocus,
            maxLines: singleLine ? 1 : null,
            // Otherwise a growing field gets a return key that adds lines.
            keyboardType: TextInputType.text,
            textAlignVertical: TextAlignVertical.center,
            inputFormatters: [
              if (!singleLine)
                FilteringTextInputFormatter.deny(
                  lineBreaks,
                  replacementString: ' ',
                ),
            ],
            textInputAction: next ? TextInputAction.next : null,
            onEditingComplete: onSubmit,
            autocorrect: autocorrect,
            enableSuggestions: autocorrect,
            smartQuotesType: autocorrect ? null : SmartQuotesType.disabled,
            smartDashesType: autocorrect ? null : SmartDashesType.disabled,
            enableIMEPersonalizedLearning: autocorrect,
            focusNode: focusNode,
            textDirection: language?.direction,
            placeholderStyle: AppText.body.copyWith(color: c.ink2),
            style: (strong ? AppText.answer : AppText.body).copyWith(
              color: c.ink,
            ),
            cursorColor: c.link,
            padding: const EdgeInsets.symmetric(
              horizontal: Space.s16,
              vertical: Space.s12,
            ),
            // Keeps the field clear of the floating panels when it gets focus.
            scrollPadding:
                const EdgeInsets.all(Space.s20) + MediaQuery.paddingOf(context),
            decoration: BoxDecoration(
              color: c.field,
              borderRadius: BorderRadius.circular(Radii.work),
              border: error == null
                  ? Border.all(color: c.line, width: 1.5)
                  : Border.all(color: c.danger, width: 2.5),
            ),
          ),
        ),
        if (error ?? warning case final text?)
          Semantics(
            liveRegion: true,
            child: Text(
              text,
              style: AppText.foot.copyWith(
                color: error == null ? c.warn : c.danger,
              ),
            ),
          ),
      ],
    );
    return MergeSemantics(
      child: showLabel ? field : Semantics(label: label, child: field),
    );
  }
}
