import 'package:flutter/widgets.dart';

import '../l10n/app_localizations.dart';
import '../widgets/app_page.dart';

class LessonsScreen extends StatelessWidget {
  const LessonsScreen({super.key});

  @override
  Widget build(BuildContext context) =>
      AppPage(title: AppLocalizations.of(context).lessons, children: const []);
}
