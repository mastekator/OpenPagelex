import 'speech.dart';

/// How the download of the recordings of one lesson goes, or how it has ended. Only [Speech]
/// changes it. It is not saved: after a restart the files alone tell what is there.
class VoiceDownload {
  VoiceDownload(this.lessonId, this.words, this.start);

  final int lessonId;
  final DateTime start;

  /// The words the user has agreed to send, by their ids. A word added or edited later is not one
  /// of them.
  final Map<int, String> words;

  bool isRunning = true;

  /// Ids of the words that are on their way. During the wait for the limit, those to be sent again.
  Set<int> requested = const {};

  /// When the wait for the limit ends. Null if there is none.
  DateTime? waitsUntil;

  /// Why it has stopped before the end. Null while it runs and if it has tried every word.
  SpeechResult? stoppedBy;

  /// Ids of the words the provider has not read, see [Speech.failedWords].
  final failed = <int>{};

  /// Batches that were answered, and those of them that could be cut into words.
  int batches = 0, goodBatches = 0;

  /// Words recorded in batches and one by one.
  int fromBatches = 0, oneByOne = 0;
}
