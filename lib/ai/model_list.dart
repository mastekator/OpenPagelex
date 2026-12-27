import 'ai_answer.dart';
import 'providers.dart';

/// Names from the provider's list: [all] of them, and those that may be [fit] for the task, in the
/// order they are shown.
typedef ModelList = ({Set<String> all, List<String> fit});

/// Skips what it does not understand in the list. Returns null if nothing is left. [isFit] gets an
/// entry of the list and the name in it.
ModelList? parseModelList(
  String body,
  bool Function(Object? entry, String name) isFit,
) {
  final entries = switch (decodeJson(body)) {
    {'models': final List<Object?> list} => list,
    {'data': final List<Object?> list} => list,
    _ => const <Object?>[],
  };
  final all = <String>{};
  final fit = <String>{};
  for (final entry in entries) {
    final name = switch (entry) {
      {'name': final String name} when name.startsWith(_prefix) =>
        name.substring(_prefix.length),
      {'id': final String id} => id,
      _ => '',
    };
    if (!_name.hasMatch(name)) continue;
    all.add(name);
    if (isFit(entry, name)) fit.add(name);
  }
  return all.isEmpty ? null : (all: all, fit: [...fit]..sort(compareModels));
}

const _prefix = 'models/';
final _name = RegExp(r'^\S+$');

/// Whether a model of [provider] may read photos and write texts.
bool isFitForAi(AiProvider provider, Object? entry, String name) =>
    _isAble(entry) && _isFitName(provider, name);

/// What the provider does not say is not a reason to hide a model.
bool _isAble(Object? entry) => switch (entry) {
  {'supportedGenerationMethods': final List<Object?> methods} =>
    methods.contains('generateContent'),
  {'capabilities': {'image_input': {'supported': false}}} ||
  {'capabilities': {'structured_outputs': {'supported': false}}} => false,
  _ => true,
};

/// A name that the user gave to a model of their own says nothing about it.
bool _isFitName(AiProvider provider, String name) =>
    name.startsWith('ft:') ||
    !provider.unfit.any((part) => hasPart(name, part));

/// Looks for the whole [part] between hyphens.
bool hasPart(String name, String part) => '-$name-'.contains('-$part-');

/// Whether the provider has removed the model [name]. Its dated version also counts.
bool isGone(ModelList list, String name) =>
    !list.all.any((other) => other == name || other.startsWith('$name-20'));

/// Letters from A to Z, numbers from large to small: newer versions and later dates come first.
int compareModels(String a, String b) {
  final x = _parts(a), y = _parts(b);
  for (var i = 0; i < x.length && i < y.length; i++) {
    final order = switch ((num.tryParse(x[i]), num.tryParse(y[i]))) {
      (final first?, final second?) => second.compareTo(first),
      _ => x[i].compareTo(y[i]),
    };
    if (order != 0) return order;
  }
  return x.length - y.length;
}

List<String> _parts(String name) => [
  for (final part in RegExp(r'\d+(\.\d+)?|\D+').allMatches(name.toLowerCase()))
    part[0]!,
];
