import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';

import '../ai/providers.dart';
import '../app_scope.dart';
import '../data/models.dart';
import '../data/store.dart';
import '../l10n/app_localizations.dart';
import '../speech/haptics.dart';
import '../speech/sounds.dart';
import '../speech/voice_request.dart' show voiceTitle;
import '../theme/theme.dart';
import '../widgets/app_button.dart';
import '../widgets/app_page.dart';
import '../widgets/app_page_route.dart';
import '../widgets/dialogs.dart';
import '../widgets/measure_text.dart';
import '../widgets/note.dart';
import '../widgets/row_group.dart';
import '../widgets/store_builder.dart';
import '../widgets/try_save.dart';
import 'ai_settings.dart';
import 'backup.dart';
import 'language_settings.dart';
import 'no_voice.dart';
import 'voice.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final AppScopeData(
      :store,
      :languages,
      :speech,
      :sounds,
      :haptics,
      :hasVoice,
      :phoneReducesMotion,
      :reduceMotion,
    ) = AppScope.of(
      context,
    );
    void open(Widget screen) =>
        Navigator.push(context, AppPageRoute<void>(builder: (_) => screen));
    void sample() => sounds.play(Moment.correct, reduceMotion: reduceMotion);
    return ListenableBuilder(
      listenable: Listenable.merge([speech, haptics.ability]),
      builder: (context, _) => StoreBuilder((context) {
        final learning = languages[store.learningLanguage!];
        final appLanguage = store.setting(Setting.interfaceLanguage);
        return AppPage(
          title: l10n.settings,
          work: true,
          navBar: false,
          children: [
            RowGroup(
              children: [
                AppRow(
                  l10n.learning,
                  value: learning.label,
                  onTap: () => store.canChangeLearningLanguage
                      ? open(const LearningLanguageScreen())
                      : showAppAlert<void>(
                          context,
                          title: l10n.lockedTitle,
                          text: store.lessons().isEmpty
                              ? l10n.lockedDraftText
                              : l10n.lockedText(
                                  learning.nameIn(l10n.localeName),
                                ),
                          buttons: (context) => [
                            AppButton(
                              l10n.ok,
                              kind: AppButtonKind.quiet,
                              onTap: () => Navigator.pop(context),
                            ),
                          ],
                        ),
                ),
                AppRow(
                  l10n.translations,
                  value: [
                    for (final code in store.hintLanguages)
                      languages[code].label,
                  ].join(', '),
                  onTap: () => open(const HintLanguagesScreen()),
                ),
                AppRow(
                  l10n.appLanguage,
                  value: appLanguage == null
                      ? l10n.asInSystem
                      : languages[appLanguage].label,
                  onTap: () => open(const AppLanguageScreen()),
                ),
              ],
            ),
            GroupTitle(l10n.review),
            RowGroup(
              children: [
                AppRow(
                  l10n.newPerDay,
                  value: '${store.newPerDay}',
                  onTap: () => _pickNewPerDay(context, store),
                ),
              ],
            ),
            GroupTitle(l10n.aiAndVoice),
            RowGroup(
              children: [
                AppRow(
                  l10n.photosAndTexts,
                  value: chosenAi(store).provider.title,
                  onTap: () => AppScope.ifInApp(
                    context,
                    () => open(const AiSettingsScreen()),
                  ),
                ),
                AppRow(
                  l10n.voice,
                  value: speech.hasCloudVoice ?? false
                      ? voiceTitle
                      : l10n.systemVoice,
                  onTap: () => AppScope.ifInApp(
                    context,
                    () => open(VoiceScreen(back: l10n.settings)),
                  ),
                ),
                if (hasVoice == false)
                  AppRow(
                    l10n.howToTurnOnAudio,
                    onTap: () => open(const NoVoiceScreen()),
                  ),
              ],
            ),
            GroupTitle(l10n.soundAndMotion),
            RowGroup(
              children: [
                AppRow(
                  l10n.sounds,
                  subtitle: l10n.soundsText,
                  toggled: store.hasSounds,
                  onTap: () {
                    final isOn = !store.hasSounds;
                    if (trySave(
                          context,
                          () => store.setSetting(
                            Setting.sounds,
                            isOn ? null : '0',
                          ),
                        ) &&
                        isOn) {
                      sample();
                    }
                  },
                ),
                if (store.hasSounds)
                  for (final set in SoundSet.values)
                    AppRow(
                      l10n.soundSet(set.name),
                      selected: set == store.soundSet,
                      onTap: () {
                        if (set == store.soundSet ||
                            trySave(
                              context,
                              () =>
                                  store.setSetting(Setting.soundSet, set.name),
                            )) {
                          sample();
                        }
                      },
                    ),
              ],
            ),
            const SizedBox(height: Space.s8),
            _CardNote(l10n.soundsInSilentMode),
            const SizedBox(height: Space.s16),
            if (haptics.ability.value != HapticAbility.none) ...[
              RowGroup(
                children: [
                  AppRow(
                    l10n.vibration,
                    subtitle: l10n.vibrationText,
                    toggled: store.hasVibration,
                    onTap: () {
                      final isOn = !store.hasVibration;
                      if (trySave(
                            context,
                            () => store.setSetting(
                              Setting.vibration,
                              isOn ? null : '0',
                            ),
                          ) &&
                          isOn) {
                        // A sample is the same with reduced motion: nothing moves here.
                        haptics.play(Moment.correct, reduceMotion: false);
                      }
                    },
                  ),
                ],
              ),
              const SizedBox(height: Space.s8),
              _CardNote(l10n.vibrationOnPhone),
              const SizedBox(height: Space.s16),
            ],
            RowGroup(
              children: [
                AppRow(
                  l10n.reduceMotion,
                  subtitle: l10n.reduceMotionText,
                  toggled: store.reduceMotion,
                  onTap: () => trySave(
                    context,
                    () => store.setSetting(
                      Setting.reduceMotion,
                      store.reduceMotion ? null : '1',
                    ),
                  ),
                ),
              ],
            ),
            if (phoneReducesMotion) ...[
              const SizedBox(height: Space.s8),
              Note.calm(
                defaultTargetPlatform == TargetPlatform.iOS
                    ? l10n.motionReducedIphone
                    : l10n.motionReducedAndroid,
              ),
            ],
            const BackupSettings(),
          ],
        );
      }),
    );
  }
}

/// A small text under a card. It gets smaller where a word would be split.
class _CardNote extends StatelessWidget {
  const _CardNote(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) => FittingText(
      text,
      style: AppText.foot.copyWith(color: AppTheme.of(context).ink2),
      width: box.maxWidth,
    ),
  );
}

/// Only "Done" saves.
Future<void> _pickNewPerDay(BuildContext context, Store store) {
  final l10n = AppLocalizations.of(context);
  var picked = store.newPerDay;
  return showAppSheet<void>(
    context,
    title: l10n.newPerDay,
    builder: (context) => AppSheet(
      title: l10n.newPerDay,
      children: [
        _NewPerDayWheel(initial: picked, onChanged: (value) => picked = value),
        AppButton(
          l10n.done,
          work: true,
          onTap: () {
            if (trySave(
              context,
              () => store.setSetting(Setting.newPerDay, '$picked'),
            )) {
              Navigator.pop(context);
            }
          },
        ),
      ],
    ),
  );
}

/// From 0 to 100 in steps of 5. Starts at the value closest to [initial], which may be
/// anything after a restored backup.
class _NewPerDayWheel extends StatefulWidget {
  const _NewPerDayWheel({required this.initial, required this.onChanged});

  final int initial;
  final ValueChanged<int> onChanged;

  @override
  State<_NewPerDayWheel> createState() => _NewPerDayWheelState();
}

class _NewPerDayWheelState extends State<_NewPerDayWheel> {
  static const _step = 5, _last = 100 ~/ _step;

  late final _wheel = FixedExtentScrollController(
    initialItem: (widget.initial / _step).round().clamp(0, _last),
  );

  @override
  void initState() {
    super.initState();
    // "Done" without a turn saves what the wheel shows.
    widget.onChanged(_wheel.initialItem * _step);
  }

  @override
  void dispose() {
    _wheel.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MediaQuery.withClampedTextScaling(
    maxScaleFactor: 1.6,
    child: Builder(
      builder: (context) {
        final row = MediaQuery.textScalerOf(context).scale(36);
        return SizedBox(
          height: row * 5,
          child: MergeSemantics(
            child: Semantics(
              label: AppLocalizations.of(context).newPerDay,
              child: CupertinoPicker(
                scrollController: _wheel,
                itemExtent: row,
                onSelectedItemChanged: (i) => widget.onChanged(i * _step),
                children: [
                  for (var i = 0; i <= _last; i++)
                    Center(
                      child: Text(
                        '${i * _step}',
                        style: AppText.wordM.copyWith(
                          color: AppTheme.of(context).ink,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    ),
  );
}
