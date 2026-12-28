import 'dart:async';
import 'dart:io';

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openpagelex/data/pdf.dart';

import '../helpers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakePdf pdf;
  setUp(() => pdf = FakePdf());

  Matcher fails(PdfProblem problem) =>
      throwsA(isA<PdfException>().having((e) => e.problem, 'problem', problem));

  test('a chosen file says its name and place', () async {
    pdf.isInCloud = true;
    final file = await pdf.pick();
    expect((file.name, file.isInCloud), (FakePdf.name, true));
    expect(await file.open(), 12);

    pdf.isCancelled = true;
    expect(await PdfFile.pick(), isNull);
  });

  test('every problem has its code, an unknown one is not lost', () async {
    for (final problem in PdfProblem.values) {
      pdf.openError = problem.name;
      final file = await pdf.pick();
      await expectLater(file.open(), fails(problem));
      await file.close();
    }
    pdf.openError = 'something new';
    await expectLater((await pdf.pick()).open(), fails(PdfProblem.cannotOpen));
  });

  test('a file that was not loaded can be opened again', () async {
    final file = await pdf.pick();
    pdf.openError = 'cannotLoad';
    await expectLater(file.open(), fails(PdfProblem.cannotLoad));
    pdf.openError = null;
    expect(await file.open(), 12);
  });

  test('closing stops the opening', () async {
    pdf.opening = Completer();
    final file = await pdf.pick();
    final count = file.open();
    await file.close();
    await file.close();
    pdf.opening!.complete();
    expect(await count, isNull);
    expect(pdf.calls, ['open 1', 'close 1']);
    // The next one does not wait.
    expect(await (await pdf.pick()).open(), 12);
  });

  test('a file waits until the previous one is closed', () async {
    final [first, cancelled, second, third] = [
      for (var i = 0; i < 4; i++) await pdf.pick(),
    ];
    await first.open();
    final stopped = cancelled.open();
    final count = second.open();
    final last = third.open();
    // Cancelling works while it waits too.
    await cancelled.close();
    expect(await stopped, isNull);
    expect(pdf.calls, ['open 1', 'close 2']);

    await first.close();
    expect(await count, 12);
    expect(pdf.calls.skip(2), ['close 1', 'open 3']);
    await second.close();
    expect(await last, 12);
  });

  test('thumbnails of two files are not mixed up', () async {
    Future<int> width(PdfPageImage image) {
      final result = Completer<int>();
      image
          .resolve(ImageConfiguration.empty)
          .addListener(
            ImageStreamListener(
              (info, _) => result.complete(info.image.width),
              onError: (error, _) => result.completeError(error),
            ),
          );
      return result.future;
    }

    final first = await pdf.pick(), second = await pdf.pick();
    await first.open();
    expect(await width(PdfPageImage(first, 3)), 63);
    expect(PdfPageImage(first, 3), PdfPageImage(first, 3));
    expect(PdfPageImage(first, 3), isNot(PdfPageImage(first, 4)));
    expect(PdfPageImage(first, 3), isNot(PdfPageImage(second, 3)));

    // The failure does not stay in the cache.
    pdf.badPages[5] = 'cannotOpen';
    await expectLater(
      width(PdfPageImage(first, 5)),
      fails(PdfProblem.cannotOpen),
    );
    pdf.badPages.clear();
    expect(await width(PdfPageImage(first, 5)), 65);
  });

  test('copies that are left are deleted, other files stay', () {
    final cache = newFolder();
    PdfFile.clearCopies(cache);
    final copy = File('${cache.path}/pdf/copy1.pdf')
      ..createSync(recursive: true);
    final other = File('${cache.path}/other')..createSync();
    PdfFile.clearCopies(cache);
    expect((copy.existsSync(), other.existsSync()), (false, true));
  });
}
