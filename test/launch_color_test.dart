import 'dart:convert';
import 'dart:io';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:openpagelex/theme/theme.dart';

/// The system draws the launch screen before Dart starts, so its color is a copy.
void main() {
  String hex(Color color) =>
      color.toARGB32().toRadixString(16).substring(2).toUpperCase();

  test('the launch screen of iOS has the background of the app', () {
    Map<String, Object> srgb(Color color) => {
      'color-space': 'srgb',
      'components': {
        'alpha': '1.000',
        'blue': '0x${hex(color).substring(4)}',
        'green': '0x${hex(color).substring(2, 4)}',
        'red': '0x${hex(color).substring(0, 2)}',
      },
    };
    final asset = jsonDecode(
      File('ios/Runner/Assets.xcassets/LaunchBackground.colorset/Contents.json')
          .readAsStringSync(),
    ) as Map<String, Object?>;
    expect(asset['colors'], [
      {'idiom': 'universal', 'color': srgb(lightColors.bg)},
      {
        'idiom': 'universal',
        'appearances': [
          {'appearance': 'luminosity', 'value': 'dark'},
        ],
        'color': srgb(darkColors.bg),
      },
    ]);
    for (final name in ['LaunchScreen', 'Main']) {
      expect(
        File('ios/Runner/Base.lproj/$name.storyboard').readAsStringSync(),
        contains('<color key="backgroundColor" name="LaunchBackground"/>'),
      );
    }
  });

  test('the launch screen of Android has the background of the app', () {
    for (final (folder, colors) in [
      ('values', lightColors),
      ('values-night', darkColors),
    ]) {
      String read(String name) =>
          File('android/app/src/main/res/$folder/$name.xml').readAsStringSync();
      expect(
        read('colors'),
        contains('<color name="launch_background">#${hex(colors.bg)}</color>'),
      );
      // The launch screen and the window behind the app.
      expect(
        RegExp('<item name="android:windowBackground">(.*)</item>')
            .allMatches(read('styles'))
            .map((match) => match[1]),
        ['@color/launch_background', '@color/launch_background'],
      );
    }
  });
}
