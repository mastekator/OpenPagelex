import 'package:flutter/widgets.dart';

import '../l10n/app_localizations.dart';
import '../widgets/app_page.dart';

class TodayScreen extends StatelessWidget {
  const TodayScreen({super.key});

  @override
  Widget build(BuildContext context) => AppPage(
    title: AppLocalizations.of(context).today,
    navBar: false,
    children: const [],
  );
}
