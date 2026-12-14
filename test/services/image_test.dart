import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:all_know_note/data/database.dart';
import 'package:all_know_note/data/store.dart';
import 'package:all_know_note/domain/note.dart';
import 'package:all_know_note/services/cache_leftovers.dart';
import 'package:all_know_note/services/image_service.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';

/// The system picker, handing over the file at [path].
class _Picker extends Fake implements ImagePicker {
  _Picker(this.path);

  final String path;

  @override
  Future<XFile?> pickImage({
    required ImageSource source,
    double? maxWidth,
    double? maxHeight,
    int? imageQuality,
    CameraDevice preferredCameraDevice = CameraDevice.rear,
    bool requestFullMetadata = true,
  }) async => XFile(path);
}

/// Shrinking without a phone: a real picture of the size asked for comes back, or it fails.
class _Compress extends Fake implements FlutterImageCompressPlatform {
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
    return _png(minWidth, minHeight);
  }
}

Future<Uint8List> _png(int width, int height) async {
  final image = await createTestImage(width: width, height: height, cache: false);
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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late Directory dir, cache;
  late Store store;
  late _Compress compress;
  late FlutterImageCompressPlatform phone;
  const screen = ui.Size(1080, 2400);

  setUp(() {
    dir = Directory.systemTemp.createTempSync('akn_image_');
    cache = Directory('${dir.path}/cache')..createSync();
    store = Store(AppDb(NativeDatabase.memory()),
        filesDir: Directory('${dir.path}/files'), cacheDir: Directory('${dir.path}/media'));
    phone = FlutterImageCompressPlatform.instance;
    FlutterImageCompressPlatform.instance = compress = _Compress();
  });

  tearDown(() async {
    FlutterImageCompressPlatform.instance = phone;
    await store.db.close();
    dir.deleteSync(recursive: true);
  });

  /// A picture the way Android's picker hands it over: a copy in a folder of its own under the cache
  /// folder, and a name that says nothing about what is in it.
  File pickedCopy(List<int> bytes) => File('${cache.path}/3f2b8c1e-9a4d-4c7b-8e21-0d5f6a7b8c9d/IMG_0001.jpg')
    ..createSync(recursive: true)
    ..writeAsBytesSync(bytes);

  ImageService serviceFor(File copy) =>
      ImageService(store, picker: _Picker(copy.path), leftovers: CacheLeftovers(() async => cache));

  List<String> stored() {
    final d = Directory('${dir.path}/files');
    return !d.existsSync()
        ? []
        : [for (final f in d.listSync(recursive: true).whereType<File>()) f.path.substring(d.path.length + 1)]..sort();
  }

  test('the small version: one file, and the picker\'s copy of the original doesn\'t stay', () async {
    final images = serviceFor(pickedCopy(await _png(40, 30)));
    final picked = (await images.pick())!;
    expect((picked.ext, picked.moving, picked.canKeepOriginal), ('png', false, true));
    final ref = await images.add(picked, screen);
    await images.discard(picked);
    expect((ref.width, ref.height, ref.original), (40, 30, null));
    expect(stored(), ['images/${ref.id}.jpg']);
    expect(cache.listSync(), isEmpty);
  });

  test('the full version: the original next to it, byte for byte', () async {
    final bytes = await _png(3000, 4000);
    final images = serviceFor(pickedCopy(bytes));
    final ref = await images.add((await images.pick())!, screen, full: true);
    expect((ref.width, ref.height), (600, 800));
    expect((ref.original!.ext, ref.original!.bytes), ('png', bytes.length));
    expect(stored(), ['images/${ref.id}.jpg', 'originals/${ref.original!.id}.png']);
    expect(File('${dir.path}/files/originals/${ref.original!.id}.png').readAsBytesSync(), bytes);
    expect(MediaKind.tryParse((await store.mediaRow(ref.original!.id))!.kind), MediaKind.original);
    // Read at half its size: all of a large photo would take too much memory.
    expect(compress.samples, [1]);
  });

  test('a very large photo is not read at its full size', () async {
    final images = serviceFor(pickedCopy(await _png(6000, 5000)));
    await images.add((await images.pick())!, screen);
    expect(compress.samples, [2]);
  });

  test('a GIF that moves is told apart by its content, kept as it is, with its first frame as cover', () async {
    final images = serviceFor(pickedCopy(gif(3)));
    final picked = (await images.pick())!;
    expect((picked.ext, picked.moving), ('gif', true));
    final ref = await images.addAnimation(picked, screen);
    expect((ref.width, ref.height, ref.bytes), (2, 2, gif(3).length));
    expect(stored(), ['animations/${ref.id}.gif', 'images/${ref.coverId}.jpg']);
    expect(File('${dir.path}/files/animations/${ref.id}.gif').readAsBytesSync(), gif(3));
  });

  test('a GIF of one frame is a picture like any other, but has no original to keep', () async {
    final picked = (await serviceFor(pickedCopy(gif(1))).pick())!;
    expect((picked.moving, picked.canKeepOriginal), (false, false));
  });

  test('what can\'t be shrunk isn\'t stored', () async {
    final images = serviceFor(pickedCopy(await _png(40, 30)));
    final picked = (await images.pick())!;
    compress.fail = true;
    await expectLater(images.add(picked, screen, full: true), throwsStateError);
    expect(stored(), isEmpty);
    expect(await store.mediaRows(), isEmpty);
  });

  test('when the original can\'t be copied, the small one doesn\'t stay either', () async {
    final copy = pickedCopy(await _png(40, 30));
    final images = serviceFor(copy);
    final picked = (await images.pick())!;
    File('${dir.path}/files/originals').createSync(recursive: true); // No folder can be made there.
    await expectLater(images.add(picked, screen, full: true), throwsA(isA<FileSystemException>()));
    expect(stored(), ['originals']);
    expect(await store.mediaRows(), isEmpty);
  });

  test('file types are told by content', () {
    List<int> ftyp(String brand) => [0, 0, 0, 24, ...'ftyp$brand'.codeUnits, 0, 0, 0, 0];
    expect([
      for (final h in [
        [0xFF, 0xD8, 0xFF, 0xE0],
        [0x89, 0x50, 0x4E, 0x47],
        'GIF89a'.codeUnits,
        'RIFF1234WEBPVP8 '.codeUnits,
        'RIFF1234WAVEfmt '.codeUnits,
        ftyp('heic'),
        ftyp('mif1'),
        ftyp('isom'),
        'BM'.codeUnits,
        <int>[],
      ])
        ImageService.typeOf(h),
    ], ['jpg', 'png', 'gif', 'webp', null, 'heic', 'heif', null, null, null]);
  });
}
