import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:openpagelex/data/draft_photos.dart';
import 'package:openpagelex/data/prepare_photo.dart';
import 'package:openpagelex/data/store.dart';

import '../helpers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  bool isRed(img.Pixel p) => p.r > 200 && p.g < 60 && p.b < 60;
  bool isBlue(img.Pixel p) => p.b > 200 && p.g < 60 && p.r < 60;

  group('a prepared photo', () {
    Future<img.Image> prepare(Uint8List picture, [Rect? crop]) async {
      final file = File('${newFolder().path}/a')..writeAsBytesSync(picture);
      return img.decodeJpg(await preparePhoto(file, crop ?? wholePhoto))!;
    }

    test('is small, upright and has no metadata', () async {
      // As a phone held upright saves it: the sensor lies on its side.
      final shot = img.Image(width: 3000, height: 1500)
        ..clear(img.ColorRgb8(0, 0, 255));
      img.fillRect(
        shot,
        x1: 0,
        y1: 0,
        x2: 1499,
        y2: 1499,
        color: img.ColorRgb8(255, 0, 0),
      );
      shot.exif.imageIfd
        ..orientation = 6
        ..make = 'Phone';
      shot.exif.gpsIfd.setGpsLocation(latitude: 12.5, longitude: 45.5);
      final original = img.encodeJpg(shot);
      expect(img.decodeJpgExif(original)!.gpsIfd.isEmpty, isFalse);

      final file = File('${newFolder().path}/a')..writeAsBytesSync(original);
      final jpeg = await preparePhoto(file, wholePhoto);
      final exif = img.decodeJpgExif(jpeg);
      expect(exif == null || exif.isEmpty, isTrue);
      expect(String.fromCharCodes(jpeg), isNot(contains('Exif')));

      final photo = img.decodeJpg(jpeg)!;
      expect((photo.width, photo.height), (1000, 2000));
      expect(isRed(photo.getPixel(500, 100)), isTrue);
      expect(isBlue(photo.getPixel(500, 1900)), isTrue);
    });

    test('has only the chosen part and is never enlarged', () async {
      final photo = await prepare(
        testPicture(),
        const Rect.fromLTRB(.5, .5, 1, 1),
      );
      expect((photo.width, photo.height), (30, 40));
      expect(isBlue(photo.getPixel(15, 5)), isTrue);
    });

    test('is white where the picture is transparent', () async {
      final photo = await prepare(
        img.encodePng(img.Image(width: 8, height: 8, numChannels: 4)),
      );
      expect(photo.getPixel(4, 4).luminance, greaterThan(250));
    });

    test('cannot be made from another file', () {
      expect(prepare(Uint8List.fromList([1, 2, 3])), throwsA(anything));
    });
  });

  group('drafts', () {
    late Store store;
    late Directory folder;
    late FakePicker picker;
    late DraftPhotos photos;

    setUp(() {
      store = readyStore();
      folder = newFolder();
      picker = FakePicker();
      photos = testPhotos(store, folder: folder, picker: picker);
    });

    /// The same data after the app was closed.
    DraftPhotos reopen() => testPhotos(store, folder: folder, picker: picker);

    Future<int> newDraft(int count) async {
      picker.pictures.addAll([for (var i = 0; i < count; i++) testPicture()]);
      return (await photos.pick(ImageSource.gallery))!;
    }

    test('keep their photos, cropped and not, after a restart', () async {
      final id = await newDraft(2);
      expect(await photos.prepare(id), isEmpty);
      final [first, second] = photos.of(id);
      expect(
        await photos.crop(first, const Rect.fromLTRB(0, 0, 1, .5)),
        isNull,
      );

      final reopened = reopen();
      await reopened.restore();
      expect(reopened.of(id), [first, second]);
      expect(img.decodeJpg(first.file.readAsBytesSync())!.height, 40);
      // Again from the whole photo.
      await reopened.crop(first, wholePhoto);
      expect(img.decodeJpg(first.file.readAsBytesSync())!.height, 80);
    });

    test('get what an interrupted preparation did not finish', () async {
      final id = await newDraft(1);
      final photo = photos.of(id).single;
      final half = File('${photo.file.path}.tmp')..writeAsStringSync('half');
      final reopened = reopen();
      await reopened.restore();
      expect(half.existsSync(), isFalse);
      expect(photo.isReady, isFalse);
      expect(await reopened.prepare(id), isEmpty);
      expect(photo.isReady, isTrue);
    });

    test('have four photos at most', () async {
      final id = await newDraft(1);
      picker.pictures.addAll([for (var i = 0; i < 5; i++) testPicture()]);
      await photos.pick(ImageSource.gallery, draftId: id);
      expect(picker.limit, 3);
      expect(photos.of(id), hasLength(4));
    });

    test('drop a file that is not a photo and keep the others', () async {
      final id = await newDraft(1);
      picker.pictures.add(Uint8List.fromList([1, 2, 3]));
      await photos.pick(ImageSource.camera, draftId: id);
      final errors = <Object>[];
      final report = FlutterError.onError;
      FlutterError.onError = (details) => errors.add(details.exception);
      expect(await photos.prepare(id), {PhotoProblem.cannotOpen});
      FlutterError.onError = report;
      expect(errors, hasLength(1));
      expect(photos.of(id).single.isReady, isTrue);
    });

    test('lose nothing when the phone has no space', () async {
      final id = await newDraft(1);
      await photos.prepare(id);
      final ready = photos.of(id).single;
      final before = ready.file.readAsBytesSync();
      picker.pictures.addAll([testPicture(), testPicture()]);
      await photos.pick(ImageSource.gallery, draftId: id);

      fillDisk();
      expect(await photos.prepare(id), {PhotoProblem.noSpace});
      expect(
        await photos.crop(ready, const Rect.fromLTRB(0, 0, 1, .5)),
        PhotoProblem.noSpace,
      );
      expect(photos.of(id), hasLength(3));
      expect(ready.file.readAsBytesSync(), before);

      IOOverrides.global = null;
      expect(await photos.prepare(id), isEmpty);
      expect(photos.of(id).every((p) => p.isReady), isTrue);
    });

    test('a photo deleted during its preparation stays deleted', () async {
      final id = await newDraft(1);
      final photo = photos.of(id).single;
      final done = photos.prepare(id);
      photos.delete(photo);
      expect(await done, isEmpty);
      expect(Directory('${folder.path}/$id').listSync(), isEmpty);
      // The next one is not mistaken for it.
      picker.pictures.add(testPicture());
      await photos.pick(ImageSource.camera, draftId: id);
      expect(photos.of(id).single, isNot(photo));
    });

    test('a new crop replaces the thumbnail in the image cache', () async {
      final id = await newDraft(1);
      await photos.prepare(id);
      final photo = photos.of(id).single;
      Future<int> height() {
        final stream = photo.thumbnail.resolve(ImageConfiguration.empty);
        final result = Completer<int>();
        late final ImageStreamListener listener;
        listener = ImageStreamListener((info, _) {
          result.complete(info.image.height);
          stream.removeListener(listener);
        });
        stream.addListener(listener);
        return result.future;
      }

      final whole = await height();
      await photos.crop(photo, const Rect.fromLTRB(0, 0, 1, .25));
      expect(await height(), lessThan(whole));
    });

    test('nothing is left of a cancelled one', () async {
      picker.onOpen = () => expect(store.drafts(), hasLength(1));
      expect(await photos.pick(ImageSource.camera), isNull);
      expect(store.drafts(), isEmpty);
      expect(folder.listSync(), isEmpty);

      picker.cameraError = Exception('no camera');
      await expectLater(photos.pick(ImageSource.camera), throwsException);
      expect(store.drafts(), isEmpty);
      expect(folder.listSync(), isEmpty);
    });

    test('files go away with the draft or its lesson', () async {
      await newDraft(1);
      final lesson = store.createLesson('One', []);
      picker.pictures.add(testPicture());
      final id = await photos.pick(ImageSource.camera, lessonId: lesson);
      expect(folder.listSync(), hasLength(2));
      store.deleteLesson(lesson);
      expect(folder.listSync(), hasLength(1));
      expect(photos.of(id!), isEmpty);
      store.deleteDraft(store.drafts().single.id);
      expect(folder.listSync(), isEmpty);
    });

    test('empty ones and files without a draft go away at launch', () async {
      final id = await newDraft(1);
      store.createDraft();
      Directory('${folder.path}/123').createSync();
      await photos.restore();
      expect(store.drafts().single.id, id);
      expect(folder.listSync(), hasLength(1));
    });

    test('one entered by hand stays at launch, even without words', () async {
      final id = store.saveManualDraft(null, 'Lesson 1', const []);
      await photos.restore();
      expect(store.drafts().single.id, id);
    });

    group('when Android closed the app while the camera was open', () {
      setUp(() => debugDefaultTargetPlatformOverride = TargetPlatform.android);
      tearDown(() => debugDefaultTargetPlatformOverride = null);

      /// Leaves everything as it is while the camera is open.
      Future<void> close({int? lessonId, int? draftId}) async {
        final open = Completer<void>();
        final hanging = _HangingPicker(open);
        final closed = testPhotos(store, folder: folder, picker: hanging);
        unawaited(
          closed.pick(ImageSource.camera, lessonId: lessonId, draftId: draftId),
        );
        await open.future;
      }

      test('the photo gets into its new draft', () async {
        await close();
        picker.lost = [picker.file(testPicture())];
        final reopened = reopen();
        await reopened.restore();
        expect(reopened.of(store.drafts().single.id), hasLength(1));
        expect(File('${folder.path}/pending').existsSync(), isFalse);
      });

      test('several photos get into the draft of a lesson', () async {
        final lesson = store.createLesson('One', []);
        await close(lessonId: lesson);
        picker.lost = [for (var i = 0; i < 5; i++) picker.file(testPicture())];
        final reopened = reopen();
        await reopened.restore();
        final draft = store.drafts().single;
        expect(draft.lesson, (id: lesson, title: 'One'));
        expect(reopened.of(draft.id), hasLength(4));
      });

      test('nothing is left if no photo was made', () async {
        await close();
        await reopen().restore();
        expect(store.drafts(), isEmpty);
        expect(folder.listSync(), isEmpty);
      });
    });
  });
}

/// The camera that never answers.
class _HangingPicker extends FakePicker {
  _HangingPicker(this.isOpen);

  final Completer<void> isOpen;

  @override
  Future<XFile?> pickImage({
    required ImageSource source,
    double? maxWidth,
    double? maxHeight,
    int? imageQuality,
    CameraDevice preferredCameraDevice = CameraDevice.rear,
    bool requestFullMetadata = true,
  }) {
    isOpen.complete();
    return Completer<XFile?>().future;
  }
}
