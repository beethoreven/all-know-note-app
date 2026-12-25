import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:all_know_note/core/time.dart';
import 'package:all_know_note/data/store.dart';
import 'package:all_know_note/domain/note.dart';
import 'package:all_know_note/services/auth_service.dart';
import 'package:all_know_note/services/drive_store.dart';
import 'package:all_know_note/services/export_service.dart';
import 'package:all_know_note/services/screen_awake.dart';
import 'package:all_know_note/services/sync_engine.dart';
import 'package:all_know_note/services/work_notice.dart';
import 'package:archive/archive_io.dart';
import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:google_sign_in_platform_interface/google_sign_in_platform_interface.dart';

import 'fake_cloud.dart';
import 'phone.dart';

String uid(int n) => '00000000-0000-4000-8000-${n.toString().padLeft(12, '0')}';

Map<String, Object> picture(int n) => {NoteBody.imageType: ImageRef(uid(n), 10, 10).encode()};

MediaFile shrunk(int n) => MediaFile(uid(n), MediaKind.image, 'jpg');

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late FakeCloud cloud;
  late Phone a, b;

  setUp(() async {
    GoogleSignInPlatform.instance = FakeGoogle();
    cloud = FakeCloud();
    a = await Phone.create(cloud);
    b = await Phone.create(cloud);
  });

  tearDown(() async {
    TimeRules.now = DateTime.now;
    await a.dispose();
    await b.dispose();
  });

  ExportService service(Phone p) => ExportService(
      store: p.store, sync: p.sync, appVersion: () => '0.1.0', cloud: ({required interactive}) => cloud);

  Directory tmp(Phone p, [String name = 'tmp']) => Directory('${p.dir.path}/$name');

  File zipOf(Phone p, String name, Object? data, [Map<String, List<int>> files = const {}]) {
    final archive = Archive();
    if (data != null) {
      final bytes = utf8.encode(jsonEncode(data));
      archive.addFile(ArchiveFile('data.json', bytes.length, bytes));
    }
    files.forEach((n, bytes) => archive.addFile(ArchiveFile(n, bytes.length, bytes)));
    return File('${p.dir.path}/$name')..writeAsBytesSync(ZipEncoder().encode(archive));
  }

  Map<String, Object?> dataWith(List<Object?> notes, {List<Object?> books = const [], int version = 1}) =>
      {'format_version': version, 'user_name': null, 'default_notebook': null, 'notebooks': books, 'notes': notes};

  Map<String, Object?> note(int n, String title, {String body = NoteBody.empty, int updated = 2, Object? book}) =>
      {'id': uid(n), 'notebook': book, 'title': title, 'body': body, 'created_at': 1, 'updated_at': updated};

  Future<(File, int)> exportFrom(Phone p, {String? id, String? name}) async {
    final out = await service(p).export(tmp(p), notebookId: id, notebookName: name);
    final entry = cloud.files.values.singleWhere((f) => f.name == out.name);
    return (File('${p.dir.path}/${out.name}')..writeAsBytesSync(entry.bytes), out.missing);
  }

  Future<ImportResult> importTo(Phone p, File file) async {
    final opened = await service(p).open(file, tmp(p, 'in'), allowPlain: true);
    final r = await service(p).apply(opened.data, opened.files);
    if (tmp(p, 'in').existsSync()) tmp(p, 'in').deleteSync(recursive: true);
    return r;
  }

  Future<Map<String, Object?>> dataIn(Phone p, File file) async {
    final opened = await service(p).open(file, tmp(p, 'look'));
    tmp(p, 'look').deleteSync(recursive: true);
    return opened.data;
  }

  test('a time in a file that can\'t be right becomes now, and doesn\'t replace the note that is here', () async {
    final now = DateTime.utc(2026, 12, 25, 4), ms = now.millisecondsSinceEpoch;
    TimeRules.now = () => now;
    const never = 9000000000000000;
    Map<String, Object?> odd(String title) => {...note(1, title, updated: never), 'created_at': -5, 'remind_at': never};
    await importTo(b, zipOf(b, 'odd.zip', dataWith([odd('怪時間'), note(2, '正常', updated: 1000)])));
    final brought = (await b.store.byId(uid(1)))!;
    expect((brought.updatedAt, brought.createdAt, brought.remindAt), (ms, ms, null));
    expect((await b.store.byId(uid(2)))!.updatedAt, 1000);
    final again = await importTo(b, zipOf(b, 'again.zip', dataWith([odd('換掉它')])));
    expect((again.kept, (await b.store.byId(uid(1)))!.title), (1, '怪時間'));
  });

  /// The sample's files, by their path inside an export.
  final sample = (jsonDecode(File('test/fixtures/export_v1.json').readAsStringSync()) as Map).cast<String, Object?>();
  final sampleFiles = {
    for (final n in (sample['notes']! as List).cast<Map>())
      for (final f in NoteBody.media(n['body'] as String))
        '${f.kind.folder}/${f.name}': List.generate(f.bytes ?? 40, (i) => (i * 7 + f.name.codeUnitAt(35)) % 256),
  };

  /// The time a notebook changed is the import's own, so that it reaches the other phones.
  Object? sameButTimes(Map<String, Object?> d) => {
        ...d,
        'notebooks': [for (final m in (d['notebooks']! as List).cast<Map>()) {...m, 'changed_at': m['changed_at'] == 0}],
      };

  test('the format is the one of the sample: imported and exported again, nothing differs', () async {
    expect(sample['format_version'], ExportService.formatVersion);
    expect({for (final n in sampleFiles.keys) n.split('/').first}, {for (final k in MediaKind.values) k.folder});
    final r = await importTo(a, zipOf(a, 'sample.zip', sample, sampleFiles));
    expect((r.added, r.missing), (2, 0));

    final (file, missing) = await exportFrom(a);
    expect(missing, 0);
    expect(utf8.decode(file.readAsBytesSync().sublist(0, 6)), isNot(startsWith('PK')));
    final opened = await service(b).open(file, tmp(b));
    expect(jsonEncode(sameButTimes(opened.data)), jsonEncode(sameButTimes(sample)), reason: 'the same fields, in the same order');
    for (final MapEntry(:key, :value) in sampleFiles.entries) {
      expect(md5.convert(File('${opened.files.path}/$key').readAsBytesSync()), md5.convert(value), reason: key);
    }
  });

  test('an export brings everything to another phone, and is readable by nobody else', () async {
    await importTo(a, zipOf(a, 'sample.zip', sample, sampleFiles));
    final (file, _) = await exportFrom(a);
    expect(utf8.decode(file.readAsBytesSync(), allowMalformed: true), isNot(contains('戚風')));
    final r = await importTo(b, file);
    expect((r.files, r.added, r.updated, r.kept, r.missing), (1, 2, 0, 0, 0));
    expect(await b.titles(), ['只有一行', '戚風蛋糕']);
    final cake = (await b.store.byId(uid(11)))!;
    expect((cake.starred, cake.tags.join('、'), cake.notebookId), (true, '甜點、週末', uid(1)));
    expect((cake.createdAt, cake.updatedAt), (1700000002000, 1700000003000));
    expect(await b.store.getSetting(Keys.userName), '小明');
    expect({for (final f in b.files) if (f.startsWith('files/')) f.substring(6)}, sampleFiles.keys.toSet());
    expect(tmp(a).listSync(), isEmpty, reason: 'nothing of the work stays on the phone');
  });

  test('it says how far it is, and the screen stays on until it is over', () async {
    final screen = <bool>[];
    final awake = ScreenAwake((on) async => screen.add(on));
    final s = ExportService(
        store: a.store, sync: a.sync, appVersion: () => '0.1.0', cloud: ({required interactive}) => cloud, awake: awake);
    await a.write('x');
    final said = <String?>[];
    s.step.addListener(() => said.add(s.step.value));
    expect(s.begin('正在匯出'), isTrue);
    // A video that is played meanwhile doesn't switch the screen back by ending first.
    await awake.hold('video', true);
    await awake.hold('video', false);
    await s.export(tmp(a));
    expect(screen, [true]);
    s.end();
    expect(screen, [true, false]);
    expect(said, containsAllInOrder(['正在加密，請勿關閉 App（100%）', '正在存到雲端硬碟，請勿關閉 App（100%）', null]));
  });

  test('the phone is told about it from the start to the end, the last word included', () async {
    final told = <(String, String?)>[];
    Future<void> moment() => Future<void>.delayed(const Duration(milliseconds: 60));
    final notice = WorkNotice(
        call: (method, text) async => told.add((method, text)), gap: const Duration(milliseconds: 20));
    final s = ExportService(
        store: a.store, sync: a.sync, appVersion: () => '0.1.0', cloud: ({required interactive}) => cloud, notice: notice);
    s.begin('正在匯出');
    s.update('太快了');
    s.update('下一步');
    await moment();
    // Something else runs at the same time: it asks for the service again (the first may have been refused),
    // the notification goes with the last of them, and nobody is asked for the sync.
    notice.say(WorkNotice.sync, '上傳');
    s.end();
    await moment();
    s.update('已經結束');
    notice.say(WorkNotice.sync, '趕不上');
    notice.say(WorkNotice.sync, null);
    await moment();
    expect(told, [('ask', null), ('show', '正在匯出'), ('update', '下一步'), ('show', '上傳'), ('update', '上傳'), ('stop', null)]);
  });

  test('a moment without a network between the encryption and the upload doesn\'t cost the export', () async {
    await a.write('一則');
    final s = ExportService(
        store: a.store, sync: a.sync, appVersion: () => '0.1.0', cloud: ({required interactive}) => cloud, retryPause: Duration.zero);
    cloud.foldersFail = 3;
    final done = await s.export(tmp(a));
    expect(cloud.files.values.any((f) => f.name == done.name), isTrue);
    // For good, it ends and says so.
    cloud.foldersFail = 1000;
    await expectLater(s.export(tmp(a)), throwsA(isA<CloudError>().having((e) => e.kind, 'kind', 'network')));
  });

  test('files only in the cloud come down several at a time, and each ends up whole in the file', () async {
    for (var i = 0; i < 20; i++) {
      cloud.files['i$i'] = FakeEntry(shrunk(100 + i).name, List.filled(500 + i, i), {}, appData: false);
    }
    await a.write('很多圖', bodyOf([for (var i = 0; i < 20; i++) picture(100 + i)]));
    var now = 0, most = 0;
    cloud.beforeDownload = (_) async {
      if (++now > most) most = now;
      await Future<void>.delayed(const Duration(milliseconds: 5));
      now--;
    };
    final (file, missing) = await exportFrom(a);
    expect((most, missing), (ExportService.filesAtOnce, 0));
    cloud.beforeDownload = null;
    await importTo(b, file);
    for (var i = 0; i < 20; i++) {
      expect(await b.store.mediaFile(shrunk(100 + i)).readAsBytes(), List.filled(500 + i, i));
    }
  });

  test('what is in the trash stays out', () async {
    final n = await a.write('丟掉的');
    await a.write('留著的');
    await a.store.trashNotes([n.id]);
    final (file, _) = await exportFrom(a);
    expect([for (final m in ((await dataIn(a, file))['notes']! as List).cast<Map>()) m['title']], ['留著的']);
  });

  test('one notebook: only its notes and files, and nothing about the rest', () async {
    await importTo(a, zipOf(a, 'sample.zip', sample, sampleFiles));
    await a.put(shrunk(90));
    await a.write('別本的', bodyOf([picture(90)]));
    final (file, _) = await exportFrom(a, id: uid(1), name: '食譜/甜點');
    expect(file.path.split('/').last, startsWith('全知筆記_食譜_甜點_'));
    final opened = await service(b).open(file, tmp(b));
    expect(opened.data.keys, ['format_version', 'notebooks', 'notes']);
    expect([for (final m in (opened.data['notebooks']! as List).cast<Map>()) m['id']], [uid(1)]);
    expect([for (final m in (opened.data['notes']! as List).cast<Map>()) m['id']], [uid(11)]);
    expect(File('${opened.files.path}/images/${uid(90)}.jpg').existsSync(), isFalse);
  });

  test('the room it says it needs covers the files twice', () async {
    await importTo(a, zipOf(a, 'sample.zip', sample, sampleFiles));
    final all = await service(a).roomNeeded();
    expect(all, greaterThan(2 * sampleFiles.values.fold(0, (n, f) => n + f.length)));
    expect(await service(a).roomNeeded(notebookId: 'default'), lessThan(all));
  });

  group('files that are only in the cloud', () {
    setUp(() async {
      await a.put(shrunk(1));
      await a.put(shrunk(2));
      await a.write('兩張圖', bodyOf([picture(1), picture(2)]));
      await a.sync.setNotesOn(true, media: true);
      await a.later(const Duration(days: 30));
      await a.sync.syncNow();
      expect(a.files, isEmpty);
    });

    test('are in the export, and none of them stays on the phone', () async {
      final (file, missing) = await exportFrom(a);
      expect(missing, 0);
      final opened = await service(b).open(file, tmp(b));
      expect(File('${opened.files.path}/images/${uid(1)}.jpg').readAsStringSync(), 'content of ${uid(1)}.jpg');
      expect([for (final f in a.files) if (!f.startsWith('全知筆記')) f], isEmpty);
    });

    test('a network that is gone for a while doesn\'t cost the export', () async {
      var fails = 8;
      cloud.beforeDownload = (_) async {
        if (fails-- > 0) throw const CloudError('network', 'no');
      };
      final (_, missing) = await exportFrom(a);
      expect(missing, 0);
      expect(fails, lessThan(0));
    });

    test('one that can\'t be had now stops the export with a message', () async {
      cloud.failDownloadsHalfway = true;
      await expectLater(service(a).export(tmp(a)),
          throwsA(isA<ExportProblem>().having((e) => e.message, 'message', contains('下載不到'))));
      expect(cloud.files.values.where((f) => f.name.endsWith('.akn')), isEmpty);
    });

    test('one the cloud doesn\'t have any more is left out and counted, when exporting and when importing', () async {
      cloud.files.removeWhere((_, f) => f.name == '${uid(1)}.jpg');
      final (file, missing) = await exportFrom(a);
      expect(missing, 1);
      final other = await Phone.create(FakeCloud());
      addTearDown(other.dispose);
      final opened = await service(a).open(file, tmp(a, 'in'));
      final r = await service(other).apply(opened.data, opened.files);
      expect((r.added, r.missing), (1, 1));
    });

    test('an import brings a file back that the table only remembers as being in the cloud', () async {
      final (file, _) = await exportFrom(a);
      cloud.files.removeWhere((_, f) => f.name.endsWith('.jpg'));
      await a.store.deleteForGood([(await a.notes()).single.id]);
      await importTo(a, file);
      await a.sync.syncNow();
      expect({for (final f in cloud.files.values) if (f.name.endsWith('.jpg')) f.name}, {'${uid(1)}.jpg', '${uid(2)}.jpg'});
    });
  });

  test('imported files don\'t stay on the phone once the cloud has them: nobody looked at them yet', () async {
    await b.sync.setNotesOn(true, media: true);
    await importTo(b, zipOf(b, 'sample.zip', sample, sampleFiles));
    expect(b.files.where((f) => f.startsWith('files/')), hasLength(sampleFiles.length));
    await b.sync.syncNow();
    expect(b.sync.state, SyncState.ok);
    expect([for (final f in b.files) if (!f.endsWith('.zip')) f], isEmpty);
    expect({for (final f in cloud.files.values) if (!f.appData) f.name},
        {for (final k in sampleFiles.keys) k.split('/').last});
  });

  test('nor does one that two of the imported notes share', () async {
    await b.sync.setNotesOn(true, media: true);
    final body = bodyOf([picture(1)]);
    await importTo(b, zipOf(b, 'p.zip', dataWith([note(5, '一', body: body), note(6, '二', body: body)]),
        {'images/${uid(1)}.jpg': [1, 2, 3]}));
    await b.sync.syncNow();
    expect([for (final f in b.files) if (!f.endsWith('.zip')) f], isEmpty);
  });

  test('a file that can\'t be put on the phone leaves no half file behind, and no note that lacks it', () async {
    // Something in its place: the copy arrives, but can't get its name.
    Directory('${b.store.mediaFile(shrunk(1)).path}/x').createSync(recursive: true);
    final pkg = zipOf(b, 'p.zip', dataWith([note(5, '圖', body: bodyOf([picture(1)]))]), {'images/${uid(1)}.jpg': [1, 2, 3]});
    await expectLater(importTo(b, pkg), throwsA(isA<FileSystemException>()));
    expect(b.files.where((f) => f.startsWith('files/')), isEmpty);
    expect(await b.store.byId(uid(5)), isNull);
  });

  group('a note the phone has already', () {
    Future<ImportResult> bring(String title, int updated) =>
        importTo(b, zipOf(b, '$title.zip', dataWith([note(5, title, updated: updated)])));

    test('the newer one wins, whichever it is', () async {
      expect((await bring('第一版', 100)).added, 1);
      final same = await bring('同一版', 100);
      expect((same.added, same.updated, same.kept), (0, 0, 1));
      expect((await bring('舊的', 50)).kept, 1);
      expect((await b.store.byId(uid(5)))!.title, '第一版');
      expect((await bring('新的', 200)).updated, 1);
      expect((await b.store.byId(uid(5)))!.title, '新的');
    });

    test('one that was deleted for good comes back', () async {
      await bring('刪掉的', 100);
      await b.store.trashNotes([uid(5)]);
      await b.store.deleteForGood([uid(5)]);
      expect((await bring('刪掉的', 100)).added, 1);
      expect(await b.titles(), ['刪掉的']);
    });
  });

  group('notebooks', () {
    Map<String, Object?> book(Object id, String name) =>
        {'id': id, 'name': name, 'starred': false, 'created_at': 1, 'changed_at': 2};

    test('one with the same name is the same one', () async {
      final mine = await b.store.createNotebook('食譜');
      await importTo(b, zipOf(b, 'p.zip', dataWith([note(5, '蛋糕', book: uid(1))], books: [book(uid(1), '食譜')])));
      expect((await b.store.byId(uid(5)))!.notebookId, mine);
      expect((await b.store.watchNotebooks().first).where((n) => n.name == '食譜'), hasLength(1));
    });

    test('a note of one that isn\'t in the file goes to the default one', () async {
      await importTo(b, zipOf(b, 'p.zip', dataWith([note(5, '蛋糕', book: uid(1))])));
      expect((await b.store.byId(uid(5)))!.notebookId, await b.store.defaultNotebook());
    });
  });

  test('a file from another Google account, a damaged one, and one that isn\'t ours are refused', () async {
    await a.write('x');
    final (file, _) = await exportFrom(a);
    Matcher says(String what) => throwsA(isA<ExportProblem>().having((e) => e.message, 'message', contains(what)));
    final bytes = file.readAsBytesSync();
    final damaged = File('${b.dir.path}/t.akn')..writeAsBytesSync([...bytes]..[bytes.length - 5] ^= 1);
    await expectLater(service(b).open(damaged, tmp(b)), says('損壞'));
    await expectLater(service(b).open(File('${b.dir.path}/o.txt')..writeAsStringSync('hello'), tmp(b)), says('不是'));
    await expectLater(service(b).open(zipOf(b, 'photos.zip', null, {'a.jpg': [1]}), tmp(b), allowPlain: true), says('不是'));
    await expectLater(service(b).open(zipOf(b, 'new.zip', dataWith([], version: 2)), tmp(b), allowPlain: true), says('更新'));
    cloud.files.removeWhere((_, f) => f.name.startsWith('akn_key_'));
    await expectLater(service(b).open(file, tmp(b)), says('帳號'));
  });

  test('paths in a package that lead elsewhere are ignored', () async {
    final pkg = zipOf(b, 'p.zip', dataWith([]), {'images/../../out.jpg': [1], 'other/x.jpg': [1], 'images/${uid(1)}.jpg': [1]});
    final opened = await service(b).open(pkg, tmp(b), allowPlain: true);
    expect([for (final f in opened.files.listSync(recursive: true).whereType<File>()) f.path.split('/').last], ['${uid(1)}.jpg']);
    expect(pkg.existsSync(), isTrue);
  });

  group('several files at once', () {
    var folders = 0;
    Future<Directory> scratch() async => Directory('${b.dir.path}/scratch/${folders++}')..createSync(recursive: true);

    test('one that can\'t be imported is left out with its reason; the others come in', () async {
      final files = [
        zipOf(b, '1.zip', dataWith([note(1, '一')])),
        File('${b.dir.path}/broken.zip')..writeAsStringSync('not an export'),
        zipOf(b, '3.zip', dataWith([note(3, '三')])),
      ];
      final read = <String>[], order = <int>[];
      final r = await service(b).importAll(files,
          scratch: scratch,
          reason: (e) => e is ExportProblem ? e.message : '$e',
          onFile: order.add,
          plainApproved: {for (final f in files) f.path},
          afterRead: (f) async => read.add(f.path));
      expect((r.files, r.added), (2, 2));
      expect([for (final s in r.skipped) (s.name, s.reason)], [('broken.zip', '這不是全知筆記的匯出檔')]);
      expect(order, [0, 1, 2]);
      expect(read, [for (final f in files) f.path], reason: 'a refused file is handed back too, so its copy can go');
      expect(await b.titles(), ['一', '三']);
      expect(Directory('${b.dir.path}/scratch').listSync(), isEmpty, reason: 'no file stays taken apart');
    });
  });

  group('the unencrypted export', () {
    var cloudAsked = 0;
    setUp(() => cloudAsked = 0);

    /// An export service whose own cloud can't be had at all: as if no account could sign in.
    ExportService noAccount(Phone p) => ExportService(
        store: p.store,
        sync: p.sync,
        appVersion: () => '0.1.0',
        cloud: ({required interactive}) {
          cloudAsked++;
          throw const NotSignedIn();
        });

    /// The system's "save as" writing to [to].
    Future<Uri?> Function(String, Stream<Uint8List>) saveTo(File to) => (name, data) async {
          to.parent.createSync(recursive: true);
          final sink = to.openWrite();
          await sink.addStream(data);
          await sink.close();
          return Uri.file(to.path);
        };

    test('needs no account at all, and what it saves comes in on a new phone as it was', () async {
      await importTo(a, zipOf(a, 'sample.zip', sample, sampleFiles));
      await a.auth.signOut();
      cloud.offline = true;
      final calls = cloud.calls;
      final saved = File('${a.dir.path}/saved/out.zip');
      final out = await noAccount(a).exportPlain(tmp(a), download: true, save: saveTo(saved));
      expect((out.saved, out.missing, cloudAsked, cloud.calls - calls), (true, 0, 0, 0));
      expect(out.name, matches(RegExp(r'^全知筆記_不加密_\d{8}_\d{6}\.zip$')));
      expect(saved.readAsBytesSync().sublist(0, 4), [0x50, 0x4B, 0x03, 0x04], reason: 'a plain zip, no header');
      expect(tmp(a).listSync(), isEmpty, reason: 'the readable zip doesn\'t stay');

      final fresh = await Phone.create(FakeCloud(), sub: 'u2');
      addTearDown(fresh.dispose);
      final opened = await service(fresh).open(saved, tmp(fresh), allowPlain: true);
      expect(jsonEncode(sameButTimes(opened.data)), jsonEncode(sameButTimes(sample)));
      final r = await service(fresh).apply(opened.data, opened.files);
      expect((r.added, r.missing), (2, 0));
      expect(await fresh.titles(), ['只有一行', '戚風蛋糕']);
      for (final MapEntry(:key, :value) in sampleFiles.entries) {
        expect(md5.convert(File('${fresh.dir.path}/files/$key').readAsBytesSync()), md5.convert(value), reason: key);
      }
    });

    test('one notebook: its name is in the file\'s', () async {
      await importTo(a, zipOf(a, 'sample.zip', sample, sampleFiles));
      final out =
          await noAccount(a).exportPlain(tmp(a), download: true, notebookId: uid(1), notebookName: '食譜/甜點', save: saveTo(File('${a.dir.path}/o.zip')));
      expect(out.name, startsWith('全知筆記_不加密_食譜_甜點_'));
      expect(out.name, endsWith('.zip'));
    });

    test('the user closing the "save as" saves nothing, and the zip is gone', () async {
      await a.write('一則');
      final out = await noAccount(a).exportPlain(tmp(a), download: true, save: (_, _) async => null);
      expect(out.saved, isFalse);
      expect(tmp(a).listSync(), isEmpty);
    });

    test('a "save as" that fails ends it, and the zip is gone', () async {
      await a.write('一則');
      await expectLater(
          noAccount(a).exportPlain(tmp(a), download: true, save: (_, data) async {
            await data.first;
            throw const FileSystemException('cannot write');
          }),
          throwsA(isA<FileSystemException>()));
      expect(tmp(a).listSync(), isEmpty);
    });

    group('files only in the cloud', () {
      setUp(() async {
        await a.put(shrunk(1));
        await a.put(shrunk(2));
        await a.write('兩張圖', bodyOf([picture(1), picture(2)]));
        await a.sync.setNotesOn(true, media: true);
        await a.later(const Duration(days: 30));
        await a.sync.syncNow();
        expect(a.files, isEmpty);
      });

      test('come down when the account is there', () async {
        final saved = File('${b.dir.path}/o.zip');
        final out = await service(a).exportPlain(tmp(a), download: true, save: saveTo(saved));
        expect((out.saved, out.missing), (true, 0));
        final opened = await service(b).open(saved, tmp(b), allowPlain: true);
        expect(File('${opened.files.path}/images/${uid(1)}.jpg').readAsStringSync(), 'content of ${uid(1)}.jpg');
      });

      test('without an account they are left out and counted; the notes are all there', () async {
        await a.auth.signOut();
        final saved = File('${b.dir.path}/o.zip');
        final out = await noAccount(a).exportPlain(tmp(a), download: true, save: saveTo(saved));
        expect((out.saved, out.missing, cloudAsked), (true, 2, 0));
        final fresh = await Phone.create(FakeCloud(), sub: 'u2');
        addTearDown(fresh.dispose);
        final opened = await service(fresh).open(saved, tmp(fresh), allowPlain: true);
        final r = await service(fresh).apply(opened.data, opened.files);
        expect((r.added, r.missing), (1, 2));
        expect(await fresh.titles(), ['兩張圖']);
      });

      test('only what is on the phone: the cloud isn\'t touched at all, and the rest is counted', () async {
        await a.put(shrunk(3));
        await a.write('手機上的', bodyOf([picture(3)]));
        expect(await service(a).onlyInCloud(), 2);
        final saved = File('${b.dir.path}/o.zip');
        final calls = cloud.calls;
        final out = await noAccount(a).exportPlain(tmp(a), download: false, save: saveTo(saved));
        expect((out.saved, out.missing, cloudAsked, cloud.calls - calls), (true, 2, 0, 0));
        final opened = await service(b).open(saved, tmp(b), allowPlain: true);
        expect([for (final f in opened.files.listSync(recursive: true).whereType<File>()) f.path.split('/').last],
            ['${uid(3)}.jpg']);
        expect((opened.data['notes']! as List).length, 2);
        expect(tmp(a).listSync(), isEmpty);
      });

      test('an account that fails in a way nobody knows ends the download, and the message offers the other choice',
          () async {
        cloud.beforeDownload = (_) async =>
            throw const GoogleSignInException(code: GoogleSignInExceptionCode.unknownError, description: 'account removed');
        await expectLater(
            service(a).exportPlain(tmp(a), download: true, save: saveTo(File('${b.dir.path}/o.zip'))),
            throwsA(isA<ExportProblem>()
                .having((e) => e.message, 'message', endsWith('。${ExportService.onlyOnPhoneHint}'))));
        expect(tmp(a).listSync(), isEmpty);
        expect(File('${b.dir.path}/o.zip').existsSync(), isFalse);
      });

      test('a full phone still ends it, and the zip is gone', () async {
        cloud.beforeDownload = (_) async => throw const FileSystemException('full', '', OSError('No space left on device', 28));
        await expectLater(service(a).exportPlain(tmp(a), download: true, save: saveTo(File('${b.dir.path}/o.zip'))),
            throwsA(isA<ExportProblem>().having((e) => e.message, 'message', contains('空間不足'))));
        expect(File('${tmp(a).path}/export.zip').existsSync(), isFalse);
        expect(File('${b.dir.path}/o.zip').existsSync(), isFalse, reason: 'nothing was offered for saving');
      });
    });
  });

  group('a file that isn\'t encrypted', () {
    test('is told apart from an encrypted one and from one that is neither', () async {
      await a.write('x');
      final (encrypted, _) = await exportFrom(a);
      expect(await ExportService.kindOf(encrypted), ExportFileKind.encrypted);
      expect(await ExportService.kindOf(zipOf(b, 'p.zip', dataWith([]))), ExportFileKind.plain);
      expect(await ExportService.kindOf(File('${b.dir.path}/o.txt')..writeAsStringSync('hello')), ExportFileKind.other);
      expect(await ExportService.kindOf(File('${b.dir.path}/none')), ExportFileKind.other);
    });

    test('is refused unless the user agreed, wherever it comes in from', () async {
      final pkg = zipOf(b, 'p.zip', dataWith([note(5, '別人寫的')]));
      await expectLater(service(b).open(pkg, tmp(b)),
          throwsA(isA<ExportProblem>().having((e) => e.message, 'message', '這是不加密的匯出檔，需要先確認才能匯入')));
      var folders = 0;
      Future<Directory> scratch() async => Directory('${b.dir.path}/scratch/${folders++}')..createSync(recursive: true);
      final refused = await service(b).importAll([pkg], scratch: scratch, reason: (e) => '$e');
      expect((refused.files, refused.skipped.single.reason), (0, '這是不加密的匯出檔，需要先確認才能匯入'));
      expect(await b.titles(), isEmpty);
      final agreed = await service(b).importAll([pkg], scratch: scratch, reason: (e) => '$e', plainApproved: {pkg.path});
      expect((agreed.files, agreed.added), (1, 1));
      expect(await b.titles(), ['別人寫的']);
    });
  });

  group('what an import takes out of a file is counted as it comes out', () {
    Matcher says(String what) => throwsA(isA<ExportProblem>().having((e) => e.message, 'message', what));

    /// [zip] with every size it states, in the entry's header and in the list at the end, set to [size].
    File lying(File zip, int size) {
      final bytes = zip.readAsBytesSync();
      final view = ByteData.sublistView(bytes);
      for (var i = 0; i + 4 <= bytes.length; i++) {
        final sig = view.getUint32(i, Endian.little);
        if (sig == 0x04034b50) view.setUint32(i + 22, size, Endian.little);
        if (sig == 0x02014b50) view.setUint32(i + 24, size, Endian.little);
      }
      return zip..writeAsBytesSync(bytes);
    }

    // Stopped by the zip package's own check of the size an entry states; the app's count is tested below.
    test('a data.json larger than it says is refused, not cut short', () async {
      final data = dataWith([note(5, '說謊的', body: textBody('很長' * 500))]);
      final pkg = lying(zipOf(b, 'p.zip', data), 40);
      await expectLater(service(b).open(pkg, tmp(b), allowPlain: true), says('檔案內容不完整，無法匯入'));
    });

    test('a data.json larger than 64 MB is refused', () async {
      final big = File('${b.dir.path}/big.zip');
      final json = Uint8List(ExportService.dataJsonLimit + 1)..fillRange(0, ExportService.dataJsonLimit + 1, 0x20);
      big.writeAsBytesSync(ZipEncoder().encode(Archive()..addFile(ArchiveFile('data.json', json.length, json))));
      expect(big.lengthSync(), lessThan(1024 * 1024), reason: 'small to carry, big once taken out');
      await expectLater(service(b).open(big, tmp(b), allowPlain: true), says('檔案太大，無法匯入'));
    });

    test('the app\'s own count stops what states its size truthfully', () async {
      ExportService limited({int dataJsonMost = ExportService.dataJsonLimit, int? free}) => ExportService(
          store: b.store,
          sync: b.sync,
          appVersion: () => '0.1.0',
          cloud: ({required interactive}) => cloud,
          dataJsonMost: dataJsonMost,
          freeBytes: () async => free);
      final data = dataWith([note(5, '誠實的', body: bodyOf([picture(1), '很長' * 300]))]);
      final pkg = zipOf(b, 'p.zip', data, {'images/${uid(1)}.jpg': List.filled(5000, 1)});
      final json = utf8.encode(jsonEncode(data)).length;
      expect((await limited(dataJsonMost: json).open(pkg, tmp(b, 'a'), allowPlain: true)).data['notes'], hasLength(1));
      await expectLater(limited(dataJsonMost: json - 1).open(pkg, tmp(b, 'b'), allowPlain: true), says('檔案太大，無法匯入'));
      // The picture's 5000 bytes, one short of room for them.
      final room = ExportService.keepFree + json + 5000;
      expect((await limited(free: room).open(pkg, tmp(b, 'c'), allowPlain: true)).data['notes'], hasLength(1));
      await expectLater(limited(free: room - 1).open(pkg, tmp(b, 'd'), allowPlain: true), says('手機的空間不足，請先騰出空間再試'));
      expect(File('${tmp(b, 'd').path}/files/images/${uid(1)}.jpg').lengthSync(), lessThan(5000),
          reason: 'it stopped before the limit, not after the whole entry was out');
    });

    group('the number of entries, empty ones included', () {
      Map<String, List<int>> empty(int n) => {for (var i = 0; i < n; i++) 'junk/$i': <int>[]};

      test('no more than data.json, the files its notes use and a few more', () async {
        final data = dataWith([note(5, '一張圖', body: bodyOf([picture(1)]))]);
        final picture1 = {'images/${uid(1)}.jpg': List.filled(10, 1)};
        final fits = zipOf(b, 'fits.zip', data, {...picture1, ...empty(ExportService.entriesSpare)});
        expect((await service(b).open(fits, tmp(b, 'a'), allowPlain: true)).data['notes'], hasLength(1));
        final over = zipOf(b, 'over.zip', data, {...picture1, ...empty(ExportService.entriesSpare + 1)});
        await expectLater(service(b).open(over, tmp(b, 'b'), allowPlain: true), says('檔案內容不完整，無法匯入'));
      });

      test('a package zipped on a Mac, with its __MACOSX twin of every file, comes in', () async {
        final data = dataWith([note(5, '很多圖', body: bodyOf([for (var i = 1; i <= 150; i++) picture(i)]))]);
        final files = <String, List<int>>{};
        for (final name in ['data.json', for (var i = 1; i <= 150; i++) 'images/${uid(i)}.jpg']) {
          if (name != 'data.json') files[name] = [1, 2, 3];
          final dir = name.contains('/') ? '${name.split('/').first}/' : '';
          files['__MACOSX/$dir._${name.split('/').last}'] = List.filled(10, 0);
        }
        files['__MACOSX/'] = <int>[];
        files['__MACOSX/images/'] = <int>[];
        final pkg = zipOf(b, 'mac.zip', data, files);
        final opened = await service(b).open(pkg, tmp(b), allowPlain: true);
        expect(opened.data['notes'], hasLength(1));
        expect(Directory('${opened.files.path}/images').listSync(), hasLength(150));
        // They still count towards the fixed limit.
        final limited = ExportService(
            store: b.store, sync: b.sync, appVersion: () => '0.1.0', cloud: ({required interactive}) => cloud, entriesMost: 300);
        await expectLater(limited.open(pkg, tmp(b, 'b'), allowPlain: true), says('檔案內容不完整，無法匯入'));
      });

      test('and never more than the fixed limit, whatever data.json says', () async {
        final data = dataWith([note(5, '很多圖', body: bodyOf([for (var i = 1; i <= 200; i++) picture(i)]))]);
        final pkg = zipOf(b, 'p.zip', data, empty(60));
        expect((await service(b).open(pkg, tmp(b, 'a'), allowPlain: true)).data['notes'], hasLength(1));
        final limited = ExportService(
            store: b.store, sync: b.sync, appVersion: () => '0.1.0', cloud: ({required interactive}) => cloud, entriesMost: 60);
        await expectLater(limited.open(pkg, tmp(b, 'b'), allowPlain: true), says('檔案內容不完整，無法匯入'));
      });
    });

    test('everything together may not leave the phone with less than it keeps free', () async {
      var free = ExportService.keepFree + 3000;
      final s = ExportService(
          store: b.store,
          sync: b.sync,
          appVersion: () => '0.1.0',
          cloud: ({required interactive}) => cloud,
          freeBytes: () async => free);
      Map<String, List<int>> pictures(int n) => {for (var i = 1; i <= n; i++) 'images/${uid(i)}.jpg': List.filled(1000, i)};
      final data = dataWith([note(5, '圖', body: bodyOf([picture(1)]))]);
      final fits = zipOf(b, 'fits.zip', data, pictures(2));
      final opened = await s.open(fits, tmp(b, 'fits'), allowPlain: true);
      expect(File('${opened.files.path}/images/${uid(2)}.jpg').lengthSync(), 1000);

      await expectLater(s.open(zipOf(b, 'more.zip', data, pictures(3)), tmp(b, 'more'), allowPlain: true),
          says('手機的空間不足，請先騰出空間再試'));
      // A size it states that is small doesn't get the rest in.
      await expectLater(s.open(lying(zipOf(b, 'lie.zip', data, pictures(3)), 10), tmp(b, 'lie'), allowPlain: true),
          throwsA(isA<ExportProblem>()));
      free = 0;
      await expectLater(s.open(fits, tmp(b, 'none'), allowPlain: true), says('手機的空間不足，請先騰出空間再試'));
    });

    test('free room that can\'t be told leaves only the full phone to stop it', () async {
      final s = ExportService(
          store: b.store,
          sync: b.sync,
          appVersion: () => '0.1.0',
          cloud: ({required interactive}) => cloud,
          freeBytes: () async => throw StateError('no platform'));
      final pkg = zipOf(b, 'p.zip', dataWith([note(5, '一')]), {'images/${uid(1)}.jpg': [1, 2, 3]});
      expect((await s.open(pkg, tmp(b), allowPlain: true)).data['notes'], hasLength(1));
    });
  });

  test('a cloud that can\'t be reached is said as such, not as a damaged file', () async {
    await a.write('x');
    cloud.offline = true;
    await expectLater(service(a).export(tmp(a)), throwsA(isA<CloudError>()));
  });
}
