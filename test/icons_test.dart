import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openpagelex/widgets/app_icon.dart';

void main() {
  final names = [
    for (final file in Directory('assets/icons').listSync())
      if (file.path.endsWith('.svg'))
        file.uri.pathSegments.last.replaceAll('.svg', ''),
  ];

  late List<Object> errors;
  setUp(() {
    errors = [];
    svg.cache.clear();
    rootBundle.clear();
  });

  /// The files whose name has [part] cannot be read.
  void breakAssets(WidgetTester t, String part) => t
      .binding
      .defaultBinaryMessenger
      .setMockMessageHandler('flutter/assets', (message) async {
        final key = Uri.decodeFull(
          utf8.decode(Uint8List.sublistView(message!)),
        );
        if (key.contains(part)) return null;
        final folder = Platform.environment['UNIT_TEST_ASSETS']!;
        return ByteData.sublistView(File('$folder/$key').readAsBytesSync());
      });

  testWidgets('every icon is ready before it is shown', (t) async {
    await loadIcons((error, _) => errors.add(error));
    expect(errors, isEmpty);
    expect(names, isNotEmpty);
    expect(svg.cache.count, names.length);
    await t.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Wrap(
          children: [
            for (final name in names)
              AppIcon(name, color: const Color(0xFF000000)),
          ],
        ),
      ),
    );
    // With another key they would be read once more.
    expect(svg.cache.count, names.length);
  });

  testWidgets('one that cannot be read does not stop the others', (t) async {
    breakAssets(t, 'icons/${names.first}.svg');
    await loadIcons((error, _) => errors.add(error));
    expect(errors, hasLength(1));
    expect(svg.cache.count, names.length - 1);
  });

  testWidgets('without the list of files there is only a report', (t) async {
    breakAssets(t, 'AssetManifest');
    await loadIcons((error, _) => errors.add(error));
    expect(errors, hasLength(1));
    expect(svg.cache.count, 0);
  });
}
