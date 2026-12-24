import 'package:flutter/cupertino.dart';

import '../theme/theme.dart';

/// Text field with a label above and an error below.
class AppField extends StatelessWidget {
  const AppField({
    super.key,
    required this.label,
    this.showLabel = true,
    this.controller,
    this.placeholder,
    this.error,
    this.autocorrect = true,
  });

  final String label;

  /// Without it the label is only read aloud.
  final bool showLabel;
  final TextEditingController? controller;
  final String? placeholder;
  final String? error;

  /// Also turns suggestions on or off.
  final bool autocorrect;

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
            autocorrect: autocorrect,
            enableSuggestions: autocorrect,
            placeholderStyle: AppText.body.copyWith(color: c.ink2),
            style: AppText.body.copyWith(color: c.ink),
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
        if (error case final error?)
          Text(error, style: AppText.foot.copyWith(color: c.danger)),
      ],
    );
    return MergeSemantics(
      child: showLabel ? field : Semantics(label: label, child: field),
    );
  }
}
