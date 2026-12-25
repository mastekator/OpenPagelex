import 'package:flutter_test/flutter_test.dart';
import 'package:openpagelex/data/models.dart';
import 'package:openpagelex/study/exercise.dart';

void main() {
  Item item(int id, Map<String, String> translations) =>
      Item('w$id', id: id, translations: translations, note: '');

  final items = [
    item(1, {'yy': 'one', 'zz': 'uno'}),
    item(2, {'zz': 'due'}),
    item(3, {}),
  ];

  for (final (exercise, direction, ids) in [
    (Exercise.spelling, Direction.recall, [1]),
    (Exercise.dictation, Direction.listen, [1, 2, 3]),
  ]) {
    test('the words of ${exercise.name}', () {
      final cards = exerciseCards(exercise, items, mainLanguage: 'yy');
      expect([for (final card in cards) card.item.id], ids);
      for (final card in cards) {
        expect(card.direction, direction);
        expect(card.language, 'yy');
        expect(card.isTyped, isTrue);
      }
    });
  }
}
