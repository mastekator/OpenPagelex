import 'package:flutter/widgets.dart';

import '../l10n/app_localizations.dart';

/// For `AppScope.whyNotRecorded`: only the texts that are [recorded] can be played in the demo. Not
/// in the texts of the app: a phone never shows this one.
String? Function(BuildContext context, String word) whyNotRecorded(
  Iterable<String> recorded,
) =>
    (context, word) => recorded.contains(word.trim())
    ? null
    : AppLocalizations.of(context).localeName == 'ru'
    ? 'В демо нет записи'
    : 'No recording in the demo';
