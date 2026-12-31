import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:openpagelex/speech/cut_recording.dart';

const rate = 24000;

/// Silence and sound by turns, in 1/100 s. Every next sound is a bit quieter than the one before.
Int16List record(List<int> parts, {int rate = rate, int noise = 0}) =>
    Int16List.fromList([
      for (final (i, length) in parts.indexed)
        for (var n = 0; n < length * rate ~/ 100; n++)
          (i.isOdd ? 8000 - i * 100 : noise) * (n.isEven ? 1 : -1),
    ]);

List<int> block(String name, List<int> content) => [
  ...ascii.encode(name),
  ...Uint8List.sublistView(Uint32List.fromList([content.length])),
  ...content,
  if (content.length.isOdd) 0,
];

Uint8List wavOf(
  Int16List samples, {
  int format = 1,
  int channels = 1,
  int bits = 16,
  int rate = rate,
  List<int> before = const [],
  List<int> after = const [],
}) {
  final header = ByteData(16)
    ..setUint16(0, format, Endian.little)
    ..setUint16(2, channels, Endian.little)
    ..setUint32(4, rate, Endian.little)
    ..setUint32(8, rate * channels * bits ~/ 8, Endian.little)
    ..setUint16(12, channels * bits ~/ 8, Endian.little)
    ..setUint16(14, bits, Endian.little);
  return Uint8List.fromList(
    block('RIFF', [
      ...ascii.encode('WAVE'),
      ...before,
      ...block('fmt ', Uint8List.sublistView(header)),
      ...block('data', Uint8List.sublistView(samples)),
      ...after,
    ]),
  );
}

// All words are made up, all recordings are built here.
void main() {
  const words = ['mire', 'solu tavi', 'ña'];
  // A short stop inside the second word.
  const good = [30, 40, 80, 40, 10, 40, 80, 30, 30];

  Future<List<Uint8List>?> cut(List<int> parts, [List<String> of = words]) =>
      cutRecording(wavOf(record(parts)), of);

  /// The samples from one 1/100 s to another, as a file of their own.
  Uint8List piece(Int16List samples, int from, int to) =>
      wavOf(Int16List.sublistView(samples, from * 240, to * 240));

  test('every word gets its own file, in the same order', () async {
    final samples = record(good);
    final pieces = await cutRecording(wavOf(samples), words);
    // 0.12 s is left on both sides.
    expect(pieces, [
      piece(samples, 30 - 12, 70 + 12),
      piece(samples, 150 - 12, 240 + 12),
      piece(samples, 320 - 12, 350 + 12),
    ]);
  });

  test('there may be no silence at the edges', () async {
    final samples = record([0, 40, 80, 30, 5]);
    expect(await cutRecording(wavOf(samples), ['mire', 'ña']), [
      piece(samples, 0, 40 + 12),
      piece(samples, 120 - 12, 155),
    ]);
  });

  test('other blocks of the file are not sound', () async {
    final samples = record(good);
    // Loud, if it were taken for sound. An odd size is followed by an empty byte.
    final other = block('note', List.filled(9001, 100));
    expect(
      await cutRecording(wavOf(samples, before: other, after: other), words),
      await cutRecording(wavOf(samples), words),
    );
  });

  test('the frequency is taken from the file', () async {
    final pieces = await cutRecording(
      wavOf(record(good, rate: 16000), rate: 16000),
      words,
    );
    final header = ByteData.sublistView(pieces!.first);
    expect(header.getUint32(24, Endian.little), 16000);
    expect(pieces.first.length, 44 + (40 + 24) * 160 * 2);
  });

  group('without the start:', () {
    const start = Duration(milliseconds: 1230);

    test('the rest is the same', () async {
      final samples = record(good);
      final note = block('note', List.filled(9001, 100));
      final wav = wavOf(samples, before: note, after: note);
      expect(await cutStart(wav, start), piece(samples, 123, 380));
      expect(await cutStart(wav, Duration.zero), wavOf(samples));
    });

    test('the frequency is taken from the file', () async {
      final samples = record(good, rate: 16000);
      expect(
        await cutStart(wavOf(samples, rate: 16000), start),
        wavOf(Int16List.sublistView(samples, 123 * 160), rate: 16000),
      );
    });

    test('nothing would be left', () async {
      final wav = wavOf(record(good));
      expect(
        await cutStart(wav, const Duration(milliseconds: 3799)),
        hasLength(44 + 48),
      );
      expect(await cutStart(wav, const Duration(milliseconds: 3800)), isNull);
      expect(await cutStart(wav, const Duration(hours: 1)), isNull);
    });

    test('another kind of file', () async {
      expect(await cutStart(Uint8List(60), start), isNull);
      expect(await cutStart(wavOf(record(good), channels: 2), start), isNull);
    });
  });

  test('a missing or an extra word drops all of them', () async {
    expect(await cut([30, 40, 80, 90, 30]), isNull);
    expect(await cut([30, 40, 80, 90, 80, 30, 80, 30, 30]), isNull);
    expect(await cut(good, []), isNull);
  });

  test('words are divided by 0.35 s of silence', () async {
    expect(await cut([9, 40, 35, 40, 9], ['mire', 'solu']), hasLength(2));
    expect(await cut([9, 40, 34, 40, 9], ['mire', 'solu']), isNull);
    expect(await cut([9, 40, 34, 40, 9], ['mire solu']), hasLength(1));
  });

  test('a pause between words is at least 1.5 of any inside a word', () async {
    expect(await cut([9, 40, 36, 40, 24, 40, 80, 30, 9]), hasLength(3));
    expect(await cut([9, 40, 36, 40, 25, 40, 80, 30, 9]), isNull);
  });

  test('a word takes a time that fits its letters', () async {
    // 0.18 to 1.54 s for four letters, without the silence left on both sides.
    for (final (length, fits) in [
      (17, false),
      (18, true),
      (154, true),
      (155, false),
    ]) {
      final pieces = await cut([30, 40, 80, length, 30], ['solu', 'mire']);
      expect(pieces != null, fits, reason: '$length');
    }
  });

  test('letters are counted in any script, signs are not', () async {
    // 0.9 s and 0.16 s for each letter.
    for (final (word, letters) in [
      ('ñöж', 3),
      ('かなカ', 3),
      ('سلم', 3),
      ("o'-!", 1),
    ]) {
      final longest = 90 + 16 * letters;
      expect(await cut([9, longest, 9], [word]), hasLength(1), reason: word);
      expect(await cut([9, longest + 1, 9], [word]), isNull, reason: word);
    }
  });

  test('silence is up to 1/100 of the loudest sound', () async {
    // The loudest sound is 7900.
    expect(
      await cutRecording(wavOf(record(good, noise: 79)), words),
      hasLength(3),
    );
    expect(await cutRecording(wavOf(record(good, noise: 80)), words), isNull);
    expect(await cut([100]), isNull);
    expect(await cut([]), isNull);
  });

  test('a file that is cut short or broken is refused', () async {
    final samples = record(good), wav = wavOf(samples);
    // The silence at the end is enough to hide the loss from the other rules.
    expect(await cutRecording(wav.sublist(0, wav.length - 2), words), isNull);
    for (final length in [0, 4, 11, 12, 20, 30, 44]) {
      expect(await cutRecording(wav.sublist(0, length), words), isNull);
    }
    for (final byte in [0, 8, 12, 36]) {
      final broken = Uint8List.fromList(wav)..[byte] = 0;
      expect(await cutRecording(broken, words), isNull, reason: '$byte');
    }
    expect(await cutRecording(wavOf(samples, rate: 0), words), isNull);
  });

  group('a reading of a text', () {
    // 25 letters: a second of sound at least.
    const text = 'Mire solu tavi,\nmire — solu tavi 2 a!';

    test('is not shorter than 0.04 s for each letter', () {
      expect(isWholeReading(wavOf(record([0, 100])), text), isTrue);
      expect(isWholeReading(wavOf(record([0, 99])), text), isFalse);
      expect(isWholeReading(wavOf(record([0, 99])), 'Mire'), isTrue);
    });

    test('is not silence', () {
      expect(isWholeReading(wavOf(record([200])), text), isFalse);
      expect(isWholeReading(wavOf(record([])), text), isFalse);
    });

    test('is a whole WAV file', () {
      final wav = wavOf(record([0, 200]));
      expect(isWholeReading(wav, text), isTrue);
      expect(isWholeReading(wav.sublist(0, wav.length - 2), text), isFalse);
      expect(isWholeReading(Uint8List(60), text), isFalse);
      expect(isWholeReading(wavOf(record([0, 200]), rate: 0), text), isFalse);
    });
  });

  test('only 16-bit mono is accepted', () async {
    final samples = record(good);
    expect(await cutRecording(wavOf(samples, bits: 8), words), isNull);
    expect(await cutRecording(wavOf(samples, channels: 2), words), isNull);
    expect(await cutRecording(wavOf(samples, format: 3), words), isNull);
  });
}
