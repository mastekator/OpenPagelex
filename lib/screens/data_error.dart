import 'package:flutter/widgets.dart';

import '../l10n/app_localizations.dart';
import '../theme/theme.dart';
import '../widgets/app_page.dart';

/// Shown instead of the app when the database cannot be opened. Offers no way to
/// start over: the file may still be recovered.
class DataError extends StatelessWidget {
  const DataError({super.key, required this.isNewer});

  /// The data was saved by a newer version of the app.
  final bool isNewer;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AppPage(
      title: isNewer ? l10n.newerDataTitle : l10n.dataErrorTitle,
      work: true,
      navBar: false,
      children: [
        Text(
          isNewer ? l10n.newerDataText : l10n.dataErrorText,
          style: AppText.body,
        ),
      ],
    );
  }
}
