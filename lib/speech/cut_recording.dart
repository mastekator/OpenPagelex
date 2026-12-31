import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';

// The rules for a recording of any provider. tool/voice_check.py holds a copy for the live voice.

/// Loudness is measured, and time is counted, in steps of 1/100 s.
const stepsInSecond = 100;

/// The shortest silence between two words, and what is left of it around a word so that its quiet
/// consonants stay whole. In steps.
const _minPause = 35, _margin = 12;

final _letter = RegExp(r'\p{L}', unicode: true);

/// The [wav] of [words] read one after another, cut into a WAV file for each word in the same
/// order. Null if there is any doubt about where a word is: then none of the pieces can be trusted.
///
/// Works in an isolate.
Future<List<Uint8List>?> cutRecording(Uint8List wav, List<String> words) =>
    compute(_cut, (wav, words));

List<Uint8List>? _cut((Uint8List, List<String>) recording) {
  final (wav, words) = recording;
  final sound = _read(wav);
  if (sound == null) return null;
  final (:samples, :rate) = sound;
  final step = rate ~/ stepsInSecond;
  if (step == 0) return null;

  final pieces = <({int start, int end})>[];
  int? shortestBetween;
  var longestInside = 0;
  for (final i in _heardSteps(sound)) {
    if (pieces.isEmpty) {
      pieces.add((start: i, end: i + 1));
      continue;
    }
    final (:start, :end) = pieces.last;
    final pause = i - end;
    if (pause >= _minPause) {
      shortestBetween = min(shortestBetween ?? pause, pause);
      pieces.add((start: i, end: i + 1));
    } else {
      longestInside = max(longestInside, pause);
      pieces.last = (start: start, end: i + 1);
    }
  }

  if (pieces.length != words.length) return null;
  // A pause inside a word is too close to those between words to tell them apart.
  if (shortestBetween != null && shortestBetween < 1.5 * longestInside) {
    return null;
  }
  for (final (i, (:start, :end)) in pieces.indexed) {
    final letters = _letter.allMatches(words[i]).length;
    final length = end - start;
    if (length < 8 + 2.5 * letters || length > 90 + 16 * letters) return null;
  }
  return [
    for (final (:start, :end) in pieces)
      _write(
        Int16List.sublistView(
          samples,
          max(0, start - _margin) * step,
          min(samples.length, (end + _margin) * step),
        ),
        rate,
      ),
  ];
}

/// The [wav] without what sounds before [start]. Null if it cannot be read or nothing would be left.
///
/// Works in an isolate.
Future<Uint8List?> cutStart(Uint8List wav, Duration start) =>
    compute(_cutStart, (wav, start));

Uint8List? _cutStart((Uint8List, Duration) recording) {
  final (wav, start) = recording;
  final sound = _read(wav);
  if (sound == null) return null;
  final (:samples, :rate) = sound;
  final from = start.inMilliseconds * rate ~/ 1000;
  if (from >= samples.length) return null;
  return _write(Int16List.sublistView(samples, from), rate);
}

/// The steps of a recording with something to hear in them, in order. None if it cannot be read.
Iterable<int> heardSteps(Uint8List wav) {
  final sound = _read(wav);
  return sound == null || sound.rate < stepsInSecond
      ? const []
      : _heardSteps(sound);
}

Iterable<int> _heardSteps(({Int16List samples, int rate}) sound) {
  final (:samples, :rate) = sound;
  final step = rate ~/ stepsInSecond;
  // Squares of the loudness: 1/100 of the loudest step is 1/10000 here.
  final loudness = [
    for (var from = 0; from + step <= samples.length; from += step)
      _power(Int16List.sublistView(samples, from, from + step)),
  ];
  final silence = loudness.fold(0, max) / 10000;
  return [
    for (final (i, power) in loudness.indexed)
      if (power > silence) i,
  ];
}

int _power(Int16List samples) =>
    samples.fold(0, (sum, sample) => sum + sample * sample);

/// Whether [wav] is a whole file with something to hear in it.
bool hasSound(Uint8List wav) =>
    _read(wav)?.samples.any((sample) => sample != 0) ?? false;

/// Whether [wav] can be all of [text] read aloud: a whole file with something to hear in it, at
/// least 0.04 s for each letter. A calm voice takes 0.08 s and more, so this only notices that
/// about a half of the text is missing.
bool isWholeReading(Uint8List wav, String text) {
  final sound = _read(wav);
  return sound != null &&
      sound.rate > 0 &&
      sound.samples.any((sample) => sample != 0) &&
      sound.samples.length * 25 >= sound.rate * _letter.allMatches(text).length;
}

/// The sound of a 16-bit mono WAV file, or null if it is something else or is cut short.
({Int16List samples, int rate})? _read(Uint8List wav) {
  final data = ByteData.sublistView(wav);
  bool has(String name, int offset) =>
      latin1.decode(Uint8List.sublistView(wav, offset, offset + 4)) == name;

  if (wav.length < 12 || !has('RIFF', 0) || !has('WAVE', 8)) return null;
  int? rate;
  // Other blocks may stand before the sound and after it.
  for (var offset = 12; offset + 8 <= wav.length;) {
    final start = offset + 8;
    final size = data.getUint32(offset + 4, Endian.little);
    if (start + size > wav.length) return null;
    if (has('fmt ', offset)) {
      if (size < 16 ||
          data.getUint16(start, Endian.little) != 1 || // Plain samples.
          data.getUint16(start + 2, Endian.little) != 1 || // One channel.
          data.getUint16(start + 14, Endian.little) != 16) {
        return null;
      }
      rate = data.getUint32(start + 4, Endian.little);
    } else if (has('data', offset)) {
      if (rate == null) return null;
      return (
        samples: Int16List.fromList([
          for (var i = 0; i + 1 < size; i += 2)
            data.getInt16(start + i, Endian.little),
        ]),
        rate: rate,
      );
    }
    // A block of an odd size is followed by an empty byte.
    offset = start + size + size % 2;
  }
  return null;
}

Uint8List _write(Int16List samples, int rate) {
  final size = samples.length * 2;
  final wav = ByteData(44 + size)
    ..setUint32(4, 36 + size, Endian.little)
    ..setUint32(16, 16, Endian.little)
    ..setUint16(20, 1, Endian.little)
    ..setUint16(22, 1, Endian.little)
    ..setUint32(24, rate, Endian.little)
    ..setUint32(28, rate * 2, Endian.little)
    ..setUint16(32, 2, Endian.little)
    ..setUint16(34, 16, Endian.little)
    ..setUint32(40, size, Endian.little);
  for (final (i, sample) in samples.indexed) {
    wav.setInt16(44 + i * 2, sample, Endian.little);
  }
  return Uint8List.sublistView(wav)
    ..setAll(0, ascii.encode('RIFF'))
    ..setAll(8, ascii.encode('WAVEfmt '))
    ..setAll(36, ascii.encode('data'));
}
