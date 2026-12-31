import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';

/// The system picker, handing over the files at [paths], however many were asked for: some Android
/// versions' pickers don't keep to the limit.
class FakePicker extends Fake implements ImagePicker {
  FakePicker(this.paths);

  final List<String> paths;
  int? limit;

  @override
  Future<List<XFile>> pickMultiImage({
    double? maxWidth,
    double? maxHeight,
    int? imageQuality,
    int? limit,
    bool requestFullMetadata = true,
  }) async {
    this.limit = limit;
    return [for (final path in paths) XFile(path)];
  }
}

/// Shrinking without a phone: a real picture of the size asked for comes back, or it fails.
class FakeCompress extends Fake implements FlutterImageCompressPlatform {
  bool fail = false;
  final samples = <int>[];

  @override
  Future<Uint8List?> compressWithFile(
    String path, {
    int minWidth = 1920,
    int minHeight = 1080,
    int inSampleSize = 1,
    int quality = 95,
    int rotate = 0,
    bool autoCorrectionAngle = true,
    CompressFormat format = CompressFormat.jpeg,
    bool keepExif = false,
    int numberOfRetries = 5,
  }) async {
    if (fail) throw StateError('cannot shrink');
    samples.add(inSampleSize);
    return File(path).readAsBytes();
  }

  @override
  Future<Uint8List> compressWithList(
    Uint8List image, {
    int minWidth = 1920,
    int minHeight = 1080,
    int quality = 95,
    int rotate = 0,
    int inSampleSize = 1,
    bool autoCorrectionAngle = true,
    CompressFormat format = CompressFormat.jpeg,
    bool keepExif = false,
  }) async {
    if (fail) throw StateError('cannot shrink');
    return pngOf(minWidth, minHeight);
  }
}

Future<Uint8List> pngOf(int width, int height) async {
  // Not createTestImage: the page tests call this while they pump frames, which it doesn't allow.
  final recorder = ui.PictureRecorder();
  ui.Canvas(recorder).drawColor(const ui.Color(0xFF3366CC), ui.BlendMode.src);
  final image = await recorder.endRecording().toImage(width, height);
  return (await image.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
}

/// A GIF of [frames] frames of 2×2.
Uint8List gif(int frames) => Uint8List.fromList([
      ...'GIF89a'.codeUnits, 2, 0, 2, 0, 0x80, 0, 0, 0xFF, 0, 0, 0, 0, 0xFF, //
      for (var i = 0; i < frames; i++) ...[
        0x21, 0xF9, 4, 0, 10, 0, 0, 0, //
        0x2C, 0, 0, 0, 0, 2, 0, 2, 0, 0, 2, 2, 0x84, 0x51, 0,
      ],
      0x3B,
    ]);
