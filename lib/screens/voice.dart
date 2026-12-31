import 'dart:io';

import 'package:flutter/widgets.dart';

import '../ai/ai_keys.dart';
import '../app_scope.dart';
import '../data/disk_full.dart';
import '../l10n/app_localizations.dart';
import '../speech/speech.dart';
import '../speech/voice_request.dart';
import '../study/schedule.dart';
import '../theme/theme.dart';
import '../widgets/app_button.dart';
import '../widgets/app_page.dart';
import '../widgets/app_page_route.dart';
import '../widgets/contents_list.dart';
import '../widgets/date_text.dart';
import '../widgets/key_editor.dart';
import '../widgets/measure_text.dart';
import '../widgets/nav_bar.dart';
import '../widgets/note.dart';
import '../widgets/row_group.dart';
import '../widgets/try_save.dart';
import 'ai_settings.dart';
import 'model.dart';
import 'no_voice.dart';
import 'texts_consent.dart';

/// Turns the cloud voice on: at once if its key is saved, which means there is a consent too,
/// otherwise after two steps. Completes when the user is back on this screen, whose title is
/// [back].
Future<void> turnOnCloudVoice(
  BuildContext context, {
  required String back,
}) async {
  final AppScopeData(:keys, :speech) = AppScope.of(context);
  final screen = ModalRoute.of(context)!;
  final hasKey = await keys.readVoice(voiceProvider) != null;
  // A second tap, or the screen is closing.
  if (!context.mounted || !screen.isCurrent) return;
  if (hasKey) {
    trySave(context, () => speech.setCloudOn(true));
    return;
  }
  await Navigator.push(
    context,
    AppPageRoute<void>(
      builder: (_) => _KeyScreen(
        back: back,
        close: (context) =>
            Navigator.popUntil(context, (route) => route == screen),
      ),
    ),
  );
}

/// Which voice reads words, and the model and the key of the cloud one.
class VoiceScreen extends StatelessWidget {
  const VoiceScreen({super.key, required this.back});

  /// Title of the previous screen.
  final String back;

  Future<void> _deleteKey(AiKeys keys, Speech speech) async {
    try {
      await speech.setCloudOn(false);
    } on FileSystemException catch (error, stack) {
      // The voice is off, and without the key it stays off after a restart too.
      isDiskFullFor('the choice of the voice', error, stack);
    }
    await keys.delete(KeySlot.voice);
    try {
      speech.forgetChoices();
    } on FileSystemException catch (error, stack) {
      // Without a key they mean nothing, and a new one comes with a new consent.
      isDiskFullFor('the choices of the voice', error, stack);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final AppScopeData(:store, :languages, :keys, :speech, :hasSystemVoice) =
        AppScope.of(context);
    final foot = AppText.foot.copyWith(color: AppTheme.of(context).ink2);
    return ListenableBuilder(
      // The model is in the store.
      listenable: Listenable.merge([speech, store]),
      builder: (context, _) {
        final isCloudOn = speech.hasCloudVoice ?? false;
        final failure = speech.cloudFailure;
        final readsTexts = speech.readsTexts ?? false;
        final sendsBatches = speech.sendsBatches ?? false;
        return KeyEditor(
          provider: voiceCompany,
          storage: (
            read: () => keys.readVoice(voiceProvider),
            write: (key) async {
              await keys.writeVoice(voiceProvider, key);
              await speech.readCloudKey();
            },
            delete: () => _deleteKey(keys, speech),
          ),
          check: (key, cancel) => speech.checkCloudKey(key, cancel: cancel),
          label: l10n.googleVoiceKey,
          savedError: failure?.reason == SpeechResult.wrongKey
              ? l10n.keyRejected(voiceCompany)
              : null,
          builder: (context, editor) {
            final hasKey = editor.hasSaved ?? false;
            return AppPage(
              title: l10n.voice,
              work: true,
              leading: NavButton.back(back),
              children: [
                RowGroup(
                  children: [
                    AppRow(
                      l10n.systemVoice,
                      subtitle: hasSystemVoice ?? true
                          ? l10n.systemVoiceText
                          : l10n.noSystemVoice(
                              languages[store.learningLanguage!].nameIn(
                                l10n.localeName,
                              ),
                            ),
                      selected: !isCloudOn,
                      // Also when it is chosen: the phone may have failed to save that.
                      onTap: () =>
                          trySave(context, () => speech.setCloudOn(false)),
                    ),
                    AppRow(
                      voiceTitle,
                      subtitle: l10n.geminiText,
                      selected: isCloudOn,
                      onTap: () async {
                        if (isCloudOn) return;
                        await turnOnCloudVoice(context, back: l10n.voice);
                        await editor.load();
                      },
                    ),
                  ],
                ),
                if (hasSystemVoice == false)
                  AppButton(
                    l10n.howToInstallVoice,
                    kind: AppButtonKind.quiet,
                    onTap: () async {
                      await Navigator.push(
                        context,
                        AppPageRoute<void>(
                          builder: (_) => const NoVoiceScreen(),
                        ),
                      );
                      await editor.load();
                    },
                  ),
                if (failure != null) ...[
                  const SizedBox(height: Space.s16),
                  _FailureNote(failure),
                ],
                SizedBox(height: failure == null ? Space.s16 : Space.s8),
                if (isCloudOn) ...[
                  RowGroup(
                    children: [
                      AppRow(
                        l10n.model,
                        value: speech.cloudModel,
                        onTap: () => Navigator.push(
                          context,
                          AppPageRoute<void>(
                            builder: (_) => const ModelScreen(isVoice: true),
                          ),
                        ),
                      ),
                      AppRow(
                        l10n.readTexts,
                        subtitle: readsTexts
                            ? l10n.textGoesToGoogle(FittingText.iconMark)
                            : hasSystemVoice ?? true
                            ? l10n.textsBySystemVoice
                            : l10n.textsByNobody,
                        subtitleIcon: readsTexts ? readTextIcon(l10n) : null,
                        toggled: readsTexts,
                        onTap: () async {
                          if (readsTexts || speech.mayReadTexts) {
                            trySave(
                              context,
                              () => speech.setReadsTexts(!readsTexts),
                            );
                            return;
                          }
                          await askAboutTexts(context, back: l10n.voice);
                          // The phone may have lost the key.
                          await editor.load();
                        },
                      ),
                      AppRow(
                        l10n.severalWords,
                        subtitle: sendsBatches
                            ? l10n.severalWordsOn(voiceBatchSize)
                            : l10n.severalWordsOff,
                        toggled: sendsBatches,
                        onTap: () => trySave(
                          context,
                          () => speech.setSendsBatches(!sendsBatches),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: Space.s8),
                ],
                Text(
                  isCloudOn
                      ? sendsBatches
                            ? l10n.geminiSendsOthers
                            : l10n.geminiSends
                      : [
                          hasSystemVoice ?? true
                              ? l10n.onlySystemVoice
                              : l10n.noVoiceAtAll,
                          if (hasKey && speech.hasRecordings)
                            l10n.recordingsKept,
                        ].join(' '),
                  style: foot,
                ),
                if (hasKey) ...[
                  GroupTitle(l10n.voiceKey),
                  editor.field,
                  const SizedBox(height: Space.s16),
                  ...editor.savedButtons(
                    deleteTitle: l10n.deleteVoiceKeyQuestion,
                    deleteText: switch ((
                      hasSystemVoice ?? true,
                      speech.mayReadTexts,
                    )) {
                      (true, false) => l10n.deleteVoiceKeyText,
                      (true, true) => l10n.deleteVoiceKeyAndTexts,
                      (false, false) => l10n.deleteOnlyVoiceKeyText,
                      (false, true) => l10n.deleteOnlyVoiceKeyAndTexts,
                    },
                  ),
                  const SizedBox(height: Space.s16),
                  Text(l10n.googleLimitPerProject, style: foot),
                  const SizedBox(height: Space.s8),
                  Text(keyStays(l10n), style: foot),
                ],
              ],
            );
          },
        );
      },
    );
  }
}

/// What has happened, when, who reads now and when Gemini is asked again.
class _FailureNote extends StatelessWidget {
  const _FailureNote(this.failure);

  final CloudFailure failure;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final AppScopeData(:day, :speech, :hasSystemVoice) = AppScope.of(context);
    final readsTexts = speech.readsTexts ?? false;
    String when(DateTime at) => [
      if (dayNumber(at) != day) dateText(context, at),
      timeText(context, at),
    ].join(', ');
    final CloudFailure(:reason, :at) = failure;
    final time = when(at);
    return Note.failure(
      switch (reason) {
        SpeechResult.limit => l10n.voiceLimitReached(time),
        SpeechResult.noNetwork => l10n.voiceOffline(time),
        SpeechResult.wrongKey => l10n.voiceKeyStopped(time),
        SpeechResult.unfitModel => l10n.voiceModelUnfit(time),
        _ => l10n.voiceNoAnswer(time),
      },
      [
        if (reason == SpeechResult.limit && readsTexts) l10n.sharedLimit,
        switch ((hasSystemVoice ?? true, readsTexts)) {
          (true, false) => l10n.systemVoiceReads,
          (true, true) => l10n.systemVoiceReadsAll,
          (false, false) => l10n.nobodyReads,
          (false, true) => l10n.nobodyReadsAll,
        },
        if (reason == SpeechResult.limit) ...[
          l10n.nextTry(when(at.add(Speech.limitPause))),
          if (!readsTexts) l10n.otherModelLimit,
        ],
        if (reason == SpeechResult.unfitModel) l10n.chooseOtherModel,
      ].join(' '),
    );
  }
}

/// The first step of turning the cloud voice on. Saves nothing.
class _KeyScreen extends StatelessWidget {
  const _KeyScreen({required this.back, required this.close});

  final String back;

  /// Closes both steps.
  final void Function(BuildContext context) close;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final speech = AppScope.of(context).speech;
    final foot = AppText.foot.copyWith(color: AppTheme.of(context).ink2);
    void open(Widget screen) =>
        Navigator.push(context, AppPageRoute<void>(builder: (_) => screen));
    return KeyEditor(
      provider: voiceCompany,
      storage: null,
      check: (key, cancel) => speech.checkCloudKey(key, cancel: cancel),
      label: l10n.googleVoiceKey,
      builder: (context, editor) => AppPage(
        title: l10n.newVoiceKey,
        work: true,
        leading: NavButton.back(back),
        footer: editor.saveButton(
          label: l10n.checkAndContinue,
          onWorks: () {
            // The user may have left while the key was being checked.
            if (!ModalRoute.of(context)!.isCurrent) return;
            open(_ConsentScreen(editor.entered, close: close));
          },
        ),
        children: [
          Text(l10n.newVoiceKeyText, style: AppText.body),
          const SizedBox(height: Space.s16),
          editor.field,
          const SizedBox(height: Space.s8),
          RowGroup(
            children: [
              AppRow(
                l10n.whereFreeKey,
                icon: 'find',
                onTap: () => open(const FreeKeyScreen()),
              ),
            ],
          ),
          const SizedBox(height: Space.s16),
          Text(l10n.googleLimitPerProject, style: foot),
          const SizedBox(height: Space.s8),
          Text(keyStays(l10n), style: foot),
        ],
      ),
    );
  }
}

/// The second step. Its texts repeat section 5 of the design document: change them only together.
class _ConsentScreen extends StatefulWidget {
  const _ConsentScreen(this.apiKey, {required this.close});

  final String apiKey;

  /// See [_KeyScreen.close].
  final void Function(BuildContext context) close;

  @override
  State<_ConsentScreen> createState() => _ConsentScreenState();
}

class _ConsentScreenState extends State<_ConsentScreen> {
  bool _busy = false;
  bool _failed = false;

  Future<void> _turnOn() async {
    final AppScopeData(:keys, :speech) = AppScope.of(context);
    setState(() {
      _busy = true;
      _failed = false;
    });
    try {
      await keys.writeVoice(voiceProvider, widget.apiKey);
    } on Exception {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _failed = true;
      });
      return;
    }
    if (!mounted) return;
    void close() => widget.close(context);
    // Without the choices the key stays: one more tap on Gemini is enough then.
    if (trySave(context, () {
      speech.setSendsBatches(true);
      speech.setCloudOn(true);
    }, onClosed: close)) {
      close();
    } else {
      setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final AppScopeData(:store, :languages) = AppScope.of(context);
    final learning = languages[store.learningLanguage!];
    final word = store.terms().values.firstOrNull;
    return PopScope(
      // The key is being saved: too late to change one's mind here.
      canPop: !_busy,
      child: AppPage(
        title: l10n.geminiVoice,
        work: true,
        leading: NavButton.back(l10n.back),
        children: [
          FittingParagraph(l10n.geminiConsent),
          const SizedBox(height: Space.s8),
          FittingParagraph(l10n.geminiConsentTap(voiceBatchSize)),
          const SizedBox(height: Space.s8),
          FittingParagraph(l10n.geminiConsentLesson),
          const SizedBox(height: Space.s24),
          ContentsList(
            l10n.sent,
            included: true,
            example: word == null ? null : (word: word, language: learning),
            [
              l10n.sentWhenHeard,
              l10n.sentWhenTapped(voiceBatchSize),
              l10n.sentLanguage(learning.nameIn(l10n.localeName)),
              l10n.sentInstructionShort,
            ],
          ),
          const SizedBox(height: Space.s24),
          ContentsList(l10n.notSent, included: false, [
            l10n.notSentNotes,
            l10n.notSentTappedText,
            l10n.notSentLesson,
            l10n.notSentProgress,
          ]),
          const SizedBox(height: Space.s16),
          FittingParagraph(l10n.sentOnce),
          const SizedBox(height: Space.s16),
          Note.warning(l10n.googleVoiceNotice),
          // Not in the footer: nobody agrees before the last line is on the screen.
          const SizedBox(height: Space.s24),
          if (_failed) ...[
            Note.failure(l10n.keyNotSaved, ''),
            const SizedBox(height: Space.s8),
          ],
          AppButton(l10n.turnOn, work: true, busy: _busy, onTap: _turnOn),
          AppButton(
            l10n.cancel,
            kind: AppButtonKind.quiet,
            onTap: _busy ? null : () => widget.close(context),
          ),
        ],
      ),
    );
  }
}
