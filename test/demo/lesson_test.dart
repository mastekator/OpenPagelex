import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:openpagelex/data/languages.dart';
import 'package:openpagelex/data/models.dart';
import 'package:openpagelex/data/store.dart';
import 'package:openpagelex/demo/lesson.dart';
import 'package:openpagelex/demo/no_files.dart';
import 'package:openpagelex/screens/lesson.dart';
import 'package:openpagelex/widgets/word_levels.dart';
import 'package:sqlite3/sqlite3.dart';

import '../helpers.dart';

typedef _Json = Map<String, Object?>;

_Json _read(String name) =>
    jsonDecode(File('site/demo/$name').readAsStringSync()) as _Json;

List<_Json> _list(Object? json) => (json! as List<Object?>).cast();

void main() {
  final data = _read('lesson.json');
  final voice = _read('voice.json').cast<String, String>();
  final hints = (data['hints']! as List<Object?>).cast<String>();
  final lesson = data['lesson']! as _Json;
  final words = _list(lesson['words']);
  final dialogue = data['dialogue']! as _Json;
  final lines = _list(dialogue['lines']);
  final draft = data['draft']! as _Json;
  final draftWords = _list(draft['words']);

  late DateTime now;
  late Database db;

  Store open() {
    final random = Random(1);
    final store = demoStore(
      db = sqlite3.openInMemory(),
      File('site/demo/lesson.json').readAsStringSync(),
      recorded: voice.keys,
      now: () => now,
      newId: () => random.nextInt(1 << 32),
    );
    addTearDown(store.dispose);
    return store;
  }

  setUp(() => now = DateTime(2030, 5, 6, 9));

  group('lesson.json', () {
    test('has as many words as the voice can record in three requests', () {
      expect(words.length, inInclusiveRange(8, 10));
      expect(draftWords.length, 8);
      final terms = {for (final word in words + draftWords) word['term']};
      expect(terms.length, words.length + draftWords.length);
    });

    test('has no empty texts', () {
      for (final word in words + draftWords) {
        for (final key in ['term', ...hints]) {
          final text = word[key]! as String;
          expect((text, text.isNotEmpty), (text.trim(), true));
        }
      }
      for (final text in [
        lesson['title'],
        draft['title'],
        for (final key in ['title', 'woman', 'man']) dialogue[key],
        for (final line in lines) line[hints.first],
      ]) {
        expect(
          text,
          isA<String>().having((it) => it.trim(), 'text', isNotEmpty),
        );
      }
    });

    test('has 8 cards of three kinds for today', () {
      final today = [
        for (final word in words) ...?word['today'] as List<Object?>?,
      ];
      expect(today.length, 8);
      expect(today.toSet(), {for (final it in Direction.values) it.name});
      for (final word in words) {
        final directions = word['today'] as List<Object?>? ?? const [];
        expect(directions.toSet().length, directions.length);
      }
    });

    test('has replies of one sentence with words of the lesson', () {
      final terms = {for (final word in words) word['term']};
      expect({for (final line in lines) line['who']}, {'woman', 'man'});
      for (final line in lines) {
        final text = line['text']! as String;
        expect(text, matches(RegExp(r'^[^.!?…\n]+[.!?…]$')));
        for (final word in line['words']! as List<Object?>) {
          expect(terms, contains(word));
          final whole = RegExp(
            '(?<![\\p{L}])${RegExp.escape(word! as String)}(?![\\p{L}])',
            unicode: true,
            // The app finds a word at the beginning of a sentence too.
            caseSensitive: false,
          );
          expect(text, matches(whole));
        }
      }
    });

    test('has one doubt in the draft', () {
      final doubts = [for (final word in draftWords) ?word['doubt']];
      expect(doubts, [isA<String>().having((it) => it, 'text', isNotEmpty)]);
    });

    test('has a recording of every word and reply, and nothing else', () {
      expect(voice.keys.toSet(), {
        for (final word in words + draftWords) word['term'],
        for (final line in lines) line['text'],
      });
      final files = {
        for (final file in Directory('site/demo/voice').listSync())
          'voice/${file.uri.pathSegments.last}',
      };
      expect(files, voice.values.toSet());
      for (final file in files) {
        expect(File('site/demo/$file').lengthSync(), greaterThan(0));
      }
    });
  });

  test('today has 8 cards, and then everything is done', () {
    final store = open();
    final cards = store.today(canSpeak: true).cards;
    expect(
      {for (final card in cards) (card.item.term, card.direction.name)},
      {
        for (final word in words)
          for (final direction in word['today'] as List<Object?>? ?? const [])
            (word['term'], direction),
      },
    );
    expect(cards.any((card) => card.isTyped), isFalse);
    for (final card in cards) {
      expect(store.options(card, Random(1)).length, greaterThan(1));
      store.answer(card, correct: true, canSpeak: true);
    }
    final day = store.overview(canSpeak: true);
    expect(day.cards, isEmpty);
    expect((day.isFinished, day.done), (true, 8));
  });

  test('the first day works just after midnight and in the last minute', () {
    for (final time in [DateTime(2030, 3, 31), DateTime(2030, 1, 1, 23, 59)]) {
      now = time;
      expect(open().today(canSpeak: true).cards.length, 8);
    }
  });

  test('has the dialogue with marked words and the draft with a doubt', () {
    final store = open();
    final lessonId = store.lessons().single.id;
    final text = store.texts(lessonId).single;
    expect(text.body, [for (final line in lines) line['text']].join('\n'));
    expect(
      [for (final it in text.dialogue!.speakers) it.name],
      [for (final line in lines) line['who']],
    );
    final marked = db.select(
      'SELECT sentence_word.position, term FROM sentence_word '
      'JOIN item ON item.id = item_id',
    );
    expect(
      {for (final row in marked) (row['position'], row['term'])},
      {
        for (final (i, line) in lines.indexed)
          for (final word in line['words']! as List<Object?>) (i, word),
      },
    );
    final saved = store.drafts().single;
    expect(saved.title, draft['title']);
    expect(
      [for (final word in store.draftWords(saved.id)!.words) word.doubt],
      [for (final word in draftWords) word['doubt']],
    );
  });

  group('a word without a recording', () {
    bool canListen(Store store, int id) =>
        store.cardsOf(id).containsKey(Direction.listen);

    test('gets no listening card, new or edited', () {
      final store = open();
      final lessonId = store.lessons().single.id;
      final first = store.items(lessonId).first;
      expect(canListen(store, first.id), isTrue);

      ItemInput named(String term) =>
          ItemInput(term, translations: first.translations);
      store.addItems(lessonId, [named('made up')]);
      final added = store.items(lessonId).last;
      expect(canListen(store, added.id), isFalse);
      expect(store.cardsOf(added.id).length, 2);

      store.updateItem(first.id, named('other'));
      expect(canListen(store, first.id), isFalse);
      store.updateItem(first.id, named(first.term));
      expect(canListen(store, first.id), isTrue);
    });

    testWidgets('opens in the editor', (t) async {
      final store = open();
      final lessonId = store.lessons().single.id;
      store.addItems(lessonId, [
        ItemInput('made up', translations: {hints.first: 'nothing'}),
      ]);
      await pumpApp(
        t,
        store: store,
        languages: Languages.parse(
          File('assets/languages.json').readAsStringSync(),
        ),
        home: LessonScreen(lessonId),
        height: 2000,
      );
      await t.tap(find.text('made up'));
      await t.pumpAndSettle();
      expect(find.byType(WordLevels), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  });

  test('there are no files', () {
    IOOverrides.runWithIOOverrides(() {
      expect(File('a').existsSync(), isFalse);
      expect(Directory('a').existsSync(), isFalse);
      expect(
        () => File('a').writeAsStringSync(''),
        throwsA(isA<FileSystemException>()),
      );
    }, NoFiles());
  });
}
