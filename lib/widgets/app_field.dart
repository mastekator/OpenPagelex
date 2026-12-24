import 'package:flutter/cupertino.dart';

import '../theme/theme.dart';

/// Text field with a label above and an error below.
class AppField extends StatelessWidget {
  const AppField({
    super.key,
    required this.label,
    this.controller,
    this.placeholder,
    this.error,
  });

  final String label;
  final TextEditingController? controller;
  final String? placeholder;
  final String? error;

  @override
  Widget build(BuildContext context) {
    final c = AppTheme.of(context);
    return MergeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: Space.s4,
        children: [
          Text(label, style: AppText.foot.copyWith(color: c.ink2)),
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: Sizes.input),
            child: CupertinoTextField(
              controller: controller,
              placeholder: placeholder,
              placeholderStyle: AppText.body.copyWith(color: c.ink2),
              style: AppText.body.copyWith(color: c.ink),
              cursorColor: c.link,
              padding: const EdgeInsets.symmetric(
                horizontal: Space.s16,
                vertical: Space.s12,
              ),
              // Keeps the field clear of the floating panels when it gets focus.
              scrollPadding:
                  const EdgeInsets.all(Space.s20) +
                  MediaQuery.paddingOf(context),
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
      ),
    );
  }
}
