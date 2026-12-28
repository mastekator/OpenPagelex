import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' show Response;
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:openpagelex/ai/ai_client.dart' hide Language;
import 'package:openpagelex/ai/providers.dart';
import 'package:openpagelex/data/draft_photos.dart';
import 'package:openpagelex/data/pdf.dart';
import 'package:openpagelex/data/prepare_photo.dart';
import 'package:openpagelex/data/store.dart';
import 'package:sqlite3/sqlite3.dart';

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
      photos.show(id);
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

    group('from a PDF', () {
      late FakePdf pdf;
      setUp(() => pdf = FakePdf());

      /// The pages that the originals of [id] are made of. The photos of the picker are "0".
      List<int> pagesOf(int id) => [
        for (final photo in photos.of(id))
          img
                  .decodeJpg(
                    File(photo.file.path.replaceAll('.jpg', ''))
                        .readAsBytesSync(),
                  )!
                  .width -
              60,
      ];

      Future<PdfFile> open() async {
        final file = await pdf.pick();
        await file.open();
        pdf.calls.clear();
        return file;
      }

      test('pages come after the photos in the order of the file', () async {
        final id = await newDraft(1);
        final file = await open();
        final (:draftId, :failed) = photos.addPages(file, {
          7,
          2,
          5,
        }, draftId: id);
        expect(draftId, id);
        // They have their places at once.
        expect(photos.of(id), hasLength(4));
        expect(photos.of(id).map(photos.isBusy), [false, true, true, true]);
        expect(await failed, isEmpty);
        expect(pagesOf(id), [0, 2, 5, 7]);

        expect(await photos.prepare(id), isEmpty);
        expect(photos.of(id).every((p) => p.isReady), isTrue);
        expect(photos.of(id).any(photos.isBusy), isFalse);
      });

      test('there are four with the photos at most', () async {
        final id = await newDraft(2);
        final file = await open();
        await photos.addPages(file, {4, 3, 2, 1}, draftId: id).failed;
        expect(pagesOf(id), [0, 0, 1, 2]);
        expect(pdf.calls, ['save 1 1', 'save 1 2', 'close 1']);
      });

      test(
        'photos added meanwhile come after them, within the limit',
        () async {
          pdf.saving = Completer();
          final (:draftId, :failed) = photos.addPages(await open(), {1, 2, 3});
          picker.pictures.addAll([testPicture(), testPicture()]);
          await photos.pick(ImageSource.gallery, draftId: draftId);
          expect(picker.limit, 1);
          pdf.saving!.complete();
          await failed;
          expect(pagesOf(draftId), [1, 2, 3, 0]);
        },
      );

      test('a new draft may belong to a lesson and is not empty', () async {
        final lesson = store.createLesson('One', []);
        pdf.saving = Completer();
        final (:draftId, :failed) = photos.addPages(await open(), {
          1,
        }, lessonId: lesson);
        final draft = store.drafts().single;
        expect(draft.id, draftId);
        expect(photos.isEmpty(draft), isFalse);
        photos.deleteIfEmpty(draftId);
        expect(store.drafts(), hasLength(1));
        pdf.saving!.complete();
        await failed;
        expect(pagesOf(draftId), [1]);
        store.deleteLesson(lesson);
        expect(store.drafts(), isEmpty);
      });

      test('the file is closed right after the last page', () async {
        final (:draftId, :failed) = photos.addPages(await open(), {1, 2});
        // It waits for the pages that are still being saved.
        final prepared = photos.prepare(draftId);
        pdf.saving = Completer();
        await pumpEventQueue();
        expect(pdf.calls, ['save 1 1']);
        pdf.saving!.complete();
        await failed;
        expect(pdf.calls, ['save 1 1', 'save 1 2', 'close 1']);
        expect(await prepared, isEmpty);
        expect(photos.of(draftId).every((p) => p.isReady), isTrue);
      });

      test('a page that fails does not touch the others', () async {
        pdf.badPages.addAll({2: 'cannotOpen', 3: 'noSpace'});
        final (:draftId, :failed) = photos.addPages(await open(), {1, 2, 3, 4});
        // Only one of the two tells about it.
        final prepared = photos.prepare(draftId);
        expect(await failed, {
          2: PhotoProblem.cannotOpen,
          3: PhotoProblem.noSpace,
        });
        expect(await prepared, isEmpty);
        expect(pagesOf(draftId), [1, 4]);
        expect(pdf.calls.last, 'close 1');
        expect(
          Directory('${folder.path}/$draftId')
              .listSync()
              .where((file) => file.path.endsWith('.tmp')),
          isEmpty,
        );
      });

      test('a draft without a single page is empty again', () async {
        pdf.badPages[1] = 'noSpace';
        final (:draftId, :failed) = photos.addPages(await open(), {1});
        expect(await failed, {1: PhotoProblem.noSpace});
        photos.deleteIfEmpty(draftId);
        expect(store.drafts(), isEmpty);
      });

      group('when nothing was saved', () {
        setUp(() => pdf.badPages[1] = 'cannotOpen');

        test('the draft stays until its photos start to close', () async {
          final (:draftId, :failed) = photos.addPages(await open(), {1});
          // The screen has not come yet.
          await failed;
          expect(store.drafts(), hasLength(1));
          photos
            ..hide(draftId)
            ..deleteIfEmpty(draftId);
          expect(store.drafts(), isEmpty);
        });

        test('it is deleted at once if its photos are closed', () async {
          pdf.saving = Completer();
          final (:draftId, :failed) = photos.addPages(await open(), {1});
          photos
            ..hide(draftId)
            ..deleteIfEmpty(draftId);
          // Another one waits for the camera.
          final other = store.createDraft();
          expect(store.drafts(), hasLength(2));
          pdf.saving!.complete();
          await failed;
          expect(store.drafts().single.id, other);
          expect(photos.takeFailed(draftId), isEmpty);
        });

        test('it stays if its photos are open again', () async {
          pdf.saving = Completer();
          final (:draftId, :failed) = photos.addPages(await open(), {1});
          photos
            ..hide(draftId)
            ..deleteIfEmpty(draftId)
            ..show(draftId);
          pdf.saving!.complete();
          await failed;
          expect(store.drafts(), hasLength(1));
          expect(photos.takeFailed(draftId), {1: PhotoProblem.cannotOpen});
          expect(photos.takeFailed(draftId), isEmpty);
        });
      });

      test('the file is closed if the draft was not made', () async {
        final file = await open();
        expect(
          () => photos.addPages(file, {1}, lessonId: 404),
          throwsException,
        );
        await pumpEventQueue();
        expect(pdf.calls, ['close 1']);
      });

      test('a page deleted meanwhile stays deleted', () async {
        pdf.saving = Completer();
        final (:draftId, :failed) = photos.addPages(await open(), {1, 2, 3});
        final [first, second, _] = photos.of(draftId);
        photos
          ..delete(first)
          ..delete(second);
        expect(photos.of(draftId), hasLength(1));
        pdf.saving!.complete();
        expect(await failed, isEmpty);
        expect(pagesOf(draftId), [3]);
        expect(pdf.calls, isNot(contains('save 1 2')));
      });

      test('nothing is left of a draft deleted meanwhile', () async {
        pdf.saving = Completer();
        final (:draftId, :failed) = photos.addPages(await open(), {1, 2});
        await pumpEventQueue();
        store.deleteDraft(draftId);
        pdf.saving!.complete();
        expect(await failed, isEmpty);
        expect(photos.of(draftId), isEmpty);
        expect(folder.listSync(), isEmpty);
        expect(pdf.calls, ['save 1 1', 'close 1']);
      });

      test('the name of the file does not leave the screen', () async {
        final db = sqlite3.openInMemory();
        store = readyStore(db: db);
        photos = testPhotos(store, folder: folder);
        final reports = <String>[];
        final report = FlutterError.onError;
        FlutterError.onError = (details) => reports.add('$details');
        addTearDown(() => FlutterError.onError = report);

        final file = await open();
        expect(file.name, FakePdf.name);
        pdf.badPages.addAll({2: 'cannotOpen', 5: 'cannotOpen'});
        // Nobody listens to the error of the image, so it is reported.
        PdfPageImage(file, 5).resolve(ImageConfiguration.empty);
        await pumpEventQueue();
        final (:draftId, :failed) = photos.addPages(file, {1, 2});
        await photos.prepare(draftId);

        var request = '';
        FlutterSecureStorage.setMockInitialValues({
          for (final provider in AiProvider.values) provider.name: 'key-1',
        });
        final ai = testAi((sent) async {
          request = sent.body;
          return Response('', 500);
        });
        await expectLater(
          ai.readWords(
            provider: AiProvider.values.first,
            model: 'model',
            photos: [
              for (final photo in photos.of(draftId))
                photo.file.readAsBytesSync(),
            ],
            learning: 'Learnish',
            hints: const [(code: 'yy', name: 'Hintish')],
          ),
          throwsA(isA<AiException>()),
        );

        final copy = '${newFolder().path}/copy.db';
        db.execute('VACUUM INTO ?', [copy]);
        expect(reports, isNotEmpty);
        expect(request, contains('base64'));
        for (final text in [
          ...reports,
          '${await failed}',
          request,
          latin1.decode(File(copy).readAsBytesSync()),
          for (final file in folder.listSync(recursive: true)) file.path,
        ]) {
          expect(text, isNot(contains('private name')));
        }
      });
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
