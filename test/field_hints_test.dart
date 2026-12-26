import 'package:flutter/cupertino.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openpagelex/l10n/app_localizations.dart';
import 'package:openpagelex/theme/theme.dart';
import 'package:openpagelex/widgets/app_field.dart';
import 'package:openpagelex/widgets/app_page.dart';

import 'helpers.dart';

/// Apart from the other tests of the widgets: a loaded font stays until the file ends.
void main() {
  // The test font is much wider than a real one.
  setUpAll(() async {
    final font = rootBundle.load('assets/fonts/ShantellSans.ttf');
    for (final family in ['CupertinoSystemText', 'CupertinoSystemDisplay']) {
      await (FontLoader(family)..addFont(font)).load();
    }
  });

  final field = find.byType(CupertinoTextField);
  final editable = find.byType(EditableText);
  late TextEditingController controller;
  setUp(() => controller = TextEditingController());
  tearDown(() => controller.dispose());

  Future<void> open(
    WidgetTester t,
    String hint, {
    double scale = 3.1,
    bool strong = false,
    bool singleLine = true,
  }) => pumpApp(
    t,
    home: AppPage(
      title: '',
      children: [
        AppField(
          label: 'Label',
          controller: controller,
          placeholder: hint,
          strong: strong,
          singleLine: singleLine,
        ),
      ],
    ),
    textScale: scale,
  );

  /// The spaces between the border and the hint: above and below.
  (double, double) spaces(WidgetTester t, String hint) {
    final outside = t.getRect(field);
    final inside = t.getRect(find.text(hint));
    return (inside.top - outside.top, outside.bottom - inside.bottom);
  }

  for (final locale in AppLocalizations.supportedLocales) {
    final l10n = lookupAppLocalizations(locale);
    for (final (hint, strong, singleLine) in [
      (l10n.lessonNameExample, false, false),
      (l10n.nameOrCode, false, true),
      (l10n.pasteKey, false, true),
      (l10n.wordOrPhrase, true, true),
    ]) {
      for (final scale in [.82, 1.0, 2.0, 3.1]) {
        testWidgets('$locale, x$scale: “$hint” is whole', (t) async {
          await open(
            t,
            hint,
            scale: scale,
            strong: strong,
            singleLine: singleLine,
          );
          final paragraph = t.renderObject<RenderParagraph>(find.text(hint));
          expect(paragraph.didExceedMaxLines, isFalse);
          for (final word in RegExp(r'\S+').allMatches(hint)) {
            final boxes = paragraph.getBoxesForSelection(
              TextSelection(baseOffset: word.start, extentOffset: word.end),
            );
            expect({for (final box in boxes) box.top}, hasLength(1));
          }

          final (above, below) = spaces(t, hint);
          expect(above, greaterThanOrEqualTo(Space.s12));
          expect(below, greaterThanOrEqualTo(Space.s12));
          // The hint of a strong field stands on the line of the larger word.
          if (!strong) expect(above, moreOrLessEquals(below, epsilon: 1));
          if (scale <= 1 && !strong) {
            expect(t.getSize(field).height, Sizes.input);
          }
        });
      }
    }
  }

  group('a field of one line with a hint of several lines', () {
    const hint = 'Name or code of it';

    int? maxLines(WidgetTester t) => t.widget<EditableText>(editable).maxLines;

    testWidgets('keeps the focus while it changes its height', (t) async {
      await open(t, hint);
      await t.showKeyboard(field);
      final state = t.state<EditableTextState>(editable);
      final empty = t.getSize(field).height;

      await t.enterText(field, longPhrase);
      await t.pumpAndSettle();
      expect(maxLines(t), 1);
      expect(t.getSize(field).height, lessThan(empty));

      await t.enterText(field, '');
      await t.pumpAndSettle();
      expect(t.getSize(field).height, empty);
      expect(spaces(t, hint).$2, greaterThanOrEqualTo(Space.s12));
      expect(t.state<EditableTextState>(editable), same(state));
      expect(state.widget.focusNode.hasFocus, isTrue);
      expect(t.testTextInput.isVisible, isTrue);
    });

    testWidgets('keeps an unfinished input', (t) async {
      await open(t, hint);
      await t.showKeyboard(field);
      t.testTextInput.log.clear();
      for (final text in ['k', 'ka']) {
        final value = TextEditingValue(
          text: text,
          selection: TextSelection.collapsed(offset: text.length),
          composing: TextRange(start: 0, end: text.length),
        );
        t.testTextInput.updateEditingValue(value);
        await t.pumpAndSettle();
        expect(maxLines(t), 1);
        expect(controller.value, value);
      }
      // Any of these would make the keyboard start over.
      expect(
        t.testTextInput.log.map((call) => call.method),
        isNot(
          anyOf(
            contains('TextInput.setClient'),
            contains('TextInput.clearClient'),
            contains('TextInput.setEditingState'),
          ),
        ),
      );
    });

    testWidgets('removes line breaks', (t) async {
      await open(t, hint);
      await t.enterText(field, 'ab\n c\n');
      expect(controller.text, 'ab c');
    });
  });
}
