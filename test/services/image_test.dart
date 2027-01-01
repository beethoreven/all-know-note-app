import 'dart:io';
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

import 'fake_pictures.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late Directory dir, cache;
  late Store store;
  late FakeCompress compress;
  late FlutterImageCompressPlatform phone;
  const screen = ui.Size(1080, 2400);

  setUp(() {
    dir = Directory.systemTemp.createTempSync('akn_image_');
    cache = Directory('${dir.path}/cache')..createSync();
    store = Store(AppDb(NativeDatabase.memory()),
        filesDir: Directory('${dir.path}/files'), cacheDir: Directory('${dir.path}/media'));
    phone = FlutterImageCompressPlatform.instance;
    FlutterImageCompressPlatform.instance = compress = FakeCompress();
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
      ImageService(store, picker: FakePicker([copy.path]), leftovers: CacheLeftovers(() async => cache, () async => Directory('${dir.path}/support')));

  List<String> stored() {
    final d = Directory('${dir.path}/files');
    return !d.existsSync()
        ? []
        : [for (final f in d.listSync(recursive: true).whereType<File>()) f.path.substring(d.path.length + 1)]..sort();
  }

  test('the small version: one file, and the picker\'s copy of the original doesn\'t stay', () async {
    final images = serviceFor(pickedCopy(await pngOf(40, 30)));
    final picked = (await images.pick()).pictures.single;
    expect((picked.ext, picked.moving, picked.canKeepOriginal), ('png', false, true));
    final ref = await images.add(picked, screen);
    await images.discard(picked);
    expect((ref.width, ref.height, ref.original), (40, 30, null));
    expect(stored(), ['images/${ref.id}.jpg']);
    expect(cache.listSync(), isEmpty);
  });

  test('the full version: the original next to it, byte for byte', () async {
    final bytes = await pngOf(3000, 4000);
    final images = serviceFor(pickedCopy(bytes));
    final ref = await images.add((await images.pick()).pictures.single, screen, full: true);
    expect((ref.width, ref.height), (600, 800));
    expect((ref.original!.ext, ref.original!.bytes), ('png', bytes.length));
    expect(stored(), ['images/${ref.id}.jpg', 'originals/${ref.original!.id}.png']);
    expect(File('${dir.path}/files/originals/${ref.original!.id}.png').readAsBytesSync(), bytes);
    expect(MediaKind.tryParse((await store.mediaRow(ref.original!.id))!.kind), MediaKind.original);
    // Read at half its size: all of a large photo would take too much memory.
    expect(compress.samples, [1]);
  });

  test('a very large photo is not read at its full size', () async {
    final images = serviceFor(pickedCopy(await pngOf(6000, 5000)));
    await images.add((await images.pick()).pictures.single, screen);
    expect(compress.samples, [2]);
  });

  test('a GIF that moves is told apart by its content, kept as it is, with its first frame as cover', () async {
    final images = serviceFor(pickedCopy(gif(3)));
    final picked = (await images.pick()).pictures.single;
    expect((picked.ext, picked.moving), ('gif', true));
    final ref = await images.addAnimation(picked, screen);
    expect((ref.width, ref.height, ref.bytes), (2, 2, gif(3).length));
    expect(stored(), ['animations/${ref.id}.gif', 'images/${ref.coverId}.jpg']);
    expect(File('${dir.path}/files/animations/${ref.id}.gif').readAsBytesSync(), gif(3));
  });

  test('a GIF of one frame is a picture like any other, but has no original to keep', () async {
    final picked = (await serviceFor(pickedCopy(gif(1))).pick()).pictures.single;
    expect((picked.moving, picked.canKeepOriginal), (false, false));
  });

  test('what can\'t be shrunk isn\'t stored', () async {
    final images = serviceFor(pickedCopy(await pngOf(40, 30)));
    final picked = (await images.pick()).pictures.single;
    compress.fail = true;
    await expectLater(images.add(picked, screen, full: true), throwsStateError);
    expect(stored(), isEmpty);
    expect(await store.mediaRows(), isEmpty);
  });

  test('when the original can\'t be copied, the small one doesn\'t stay either', () async {
    final copy = pickedCopy(await pngOf(40, 30));
    final images = serviceFor(copy);
    final picked = (await images.pick()).pictures.single;
    File('${dir.path}/files/originals').createSync(recursive: true); // No folder can be made there.
    await expectLater(images.add(picked, screen, full: true), throwsA(isA<FileSystemException>()));
    expect(stored(), ['originals']);
    expect(await store.mediaRows(), isEmpty);
  });

  /// Several, each in a folder of its own.
  List<String> copies(List<List<int>> files) => [
        for (final (i, bytes) in files.indexed)
          (File('${cache.path}/3f2b8c1e-9a4d-4c7b-8e21-0d5f6a7b8c${10 + i}/IMG.jpg')
                ..createSync(recursive: true)
                ..writeAsBytesSync(bytes))
              .path,
      ];

  test('several at once: in the order chosen, one that fails doesn\'t stop the others, no copy stays', () async {
    final picker = FakePicker(copies([await pngOf(40, 30), 'not a picture'.codeUnits, gif(3), await pngOf(20, 30)]));
    final images = ImageService(store, picker: picker, leftovers: CacheLeftovers(() async => cache, () async => Directory('${dir.path}/support')));
    final picked = await images.pick();
    expect((picker.limit, picked.pictures.length, picked.over), (10, 4, 0));
    final done = <int>[];
    final result = await images.addAll(picked.pictures, screen, full: true, onDone: done.add);
    expect([for (final a in result.added) a.type], [NoteBody.imageType, NoteBody.animationType, NoteBody.imageType]);
    final first = ImageRef.tryParse(result.added.first.data)!, last = ImageRef.tryParse(result.added.last.data)!;
    expect((first.width, first.original?.ext, last.width, last.original?.ext), (40, 'png', 20, 'png'));
    expect(done, [1, 2, 3, 4]);
    expect(ImageProblem.summary(added: 3, problems: result.problems), '有 1 張沒有加入，請再試一次');
    for (final p in picked.pictures) {
      await images.discard(p);
    }
    expect(cache.listSync(), isEmpty);
  });

  test('a picker that hands over more than ten: the first ten are taken, and the user is told', () async {
    final png = await pngOf(4, 3);
    final paths = copies([for (var i = 0; i < 12; i++) png]);
    final picked = await ImageService(store, picker: FakePicker(paths), leftovers: CacheLeftovers(() async => cache, () async => Directory('${dir.path}/support'))).pick();
    expect(picked.pictures, hasLength(10));
    expect(cache.listSync(), isEmpty, reason: 'ten are out of the cache folder, the copies of the other two are gone');
    expect(Directory('${dir.path}/support').listSync(recursive: true).whereType<File>(), hasLength(10));
    expect(ImageProblem.summary(added: 10, problems: const [], over: picked.over), '一次最多加入 10 張，多選的 2 張沒有加入');
  });

  test('Android emptying the cache after the pick takes nothing away; no copy stays once done', () async {
    final bytes = await pngOf(40, 30);
    final images = serviceFor(pickedCopy(bytes));
    final picked = await images.pick();
    cache.deleteSync(recursive: true);
    final result = await images.addAll(picked.pictures, screen, full: true);
    expect((result.added.length, result.problems.length), (1, 0));
    final original = ImageRef.tryParse(result.added.single.data)!.original!;
    expect(File('${dir.path}/files/originals/${original.id}.png').readAsBytesSync(), bytes);
    await images.discard(picked.pictures.single);
    expect(Directory('${dir.path}/support').listSync(recursive: true).whereType<File>(), isEmpty);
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
