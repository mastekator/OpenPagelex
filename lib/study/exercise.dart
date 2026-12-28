import '../data/models.dart';

/// Practice with the words of a lesson. Its answers are saved apart from the review and do not move
/// the review dates.
enum Exercise {
  /// The translation is shown, the word is typed.
  spelling,

  /// The word is only heard and is typed.
  dictation,
}

/// The cards of [exercise] for those of [items] that suit it: only spelling needs a translation
/// into [mainLanguage].
List<StudyCard> exerciseCards(
  Exercise exercise,
  Iterable<Item> items, {
  required String mainLanguage,
}) => [
  for (final item in items)
    if (exercise == Exercise.dictation ||
        item.translations.containsKey(mainLanguage))
      StudyCard(
        item: item,
        direction: switch (exercise) {
          Exercise.spelling => Direction.recall,
          Exercise.dictation => Direction.listen,
        },
        language: mainLanguage,
        progress: const Progress(),
        isTyped: true,
      ),
];

/// One answer in an exercise: the local calendar [day] and the UTC milliseconds [at].
typedef ExerciseAnswer = ({int day, int at, bool correct});

/// What the answers in one exercise say about a word.
enum ExerciseMark { notAsked, correct, needsWork }

/// The mark of a word by its [answers] in one exercise, from the oldest. Only a right answer on a
/// later day makes up for a mistake.
ExerciseMark exerciseMark(List<ExerciseAnswer> answers) {
  if (answers.isEmpty) return ExerciseMark.notAsked;
  int? wrongOn;
  for (final (:day, at: _, :correct) in answers) {
    if (!correct) {
      wrongOn = day;
    } else if (wrongOn != null && day > wrongOn) {
      wrongOn = null;
    }
  }
  return wrongOn == null ? ExerciseMark.correct : ExerciseMark.needsWork;
}

/// The words to ask now, out of [cards] in the order of the lesson. [answers] are those in the
/// same exercise by the id of the word, from the oldest.
///
/// `isRepeat` means that nothing has to be asked today: these are the words asked longest ago.
({List<StudyCard> cards, bool isRepeat}) exercisePortion(
  List<StudyCard> cards,
  Map<int, List<ExerciseAnswer>> answers, {
  required int today,
}) {
  List<ExerciseAnswer> of(StudyCard card) => answers[card.item.id] ?? const [];
  List<StudyCard> marked(ExerciseMark mark) => [
    for (final card in cards)
      if (exerciseMark(of(card)) == mark) card,
  ];
  List<StudyCard> oldestFirst(Iterable<StudyCard> asked) =>
      [...asked]..sort((a, b) => of(a).last.at.compareTo(of(b).last.at));

  final needWork = oldestFirst(
    marked(ExerciseMark.needsWork).where((card) {
      final last = of(card).last;
      return !last.correct || last.day != today;
    }),
  );
  final toAsk = [
    ...needWork.take(5),
    ...marked(ExerciseMark.notAsked),
    ...needWork.skip(5),
  ];
  final isRepeat = toAsk.isEmpty && cards.isNotEmpty;
  final from = isRepeat ? oldestFirst(cards) : toAsk;
  // The rest is never less than 5 words.
  return (
    cards: from.length <= 14 ? from : from.sublist(0, 10),
    isRepeat: isRepeat,
  );
}
