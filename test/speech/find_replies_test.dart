import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:openpagelex/speech/find_replies.dart';

import 'cut_recording_test.dart' show record, wavOf;

// All texts are made up, all recordings are built here.
void main() {
  const replies = [
    'Mire solu, tavi ña?',
    'Ña.',
    'Solu! Mire tavi solu mire, ña tavi.',
    'Tavi solu mire tavi.',
  ];

  /// A recording of pieces of so many letters, by replies. Also gives the starts of the replies.
  (Uint8List, List<Duration>) read(List<List<int>> letters) {
    final parts = <int>[];
    final starts = <Duration>[];
    var length = 0;
    for (final reply in letters) {
      for (final (i, count) in reply.indexed) {
        final pause = parts.isEmpty
            ? 10
            : i == 0
            ? 60
            : 30;
        if (i == 0) starts.add(Duration(milliseconds: (length + pause) * 10));
        parts.addAll([pause, 8 + 7 * count]);
        length += pause + 8 + 7 * count;
      }
    }
    return (wavOf(record(parts, rate: 100), rate: 100), starts);
  }

  const letters = [
    [8, 6],
    [2],
    [4, 16, 6],
    [16],
  ];

  test('every reply is found', () async {
    final (wav, starts) = read(letters);
    expect(await findReplies(wav, replies), starts);
  });

  test('a mark without a pause and a pause without a mark', () async {
    final (wav, starts) = read(const [
      [14],
      [2],
      [20, 6],
      [8, 8],
    ]);
    expect(await findReplies(wav, replies), starts);
  });

  test('the same replies and short ones in a row', () async {
    final (wav, starts) = read(const [
      [2],
      [2],
      [4],
      [2],
      [8, 6],
      [8, 6],
    ]);
    expect(
      await findReplies(wav, const [
        'Ña.',
        'Ña.',
        'Solu?',
        'Ña!',
        'Mire solu, tavi ña.',
        'Mire solu, tavi ña.',
      ]),
      starts,
    );
  });

  test('a line break inside a reply is not a new one', () async {
    final (wav, starts) = read(letters);
    final broken = [...replies]..[2] = 'Solu!\nMire tavi solu\nmire, ña tavi.';
    expect(await findReplies(wav, broken), starts);
  });

  test('a script without spaces, with marks of its own', () async {
    final (wav, starts) = read(const [
      [5, 6],
      [2],
      [9],
    ]);
    expect(
      await findReplies(wav, const ['あいうえお、かきくけこさ。', 'はい！', '「たちつてとなにぬね」']),
      starts,
    );
  });

  test('a doubt which piece begins a reply, unless they are near', () async {
    const twice = ['Mire. Solu.', 'Tavi. Mire.'];
    final (far, _) = read(const [
      [12],
      [12],
      [12],
    ]);
    expect(await findReplies(far, twice), isNull);
    expect(matchReplies(far, twice)!.margin, lessThan(1.5));
    final (near, _) = read(const [
      [4],
      [4],
      [4],
    ]);
    expect(await findReplies(near, twice), isNotNull);
  });

  for (var i = 0; i < replies.length; i++) {
    test('the voice has skipped reply $i', () async {
      final (wav, _) = read([...letters]..removeAt(i));
      expect(await findReplies(wav, replies), isNull);
    });
  }

  test('a reply without letters: the next numbers would shift', () async {
    final (wav, _) = read(letters);
    for (final mark in ['…', '?!', '']) {
      expect(await findReplies(wav, [...replies, mark]), isNull);
    }
  });

  test('a digit is four letters, a mark between two divides nothing', () {
    final (wav, _) = read(const [
      [20],
      [6],
      [8, 4],
    ]);
    ReplyStarts match(String first) =>
        matchReplies(wav, [first, 'Tavi ña.', 'Mire solu, tavi.'])!;
    final words = match('Mire miremiremiremire.');
    expect(match('Mire 10:30.'), _same(words));
    expect(match('Mire 10,30.'), _same(words));
    expect(match('Mire 10, 30.'), isNot(_same(words)));
  });

  test('an apostrophe and a hyphen divide nothing', () {
    final (wav, _) = read(letters);
    final whole = matchReplies(wav, replies)!;
    for (final word in ["so'lu", 'so’lu', 'so-lu']) {
      final marked = [...replies]..[3] = 'Tavi $word mire tavi.';
      expect(matchReplies(wav, marked), _same(whole));
    }
  });

  test('nothing to hear', () async {
    for (final wav in [
      Uint8List(0),
      wavOf(record([100], rate: 100), rate: 100),
    ]) {
      expect(await findReplies(wav, replies), isNull);
    }
  });
}

Matcher _same(ReplyStarts other) => isA<ReplyStarts>()
    .having((it) => it.starts, 'starts', other.starts)
    .having((it) => it.margin, 'margin', other.margin)
    .having((it) => it.skipped, 'skipped', other.skipped);
