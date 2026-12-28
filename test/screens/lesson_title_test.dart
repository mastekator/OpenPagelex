import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openpagelex/data/models.dart';
import 'package:openpagelex/ink/ink_level.dart';
import 'package:openpagelex/screens/lessons.dart';
import 'package:sqlite3/sqlite3.dart';

import '../helpers.dart';

void main() {
  // The test font is much wider than a real one.
  setUpAll(() async {
    final font = rootBundle.load('assets/fonts/ShantellSans.ttf');
    for (final family in ['CupertinoSystemText', 'CupertinoSystemDisplay']) {
      await (FontLoader(family)..addFont(font)).load();
    }
  });

  for (final width in [320.0, 360.0, 375.0, 402.0]) {
    testWidgets('the blot of a learned lesson splits no word of its title, '
        '$width pt', (t) async {
      final db = sqlite3.openInMemory();
      final store = readyStore(db: db);
      const titles = ['Знакомство', 'Путешествие', 'Conversation'];
      for (final title in titles) {
        for (final isLearned in [false, true]) {
          final lesson = store.createLesson(title, [
            ItemInput('w', translations: {'yy': 't'}),
          ]);
          if (!isLearned) continue;
          db.execute(
            'UPDATE card SET step = 4, introduced_on = 10, last_on = 10, '
            'due_on = 99999 WHERE item_id = ?',
            [store.items(lesson).single.id],
          );
        }
      }
      await pumpApp(
        t,
        store: store,
        home: const LessonsScreen(),
        width: width,
        height: 6000,
      );
      expect(find.byType(LevelMark), findsNWidgets(titles.length));

      for (var tenths = 10; tenths <= 31; tenths++) {
        t.platformDispatcher.textScaleFactorTestValue = tenths / 10;
        await t.pumpAndSettle();
        for (final title in titles) {
          final split = [
            for (final text in t.renderObjectList<RenderParagraph>(
              find.descendant(
                of: find.text(title),
                matching: find.byType(RichText),
              ),
            ))
              text.getMinIntrinsicWidth(double.infinity) >
                  text.constraints.maxWidth,
          ];
          expect(split, hasLength(2));
          expect(split.toSet(), hasLength(1), reason: '$title x${tenths / 10}');
        }
      }
      expect(find.byType(LevelMark), findsNothing);
    });
  }
}
