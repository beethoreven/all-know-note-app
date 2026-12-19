import 'dart:convert';
import 'dart:io';

import 'package:all_know_note/core/constants.dart';
import 'package:all_know_note/core/time.dart';
import 'package:all_know_note/data/database.dart';
import 'package:all_know_note/data/store.dart';
import 'package:all_know_note/domain/note.dart';
import 'package:all_know_note/domain/note_filter.dart';
import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

String text(String t) => jsonEncode([{'insert': '$t\n'}]);
String withImage(String id, {String t = ''}) => jsonEncode([
      {'insert': t},
      {'insert': {NoteBody.imageType: ImageRef(id, 10, 10).encode()}},
      {'insert': '\n'},
    ]);

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late Directory dir;
  late Store store;
  var now = DateTime.utc(2026, 12, 14, 4);

  setUp(() {
    now = DateTime.utc(2026, 12, 14, 4);
    TimeRules.now = () => now;
    dir = Directory.systemTemp.createTempSync('akn_store_');
    store = Store(AppDb(NativeDatabase.memory()), filesDir: Directory('${dir.path}/files'));
  });
  tearDown(() async {
    await store.db.close();
    TimeRules.now = DateTime.now;
    dir.deleteSync(recursive: true);
  });

  Future<Note> add(String title, {String body = NoteBody.empty, String? notebook}) async {
    now = now.add(const Duration(minutes: 1));
    return store.save(NoteInput(notebookId: notebook ?? await store.defaultNotebook(), title: title, body: body));
  }

  Future<List<String>> list(NoteFilter f, [NoteSort sort = NoteSort.updated]) async =>
      [for (final n in await store.watchNotes(f, sort: sort).first) n.heading];

  Future<NoteRow> row(String id) =>
      (store.db.select(store.db.notes)..where((t) => t.id.equals(id))).getSingle();

  test('a setting set to what it is already isn\'t written again: nothing watching starts over', () async {
    final seen = <Map<String, String>>[];
    final watching = store.watchSettings().listen(seen.add);
    await pumpEventQueue();
    await store.setSetting('k', 'v');
    await pumpEventQueue();
    final after = seen.length;
    await store.setSetting('k', 'v');
    await store.setSetting('missing', null);
    await pumpEventQueue();
    expect(seen.length, after);
    await store.setSetting('k', 'w');
    await pumpEventQueue();
    expect(seen.last, {'k': 'w'});
    await watching.cancel();
  });

  test('the time put on a note going into the trash is the later of this phone\'s clock and the server\'s', () async {
    Future<int> trashedNow() async {
      final n = await add('垃圾');
      await store.trashNotes([n.id]);
      return (await (store.db.select(store.db.notes)..where((t) => t.id.equals(n.id))).getSingle()).trashedAt!;
    }

    final day = const Duration(days: 1).inMilliseconds;
    // This phone's clock is 40 days behind: other phones would find the note a month old at once.
    await store.noteServerTime(TimeRules.now().add(const Duration(days: 40)));
    expect(await trashedNow(), greaterThan(TimeRules.nowMs() + 39 * day));
    // A server telling an old time can't bring the emptying forward.
    await store.noteServerTime(TimeRules.now().subtract(const Duration(days: 40)));
    expect(await trashedNow(), greaterThanOrEqualTo(TimeRules.nowMs() - day));
  });

  group('saving', () {
    test('an empty title is fine, an empty note is not', () async {
      expect((await add('', body: text('買牛奶'))).title, '');
      await expectLater(add('  ', body: text('  ')), throwsA(isA<InputProblem>()));
      expect((await add('', body: withImage('a'))).id, isNotEmpty);
      await expectLater(add('字' * 101), throwsA(isA<InputProblem>()));
    });

    test('only the title and body move the edit time and the content version', () async {
      final n = await add('一');
      now = now.add(const Duration(hours: 1));
      await store.starNote(n.id, true);
      await store.setTags(n.id, ['食譜']);
      await store.setReminder(n.id, 5);
      var after = (await store.byId(n.id))!;
      expect((after.updatedAt, after.contentRev), (n.updatedAt, n.contentRev));
      expect((after.starred, after.remindAt), (true, 5));
      expect(after.tags, ['食譜']);
      await store.save(NoteInput(id: n.id, notebookId: n.notebookId, title: '一', body: n.body, baseRev: n.contentRev));
      expect((await store.byId(n.id))!.contentRev, n.contentRev, reason: 'nothing was changed');
      await store.save(NoteInput(id: n.id, notebookId: n.notebookId, title: '二', body: n.body, baseRev: n.contentRev));
      after = (await store.byId(n.id))!;
      expect(after.updatedAt, greaterThan(n.updatedAt));
      expect(after.contentRev, isNot(n.contentRev));
      expect(after.starred, isTrue);
    });

    test('a version that came in while editing is kept as a copy', () async {
      final n = await add('共用', body: text('原本'));
      await store.save(NoteInput(id: n.id, notebookId: n.notebookId, title: '共用', body: text('別支手機'), baseRev: n.contentRev));
      await store.save(NoteInput(id: n.id, notebookId: n.notebookId, title: '共用', body: text('這支手機'), baseRev: n.contentRev));
      expect(NoteBody.plainText((await store.byId(n.id))!.body), '這支手機');
      final all = await store.watchNotes(const NoteFilter()).first;
      final copy = all.singleWhere((x) => x.id != n.id);
      expect((copy.title, copy.snippet), ('共用（衝突副本）', '別支手機'));
    });

    test('saving a note that was deleted or put in the trash meanwhile brings it back', () async {
      final a = await add('甲'), b = await add('乙');
      await store.trashNotes([a.id]);
      await store.deleteForGood([b.id]);
      for (final n in [a, b]) {
        await store.save(NoteInput(id: n.id, notebookId: n.notebookId, title: '${n.title}改', body: n.body, baseRev: n.contentRev));
      }
      expect(await list(const NoteFilter()), unorderedEquals(['甲改', '乙改']));
    });
  });

  group('notebooks', () {
    test('there is always a default one, the same on every phone', () async {
      expect(await store.defaultNotebook(), Store.firstNotebook);
      final b = (await store.watchNotebooks().first).single;
      expect((b.name, b.isDefault, b.notes), ('我的記事本', true, 0));
      await expectLater(store.deleteNotebook(b.id), throwsA(isA<InputProblem>()));
    });

    test('names are needed, limited and not repeated', () async {
      final id = await store.createNotebook(' 食譜 ');
      for (final bad in ['', '食譜', '字' * 31]) {
        await expectLater(store.createNotebook(bad), throwsA(isA<InputProblem>()));
      }
      await store.renameNotebook(id, '食譜');
      await store.renameNotebook(id, '旅行');
      await store.createNotebook('食譜');
    });

    test('deleting one moves its notes, trashed ones too, to the default one', () async {
      final id = await store.createNotebook('食譜');
      final a = await add('甲', notebook: id), b = await add('乙', notebook: id);
      await store.trashNotes([b.id]);
      await store.deleteNotebook(id);
      expect((await store.byId(a.id))!.notebookId, Store.firstNotebook);
      expect((await store.byId(b.id))!.notebookId, Store.firstNotebook);
      expect((await store.watchNotebooks().first).single.notes, 1);
    });

    test('the default can be another one, and then the first one can go', () async {
      final id = await store.createNotebook('食譜');
      await store.setDefaultNotebook(id);
      await store.deleteNotebook(Store.firstNotebook);
      expect(await store.defaultNotebook(), id);
    });

    test('a note whose notebook is not here yet shows in the default one, unchanged', () async {
      final n = await add('甲', notebook: 'not-here');
      expect(await list(const NoteFilter(notebookId: Store.firstNotebook)), ['甲']);
      expect((await store.watchNotebooks().first).single.notes, 1);
      await store.adoptStrayNotes();
      expect((await store.byId(n.id))!.notebookId, 'not-here');
    });
  });

  group('lists', () {
    test('every filter, together and alone', () async {
      final food = await store.createNotebook('食譜');
      final a = await add('An Apple', body: text('紅色'));
      final b = await add('蛋糕', body: withImage('i', t: '100%_糖'), notebook: food);
      await store.setTags(b.id, ['甜', '難']);
      await store.starNote(b.id, true);
      await store.setReminder(a.id, 9);
      expect(await list(const NoteFilter(text: ' apple ')), ['An Apple']);
      expect(await list(const NoteFilter(text: 'AnApple')), isEmpty);
      expect(await list(const NoteFilter(text: '紅色', scope: SearchScope.title)), isEmpty);
      expect(await list(const NoteFilter(text: '紅色', scope: SearchScope.body)), ['An Apple']);
      expect(await list(const NoteFilter(text: '0%_')), ['蛋糕'], reason: 'the signs mean themselves');
      expect(await list(const NoteFilter(text: '%')), ['蛋糕']);
      expect(await list(NoteFilter(notebookId: food)), ['蛋糕']);
      expect(await list(const NoteFilter(tag: '甜', starred: true, media: {MediaKind.image, MediaKind.video})), ['蛋糕']);
      expect(await list(const NoteFilter(tag: '甜', hasReminder: true)), isEmpty);
      expect(await list(const NoteFilter(hasReminder: true)), ['An Apple']);
      const today = DayRange(Day(2026, 12, 14), null), before = DayRange(null, Day(2026, 12, 13));
      expect(await list(const NoteFilter(created: today, updated: today)), hasLength(2));
      expect(await list(const NoteFilter(created: before)), isEmpty);
      expect(await store.watchTags().first, {'甜': 1, '難': 1});
    });

    test('a cover is not a picture', () async {
      const gif = AnimationRef(id: 'a', ext: 'gif', coverId: 'c', width: 1, height: 1, bytes: 1);
      await add('動', body: jsonEncode([{'insert': {NoteBody.animationType: gif.encode()}}, {'insert': '\n'}]));
      expect(await list(const NoteFilter(media: {MediaKind.image})), isEmpty);
      final s = (await store.watchNotes(const NoteFilter(media: {MediaKind.animation})).first).single;
      expect((s.hasImage, s.hasAnimation, s.hasVideo), (false, true, false));
    });

    test('order by edit and by creation', () async {
      final a = await add('甲');
      await add('乙');
      now = now.add(const Duration(minutes: 1));
      await store.save(NoteInput(id: a.id, notebookId: a.notebookId, title: '甲', body: text('改'), baseRev: a.contentRev));
      expect(await list(const NoteFilter()), ['甲', '乙']);
      expect(await list(const NoteFilter(), NoteSort.created), ['乙', '甲']);
    });

    test('two thousand notes list and search quickly', () async {
      await store.db.batch((b) {
        for (var i = 0; i < 2000; i++) {
          b.insert(store.db.notes, Store.bodyColumns(text('第 $i 則 ${'內文 ' * 300}')).copyWith(
              id: Value('n$i'), notebookId: const Value('default'), title: Value('標題 $i'), createdAt: Value(i),
              updatedAt: Value(i), contentRev: const Value('r'), metaAt: const Value(0), metaRev: const Value('r')));
        }
      });
      final t = Stopwatch()..start();
      expect(await list(const NoteFilter()), hasLength(2000));
      expect(await list(const NoteFilter(text: '第 1999 則')), ['標題 1999']);
      expect(t.elapsedMilliseconds, lessThan(1500));
    });
  });

  group('trash', () {
    test('out of every list, back on restore, gone after 30 days', () async {
      final a = await add('甲'), b = await add('乙');
      await store.trashNotes([a.id, b.id]);
      expect(await list(const NoteFilter()), isEmpty);
      expect(await list(const NoteFilter(trashed: true)), hasLength(2));
      await store.restoreNotes([a.id]);
      expect(await list(const NoteFilter()), ['甲']);
      now = now.add(Timing.trashKeep - const Duration(minutes: 1));
      await store.emptyOldTrash();
      expect(await store.byId(b.id), isNotNull);
      now = now.add(const Duration(minutes: 2));
      await store.emptyOldTrash();
      expect(await store.byId(b.id), isNull);
    });

    test('a note deleted for good keeps nothing that was written', () async {
      final n = await add('秘密', body: withImage('i', t: '內容'));
      await store.setTags(n.id, ['標']);
      await store.deleteForGood([n.id]);
      final r = await row(n.id);
      expect((r.title, r.bodyPlain, r.media, r.tags, r.deleted), ('', '', '[]', '[]', true));
      await store.starNote(n.id, true);
      expect((await row(n.id)).deleted, isTrue);
    });
  });

  test('a tag is renamed, merged and taken off everywhere', () async {
    final a = await add('甲'), b = await add('乙');
    await store.setTags(a.id, ['x', 'y', 'x']);
    await store.setTags(b.id, ['x']);
    await store.replaceTag('x', 'y');
    expect((await store.byId(a.id))!.tags, ['y']);
    await store.replaceTag('y', null);
    expect(await store.watchTags().first, isEmpty);
    await expectLater(store.setTags(a.id, [for (var i = 0; i < 21; i++) '$i']), throwsA(isA<InputProblem>()));
  });

  group('files', () {
    const image = MediaFile('i', MediaKind.image, 'jpg');
    const original = MediaFile('o', MediaKind.original, 'png');
    Future<File> put(MediaFile f, {bool cached = false, Duration age = const Duration(hours: 1)}) async {
      final file = cached ? store.cachedFile(f) : store.mediaFile(f);
      await file.create(recursive: true);
      await file.writeAsString(f.id);
      await file.setLastModified(DateTime.now().subtract(age));
      return file;
    }

    String full() => jsonEncode([
          {'insert': {NoteBody.imageType: const ImageRef('i', 1, 1, original: OriginalRef(id: 'o', ext: 'png', bytes: 1)).encode()}},
          {'insert': '\n'},
        ]);

    test('unused ones go whatever their extension, used ones stay: notes, trash, drafts', () async {
      final files = [await put(image), await put(original)];
      final n = await add('圖', body: full());
      expect(files.every((f) => f.existsSync()), isTrue);
      await store.trashNotes([n.id]);
      await store.cleanupMedia();
      expect(files.every((f) => f.existsSync()), isTrue, reason: 'the trash still uses them');
      await store.saveDraft(key: 'new:1', notebookId: 'default', title: '', body: full());
      await store.deleteForGood([n.id]);
      expect(files.every((f) => f.existsSync()), isTrue, reason: 'the draft uses them');
      await store.deleteDraft('new:1');
      await store.cleanupMedia();
      expect(files.any((f) => f.existsSync()), isFalse);
    });

    test('a just-added file and, when a note may be open, anything newer than a week are left', () async {
      final fresh = await put(image, age: Duration.zero), day = await put(original);
      await store.cleanupMedia(onlyOld: true);
      expect((fresh.existsSync(), day.existsSync()), (true, true));
      await store.cleanupMedia();
      expect((fresh.existsSync(), day.existsSync()), (true, false));
    });

    test('one uploaded moves to the cache when it was seen lately, and goes at once when not', () async {
      await put(image);
      await put(original, age: const Duration(days: 8));
      for (final f in [image, original]) {
        await store.addMedia(f);
        await store.giveUpOwn(f);
        expect(store.mediaFile(f).existsSync(), isFalse);
        expect((await store.mediaRow(f.id))!.hasLocal, isFalse);
      }
      expect((store.cachedFile(image).existsSync(), store.cachedFile(original).existsSync()), (true, false));
    });

    test('cached ones are due after a week without a look', () async {
      await put(image, cached: true, age: const Duration(days: 8));
      await put(original, cached: true, age: const Duration(days: 6));
      expect(await store.dueCached(), [image]);
      await store.markSeen(store.cachedFile(image));
      expect(await store.dueCached(), isEmpty);
      expect((await store.mediaBytes()).cached, 2);
    });

    test('a failing clean-up never makes a save fail', () async {
      await store.db.customStatement('ALTER TABLE media RENAME TO elsewhere');
      await put(image);
      expect((await add('照樣存')).title, '照樣存');
    });
  });

  test('drafts keep the version that was being edited', () async {
    await store.saveDraft(key: 'edit:n', noteId: 'n', notebookId: 'b', title: 't', body: text('x'), baseRev: 'r1');
    final d = (await store.draft('edit:n'))!;
    expect((d.baseRev, d.noteId, d.notebookId), ('r1', 'n', 'b'));
  });
}
