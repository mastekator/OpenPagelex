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
  ),
  anthropic(
    title: 'Anthropic',
    url: 'https://api.anthropic.com/v1',
    models: ['claude-sonnet-5-6', 'claude-haiku-5-5'],
    keySlot: KeySlot.anthropic,
    headers: {'anthropic-version': '2026-10-21'},
  ),
  openai(
    title: 'OpenAI',
    url: 'https://api.openai.com/v1',
    models: ['gpt-6.2-sol', 'gpt-6-luna'],
    keySlot: KeySlot.openai,
  );

  const AiProvider({
    required this.title,
    required this.url,
    required this.models,
    required this.keySlot,
    this.headers = const {},
  });

  /// Used until the user chooses another one.
  static const initial = google;

  final String title;
  final String url;

  /// The first one is used until the user chooses another one.
  final List<String> models;
  final KeySlot keySlot;

  /// Sent with every request besides the key.
  final Map<String, String> headers;
}

/// What the user has chosen. A name this version does not know, for example from a backup,
/// gives the first provider or the first model.
({AiProvider provider, String model}) chosenAi(Store store) {
  final provider =
      AiProvider.values.asNameMap()[store.setting(Setting.provider)] ??
      AiProvider.initial;
  final model = store.setting(Setting.model);
  return (
    provider: provider,
    model: provider.models.contains(model) ? model! : provider.models.first,
  );
}
