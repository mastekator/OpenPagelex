/// Setting names are stored in the database: do not rename them.
///
/// The learning language is not here, see `Store.setLearningLanguage`. AI keys and the voice
/// consent never go into the database, because a backup is a copy of it.
enum Setting {
  interfaceLanguage,
  newPerDay,
  reduceMotion,
  provider,
  model,
  exportedAt,
  aiNoticeSeen,
}

class Lesson {
  const Lesson({
    required this.id,
    required this.title,
    required this.createdAt,
    required this.itemCount,
  });

  final int id;
  final String title;
  final DateTime createdAt;
  final int itemCount;
}

/// What the user enters for a word or an expression.
class ItemInput {
  const ItemInput(this.term, {this.translations = const {}, this.note = ''});

  final String term;

  /// Hint language code to text. A missing language means there is no translation.
  final Map<String, String> translations;
  final String note;
}

class Item extends ItemInput {
  const Item(
    super.term, {
    required this.id,
    required super.translations,
    required super.note,
  });

  final int id;
}
