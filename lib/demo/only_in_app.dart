import 'package:flutter/widgets.dart';

import '../ink/ink_body.dart';
import '../ink/ink_stage.dart';
import '../l10n/app_localizations.dart';
import '../theme/theme.dart';
import '../widgets/app_button.dart';
import '../widgets/dialogs.dart';
import '../widgets/measure_text.dart';

/// Not in the texts of the app: a phone never shows them.
typedef _Texts = ({String title, String text, String install, String back});

const _Texts _en = (
  title: 'This part is in the app',
  text:
      'Photos, files, AI and phone settings don’t work in the browser demo. '
      'Install OpenPagelex to use them.',
  install: 'Install the app',
  back: 'Back to the demo',
);

const _Texts _ru = (
  title: 'Это есть в приложении',
  text:
      'Фото, файлы, ИИ и настройки телефона в браузерном демо не работают. '
      'Установите OpenPagelex, чтобы ими пользоваться.',
  install: 'Установить приложение',
  back: 'Вернуться в демо',
);

/// Opens in place of what the demo cannot do, see `AppScope.ifInApp`. [install] leads to the site.
Future<void> showOnlyInApp(
  BuildContext context, {
  required VoidCallback install,
}) {
  final texts = AppLocalizations.of(context).localeName == 'ru' ? _ru : _en;
  return showAppSheet<void>(
    context,
    title: texts.title,
    builder: (context) => AppSheet(
      children: [
        const Center(
          child: Blot(Ink.blot, pose: InkPose.calm, width: Sizes.learnedBlot),
        ),
        Semantics(
          header: true,
          child: DisplayTextScale(
            child: Text(
              texts.title,
              textAlign: TextAlign.center,
              style: AppText.title,
            ),
          ),
        ),
        FittingParagraph(texts.text, textAlign: TextAlign.center),
        const SizedBox(height: Space.s4),
        AppButton(
          texts.install,
          work: true,
          onTap: () {
            Navigator.pop(context);
            install();
          },
        ),
        AppButton(
          texts.back,
          kind: AppButtonKind.secondary,
          work: true,
          onTap: () => Navigator.pop(context),
        ),
      ],
    ),
  );
}
