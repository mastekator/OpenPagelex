import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openpagelex/data/draft_photos.dart';
import 'package:openpagelex/data/store.dart';
import 'package:openpagelex/screens/crop.dart';
import 'package:openpagelex/screens/lesson.dart';
import 'package:openpagelex/screens/photos.dart';
import 'package:openpagelex/theme/theme.dart';
import 'package:openpagelex/widgets/app_button.dart';

import '../helpers.dart';

void main() {
  late Store store;
  late FakePicker picker;
  late DraftPhotos photos;

  Future<void> open(
    WidgetTester t, {
    double textScale = 1,
    Brightness brightness = Brightness.light,
  }) async {
    await pumpApp(
      t,
      store: store,
      photos: photos,
      textScale: textScale,
      brightness: brightness,
    );
    await tapOn(t, find.text('Lessons').last);
  }

  void setUpDraft(WidgetTester t) {
    store = readyStore();
    picker = FakePicker();
    photos = testPhotos(store, picker: picker);
  }

  Future<void> tap(WidgetTester t, Finder finder) async {
    await scrollTo(t, finder);
    await t.ensureVisible(finder);
    await t.pumpAndSettle();
    await t.tap(finder);
    await settlePhotos(t);
  }

  void take(int count) =>
      picker.pictures.addAll([for (var i = 0; i < count; i++) testPicture()]);

  Future<void> start(WidgetTester t, String source) async {
    await tapOn(t, find.bySemanticsLabel('New lesson').first);
    await tap(t, find.text(source));
  }

  Future<void> back(WidgetTester t) async {
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
  }

  testWidgets('a draft is made, filled up to four photos and reopened', (
    t,
  ) async {
    setUpDraft(t);
    await open(t);
    take(1);
    await start(t, 'Take a photo');
    expect(find.byType(PhotosScreen), findsOneWidget);
    expect(find.bySemanticsLabel('Crop photo 1'), findsOneWidget);

    take(3);
    await tap(t, find.text('Add a photo'));
    expect(find.text('Enter words by hand'), findsNothing);
    await tap(t, find.text('Choose from library'));
    expect(picker.limit, 3);
    expect(find.bySemanticsLabel('Delete photo 4'), findsOneWidget);
    expect(find.text('Add a photo'), findsNothing);
    await tap(t, find.bySemanticsLabel('Delete photo 4'));
    expect(find.text('Add a photo'), findsOneWidget);

    await tapOn(t, find.text('Close'));
    expect(find.text('No lessons yet'), findsNothing);
    expect(find.text('3 photos, not sent yet'), findsOneWidget);
    await tap(t, find.text('Draft'));
    expect(find.bySemanticsLabel('Crop photo 3'), findsOneWidget);
  });

  for (final brightness in Brightness.values) {
    testWidgets('the spinners are seen, ${brightness.name}', (t) async {
      setUpDraft(t);
      await open(t, brightness: brightness);
      take(1);
      await tapOn(t, find.bySemanticsLabel('New lesson').first);
      await scrollTo(t, find.text('Take a photo'));
      await t.tap(find.text('Take a photo'));
      for (var i = 0; i < 10; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
      final c = AppTheme.of(t.element(find.byType(PhotosScreen)));
      expectSpinnerIsSeen(t, c.surf);
      await settlePhotos(t);

      await t.tap(find.bySemanticsLabel('Crop photo 1'));
      for (var i = 0; i < 10; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
      expect(find.byType(CropScreen), findsOneWidget);
      expectSpinnerIsSeen(t, c.bgWork);
      await settlePhotos(t);
    });
  }

  testWidgets('a draft without its last photo is gone after closing', (
    t,
  ) async {
    setUpDraft(t);
    await open(t);
    take(1);
    await start(t, 'Take a photo');
    await tap(t, find.bySemanticsLabel('Delete photo 1'));
    // Still open for another photo.
    expect(store.drafts(), hasLength(1));
    await back(t);
    expect(store.drafts(), isEmpty);
    expect(find.text('No lessons yet'), findsOneWidget);
  });

  testWidgets('a cancelled choice leaves nothing', (t) async {
    setUpDraft(t);
    await open(t);
    await start(t, 'Choose from library');
    expect(find.byType(PhotosScreen), findsNothing);
    expect(store.canChangeLearningLanguage, isTrue);
  });

  testWidgets('a swipe deletes a draft after a question', (t) async {
    setUpDraft(t);
    take(1);
    await t.runAsync(() => photos.pick(.gallery));
    await open(t);
    await t.drag(find.text('Draft'), const Offset(-300, 0));
    await t.pumpAndSettle();
    expect(find.text('Delete the draft?'), findsOneWidget);
    await tapOn(t, find.text('Cancel'));
    expect(store.drafts(), hasLength(1));
    await t.drag(find.text('Draft'), const Offset(-300, 0));
    await t.pumpAndSettle();
    await tapOn(t, find.text('Delete'));
    expect(store.drafts(), isEmpty);
    expect(find.text('No lessons yet'), findsOneWidget);
  });

  testWidgets('a lesson has one draft, which is deleted with it', (t) async {
    setUpDraft(t);
    store.createLesson('Lesson 1', const []);
    await open(t);
    await tapOn(t, find.text('Lesson 1'));
    Future<void> addByPhoto() async {
      await tapOn(t, find.bySemanticsLabel('Lesson actions'));
      await tap(t, find.text('Add words from a photo'));
    }

    await addByPhoto();
    take(1);
    await tap(t, find.text('Choose from library'));
    await tapOn(t, find.text('Close'));
    expect(find.byType(LessonScreen), findsOneWidget);
    await addByPhoto();
    expect(find.byType(PhotosScreen), findsOneWidget);
    expect(store.drafts(), hasLength(1));

    await back(t);
    await back(t);
    expect(find.text('Draft for “\u2068Lesson 1\u2069”'), findsOneWidget);
    await t.drag(find.text('Lesson 1'), const Offset(-300, 0));
    await t.pumpAndSettle();
    expect(find.textContaining('Its draft will be'), findsOneWidget);
    await tapOn(t, find.text('Delete'));
    expect(store.drafts(), isEmpty);
  });

  group('without the camera', () {
    testWidgets('the way to the settings and to the gallery is shown', (
      t,
    ) async {
      final opened = <Object?>[];
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('openpagelex/open_url'),
        (call) async {
          opened.add(call.arguments);
          return true;
        },
      );
      setUpDraft(t);
      picker.cameraError = PlatformException(code: 'camera_access_denied');
      await open(t);
      await start(t, 'Take a photo');
      expect(find.text('No access to the camera'), findsOneWidget);
      await tapOn(t, find.text('Open Settings'));
      expect(opened, ['app-settings:']);
      expect(store.drafts(), isEmpty);

      await start(t, 'Take a photo');
      take(1);
      await tap(t, find.text('Choose from library'));
      expect(find.byType(PhotosScreen), findsOneWidget);
    });

    testWidgets('settings do not help a phone that has none', (t) async {
      setUpDraft(t);
      picker.cameraError = PlatformException(code: 'no_available_camera');
      await open(t);
      await start(t, 'Take a photo');
      expect(find.text('No access to the camera'), findsOneWidget);
      expect(find.text('Open Settings'), findsNothing);
      expect(find.text('Choose from library'), findsOneWidget);
    });

    testWidgets('the picker of an iPhone is not even opened', (t) async {
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('openpagelex/camera'),
        (call) async => call.method != 'isAvailable',
      );
      // The app listens to it on iOS.
      t.binding.defaultBinaryMessenger.setMockStreamHandler(
        const EventChannel('openpagelex/reduce_transparency'),
        MockStreamHandler.inline(onListen: (_, _) {}),
      );
      setUpDraft(t);
      picker.onOpen = () => fail('The picker shows its own window.');
      await open(t);
      await start(t, 'Take a photo');
      expect(find.text('No access to the camera'), findsOneWidget);
      expect(find.text('Open Settings'), findsNothing);
      expect(store.drafts(), isEmpty);
    }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));
  });

  group('when the phone has no space', () {
    void expectNoSpace() {
      expect(find.text('Not enough space on the phone'), findsOneWidget);
      expect(find.textContaining('could not be opened'), findsNothing);
      expect(find.text('No access to the camera'), findsNothing);
    }

    testWidgets('neither the photo nor the camera is blamed', (t) async {
      setUpDraft(t);
      picker.cameraError = const FileSystemException('', '', OSError('', 28));
      await open(t);
      await start(t, 'Take a photo');
      expectNoSpace();
    });

    testWidgets('new photos and old crops stay in the draft', (t) async {
      setUpDraft(t);
      await open(t);
      take(1);
      await start(t, 'Take a photo');
      fillDisk();

      await tap(t, find.bySemanticsLabel('Crop photo 1'));
      await tap(t, find.text('Done'));
      expectNoSpace();
      await tapOn(t, find.text('OK'));

      take(1);
      await tap(t, find.text('Add a photo'));
      await tap(t, find.text('Choose from library'));
      expectNoSpace();
      await tapOn(t, find.text('OK'));
      expect(find.bySemanticsLabel('Delete photo 2'), findsOneWidget);
      expect(find.byType(RawImage), findsOneWidget);
    });
  });

  testWidgets('a photo is prepared again when the user is back with space', (
    t,
  ) async {
    setUpDraft(t);
    Future<void> leaveAndReturn() async {
      const away = [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
      ];
      [
        ...away,
        ...away.reversed.skip(1),
        AppLifecycleState.resumed,
      ].forEach(t.binding.handleAppLifecycleStateChanged);
      await settlePhotos(t);
    }

    bool canGoOn() =>
        t.widget<AppButton>(find.widgetWithText(AppButton, 'Next')).onTap !=
        null;
    final message = find.text('Not enough space on the phone');

    await open(t);
    fillDisk();
    take(1);
    await start(t, 'Take a photo');
    expect(message, findsOneWidget);

    await leaveAndReturn();
    expect(message, findsOneWidget, reason: 'not a second one over the first');
    await tapOn(t, find.text('OK'));
    expect(message, findsNothing);
    expect(canGoOn(), isFalse);

    await leaveAndReturn();
    expect(message, findsOneWidget);
    IOOverrides.global = null;
    await leaveAndReturn();
    await tapOn(t, find.text('OK'));
    expect(find.byType(RawImage), findsOneWidget);
    expect(canGoOn(), isTrue);
  });

  testWidgets('a file that is not a photo is explained and dropped', (t) async {
    setUpDraft(t);
    picker.pictures.add(Uint8List.fromList([1, 2, 3]));
    await open(t);
    await start(t, 'Choose from library');
    expect(t.takeException(), isNotNull);
    expect(find.textContaining('could not be opened'), findsOneWidget);
    await tapOn(t, find.text('OK'));
    expect(find.bySemanticsLabel('Delete photo 1'), findsNothing);
  });

  group('the crop', () {
    Future<Rect?> crop(
      WidgetTester t,
      Future<void> Function(Offset Function(String) corner) edit, {
      String button = 'Done',
      Brightness brightness = Brightness.light,
    }) async {
      setUpDraft(t);
      take(1);
      final id = await t.runAsync(() => photos.pick(.gallery));
      Rect? result;
      await pumpApp(
        t,
        store: store,
        photos: photos,
        brightness: brightness,
        home: Builder(
          builder: (context) => CupertinoButton(
            child: const Text('open'),
            onPressed: () async => result = await Navigator.push(
              context,
              CupertinoPageRoute<Rect>(
                fullscreenDialog: true,
                builder: (_) => CropScreen(photos.of(id!).single),
              ),
            ),
          ),
        ),
      );
      await tap(t, find.text('open'));
      await edit((label) => t.getCenter(find.bySemanticsLabel(label)));
      await t.pumpAndSettle();
      await tapOn(t, find.text(button));
      expect(find.byType(CropScreen), findsNothing);
      return result;
    }

    testWidgets('follows the corners', (t) async {
      final result = await crop(t, (corner) async {
        final whole = Rect.fromPoints(
          corner('Top left corner'),
          corner('Bottom right corner'),
        );
        await t.dragFrom(
          whole.topLeft,
          Offset(whole.width / 4, whole.height / 2),
        );
        await t.pump();
        await t.dragFrom(whole.bottomRight, Offset(-whole.width / 4, 0));
      });
      expect(result!.left, moreOrLessEquals(.25, epsilon: .01));
      expect(result.top, moreOrLessEquals(.5, epsilon: .01));
      expect(result.right, moreOrLessEquals(.75, epsilon: .01));
      expect(result.bottom, 1);
    });

    testWidgets('stays inside the photo and does not collapse', (t) async {
      final result = await crop(t, (corner) async {
        await t.dragFrom(corner('Top right corner'), const Offset(300, -300));
        await t.pump();
        await t.dragFrom(corner('Bottom right corner'), const Offset(-900, 0));
        await t.pump();
        await t.dragFrom(corner('Bottom left corner'), const Offset(0, -900));
      });
      expect((result!.left, result.top), (0, 0));
      expect(result.width, inExclusiveRange(.1, .3));
      expect(result.height, inExclusiveRange(.1, .3));
    });

    testWidgets('can be changed with a screen reader', (t) async {
      final result = await crop(t, (_) async {
        final corner = find.semantics.byLabel('Top left corner');
        t.semantics.customAction(
          corner,
          const CustomSemanticsAction(label: 'Move right'),
        );
        await t.pump();
        t.semantics.customAction(
          corner,
          const CustomSemanticsAction(label: 'Move down'),
        );
        await t.pump();
        expect(
          t.getSemantics(find.bySemanticsLabel('Top left corner')).value,
          '5% from the left, 5% from the top',
        );
      });
      expect(result!.topLeft, const Offset(.05, .05));
    });

    testWidgets('has a title for a screen reader', (t) async {
      await crop(t, (_) async {
        expect(
          t.getSemantics(find.bySemanticsLabel('Crop')),
          isSemantics(label: 'Crop', isHeader: true),
        );
      });
    });

    for (final brightness in Brightness.values) {
      testWidgets('is seen on white paper, ${brightness.name}', (t) async {
        await crop(t, brightness: brightness, (_) async {
          final frame = AppTheme.of(t.element(find.byType(CropScreen))).lip;
          expect(
            1.05 / (frame.computeLuminance() + .05),
            greaterThanOrEqualTo(3),
          );
          expect(
            find.byType(CropScreen),
            paints
              ..path()
              ..rect(color: frame, style: PaintingStyle.stroke),
          );
        });
      });
    }

    testWidgets('is dropped with "Cancel"', (t) async {
      expect(await crop(t, (_) async {}, button: 'Cancel'), isNull);
    });
  });

  testWidgets('a new crop shows up in the draft', (t) async {
    setUpDraft(t);
    await open(t);
    take(1);
    await start(t, 'Take a photo');
    double ratio() {
      final image = t.widget<RawImage>(find.byType(RawImage).last).image!;
      return image.width / image.height;
    }

    expect(ratio(), .75);
    await tap(t, find.bySemanticsLabel('Crop photo 1'));
    // The edge belongs to the corners.
    await swipeBack(t);
    expect(find.byType(CropScreen), findsOneWidget);
    final corners = [
      for (final label in ['Bottom right corner', 'Top right corner'])
        t.getCenter(find.bySemanticsLabel(label)),
    ];
    await t.dragFrom(
      corners.first,
      Offset(0, (corners.last.dy - corners.first.dy) / 2),
    );
    await tap(t, find.text('Done'));
    expect(ratio(), moreOrLessEquals(1.5, epsilon: .05));

    await swipeBack(t);
    expect(find.byType(PhotosScreen), findsNothing);
    expect(store.drafts(), hasLength(1));
  });

  for (final brightness in Brightness.values) {
    for (final title in [longPhrase, longWord]) {
      testWidgets(
        'no overflow: ${title.length} characters, ${brightness.name}',
        (t) async {
          setUpDraft(t);
          final lesson = store.createLesson(title, const []);
          take(1);
          await t.runAsync(() => photos.pick(.gallery, lessonId: lesson));
          await open(t, textScale: 3, brightness: brightness);
          await tap(t, find.text('1 photo, not sent yet'));
          await tap(t, find.text('Add a photo'));
          await back(t);
          await tap(t, find.bySemanticsLabel('Crop photo 1'));
          expect(find.text('Drag the corners'), findsOneWidget);
          await back(t);
          await tapOn(t, find.text('Close'));

          picker.cameraError = PlatformException(code: 'camera_access_denied');
          await start(t, 'Take a photo');
          expect(find.text('No access to the camera'), findsOneWidget);
          expect(t.takeException(), isNull);
        },
      );
    }
  }
}
