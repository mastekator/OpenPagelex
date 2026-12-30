import 'dart:math';

import '../data/models.dart';
import 'options.dart';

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

/// The exercise that asks [card], one of [exerciseCards].
Exercise exerciseOf(StudyCard card) =>
    card.direction == Direction.listen ? Exercise.dictation : Exercise.spelling;

/// One answer about a word: the local calendar [day] and the UTC milliseconds [at].
typedef ExerciseAnswer = ({int day, int at, bool correct});

/// Where a word was answered: a [Direction] of the review or an [Exercise], under the same names.
enum AnswerPlace {
  recognize(Exercise.spelling),
  recall(Exercise.spelling),
  listen(Exercise.dictation),
  spelling(Exercise.spelling),
  dictation(Exercise.dictation);

  const AnswerPlace(this.exercise);

  /// Asks again about a mistake made here. It makes up for the mistake, as this place itself does.
  final Exercise exercise;

  bool get isReview => name != exercise.name;

  /// Whether a mistake made here cannot be made up for without a translation into the main language:
  /// all that counts for it asks by that translation.
  bool get needsMain => this == recall || this == spelling;

  /// Whether a right answer here counts for a mistake made in [other].
  bool counts(AnswerPlace other) =>
      this == other || !isReview && exercise == other.exercise;
}

typedef PlacedAnswer = (AnswerPlace, ExerciseAnswer);

/// A mistake that is not made up for: how many there were since the place needs work, when the last
/// one was made, and the day of a right answer after it, which was too early to make up for it.
typedef OpenMistake = ({int count, int day, int at, int? rightOn});

/// Where a word needs work by all its [answers], from the oldest. Only a right answer on a later
/// day makes up for a mistake.
Map<AnswerPlace, OpenMistake> openMistakes(Iterable<PlacedAnswer> answers) {
  final open = <AnswerPlace, OpenMistake>{};
  var isMet = false;
  for (final (place, (:day, :at, :correct)) in answers) {
    // The first answer of the review only introduces the word.
    if (place.isReview && !isMet) {
      isMet = true;
      continue;
    }
    if (!correct) {
      final count = (open[place]?.count ?? 0) + 1;
      open[place] = (count: count, day: day, at: at, rightOn: null);
      continue;
    }
    open.removeWhere((other, it) => place.counts(other) && day > it.day);
    open.updateAll(
      (other, it) => place.counts(other)
          ? (count: it.count, day: it.day, at: it.at, rightOn: day)
          : it,
    );
  }
  return open;
}

/// What the answers in one exercise say about a word.
enum ExerciseMark { notAsked, correct, needsWork }

/// The mark of a word by its [answers] in one exercise, from the oldest.
ExerciseMark exerciseMark(List<ExerciseAnswer> answers) => answers.isEmpty
    ? ExerciseMark.notAsked
    : _openMistake(answers) == null
    ? ExerciseMark.correct
    : ExerciseMark.needsWork;

/// The mistake in one exercise by the [answers] in it. The rule is the same for all exercises.
OpenMistake? _openMistake(List<ExerciseAnswer> answers) => openMistakes([
  for (final answer in answers) (AnswerPlace.spelling, answer),
])[AnswerPlace.spelling];

/// The first words of [from] that make one portion. The rest is never less than 5 words.
List<T> _portionOf<T>(List<T> from) =>
    from.length <= 14 ? from : from.sublist(0, 10);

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
    marked(ExerciseMark.needsWork)
        .where((card) => _openMistake(of(card))!.rightOn != today),
  );
  final toAsk = [
    ...needWork.take(5),
    ...marked(ExerciseMark.notAsked),
    ...needWork.skip(5),
  ];
  final isRepeat = toAsk.isEmpty && cards.isNotEmpty;
  final from = isRepeat ? oldestFirst(cards) : toAsk;
  return (cards: _portionOf(from), isRepeat: isRepeat);
}

/// A word with a mistake in the review or in an exercise that is not made up for.
class WordToFix {
  const WordToFix(this.item, this.mistakes, {required this.askedAt});

  final Item item;

  /// Never empty.
  final Map<AnswerPlace, OpenMistake> mistakes;

  /// When it was last answered anywhere.
  final int askedAt;

  int get _count => mistakes.values.fold(0, (sum, it) => sum + it.count);
  int get _wrongAt => mistakes.values.map((it) => it.at).reduce(max);

  /// The exercises that have to ask it on the day [today].
  Set<Exercise> _exercises(int today) => {
    for (final MapEntry(key: place, value: mistake) in mistakes.entries)
      if (mistake.rightOn != today) place.exercise,
  };
}

/// Those of [items] that need work by their [answers], see [openMistakes]: first the words with more
/// mistakes, then with a more recent one.
List<WordToFix> wordsToFix(
  Iterable<Item> items,
  Map<int, List<PlacedAnswer>> answers,
) {
  final words = <WordToFix>[];
  for (final item in items) {
    final given = answers[item.id];
    if (given == null) continue;
    final mistakes = openMistakes(given);
    if (mistakes.isEmpty) continue;
    words.add(WordToFix(item, mistakes, askedAt: given.last.$2.at));
  }
  return words..sort((a, b) {
    final byCount = b._count.compareTo(a._count);
    return byCount != 0 ? byCount : b._wrongAt.compareTo(a._wrongAt);
  });
}

/// Whether the review can make up for all [mistakes] of [item], which has no translation into the
/// main one of [languages], the hint languages in the user's order.
bool canReviewFix(
  Item item,
  Iterable<AnswerPlace> mistakes,
  List<String> languages,
) =>
    !mistakes.any((it) => it.needsMain) &&
    questionLanguages(
      item,
      Direction.recognize,
      languages,
      streak: 0,
    ).isNotEmpty;

/// Why a word that needs work is not asked now.
enum FixWait {
  /// It has to be asked by ear, and there is no voice.
  voice,

  /// It has to be asked by the translation into the main language, and there is none.
  translation,

  /// It was right today and is checked on another day.
  anotherDay,
}

/// The questions about [words] to ask now, for a `ReviewQueue`: one or two about a word. The words
/// asked longest ago go first.
///
/// `wordCount` is how many words they are about. `waits` has every word that cannot be asked today,
/// by its id. The others may still be left for the next portion.
({List<StudyCard> cards, int wordCount, Map<int, FixWait> waits}) fixPortion(
  List<WordToFix> words, {
  required String mainLanguage,
  required bool canSpeak,
  required int today,
}) {
  final waits = <int, FixWait>{};
  final toAsk = <({int askedAt, List<StudyCard> cards})>[];
  for (final word in words) {
    final exercises = word._exercises(today);
    final cards = [
      for (final exercise in exercises)
        if (exercise != Exercise.dictation || canSpeak)
          ...exerciseCards(exercise, [word.item], mainLanguage: mainLanguage),
    ];
    if (cards.isNotEmpty) {
      toAsk.add((askedAt: word.askedAt, cards: cards));
    } else {
      waits[word.item.id] = exercises.isEmpty
          ? FixWait.anotherDay
          : exercises.contains(Exercise.dictation)
          ? FixWait.voice
          : FixWait.translation;
    }
  }
  final portion = _portionOf(
    toAsk..sort((a, b) => a.askedAt.compareTo(b.askedAt)),
  );
  return (
    cards: [for (final word in portion) ...word.cards],
    wordCount: portion.length,
    waits: waits,
  );
}

/// Where a lesson is in one exercise. The card of the exercise and the list of its words take the
/// numbers from here, so they always match.
class ExerciseProgress {
  /// See [exercisePortion].
  ExerciseProgress(
    this.cards,
    Map<int, List<ExerciseAnswer>> answers, {
    required int today,
  }) : portion = exercisePortion(cards, answers, today: today) {
    for (final card in cards) {
      final given = answers[card.item.id] ?? const [];
      final group = switch (exerciseMark(given)) {
        ExerciseMark.notAsked => notAsked,
        ExerciseMark.correct => correct,
        ExerciseMark.needsWork =>
          _openMistake(given)!.rightOn == today ? waiting : toFix,
      };
      group.add(card.item);
    }
  }

  /// All the words that suit the exercise, in the order of the lesson.
  final List<StudyCard> cards;
  final ({List<StudyCard> cards, bool isRepeat}) portion;

  // Every word is in one of these.
  final toFix = <Item>[], notAsked = <Item>[], correct = <Item>[];

  /// Had a mistake and a right answer after it today: they are checked on another day.
  final waiting = <Item>[];
}
