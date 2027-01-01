import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:image_picker/image_picker.dart';

import '../core/constants.dart';
import '../core/files.dart';
import '../core/log.dart';
import '../data/store.dart';
import '../domain/note.dart';
import 'cache_leftovers.dart';

/// A picture chosen in the photo library: the picker's copy of it, nothing is stored yet.
class PickedPicture {
  const PickedPicture({required this.file, required this.bytes, required this.ext, required this.moving});

  final File file;
  final int bytes;

  /// What it really is, by its content; null for a format a note can't keep untouched.
  final String? ext;

  /// Has more than one frame.
  final bool moving;

  bool get canKeepOriginal => ext != null && MediaKind.original.types.containsKey(ext) && bytes <= Limits.originalMaxBytes;
}

/// What came back from the photo library.
class PickedPictures {
  const PickedPictures(this.pictures, {this.problems = const [], this.over = 0});

  /// In the order they were chosen.
  final List<PickedPicture> pictures;

  /// One for each that can't be added.
  final List<ImageProblem> problems;

  /// How many were chosen beyond [Limits.picturesAtOnce]; these are left out.
  final int over;
}

/// Why a picture wasn't added; the message is for the user.
class ImageProblem implements Exception {
  const ImageProblem(this.message);

  /// Something went wrong that the user can't do anything about (the log has it).
  static const unknown = ImageProblem('加入圖片沒有成功，請再試一次');

  /// What to tell the user after adding pictures; null when every one of them was added.
  static String? summary({required int added, required List<ImageProblem> problems, int over = 0}) {
    if (added == 0 && over == 0 && problems.length == 1) return problems.single.message;
    final why = {for (final p in problems) if (!identical(p, unknown)) p.message};
    final parts = [
      if (over > 0) '一次最多加入 ${Limits.picturesAtOnce} 張，多選的 $over 張沒有加入',
      if (problems.isNotEmpty) '有 ${problems.length} 張沒有加入${why.isEmpty ? '，請再試一次' : '：${why.join('、')}'}',
    ];
    return parts.isEmpty ? null : parts.join('。');
  }

  final String message;

  @override
  String toString() => message;
}

/// Adding a picture to a note.
///
/// - Only from the phone's photo library (the system picker; no permission to read the whole library).
/// - What the note shows is always a shrunk JPEG: height = 1/3 of the screen height, width by the
///   original ratio; if that is wider than the screen, width = screen width instead. Upright, without
///   EXIF (no location).
/// - 「完整圖片」 keeps the original next to it, byte for byte, whatever it says about itself.
/// - A moving picture (GIF, WebP) is kept byte for byte with its first frame as the cover: shrinking it
///   like a photo would stop it.
/// - The picker's copy doesn't stay in the cache folder (cache_leftovers.dart).
class ImageService {
  ImageService(this.store, {ImagePicker? picker, this._leftovers = const CacheLeftovers()})
      : _picker = picker ?? ImagePicker();

  final Store store;
  final ImagePicker _picker;
  final CacheLeftovers _leftovers;

  static const quality = 85;

  /// Lets the user pick up to [Limits.picturesAtOnce]. Nothing in it when they back out. Hand each picture
  /// to [discard] when done with it.
  ///
  /// Not every Android version's picker keeps to the limit, so more can come back than asked for.
  Future<PickedPictures> pick() async {
    final chosen = await _picker.pickMultiImage(limit: Limits.picturesAtOnce, requestFullMetadata: false);
    final pictures = <PickedPicture>[], problems = <ImageProblem>[], files = <File>[];
    // All of them out of the cache folder before anything else: Android may empty it at any moment, and the
    // user can take their time over the question that follows.
    for (final (i, x) in chosen.indexed) {
      if (i < Limits.picturesAtOnce) {
        try {
          files.add(await _leftovers.take(x.path));
          continue;
        } catch (e, st) {
          problems.add(_problem(e, st));
        }
      }
      await _leftovers.removePicked(x.path);
    }
    for (final file in files) {
      try {
        pictures.add(await look(file));
      } catch (e, st) {
        problems.add(_problem(e, st));
        await _leftovers.removePicked(file.path);
      }
    }
    return PickedPictures(pictures, problems: problems, over: max(0, chosen.length - Limits.picturesAtOnce));
  }

  static ImageProblem _problem(Object e, StackTrace st) {
    if (e is ImageProblem) return e;
    AppLog.error('image.add_failed', e, st);
    return ImageProblem.unknown;
  }

  /// The full-size original, EXIF included, whether it was stored or not.
  Future<void> discard(PickedPicture p) => _leftovers.removePicked(p.file.path);

  static Future<PickedPicture> look(File file) async {
    final raf = await file.open();
    final Uint8List head;
    try {
      head = await raf.read(32);
    } finally {
      await raf.close();
    }
    final bytes = await file.length(), ext = typeOf(head);
    var moving = false;
    if (MediaKind.animation.types.containsKey(ext)) {
      if (bytes > Limits.animationMaxBytes) {
        // Too big to look into, and to play.
        if (ext == 'gif') throw const ImageProblem('GIF 最大 ${Limits.animationMaxBytes ~/ (1024 * 1024)} MB');
      } else {
        final buffer = await ui.ImmutableBuffer.fromFilePath(file.path);
        final codec = await ui.instantiateImageCodecFromBuffer(buffer);
        moving = codec.frameCount > 1;
        codec.dispose();
      }
    }
    return PickedPicture(file: file, bytes: bytes, ext: ext, moving: moving);
  }

  /// A picture's file type by its first bytes. The name says little: pickers and other apps rename.
  static String? typeOf(List<int> h) {
    bool at(int i, List<int> want) {
      if (h.length < i + want.length) return false;
      for (var k = 0; k < want.length; k++) {
        if (h[i + k] != want[k]) return false;
      }
      return true;
    }

    if (at(0, const [0xFF, 0xD8, 0xFF])) return 'jpg';
    if (at(0, const [0x89, 0x50, 0x4E, 0x47])) return 'png';
    if (at(0, 'GIF8'.codeUnits)) return 'gif';
    if (at(0, 'RIFF'.codeUnits) && at(8, 'WEBP'.codeUnits)) return 'webp';
    if (at(4, 'ftyp'.codeUnits) && h.length >= 12) {
      final brand = String.fromCharCodes(h.sublist(8, 12));
      if (const {'heic', 'heix', 'hevc', 'heim', 'heis'}.contains(brand)) return 'heic';
      if (const {'mif1', 'msf1'}.contains(brand)) return 'heif';
    }
    return null;
  }

  /// The pixel size to show a [width]×[height] (upright) picture at on a [screen]-sized display.
  static ({int width, int height}) targetSize(int width, int height, ui.Size screen) {
    var h = screen.height / 3;
    var w = width * h / height;
    if (w > screen.width) {
      w = screen.width;
      h = height * w / width;
    }
    // Never enlarge a picture that is already smaller.
    if (h > height) return (width: width, height: height);
    return (width: w.round().clamp(1, width), height: h.round().clamp(1, height));
  }

  /// Stores [pictures] one after the other (several large photos at once would take too much memory) and
  /// returns what to put in the note, in the same order. One that fails doesn't stop the others. With
  /// [full], those that can keep their original do. [onDone] hears how many are finished.
  Future<({List<({String type, String data})> added, List<ImageProblem> problems})> addAll(
      List<PickedPicture> pictures, ui.Size screen,
      {bool full = false, void Function(int done)? onDone}) async {
    final added = <({String type, String data})>[], problems = <ImageProblem>[];
    for (final (i, p) in pictures.indexed) {
      try {
        added.add(p.moving
            ? (type: NoteBody.animationType, data: (await addAnimation(p, screen)).encode())
            : (type: NoteBody.imageType, data: (await add(p, screen, full: full && p.canKeepOriginal)).encode()));
      } catch (e, st) {
        problems.add(_problem(e, st));
      }
      onDone?.call(i + 1);
    }
    return (added: added, problems: problems);
  }

  /// Stores [p] shrunk, with the original next to it when [full]. [screen] is the screen size in physical
  /// pixels.
  Future<ImageRef> add(PickedPicture p, ui.Size screen, {bool full = false}) async {
    final (bytes, size) = await _shrink(p.file, screen);
    final image = MediaFile(Store.newId(), MediaKind.image, 'jpg');
    if (!full) {
      await _store([(image, (part) => part.writeAsBytes(bytes, flush: true))]);
      return ImageRef(image.id, size.width, size.height);
    }
    if (!p.canKeepOriginal) {
      throw const ImageProblem('這張圖片不能用「完整圖片」加入（格式不支援，或超過 ${Limits.originalMaxBytes ~/ (1024 * 1024)} MB）');
    }
    final original = MediaFile(Store.newId(), MediaKind.original, p.ext!);
    await _store([
      (image, (part) => part.writeAsBytes(bytes, flush: true)),
      (original, (part) => p.file.copy(part.path)),
    ]);
    AppLog.info('image.full_added', {'type': p.ext, 'kb': p.bytes ~/ 1024});
    return ImageRef(image.id, size.width, size.height,
        original: OriginalRef(id: original.id, ext: original.ext, bytes: p.bytes));
  }

  Future<AnimationRef> addAnimation(PickedPicture p, ui.Size screen) async {
    final (bytes, size) = await _firstFrame(p.file, screen);
    final cover = MediaFile(Store.newId(), MediaKind.image, 'jpg');
    final animation = MediaFile(Store.newId(), MediaKind.animation, p.ext!);
    await _store([
      (cover, (part) => part.writeAsBytes(bytes, flush: true)),
      (animation, (part) => p.file.copy(part.path)),
    ]);
    AppLog.info('image.animation_added', {'type': p.ext, 'kb': p.bytes ~/ 1024});
    return AnimationRef(
        id: animation.id, ext: animation.ext, coverId: cover.id, width: size.width, height: size.height, bytes: p.bytes);
  }

  /// Writes files under temporary names and gives them their own only once all are whole: half a file at
  /// the real name would be shown (and uploaded). Nothing is left when one fails.
  Future<void> _store(List<(MediaFile, Future<void> Function(File part))> files) async {
    final parts = {for (final (f, _) in files) f: File('${store.mediaFile(f).path}.part')};
    try {
      for (final (f, write) in files) {
        await parts[f]!.parent.create(recursive: true);
        await write(parts[f]!);
      }
      for (final (f, _) in files) {
        await parts[f]!.rename(store.mediaFile(f).path);
        await store.markSeen(store.mediaFile(f));
        await store.addMedia(f);
      }
    } catch (_) {
      for (final (f, _) in files) {
        await deleteIfThere(parts[f]!);
        await deleteIfThere(store.mediaFile(f));
        await store.deleteMediaRow(f.id);
      }
      rethrow;
    }
  }

  Future<(Uint8List, ({int width, int height}))> _shrink(File file, ui.Size screen) async {
    // Pass 1: upright it and drop EXIF without aiming at a size. The plugin resizes *before* rotating
    // and only knows the raw (unrotated) size, so the exact target can only be computed afterwards. A
    // very large photo is read at half, a quarter… of its size: all of a 50-megapixel one would take
    // 200 MB of memory.
    var sample = 1;
    try {
      final raw = await _sizeOf(await ui.ImmutableBuffer.fromFilePath(file.path));
      while (max(raw.width, raw.height) ~/ (sample * 2) >= screen.longestSide) {
        sample *= 2;
      }
    } catch (_) {
      // A format only the plugin reads.
    }
    final upright = await FlutterImageCompress.compressWithFile(
      file.path,
      minWidth: 1 << 15,
      minHeight: 1 << 15,
      inSampleSize: sample,
      quality: 95,
      autoCorrectionAngle: true,
      keepExif: false,
      format: CompressFormat.jpeg,
    );
    if (upright == null) throw const ImageProblem('讀不出這張圖片');
    final size = await _sizeOf(await ui.ImmutableBuffer.fromUint8List(upright));
    return _jpeg(upright, targetSize(size.width, size.height, screen));
  }

  /// Pass 2: resize. The plugin divides both sides by max(1, min(width/minWidth, height/minHeight)), so
  /// giving both target sides (same ratio as the picture) lands on the target.
  static Future<(Uint8List, ({int width, int height}))> _jpeg(Uint8List bytes, ({int width, int height}) target) async {
    final out = await FlutterImageCompress.compressWithList(
      bytes,
      minWidth: target.width,
      minHeight: target.height,
      quality: quality,
      autoCorrectionAngle: false,
      keepExif: false,
      format: CompressFormat.jpeg,
    );
    return (out, await _sizeOf(await ui.ImmutableBuffer.fromUint8List(out)));
  }

  static Future<(Uint8List, ({int width, int height}))> _firstFrame(File file, ui.Size screen) async {
    final codec = await ui.instantiateImageCodecFromBuffer(await ui.ImmutableBuffer.fromFilePath(file.path));
    final frame = (await codec.getNextFrame()).image;
    codec.dispose();
    try {
      final target = targetSize(frame.width, frame.height, screen);
      final rect = ui.Rect.fromLTWH(0, 0, target.width.toDouble(), target.height.toDouble());
      final recorder = ui.PictureRecorder();
      // On white: a JPEG has no see-through parts, and they would turn black.
      ui.Canvas(recorder)
        ..drawRect(rect, ui.Paint()..color = const ui.Color(0xFFFFFFFF))
        ..drawImageRect(frame, ui.Rect.fromLTWH(0, 0, frame.width.toDouble(), frame.height.toDouble()), rect,
            ui.Paint()..filterQuality = ui.FilterQuality.medium);
      final picture = recorder.endRecording();
      final image = await picture.toImage(target.width, target.height);
      picture.dispose();
      try {
        final png = (await image.toByteData(format: ui.ImageByteFormat.png))!;
        return await _jpeg(png.buffer.asUint8List(), target);
      } finally {
        image.dispose();
      }
    } finally {
      frame.dispose();
    }
  }

  static Future<({int width, int height})> _sizeOf(ui.ImmutableBuffer buffer) async {
    final descriptor = await ui.ImageDescriptor.encoded(buffer);
    final size = (width: descriptor.width, height: descriptor.height);
    descriptor.dispose();
    buffer.dispose();
    return size;
  }
}
