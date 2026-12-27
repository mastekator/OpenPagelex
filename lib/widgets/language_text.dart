import 'package:flutter/widgets.dart';

import '../app_scope.dart';
import '../data/languages.dart';
import '../data/models.dart';
import '../theme/theme.dart';

/// Text in [language]: its own direction, letter shapes and screen reader voice.
class LanguageText extends StatelessWidget {
  const LanguageText(this.text, this.language, {super.key, this.style});

  final String text;
  final Language language;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) => Text.rich(
    // The span sets the voice, the widget sets the letter shapes.
    TextSpan(text: text, locale: language.locale),
    locale: language.locale,
    textDirection: language.direction,
    style: style,
  );
}

/// Makes a screen reader say the content of a text field in the voice of [language].
class LanguageEditingController extends TextEditingController {
  LanguageEditingController(this.language, {super.text});

  final Language language;

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) => TextSpan(
    locale: language.locale,
    children: [
      super.buildTextSpan(
        context: context,
        style: style?.copyWith(locale: language.locale),
        withComposing: withComposing,
      ),
    ],
  );
}

/// A word with all its translations, the main one first.
class WordSummary extends StatelessWidget {
  const WordSummary(this.word, {super.key, required this.style});

  final ItemInput word;

  /// Style of the word itself.
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final AppScopeData(:store, :languages) = AppScope.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LanguageText(
          word.term,
          languages[store.learningLanguage!],
          style: style,
        ),
        Translations(word, color: AppTheme.of(context).ink2),
      ],
    );
  }
}

/// All translations of a word with the codes of their languages, the main one first.
class Translations extends StatelessWidget {
  const Translations(
    this.word, {
    super.key,
    required this.color,
    this.except,
    this.firstKey,
  });

  final ItemInput word;
  final Color color;

  /// Code of a language that is already on the screen.
  final String? except;

  /// Of the first translation.
  final Key? firstKey;

  @override
  Widget build(BuildContext context) {
    final AppScopeData(:store, :languages) = AppScope.of(context);
    // Like icons, codes stop growing so that the text next to them keeps its room.
    final codeScaler = MediaQuery.textScalerOf(context)
        .clamp(maxScaleFactor: 1.6);
    final shown = [
      for (final code in store.hintLanguages)
        if (code != except)
          if (word.translations[code] case final text?) (code, text),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (i, (code, text)) in shown.indexed)
          Row(
            key: i == 0 ? firstKey : null,
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            spacing: Space.s8,
            children: [
              ConstrainedBox(
                // Two-letter codes line up.
                constraints: BoxConstraints(minWidth: codeScaler.scale(20)),
                child: Text(
                  code.toUpperCase(),
                  textScaler: codeScaler,
                  semanticsLabel: languages[code].label,
                  style: AppText.code.copyWith(color: color),
                ),
              ),
              Flexible(
                child: LanguageText(
                  text,
                  languages[code],
                  style: AppText.sub.copyWith(color: color),
                ),
              ),
            ],
          ),
      ],
    );
  }
}
