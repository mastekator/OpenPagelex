import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

import '../theme/theme.dart';

const wholePhoto = ui.Rect.fromLTRB(0, 0, 1, 1);

/// Longest side of a prepared photo, and of its original in memory: a 48 MP one at full size
/// takes 200 MB.
const _maxSide = 2000, _maxDecoded = 4000;

/// A JPEG of the [crop] part of [source], turned upright. [crop] is in shares of the upright photo.
///
/// Only pixels get into it, so the place and the time of the shot stay in [source].
Future<Uint8List> preparePhoto(File source, ui.Rect crop) async {
  final codec = await ui.instantiateImageCodecWithSize(
    await ui.ImmutableBuffer.fromFilePath(source.path),
    getTargetSize: (width, height) {
      final scale = min(1, _maxDecoded / max(width, height));
      return ui.TargetImageSize(
        width: max(1, (width * scale).round()),
        height: max(1, (height * scale).round()),
      );
    },
  );
  final photo = (await codec.getNextFrame()).image;
  codec.dispose();

  final from = ui.Rect.fromLTRB(
    crop.left * photo.width,
    crop.top * photo.height,
    crop.right * photo.width,
    crop.bottom * photo.height,
  );
  final scale = min(1, _maxSide / from.longestSide);
  final width = max(1, (from.width * scale).round());
  final height = max(1, (from.height * scale).round());
  final recorder = ui.PictureRecorder();
  ui.Canvas(recorder)
    // JPEG has no transparency: without this it would turn black.
    ..drawColor(photoPaper, ui.BlendMode.src)
    ..drawImageRect(
      photo,
      from,
      ui.Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
      ui.Paint()..filterQuality = ui.FilterQuality.medium,
    );
  final picture = recorder.endRecording();
  final result = await picture.toImage(width, height);
  picture.dispose();
  photo.dispose();
  final pixels = (await result.toByteData())!;
  result.dispose();
  return compute(_encode, (width, height, pixels));
}

Uint8List _encode((int, int, ByteData) photo) => img.encodeJpg(
  img.Image.fromBytes(
    width: photo.$1,
    height: photo.$2,
    bytes: photo.$3.buffer,
    numChannels: 4,
  ),
  quality: 88,
);
