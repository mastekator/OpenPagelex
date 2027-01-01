import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';

import '../data/languages.dart';
import '../data/models.dart';
import '../theme/theme.dart';

/// Hides the keyboard before a panel opens, otherwise it comes back for the field after the panel. A
/// button keeps the focus.
void leaveField() {
  final focus = primaryFocus;
  if (focus != null && _isField(focus)) focus.unfocus();
}

bool _isField(FocusNode node) =>
    node.context?.findAncestorStateOfType<EditableTextState>() != null;

/// Goes to the closest field below, past the buttons, which can have the focus too.
void _toNextField() {
  final field = primaryFocus!;
  final below =
      field.nearestScope!.traversalDescendants
          .where((node) => _isField(node) && node.rect.top > field.rect.top)
          .toList()
        ..sort((a, b) => a.rect.top.compareTo(b.rect.top));
  below.isEmpty ? field.unfocus() : below.first.requestFocus();
}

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
    this.digits,
    this.autofocus = false,
    this.next = false,
    this.onSubmit,
  }) : assert(!singleLine || controller != null);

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

  /// Scrolls sideways instead of growing; only the placeholder takes as many lines as it needs.
  /// Line breaks are removed, not replaced with spaces.
  final bool singleLine;

  /// Only a number of up to so many digits, with a keyboard for it.
  final int? digits;
  final bool autofocus;

  /// The return key goes to the next field instead of closing the keyboard.
  final bool next;

  /// Called by the return key, which then leaves the keyboard open.
  final VoidCallback? onSubmit;

  @override
  Widget build(BuildContext context) {
    final c = AppTheme.of(context);
    Widget input({int? maxLines}) => ConstrainedBox(
      constraints: const BoxConstraints(minHeight: Sizes.input),
      child: CupertinoTextField(
        controller: controller,
        placeholder: placeholder,
        autofocus: autofocus,
        maxLines: maxLines,
        // Otherwise a growing field gets a return key that adds lines.
        keyboardType: digits == null
            ? TextInputType.text
            : TextInputType.number,
        // Centered, a placeholder of several lines goes over the border. Text smaller than usual
        // leaves space in the field and would be too high at the top.
        textAlignVertical: MediaQuery.textScalerOf(context).scale(1) < 1
            ? TextAlignVertical.center
            : TextAlignVertical.top,
        inputFormatters: [
          if (singleLine)
            FilteringTextInputFormatter.singleLineFormatter
          else
            FilteringTextInputFormatter.deny(
              lineBreaks,
              replacementString: ' ',
            ),
          if (digits != null) ...[
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(digits),
          ],
        ],
        textInputAction: next ? TextInputAction.next : null,
        onEditingComplete: onSubmit ?? (next ? _toNextField : null),
        autocorrect: autocorrect,
        enableSuggestions: autocorrect,
        smartQuotesType: autocorrect ? null : SmartQuotesType.disabled,
        smartDashesType: autocorrect ? null : SmartDashesType.disabled,
        enableIMEPersonalizedLearning: autocorrect,
        focusNode: focusNode,
        textDirection: language?.direction,
        placeholderStyle: AppText.body.copyWith(color: c.ink2),
        style: (strong ? AppText.answer : AppText.body).copyWith(color: c.ink),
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
    );
    final field = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Space.s4,
      children: [
        if (showLabel) Text(label, style: AppText.foot.copyWith(color: c.ink2)),
        if (singleLine)
          ValueListenableBuilder(
            valueListenable: controller!,
            builder: (context, value, _) =>
                input(maxLines: value.text.isEmpty ? null : 1),
          )
        else
          input(),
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
