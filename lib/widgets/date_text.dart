import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';

import '../l10n/app_localizations.dart';

/// Without the Russian "г." after the year: a sentence may end here.
String dateText(BuildContext context, DateTime at) =>
    DateFormat.yMMMMd(AppLocalizations.of(context).localeName)
        .format(at)
        .replaceFirst(RegExp(r'\sг\.$'), '');

/// With 12 or 24 hours, as the phone shows them.
String timeText(BuildContext context, DateTime at) {
  final locale = AppLocalizations.of(context).localeName;
  final format = MediaQuery.alwaysUse24HourFormatOf(context)
      ? DateFormat.Hm(locale)
      : DateFormat.jm(locale);
  return format.format(at);
}
