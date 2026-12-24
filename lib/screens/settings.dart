import 'package:flutter/widgets.dart';

import '../l10n/app_localizations.dart';
import '../widgets/app_page.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) => AppPage(
    title: AppLocalizations.of(context).settings,
    work: true,
    navBar: false,
    children: const [],
  );
}
