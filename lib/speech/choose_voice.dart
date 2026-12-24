import 'dart:math';

import '../data/languages.dart';

/// A voice as the phone describes it.
typedef Voice = ({
  String id,

  /// BCP 47, usually with a region.
  String language,

  /// More is better. Phones use different scales.
  int quality,

  /// On the phone already and never sends the text anywhere.
  bool isOffline,
});

/// The id of the voice to read [language] with, or null if there is none.
///
/// The best quality wins. Among equals it is [preferred], the one the phone itself would take,
/// then the first by id: the order of [voices] is random on Android.
String? chooseVoice(
  Iterable<Voice> voices,
  Language language, {
  String? preferred,
}) {
  final offline = voices.where((v) => v.isOffline);
  var found = offline.where(
    (v) => v.language == (language.voice ?? language.code),
  );
  if (found.isEmpty && language.voice == null) {
    String base(String tag) => tag.split('-').first;
    found = offline.where((v) => base(v.language) == base(language.code));
  }
  if (found.isEmpty) return null;
  final best = found.map((v) => v.quality).reduce(max);
  final ids = [
    for (final v in found)
      if (v.quality == best) v.id,
  ]..sort();
  return ids.contains(preferred) ? preferred : ids.first;
}
