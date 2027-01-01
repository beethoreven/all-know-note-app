import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:all_know_note/core/constants.dart';
import 'package:all_know_note/core/time.dart';
import 'package:all_know_note/data/database.dart';
import 'package:all_know_note/data/store.dart';
import 'package:all_know_note/domain/note.dart';
import 'package:all_know_note/domain/note_filter.dart';
import 'package:all_know_note/services/auth_service.dart';
import 'package:all_know_note/services/drive_store.dart';
import 'package:all_know_note/services/sync_engine.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_sign_in_platform_interface/google_sign_in_platform_interface.dart';

import 'fake_cloud.dart';
import 'phone.dart';

/// Ids like the app's own.
String uid(int n) => '00000000-0000-4000-8000-${n.toString().padLeft(12, '0')}';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late FakeCloud cloud;
  late Phone a, b;
  var clock = DateTime.now();

  setUp(() async {
    GoogleSignInPlatform.instance = FakeGoogle();
    clock = DateTime.now();
    TimeRules.now = () => clock = clock.add(const Duration(seconds: 1));
    cloud = FakeCloud();
    a = await Phone.create(cloud);
    b = await Phone.create(cloud);
  });

  tearDown(() async {
    TimeRules.now = DateTime.now;
    await a.dispose();
    await b.dispose();
  });

  Future<void> both({bool media = false}) async {
    await a.sync.setNotesOn(true, media: media);
    await b.sync.setNotesOn(true, media: media);
    expect((a.sync.state, b.sync.state), (SyncState.ok, SyncState.ok));
  }

  Future<void> settle([int rounds = 2]) async {
    for (var i = 0; i < rounds; i++) {
      await a.sync.syncNow();
      await b.sync.syncNow();
    }
  }

  Future<void> nextDay() async {
    clock = clock.add(const Duration(days: 1));
  }

  Future<void> cloudOlder([Duration by = const Duration(days: 8)]) async {
    for (final f in cloud.files.values) {
      f.createdAt = f.createdAt.subtract(by);
    }
  }

  final image = MediaFile(uid(1), MediaKind.image, 'jpg');
  final png = MediaFile(uid(2), MediaKind.original, 'png', bytes: 5);
  final gif = MediaFile(uid(3), MediaKind.animation, 'gif', bytes: 5);
  final cover = MediaFile(uid(4), MediaKind.image, 'jpg', cover: true);
  final heic = MediaFile(uid(5), MediaKind.original, 'heic', bytes: 5);
  final video = MediaFile(uid(6), MediaKind.video, 'mp4', bytes: 5);
  Map<String, String> embed(MediaFile f, [MediaFile? with_]) => switch (f.kind) {
        MediaKind.animation => {
            NoteBody.animationType:
                AnimationRef(id: f.id, ext: f.ext, coverId: with_!.id, width: 1, height: 1, bytes: 5).encode()
          },
        MediaKind.video => {
            NoteBody.videoType:
                VideoRef(id: f.id, coverId: with_!.id, width: 1, height: 1, durationMs: 1, bytes: 5).encode()
          },
        _ => {
            NoteBody.imageType: ImageRef(f.id, 1, 1,
                    original: with_ == null ? null : OriginalRef(id: with_.id, ext: with_.ext, bytes: 5))
                .encode()
          },
      };
  CloudFile cloudFile(MediaFile f) =>
      cloud.files.entries.where((e) => e.value.name == f.name).map((e) => e.value.toCloud(e.key)).single;

  group('notes', () {
    test('what one phone writes reaches the other, with everything that belongs to it', () async {
      final food = await a.store.createNotebook('食譜');
      final n = await a.store.save(NoteInput(notebookId: food, title: '蛋糕', body: textBody('糖')));
      await a.store.setTags(n.id, ['甜']);
      await a.store.starNote(n.id, true);
      await a.store.setReminder(n.id, 99);
      await a.store.setDefaultNotebook(food);
      await a.store.setSetting(Keys.userName, '小明');
      await a.store.setSetting(SyncKeys.userNameAt, '5');
      await both();
      final got = (await b.store.byId(n.id))!;
      expect((got.title, got.starred, got.remindAt, got.notebookId), ('蛋糕', true, 99, food));
      expect((got.createdAt, got.updatedAt), (n.createdAt, n.updatedAt));
      expect(got.tags, ['甜']);
      expect(await b.store.defaultNotebook(), food);
      expect(await b.store.getSetting(Keys.userName), '小明');
      expect([for (final x in await b.store.watchNotebooks().first) x.name], ['我的記事本', '食譜']);
      expect(b.told, 1);
    });

    test('a pass with nothing new is one listing', () async {
      await a.write('一');
      await both();
      await settle();
      cloud.listings = 0;
      cloud.asked = 0;
      final files = cloud.files.length;
      await a.sync.syncNow();
      expect((cloud.listings, cloud.asked, cloud.files.length), (1, 0, files));
    });

    test('changed on one side: that side, taking things away included', () async {
      final n = await a.write('一', textBody('甲'));
      await a.store.setReminder(n.id, 9);
      await both();
      final there = (await b.store.byId(n.id))!;
      await b.write('二', textBody('乙'), there);
      await b.store.setReminder(n.id, null);
      await b.sync.syncNow();
      await a.sync.syncNow();
      final got = (await a.store.byId(n.id))!;
      expect((got.title, got.remindAt), ('二', null));
      expect(await a.titles(), ['二']);
    });

    test('text changed on both: the later stays, the other becomes a copy, on both phones', () async {
      final n = await a.write('共用', textBody('原本'));
      await both();
      final there = (await b.store.byId(n.id))!;
      await a.write('共用', textBody('甲改'), n);
      await b.write('共用', textBody('乙改'), there);
      await settle();
      for (final p in [a, b]) {
        expect(await p.titles(), ['共用', '共用（衝突副本）']);
        expect(await p.text(n.id), '乙改');
        final copy = (await p.notes()).singleWhere((x) => x.id != n.id);
        expect(copy.snippet, '甲改');
      }
    });

    test('the same when the other one was earlier', () async {
      final n = await a.write('共用', textBody('原本'));
      await both();
      final there = (await b.store.byId(n.id))!;
      await b.write('共用', textBody('乙改'), there);
      await a.write('共用', textBody('甲改'), n);
      await settle();
      for (final p in [a, b]) {
        expect(await p.text(n.id), '甲改');
        expect((await p.notes()).singleWhere((x) => x.id != n.id).snippet, '乙改');
      }
    });

    test('the same text written on both is no conflict', () async {
      final n = await a.write('共用', textBody('原本'));
      await both();
      final there = (await b.store.byId(n.id))!;
      await a.write('共用', textBody('一樣'), n);
      await b.write('共用', textBody('一樣'), there);
      await settle();
      expect(await a.titles(), ['共用']);
      expect(await b.titles(), ['共用']);
    });

    test('a picture not uploaded yet survives a conflict that broke off half-way', () async {
      final n = await a.write('共用', textBody('原本'));
      await both();
      final there = (await b.store.byId(n.id))!;
      await a.put(image);
      await a.write('共用', bodyOf([embed(image)]), n);
      await a.sync.syncNow(); // Only the text: pictures stay on the phone with that switch off.
      await b.write('共用', textBody('乙改'), there);
      cloud.beforeCreate = (_) async => throw const CloudError('network', 'no');
      await b.sync.syncNow();
      await a.sync.syncNow();
      await a.later(const Duration(days: 3));
      await a.store.cleanupMedia();
      cloud.beforeCreate = null;
      await settle();
      expect(a.files, {'files/images/${image.name}'});
      expect(await a.titles(), ['共用', '共用（衝突副本）']);
    });

    test('a picture that was replaced before it went up is still there for the copy another phone kept', () async {
      final n = await a.write('共用', textBody('原本'));
      await both();
      final there = (await b.store.byId(n.id))!;
      await a.put(image);
      final had = await a.write('共用', bodyOf([embed(image)]), n);
      await a.sync.syncNow(); // Only the text: pictures stay on the phone with that switch off.
      await a.later(const Duration(days: 3));
      await a.write('共用', textBody('甲換掉圖了'), had);
      expect(a.files, {'files/images/${image.name}'});
      await b.write('共用', textBody('乙改'), there);
      await b.sync.syncNow();
      await settle();
      await a.store.cleanupMedia();
      await a.later(const Duration(days: 30));
      await a.store.cleanupMedia();
      expect(await a.titles(), hasLength(greaterThan(1)));
      expect(a.files, {'files/images/${image.name}'}, reason: 'a copy uses it');
    });

    test('a picture that was replaced and that no copy wants goes after a week', () async {
      await both();
      await a.put(image);
      final had = await a.write('共用', bodyOf([embed(image)]));
      await a.sync.syncNow();
      await a.later(const Duration(days: 3));
      await a.write('共用', textBody('甲換掉圖了'), had);
      await a.later(const Duration(days: 6));
      await a.store.cleanupMedia();
      expect(a.files, isNotEmpty);
      await a.later(const Duration(days: 2));
      await a.store.cleanupMedia();
      expect(a.files, isEmpty);
    });

    test('one whose text never left the phone goes at once', () async {
      await a.put(image);
      final had = await a.write('自己的', bodyOf([embed(image)]));
      await a.later(const Duration(minutes: 5));
      await a.write('自己的', textBody('不要圖了'), had);
      expect(a.files, isEmpty);
    });

    test('notes on their way from the cloud are counted', () async {
      for (var i = 0; i < 5; i++) {
        await a.write('第 $i');
      }
      await a.sync.setNotesOn(true);
      final seen = <(int, int)?>[];
      b.sync.arriving.addListener(() {
        final v = b.sync.arriving.value;
        seen.add(v == null ? null : (v.done, v.total));
      });
      await b.sync.setNotesOn(true);
      expect(seen, [for (var i = 0; i <= 5; i++) (i, 5), null]);
    });

    test('a star here and new text there both stay; of two stars the later counts', () async {
      final n = await a.write('共用', textBody('原本'));
      await both();
      await a.store.starNote(n.id, true);
      await b.write('共用', textBody('乙改'), (await b.store.byId(n.id))!);
      await settle();
      for (final p in [a, b]) {
        final got = (await p.store.byId(n.id))!;
        expect((got.starred, NoteBody.plainText(got.body)), (true, '乙改'));
      }
      await a.store.setTags(n.id, ['早']);
      await b.store.setTags(n.id, ['晚']);
      await settle();
      expect((await a.store.byId(n.id))!.tags, ['晚']);
      expect((await b.store.byId(n.id))!.tags, ['晚']);
    });

    test('deleted for good goes everywhere, unless the other phone changed it without knowing', () async {
      final gone = await a.write('刪'), kept = await a.write('留', textBody('原本'));
      await both();
      await a.store.deleteForGood([gone.id, kept.id]);
      await b.write('留', textBody('改過'), (await b.store.byId(kept.id))!);
      await settle();
      for (final p in [a, b]) {
        expect(await p.titles(), ['留']);
        expect(await p.text(kept.id), '改過');
      }
    });

    test('even a star is enough to keep it, text and all', () async {
      final n = await a.write('留', textBody('內容'));
      await both();
      await a.store.deleteForGood([n.id]);
      await b.store.starNote(n.id, true);
      await a.sync.syncNow();
      await settle();
      expect((await a.text(n.id), await b.text(n.id)), ('內容', '內容'));
    });

    test('deleted here while the other changed it: it is back', () async {
      final n = await a.write('留', textBody('內容'));
      await both();
      await b.write('留', textBody('改過'), (await b.store.byId(n.id))!);
      await b.sync.syncNow();
      await a.store.deleteForGood([n.id]);
      await settle();
      expect((await a.text(n.id), await b.text(n.id)), ('改過', '改過'));
    });

    test('a note saved while its new version is on its way is not overwritten', () async {
      final n = await a.write('共用', textBody('原本'));
      await both();
      await b.write('共用', textBody('乙改'), (await b.store.byId(n.id))!);
      await b.sync.syncNow();
      var once = false;
      cloud.beforeRead = () async {
        if (once) return;
        once = true;
        await a.write('共用', textBody('剛存的'), (await a.store.byId(n.id))!);
      };
      await a.sync.syncNow();
      expect([for (final x in await a.notes()) x.snippet], unorderedEquals(['乙改', '剛存的']));
    });

    test('a version another phone sent just before is not overwritten', () async {
      final n = await a.write('共用', textBody('原本'));
      await both();
      await a.write('共用', textBody('甲改'), (await a.store.byId(n.id))!);
      await b.write('共用', textBody('乙改'), (await b.store.byId(n.id))!);
      // b sends its version after a has looked at the list.
      var once = false;
      cloud.beforeAnswer = (_) async {
        if (once) return;
        once = true;
        await b.sync.syncNow();
      };
      await a.sync.syncNow();
      cloud.beforeAnswer = null;
      await settle();
      for (final p in [a, b]) {
        expect([for (final x in await p.notes()) x.snippet], unorderedEquals(['甲改', '乙改']));
      }
    });

    test('a notebook deleted there while notes were added here', () async {
      final food = await a.store.createNotebook('食譜');
      await both();
      await a.store.deleteNotebook(food);
      final n = await b.store.save(NoteInput(notebookId: food, title: '蛋糕', body: NoteBody.empty));
      await settle();
      for (final p in [a, b]) {
        expect((await p.store.byId(n.id))!.notebookId, Store.firstNotebook);
      }
    });

    test('an upload whose answer was lost is not a change', () async {
      await a.sync.setNotesOn(true);
      final n = await a.write('一');
      cloud.loseAnswers = true;
      await a.sync.syncNow();
      expect(a.sync.state, SyncState.error);
      cloud.loseAnswers = false;
      await a.sync.syncNow();
      await b.sync.setNotesOn(true);
      expect(await b.titles(), ['一']);
      expect(cloud.files.values.where((f) => f.name.contains(n.id)), hasLength(1));
    });

    test('the hidden data wiped in Drive: the phone sends everything again', () async {
      await a.store.createNotebook('食譜');
      await a.write('一');
      await both();
      cloud.files.clear();
      await a.sync.syncNow();
      final c = await Phone.create(cloud);
      addTearDown(c.dispose);
      await c.sync.setNotesOn(true);
      expect(await c.titles(), ['一']);
      expect(await c.store.watchNotebooks().first, hasLength(2));
    });

    test('a note of a newer app is left alone, and so is the whole cloud', () async {
      final n = await a.write('一');
      await both(media: true);
      final file = cloud.files.values.singleWhere((f) => f.name.contains(n.id));
      file.bytes = utf8.encode(jsonEncode({'v': 2}));
      file.props['c'] = 'newer';
      cloud.files['x'] = FakeEntry(image.name, [1], {}, appData: false)..createdAt = DateTime(2020);
      await nextDay();
      await b.sync.syncNow();
      expect(b.sync.state, SyncState.ok);
      expect(await b.titles(), ['一']);
      expect(cloud.trashed, isEmpty);
    });

    test('another Google account stops the sync and starts over when chosen', () async {
      await a.write('一');
      await a.sync.setNotesOn(true);
      await a.store.setSetting(SyncKeys.account, 'someone-else');
      await a.sync.syncNow();
      expect(a.sync.lastError, contains('帳號不同'));
      cloud.files.clear();
      await a.sync.setNotesOn(false);
      await a.sync.setNotesOn(true);
      expect(cloud.files.values.where((f) => f.name.startsWith('akn_note_')), hasLength(1));
    });
  });

  test('cloud account A, then B, then A again: A\'s cloud gets what was done meanwhile, nothing comes back and '
      'nothing is doubled', () async {
    final clouds = {'acc-a': FakeCloud(), 'acc-b': FakeCloud()};
    final dir = Directory.systemTemp.createTempSync('akn_switch_');
    final store = Store(AppDb(NativeDatabase.memory()),
        filesDir: Directory('${dir.path}/files'), cacheDir: Directory('${dir.path}/cache'));
    final auth = _Switching(MemoryStorage()..values['auth_user'] = jsonEncode({'sub': 'acc-a', 'email': 'a@example.com'}));
    await auth.init();
    final sync = SyncEngine(
        store: store,
        auth: auth,
        cloud: ({required interactive}) => clouds[auth.user!.sub]!,
        retryPause: Duration.zero);
    addTearDown(() async {
      sync.dispose();
      await store.db.close();
      dir.deleteSync(recursive: true);
    });
    Future<void> use(String account) async {
      auth.who = SignedInUser(sub: account, email: '$account@example.com');
      if (await sync.notesOn) await sync.setNotesOn(false);
      await sync.setNotesOn(true);
      expect(sync.state, SyncState.ok);
    }

    final book = await store.defaultNotebook();
    Future<Note> write(String title, [Note? over]) => store.save(NoteInput(
        id: over?.id, notebookId: over?.notebookId ?? book, title: title, body: NoteBody.empty, baseRev: over?.contentRev));
    await write('留著');
    final gone = await write('要刪掉的');
    final edited = await write('會改的');
    final both = await write('兩邊都改');
    final shelf = await store.createNotebook('書架');
    await use('acc-a');
    // Another phone on A's cloud.
    final other = await Phone.create(clouds['acc-a']!, sub: 'acc-a');
    addTearDown(other.dispose);
    await other.sync.setNotesOn(true);

    await use('acc-b');
    await store.deleteForGood([gone.id]);
    await write('改過了', (await store.byId(edited.id))!);
    await write('這支改的', (await store.byId(both.id))!);
    await store.renameNotebook(shelf, '大書架');
    await sync.syncNow();
    // Meanwhile the other phone changes a note in A's cloud too: that is a real conflict.
    await other.write('那支改的', '', (await other.store.byId(both.id))!);
    await other.sync.syncNow();
    await use('acc-a');
    await sync.syncNow();

    final titles = [for (final n in await store.watchNotes(const NoteFilter()).first) n.heading]..sort();
    expect(titles, ['改過了', '留著', '這支改的（衝突副本）', '那支改的'],
        reason: 'no note came back from the cloud; only the note changed on both phones has a second version');
    expect([for (final b in await store.watchNotebooks().first) b.name], contains('大書架'));
    await other.sync.syncNow();
    expect([for (final b in await other.store.watchNotebooks().first) b.name], contains('大書架'),
        reason: 'the renamed notebook went to A\'s cloud');
    Map<String, String> propsOf(Note n) =>
        clouds['acc-a']!.files.values.singleWhere((f) => f.name == 'akn_note_${n.id}.json').props;
    expect(propsOf(gone)['d'], '1', reason: 'the deletion reached A\'s cloud');
    expect(propsOf(edited)['c'], (await store.byId(edited.id))!.contentRev, reason: 'so did the change');
    expect(dir.listSync(recursive: true).whereType<File>().where((f) => f.path.contains('cloud_versions')),
        hasLength(1), reason: 'B\'s versions are kept for when it is chosen again; A\'s were taken up');
  });

  test('two phones write the same note at once: the one whose write was overwritten finds out, both texts stay',
      () async {
    final n = await a.write('原文');
    await both();
    await settle();
    final entry = cloud.files.entries.singleWhere((e) => e.value.name == 'akn_note_${n.id}.json');
    await a.write('甲改的', NoteBody.empty, (await a.store.byId(n.id))!);
    await b.write('乙改的', NoteBody.empty, (await b.store.byId(n.id))!);
    final before = (bytes: List.of(entry.value.bytes), props: Map.of(entry.value.props));
    var asked = 0;
    cloud.beforeAnswer = (id) async {
      // a's check before writing, then a's look after: by then b, which had checked before a wrote, writes.
      if (id != entry.key || ++asked != 2) return;
      entry.value
        ..bytes = before.bytes
        ..props.addAll(before.props);
      await b.sync.syncNow();
    };
    await a.sync.syncNow();
    cloud.beforeAnswer = null;
    await settle(3);
    for (final p in [a, b]) {
      final titles = await p.titles();
      expect(titles, hasLength(2));
      expect(titles.where((t) => t.contains('甲改的')), hasLength(1), reason: 'a\'s text stays');
      expect(titles.where((t) => t.contains('乙改的')), hasLength(1));
    }
  });

  for (final ours in ['later', 'earlier']) {
    test('a note sent as a new file by two phones at once, this phone\'s file the $ours: the earlier file\'s text '
        'stays as a conflict copy, once', () async {
      final n = await a.write('這支的');
      await a.sync.setNotesOn(true);
      final entry = cloud.files.values.singleWhere((e) => e.name == 'akn_note_${n.id}.json');
      final m = (jsonDecode(utf8.decode(entry.bytes)) as Map).cast<String, Object?>();
      m['title'] = '另一支的';
      m['content_rev'] = 'other-rev';
      final u = int.parse(entry.props['u']!) + (ours == 'later' ? -1 : 1);
      cloud.files['double'] = FakeEntry(entry.name, utf8.encode(jsonEncode(m)),
          {...entry.props, 'c': 'other-rev', 'u': '$u'},
          appData: true);
      await a.sync.syncNow();
      await a.sync.syncNow();
      expect(await a.titles(), ours == 'later' ? ['另一支的（衝突副本）', '這支的'] : ['另一支的', '這支的（衝突副本）']);
      expect(cloud.files.values.where((e) => e.name == entry.name), hasLength(1));
    });
  }

  test('a time in the cloud that can\'t be right becomes now on the phone that brings it in', () async {
    final n = await a.write('怪時間');
    await a.sync.setNotesOn(true);
    final entry = cloud.files.values.singleWhere((e) => e.name == 'akn_note_${n.id}.json');
    final m = (jsonDecode(utf8.decode(entry.bytes)) as Map).cast<String, Object?>();
    const never = 9000000000000000;
    entry.bytes = utf8.encode(jsonEncode({...m, 'updated_at': never, 'created_at': never, 'remind_at': never}));
    await b.sync.setNotesOn(true);
    final brought = (await b.store.byId(n.id))!, latest = TimeRules.nowMs();
    expect(brought.updatedAt, lessThanOrEqualTo(latest));
    expect((brought.createdAt <= latest, brought.remindAt), (true, null));
  });

  test('a file that always reads as changed doesn\'t keep the sync going round', () async {
    final n = await a.write('一');
    await a.sync.setNotesOn(true);
    // Its version in the listing never matches what is in it.
    cloud.files.values.singleWhere((e) => e.name == 'akn_note_${n.id}.json').props['c'] = 'never-this';
    final before = cloud.listings;
    await a.sync.syncNow();
    expect(cloud.listings - before, lessThanOrEqualTo(4));
  });

  test('the profile: a change whose time is older than the other part\'s still arrives', () async {
    final book = await b.store.createNotebook('書');
    await both();
    await settle();
    final day = DateTime.now().add(const Duration(days: 1)).millisecondsSinceEpoch;
    await b.store.setSetting(Keys.defaultNotebook, book);
    await b.store.setSetting(Keys.defaultNotebookAt, '$day');
    await a.store.setSetting(Keys.userName, '甲');
    await a.store.setSetting(SyncKeys.userNameAt, '${day + 1000}');
    await a.sync.syncNow();
    await b.sync.syncNow(); // the profile's time stays a's
    await a.sync.syncNow();
    expect(await a.store.getSetting(Keys.defaultNotebook), book);
  });

  test('the profile: a name saved while it goes up goes up too', () async {
    await a.store.setSetting(Keys.userName, '甲');
    cloud.beforeCreate = (name) async {
      if (name != 'akn_profile.json') return;
      await a.store.setSetting(Keys.userName, '甲改名');
      await a.store.setSetting(SyncKeys.userNameAt, '${DateTime.now().add(const Duration(days: 1)).millisecondsSinceEpoch}');
    };
    await a.sync.setNotesOn(true);
    cloud.beforeCreate = null;
    await a.sync.syncNow();
    await b.sync.setNotesOn(true);
    expect(await b.store.getSetting(Keys.userName), '甲改名');
  });

  test('the profile is read only when it changed', () async {
    await a.store.setSetting(Keys.userName, '小明');
    await both();
    final before = cloud.read.length;
    await a.sync.syncNow();
    await a.sync.syncNow();
    expect(cloud.read.skip(before).where((n) => n == 'akn_profile.json'), isEmpty,
        reason: 'a wrote it, nothing changed since');
    await b.store.setSetting(Keys.userName, '小美');
    await b.store.setSetting(SyncKeys.userNameAt, '${DateTime.now().add(const Duration(days: 1)).millisecondsSinceEpoch}');
    await b.sync.syncNow();
    await a.sync.syncNow();
    expect(await a.store.getSetting(Keys.userName), '小美');
  });

  group('files', () {
    test('the second switch needs the first, and goes off first', () async {
      await expectLater(a.sync.setMediaOn(true), throwsA(isA<SyncProblem>()));
      await a.sync.setNotesOn(true, media: true);
      await expectLater(a.sync.setNotesOn(false), throwsA(isA<SyncProblem>()));
      expect(await a.sync.notesOn, isTrue);
    });

    test('a large upload is told to the phone until it is over, also when it breaks off; a small one isn\'t', () async {
      await a.put(image);
      await a.write('小', bodyOf([embed(image)]));
      await a.sync.setNotesOn(true, media: true);
      expect(a.long, isEmpty);
      const big = VideoRef(
          id: '00000000-0000-4000-8000-000000000055', coverId: '00000000-0000-4000-8000-000000000056', width: 1, height: 1, durationMs: 1, bytes: 30 * 1024 * 1024);
      for (final f in NoteBody.media(bodyOf([{NoteBody.videoType: big.encode()}]))) {
        await a.put(f);
      }
      await a.write('大', bodyOf([{NoteBody.videoType: big.encode()}]));
      cloud.beforeUpload = (_) async => throw const CloudError('network', 'no');
      await a.sync.syncNow();
      expect(a.long, ['正在上傳圖片與影片（0／2）', null]);
      cloud.beforeUpload = null;
      a.long.clear();
      await a.sync.syncNow();
      expect(a.long, [for (var i = 0; i <= 2; i++) '正在上傳圖片與影片（$i／2）', null]);
    });

    test('every kind goes up under its own extension and folder, and shows on the other phone', () async {
      final all = [image, png, gif, cover, video];
      for (final f in all) {
        await a.put(f);
      }
      final cover2 = await a.put(MediaFile(uid(7), MediaKind.image, 'jpg'));
      await a.put(heic);
      await a.write('圖', bodyOf([embed(image, png), embed(gif, cover), embed(video, cover2), embed(cover, heic)]));
      await both(media: true);
      expect({for (final f in cloud.files.values) if (!f.appData) f.folder},
          {'folder:全知筆記/圖片', 'folder:全知筆記/原圖', 'folder:全知筆記/GIF', 'folder:全知筆記/影片'});
      expect(b.files, isEmpty, reason: 'only the text comes by itself');
      for (final f in [...all, heic]) {
        expect(await b.content(f), 'content of ${f.name}');
      }
    });

    test('just added: moved to the cache once the cloud has it, gone a week after the last look', () async {
      await a.put(image);
      await a.write('圖', bodyOf([embed(image)]));
      await both(media: true);
      expect(a.files, {'cache/images/${image.name}'});
      await a.later(const Duration(days: 6));
      await a.sync.syncNow();
      expect(await a.content(image), isNotNull);
      await a.later(const Duration(days: 6));
      await a.sync.syncNow();
      expect(a.files, hasLength(1), reason: 'looked at six days ago');
      await a.later(const Duration(days: 2));
      await a.sync.syncNow();
      expect(a.files, isEmpty);
      expect(await a.content(image), 'content of ${image.name}');
    });

    test('looked at again while Android empties the cache folder: the download still arrives', () async {
      await a.put(image);
      await a.write('圖', bodyOf([embed(image)]));
      await both(media: true);
      await b.sync.resolve(image);
      await b.store.dropCached(image);
      // Emptied when the cloud is about to send it, folders and all.
      cloud.beforeDownload = (_) async {
        if (b.store.cacheDir.existsSync()) b.store.cacheDir.deleteSync(recursive: true);
      };
      final shown = await b.sync.resolve(image);
      expect(shown?.path, b.store.cachedFile(image).path);
      expect(shown?.existsSync(), isTrue);
      expect(b.files, {'cache/images/${image.name}'}, reason: 'nothing of the download stays in the work folder');
    });

    test('nobody looked at it for long, or it was imported: gone at once', () async {
      await a.put(png);
      await a.store.markUnseen(png);
      await a.put(image);
      await a.write('圖', bodyOf([embed(image, png)]));
      await both(media: true);
      expect(a.files, {'cache/images/${image.name}'});
    });

    for (final (why, break_) in [
      ('the cloud tells no MD5', (FakeCloud c) => c.tellsNoMd5 = true),
      ('it arrived damaged', (FakeCloud c) => c.corruptUploads = true),
    ]) {
      test('kept on the phone when $why', () async {
        break_(cloud);
        await a.put(image);
        await a.write('圖', bodyOf([embed(image)]));
        await a.sync.setNotesOn(true, media: true);
        await a.later(const Duration(days: 30));
        await a.sync.syncNow();
        expect(a.files, {'files/images/${image.name}'});
        cloud
          ..tellsNoMd5 = false
          ..corruptUploads = false;
        await a.sync.syncNow();
        expect(a.files, isEmpty);
        expect(cloud.files.values.where((f) => f.name == image.name).single.bytes, utf8.encode('content of ${image.name}'));
      });
    }

    test('due, but the cloud\'s file of that name is another one: it is the last copy, and goes up again', () async {
      await a.put(image);
      await a.write('圖', bodyOf([embed(image)]));
      await both(media: true);
      expect(a.files, {'cache/images/${image.name}'});
      cloud.files.values.singleWhere((f) => f.name == image.name).bytes = utf8.encode('another file');
      await a.later(const Duration(days: 8));
      await a.sync.syncNow();
      expect(await a.content(image), 'content of ${image.name}');
      expect(cloud.files.values.where((f) => f.name == image.name).map((f) => utf8.decode(f.bytes)),
          contains('content of ${image.name}'));
    });

    test('the phone\'s own file and the cloud\'s of that name differ: the phone\'s goes up again', () async {
      cloud.tellsNoMd5 = true;
      await a.put(image);
      await a.write('圖', bodyOf([embed(image)]));
      await a.sync.setNotesOn(true, media: true);
      expect(a.files, {'files/images/${image.name}'});
      cloud.files.values.singleWhere((f) => f.name == image.name).bytes = utf8.encode('another file');
      cloud.tellsNoMd5 = false;
      await a.sync.syncNow();
      expect(cloud.files.values.where((f) => f.name == image.name).map((f) => utf8.decode(f.bytes)),
          contains('content of ${image.name}'));
      await a.sync.syncNow();
      expect(a.files, {'cache/images/${image.name}'}, reason: 'given up once the cloud has it');
      expect(await a.content(image), 'content of ${image.name}');
    });

    test('the folders are looked up once, not on every pass that uploads; again once one is in the trash', () async {
      await a.put(image);
      await a.write('一', bodyOf([embed(image)]));
      await a.sync.setNotesOn(true, media: true);
      final first = cloud.folderLookups;
      final second = MediaFile(uid(20), MediaKind.image, 'jpg', bytes: 5);
      final third = MediaFile(uid(21), MediaKind.image, 'jpg', bytes: 5);
      await a.put(second);
      await a.write('二', bodyOf([embed(second)]));
      await a.sync.syncNow();
      expect(cloud.folderLookups, first, reason: 'the same folder');
      cloud.trashedFolders.add('folder:全知筆記/圖片');
      await a.put(third);
      await a.write('三', bodyOf([embed(third)]));
      await a.sync.syncNow();
      await a.sync.syncNow();
      expect(cloud.folders, contains('folder:全知筆記/圖片 (new)'));
    });

    test('the folder put in the trash: the user is told until they take it out, a pass into a new folder or not', () async {
      await a.put(image);
      await a.write('一', bodyOf([embed(image)]));
      await a.sync.setNotesOn(true, media: true);
      cloud.trashedFolders.add('folder:全知筆記/圖片');
      final second = MediaFile(uid(23), MediaKind.image, 'jpg', bytes: 5);
      await a.put(second);
      await a.write('二', bodyOf([embed(second)]));
      await a.sync.syncNow();
      expect(await a.store.getSetting(SyncKeys.folderTrashed), isNotNull);
      await a.sync.syncNow(); // into a new folder this time, and it succeeds
      expect(a.sync.state, SyncState.ok);
      expect(await a.store.getSetting(SyncKeys.folderTrashed), isNotNull, reason: 'the old folder is still in the trash');
      cloud.trashedFolders.remove('folder:全知筆記/圖片'); // the user took it out
      await a.sync.syncNow();
      expect(await a.store.getSetting(SyncKeys.folderTrashed), isNull);
    });

    test('the folder put in the trash between passes, six images going up at once: no new folder in that pass', () async {
      await a.put(image);
      await a.write('一', bodyOf([embed(image)]));
      await a.sync.setNotesOn(true, media: true);
      cloud.trashedFolders.add('folder:全知筆記/圖片');
      final more = [for (var i = 0; i < 6; i++) MediaFile(uid(30 + i), MediaKind.image, 'jpg', bytes: 5)];
      for (final f in more) {
        await a.put(f);
      }
      await a.write('六張', bodyOf([for (final f in more) embed(f)]));
      // The first one finds the folder in the trash; the others look for the folder only after that.
      var first = true;
      cloud.beforeFind = (name) async {
        if (first) {
          first = false;
          return;
        }
        await Future<void>.delayed(const Duration(milliseconds: 50));
      };
      await a.sync.syncNow();
      cloud.beforeFind = null;
      expect(a.sync.lastError, contains('垃圾桶'));
      expect(cloud.folders.where((f) => f.endsWith('(new)')), isEmpty, reason: 'the user decides first');
    });

    test('a remembered folder deleted for good meanwhile: looked up again in the same pass, which goes on', () async {
      await a.put(image);
      await a.write('一', bodyOf([embed(image)]));
      await a.sync.setNotesOn(true, media: true);
      cloud.deletedFolders.add('folder:全知筆記/圖片');
      final second = MediaFile(uid(22), MediaKind.image, 'jpg', bytes: 5);
      await a.put(second);
      await a.write('二', bodyOf([embed(second)]));
      await a.sync.syncNow();
      expect(a.sync.state, SyncState.ok);
      expect(cloud.files.values.singleWhere((f) => f.name == second.name).folder, 'folder:全知筆記/圖片 (new)');
    });

    test('due, but the cloud lost it: it is the last copy, and goes up again', () async {
      await a.put(image);
      await a.write('圖', bodyOf([embed(image)]));
      await a.sync.setNotesOn(true, media: true);
      cloud.files.removeWhere((_, f) => f.name == image.name);
      await a.later(const Duration(days: 8));
      await a.sync.syncNow();
      expect(cloud.files.values.where((f) => f.name == image.name), hasLength(1));
      expect(await b.sync.setNotesOn(true).then((_) => b.content(image)), isNotNull);
    });

    test('due, but the cloud can not be asked: kept', () async {
      await a.put(image);
      await a.write('圖', bodyOf([embed(image)]));
      await a.sync.setNotesOn(true, media: true);
      await a.later(const Duration(days: 8));
      cloud.offline = true;
      await a.sync.syncNow();
      expect(a.files, hasLength(1));
      cloud.offline = false;
      await a.sync.syncNow();
      expect(a.files, isEmpty);
    });

    test('one refused file keeps the others from nothing', () async {
      await a.put(image);
      await a.put(png);
      await a.write('圖', bodyOf([embed(image, png)]));
      cloud.beforeUpload = (name) async {
        if (name == image.name) throw const CloudError('other', 'no');
      };
      await a.sync.setNotesOn(true, media: true);
      cloud.beforeUpload = null;
      await a.sync.syncNow();
      expect(a.files.every((f) => f.startsWith('cache/')), isTrue);
    });

    test('only on Wi‑Fi when asked', () async {
      await a.put(image);
      await a.write('圖', bodyOf([embed(image)]));
      await a.store.setSetting(SyncKeys.mediaWifiOnly, '1');
      a.onWifi = false;
      await a.sync.setNotesOn(true, media: true);
      expect(a.sync.heldForWifi, 1);
      a.onWifi = true;
      await a.sync.syncNow();
      expect(a.sync.heldForWifi, 0);
      expect(a.files, {'cache/images/${image.name}'});
    });

    test('a broken-off, damaged or timed-out download leaves nothing and says why', () async {
      await a.put(image);
      await a.write('圖', bodyOf([embed(image)]));
      await both(media: true);
      cloud.failDownloadsHalfway = true;
      expect(await b.content(image), isNull);
      expect(b.sync.notHad[image.id], Fetched.unreachable);
      cloud.failDownloadsHalfway = false;
      expect(b.files, isEmpty);
      final good = cloud.files.values.singleWhere((f) => f.name == image.name);
      final bytes = good.bytes;
      cloud.beforeDownload = (_) async => good.bytes = [1, 2, 3];
      cloud.tellsMd5 = {image.name: cloudFile(image).md5!};
      expect(await b.content(image), isNull);
      expect(b.files, isEmpty);
      cloud
        ..beforeDownload = null
        ..tellsMd5 = {};
      good.bytes = bytes;
      expect(await b.content(image), isNotNull);
    });
  });

  group('turning the files switch off', () {
    setUp(() async {
      await a.put(image);
      await a.put(gif);
      await a.put(cover);
      await a.write('圖', bodyOf([embed(image), embed(gif, cover)]));
      await both(media: true);
    });

    test('brings everything back, other phones’ files too', () async {
      expect(await b.sync.bytesToBringBack(), greaterThan(0));
      expect(await b.sync.setMediaOn(false), 0);
      expect(b.files, {'files/images/${image.name}', 'files/animations/${gif.name}', 'files/images/${cover.name}'});
      expect(await b.sync.mediaOn, isFalse);
      await b.sync.syncNow();
      await b.store.cleanupMedia();
      expect(b.files, hasLength(3));
      await b.sync.setMediaOn(true);
      expect(b.files, isEmpty);
    });

    test('no room: says so, clears what it brought, stays on, touches nothing in the cloud', () async {
      final before = cloud.files.length;
      var n = 0;
      cloud.beforeDownload = (_) async {
        if (++n == 3) throw const FileSystemException('full', '', OSError('No space left on device', 28));
      };
      await expectLater(b.sync.setMediaOn(false),
          throwsA(isA<SyncProblem>().having((e) => e.message, 'message', allOf(contains('空間不足'), contains('清掉')))));
      cloud.beforeDownload = null;
      await b.sync.whenIdle();
      expect(b.files, isEmpty);
      expect(await b.sync.mediaOn, isTrue);
      expect(cloud.files.length, before);
      expect(cloud.trashed, isEmpty);
      // A row with neither a phone nor a cloud copy would say that the file is nowhere, and changing the
      // account would no longer be held back for it.
      expect([for (final r in await b.store.mediaRows()) if (!r.hasLocal && r.cloudFileId == null) r.id], isEmpty);
      expect(await b.content(gif), isNotNull);
    });

    test('no network: what is back stays for the next try', () async {
      var n = 0;
      cloud.beforeDownload = (_) async {
        if (++n == 3) throw const CloudError('network', 'no');
      };
      await expectLater(b.sync.setMediaOn(false), throwsA(isA<CloudError>()));
      cloud.beforeDownload = null;
      await b.sync.syncNow();
      expect(b.files, hasLength(2));
      expect(await b.sync.setMediaOn(false), 0);
      expect(b.files, hasLength(3));
    });

    test('the cloud lost one: the rest comes back and it says how many', () async {
      cloud.files.removeWhere((_, f) => f.name == gif.name);
      expect(await b.sync.setMediaOn(false), 1);
      expect(b.files, hasLength(2));
    });

    test('a pass asked for meanwhile waits', () async {
      final gate = Completer<void>();
      cloud.beforeDownload = (_) => gate.future;
      final off = b.sync.setMediaOn(false);
      await pumpEventQueue();
      await b.sync.syncNow();
      gate.complete();
      expect(await off, 0);
      await b.sync.whenIdle();
      expect(b.files, hasLength(3));
    });
  });

  group('once a day, in step with the notes', () {
    late Note n;
    setUp(() async {
      await a.put(image);
      n = await a.write('圖', bodyOf([embed(image)]));
      await both(media: true);
    });

    test('any phone clears what no note uses, into the trash', () async {
      await b.store.deleteForGood([n.id]);
      await cloudOlder();
      await nextDay();
      await b.sync.syncNow();
      expect(cloud.trashed, {cloudFile(image).id});
      expect(cloud.files.values.any((f) => f.name == image.name), isTrue, reason: 'not deleted for good');
    });

    test('once a day by itself, at once when the user syncs by hand; what protects the files stays', () async {
      cloud.trashed.add(cloudFile(image).id); // By the user, in the Drive.
      await b.sync.syncNow();
      expect(cloud.trashed, isNotEmpty, reason: 'compared today already');
      await b.sync.syncNow(interactive: true);
      expect(cloud.trashed, isEmpty);

      await b.store.deleteForGood([n.id]);
      await b.sync.syncNow(interactive: true);
      expect(cloud.trashed, isEmpty, reason: 'uploaded less than a week ago');
      await cloudOlder();
      await b.sync.syncNow();
      expect(cloud.trashed, isEmpty);
      await b.sync.syncNow(interactive: true);
      expect(cloud.trashed, {cloudFile(image).id});
    });

    test('what the user takes out of the trash is left alone, by every phone, until a note used it again', () async {
      await b.store.deleteForGood([n.id]);
      await cloudOlder();
      await b.sync.syncNow(interactive: true);
      expect(cloud.trashed, {cloudFile(image).id});
      cloud.trashed.clear(); // By the user, in the Drive.
      for (final phone in [a, b]) {
        await phone.sync.syncNow(interactive: true);
        expect(cloud.trashed, isEmpty);
      }
      final again = await a.write('又用到', bodyOf([embed(image)]));
      await a.sync.syncNow(interactive: true);
      await a.store.deleteForGood([again.id]);
      await a.sync.syncNow(interactive: true);
      expect(cloud.trashed, {cloudFile(image).id});
    });

    test('a file uploaded lately waits: its note may not have arrived', () async {
      await b.store.deleteForGood([n.id]);
      await nextDay();
      await b.sync.syncNow();
      expect(cloud.trashed, isEmpty);
    });

    test('the trash, a draft and another note count as using it', () async {
      await cloudOlder();
      await b.store.trashNotes([n.id]);
      await nextDay();
      await b.sync.syncNow();
      expect(cloud.trashed, isEmpty);
      await b.store.saveDraft(key: 'new:1', notebookId: 'default', title: '', body: bodyOf([embed(image)]));
      await b.store.deleteForGood([n.id]);
      await nextDay();
      await b.sync.syncNow();
      expect(cloud.trashed, isEmpty);
    });

    test('used but in the trash: out again; used and gone: up again from the phone that has it', () async {
      cloud.trashed.add(cloudFile(image).id);
      await nextDay();
      await b.sync.syncNow();
      expect(cloud.trashed, isEmpty);
      cloud.files.removeWhere((_, f) => f.name == image.name);
      await nextDay();
      await b.sync.syncNow();
      expect(await b.store.getSetting(SyncKeys.mediaLost), '1');
      await a.sync.syncNow();
      expect(cloud.files.values.where((f) => f.name == image.name), hasLength(1));
      await nextDay();
      await b.sync.syncNow();
      expect(await b.store.getSetting(SyncKeys.mediaLost), isNull);
    });

    test('the whole folder in the trash: the user is told', () async {
      cloud.trashedFolders.add('folder:全知筆記/圖片');
      await nextDay();
      await b.sync.syncNow();
      expect(b.sync.lastError, contains('垃圾桶'));
      expect(await b.store.getSetting(SyncKeys.folderTrashed), isNotNull, reason: 'told until it is out of the trash');
    });

    test('never with the notes switch off or another account', () async {
      await b.store.deleteForGood([n.id]);
      await cloudOlder();
      await nextDay();
      await b.store.setSetting(SyncKeys.account, 'other');
      await b.sync.syncNow();
      await b.store.setSetting(SyncKeys.account, 'u1');
      await b.store.setSetting(SyncKeys.notes, null);
      await b.sync.syncNow();
      expect(cloud.trashed, isEmpty);
    });

    test('never while a note holds something unknown', () async {
      await b.store.deleteForGood([n.id]);
      await b.write('新', bodyOf([{'note_table': 'x'}]));
      await cloudOlder();
      await nextDay();
      await b.sync.syncNow();
      expect(cloud.trashed, isEmpty);
    });

    test('exports and other files are left alone, and it runs once a day', () async {
      cloud.files['e'] = FakeEntry('全知筆記_匯出_1.akn', [1], {}, appData: false)..createdAt = DateTime(2020);
      cloud.files['p'] = FakeEntry('photo.jpg', [1], {}, appData: false)..createdAt = DateTime(2020);
      await nextDay();
      await b.sync.syncNow();
      expect(cloud.trashed, isEmpty);
      await b.store.deleteForGood([n.id]);
      await cloudOlder();
      await b.sync.syncNow();
      expect(cloud.trashed, isEmpty);
    });

    test('a conflict copy keeps the files of both versions', () async {
      await a.put(png);
      await a.write('圖', bodyOf([embed(image, png)]), n);
      await b.write('圖', textBody('沒有圖了'), (await b.store.byId(n.id))!);
      await settle();
      await cloudOlder();
      await nextDay();
      await settle();
      expect(cloud.trashed, isEmpty);
      expect(await b.content(png), isNotNull);
      expect((await a.notes(NoteFilter(media: {MediaKind.image}))), hasLength(1));
    });
  });

  test('cleaning up on return leaves files that are in use', () async {
    await a.put(image);
    await a.write('圖', bodyOf([embed(image)]));
    await a.later(Timing.cacheKeep * 2);
    await a.store.cleanupMedia(onlyOld: true);
    expect(a.files, hasLength(1));
  });
}

/// An account that can be changed under the sync, as choosing another Google account does.
class _Switching extends AuthService {
  _Switching(super.storage);

  SignedInUser? who;

  @override
  SignedInUser? get user => who ?? super.user;
}
