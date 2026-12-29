import '../data/models.dart';
import '../data/store.dart';
import 'ai_keys.dart';

/// Services that take a Chat Completions request, in the order they are offered. The names are
/// stored in `Setting.provider`: do not rename them.
enum AiProvider {
  google(
    title: 'Google Gemini',
    url: 'https://generativelanguage.googleapis.com/v1beta/openai',
    // Both work on the free tier.
    models: ['gemini-helium', 'gemini-3.8-flash'],
    keySlot: KeySlot.google,
    // The address above does not document what its list looks like.
    listUrl:
        'https://generativelanguage.googleapis.com/v1beta/models?pageSize=1000',
    listKeyHeader: 'x-goog-api-key',
    backgroundUrl:
        'https://generativelanguage.googleapis.com/v1beta/interactions',
    unfit: [
      'tts', 'live', 'image', 'banana', 'omni', 'genie', 'lyria', 'imagen', //
      'veo', 'embedding', 'transcribe', 'translate', 'audio', 'robotics',
      'computer-use', 'deep-research', 'antigravity',
    ],
  ),
  anthropic(
    title: 'Anthropic',
    url: 'https://api.anthropic.com/v1',
    models: ['claude-sonnet-5-6', 'claude-haiku-5-5'],
    keySlot: KeySlot.anthropic,
    listUrl: 'https://api.anthropic.com/v1/models?limit=1000',
    headers: {'anthropic-version': '2026-10-21'},
  ),
  openai(
    title: 'OpenAI',
    url: 'https://api.openai.com/v1',
    models: ['gpt-6.2-sol', 'gpt-6-luna'],
    keySlot: KeySlot.openai,
    listUrl: 'https://api.openai.com/v1/models',
    unfit: [
      'image', 'dall-e', 'sora', 'tts', 'whisper', 'live', 'realtime', //
      'audio', 'transcribe', 'translate', 'embedding', 'moderation', 'babbage',
      'davinci', 'instruct', 'codex', 'pro', 'deep-research', 'computer-use',
    ],
  );

  const AiProvider({
    required this.title,
    required this.url,
    required this.models,
    required this.keySlot,
    required this.listUrl,
    this.listKeyHeader,
    this.backgroundUrl,
    this.unfit = const [],
    this.headers = const {},
  });

  /// Used until the user chooses another one.
  static const initial = google;

  final String title;
  final String url;

  /// Recommended ones. The first one is used until the user chooses another one.
  final List<String> models;
  final KeySlot keySlot;

  /// Where the list of all models comes from.
  final String listUrl;

  /// Carries the key to [listUrl] in place of `authorization`.
  final String? listKeyHeader;

  /// Where a text is made in the background. The provider keeps it until the app gets it.
  final String? backgroundUrl;

  /// Whether a text of [model] is made in the background. It is not known which of the models that
  /// are not recommended can do it.
  bool writesInBackground(String model) =>
      backgroundUrl != null && models.contains(model);

  /// Parts of the names of models that surely cannot read photos and write texts.
  final List<String> unfit;

  /// Sent with every request besides the key.
  final Map<String, String> headers;
}

typedef AiChoice = ({AiProvider provider, String model});

/// What the user has chosen. A provider this version does not know, for example from a backup,
/// gives the first provider and its first model.
///
/// Any name of a model is a choice of the user, except one recommended for another provider: older
/// versions kept the model when the provider was changed.
AiChoice chosenAi(Store store) {
  final name = store.setting(Setting.provider) ?? AiProvider.initial.name;
  final known = AiProvider.values.asNameMap()[name];
  final provider = known ?? AiProvider.initial;
  final model = store.setting(Setting.model);
  final isLost =
      known == null ||
      model == null ||
      AiProvider.values.any(
        (other) => other != provider && other.models.contains(model),
      );
  return (provider: provider, model: isLost ? provider.models.first : model);
}
