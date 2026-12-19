import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:all_know_note/data/store.dart';
import 'package:all_know_note/domain/note.dart';
import 'package:all_know_note/domain/note_filter.dart';
import 'package:all_know_note/services/account_wipe.dart';
import 'package:all_know_note/services/auth_service.dart';
import 'package:all_know_note/services/daily_check.dart';
import 'package:all_know_note/services/sync_engine.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:google_sign_in_platform_interface/google_sign_in_platform_interface.dart';

import 'fake_cloud.dart';
import 'phone.dart';

/// 主動登出：先登出、後只刪本機（AccountWipe）。雲端一個檔案都不能動。
void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late FakeCloud cloud;
  late Phone a;
  late Directory noBackup;

  final image = MediaFile('11111111-1111-4111-8111-111111111111', MediaKind.image, 'jpg');
  final held = MediaFile('22222222-2222-4222-8222-222222222222', MediaKind.image, 'jpg');
  String withImage(MediaFile f, String text) =>
      bodyOf([text, {NoteBody.imageType: ImageRef(f.id, 1, 1).encode()}]);

  setUp(() async {
    GoogleSignInPlatform.instance = FakeGoogle();
    cloud = FakeCloud();
    a = await Phone.create(cloud);
    noBackup = Directory.systemTemp.createTempSync('akn_wipe_');
  });

  tearDown(() async {
    await a.dispose();
    if (noBackup.existsSync()) noBackup.deleteSync(recursive: true);
  });

  AccountWipe wipeOf(Phone p) => AccountWipe(store: p.store, auth: p.auth, sync: p.sync, noBackupDir: noBackup.path);

  /// A phone with two notes, one with a picture, notes and files in the cloud, and the things signing out
  /// takes and keeps.
  Future<void> inCloud() async {
    await a.store.setSetting(Keys.userName, '小明');
    await a.write('第一則', textBody('文字'));
    await a.put(image);
    await a.write('有圖', withImage(image, '圖'));
    await a.sync.setNotesOn(true, media: true);
    expect(a.sync.state, SyncState.ok);
    await a.store.setSetting(Keys.theme, 'dark');
    await a.store.setSetting(CheckKeys.forceMin, '0.1.0');
    await a.store.setSetting(Keys.dataOwner, 'u1');
    await a.store.noteServerTime(DateTime.now());
    await Directory('${noBackup.path}/feedback_queue').create();
    await File('${noBackup.path}/feedback_queue/x.json').writeAsString('{}');
    // What another account's Drive had, kept for coming back to it.
    await Directory('${a.dir.path}/files/cloud_versions').create(recursive: true);
    await File('${a.dir.path}/files/cloud_versions/u9.json').writeAsString('{}');
  }

  Future<void> expectEmpty(Phone p) async {
    expect(await p.notes(), isEmpty);
    expect([for (final b in await p.store.db.select(p.store.db.notebooks).get()) (b.id, b.rev)], [(Store.firstNotebook, '')],
        reason: 'only the first notebook, as on a new phone: never sent unless changed');
    expect(await p.store.mediaRows(), isEmpty);
    expect(await p.store.drafts(), isEmpty);
    final s = await p.store.allSettings();
    expect(s.keys.toSet(), {Keys.theme, CheckKeys.forceMin}, reason: 'only what is the phone\'s stays');
    expect(p.files.where((f) => !f.startsWith('files/db')), isEmpty,
        reason: 'pictures, cache, cloud versions and the server clock are gone');
    expect(Directory('${noBackup.path}/feedback_queue').existsSync(), isFalse);
    expect(p.auth.user, isNull);
  }

  // What keeps a sync from the cloud while deleting (the engine held, Keys.clearing) is tested apart, with
  // passes able to run signed out: account_wipe_hold_test.dart.
  test('先登出、後刪除：本機全清，雲端一個檔案都沒有被刪或丟進垃圾桶', () async {
    await inCloud();
    final before = cloud.snapshot;
    expect(before.length, greaterThanOrEqualTo(4), reason: 'two notes, the profile, the picture');
    final wipe = wipeOf(a);
    wipe.afterTables = () async {
      expect(await a.notes(), isEmpty);
      expect(await a.store.getSetting(SyncKeys.notes), isNull, reason: 'signed out and sync off before deleting');
      expect(a.auth.user, isNull);
    };
    await wipe.signOutAndWipe();
    await expectEmpty(a);
    expect(cloud.snapshot, before);
  });

  test('先後順序：先登出（帳號、同步開關）才刪第一筆', () async {
    await inCloud();
    final before = cloud.snapshot;
    final events = <String>[];
    a.auth.addListener(() {
      if (a.auth.user == null && !events.contains('signed out')) events.add('signed out');
    });
    final watching = a.store.watchNotes(const NoteFilter()).listen((notes) {
      if (notes.isEmpty && !events.contains('first deletion')) events.add('first deletion');
    });
    addTearDown(watching.cancel);
    final wipe = wipeOf(a);
    await wipe.signOutAndWipe();
    expect(events, ['signed out', 'first deletion']);
    expect(a.files.where((f) => f.contains(image.id)), isEmpty);
    expect(cloud.snapshot, before);
  });

  test('登出時有一輪正在上傳：等它傳完才登出、清除；雲端拿到的是完整的檔案，什麼都沒被刪', () async {
    await inCloud();
    final late = MediaFile('33333333-3333-4333-8333-333333333333', MediaKind.image, 'jpg');
    await a.put(late, 'the late one');
    await a.write('最後一則', withImage(late, '圖'));
    final uploading = Completer<void>(), started = Completer<void>();
    cloud.beforeUpload = (name) {
      if (!started.isCompleted) started.complete();
      return uploading.future;
    };
    final pass = a.sync.syncNow();
    await started.future;
    var wiped = false;
    final wiping = wipeOf(a).signOutAndWipe().then((_) => wiped = true);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect((wiped, a.auth.user != null, (await a.notes()).length), (false, true, 3), reason: 'waits for the pass');
    uploading.complete();
    await pass;
    await wiping;
    await expectEmpty(a);
    final up = cloud.files.values.where((f) => f.name == late.name).single;
    expect(String.fromCharCodes(up.bytes), 'the late one');
    expect(cloud.files.values.where((f) => f.name.startsWith('akn_note_')), hasLength(3));
    expect(cloud.trashed, isEmpty);
  });

  test('清除開始時正在下載的圖片：下載完也不會留在手機上', () async {
    await inCloud();
    // The picture went up and the phone's own copy was given up: showing it downloads it.
    await a.later(const Duration(days: 8));
    await a.sync.syncNow();
    expect(await a.store.mediaFile(image).exists(), isFalse);
    expect(await a.store.cachedFile(image).exists(), isFalse);
    final downloading = Completer<void>(), started = Completer<void>();
    cloud.beforeDownload = (_) {
      started.complete();
      return downloading.future;
    };
    final shown = a.sync.resolve(image);
    await started.future;
    await wipeOf(a).signOutAndWipe();
    downloading.complete();
    expect(await shown, isNull);
    expect(a.files.where((f) => f.contains(image.id)), isEmpty);
  });

  test('真正清除前再看一次：登入已過期、或要強制更新，就不登出也不刪', () async {
    await inCloud();
    a.auth.exchange = (_) async => throw const SessionRefused();
    expect(a.auth.state, AuthState.sessionExpired);
    await expectLater(wipeOf(a).signOutAndWipe(), throwsA(isA<SignOutChanged>()));
    expect((a.auth.user != null, (await a.notes()).length), (true, 2));

    a.auth.exchange = null;
    await a.store.setSetting(CheckKeys.forceMin, '9.0.0');
    final wipe = AccountWipe(
        store: a.store, auth: a.auth, sync: a.sync, noBackupDir: noBackup.path, appVersion: () => '1.0.0');
    await expectLater(wipe.signOutAndWipe(), throwsA(isA<SignOutChanged>()));
    expect((a.auth.user != null, (await a.notes()).length), (true, 2));
    expect(await a.store.getSetting(AccountWipe.pendingKey), isNull);
  });

  test('有「正在清除」的記號時，同步一輪都不跑', () async {
    await inCloud();
    await a.store.setSetting(AccountWipe.pendingKey, '1');
    final calls = cloud.calls;
    await a.sync.syncNow(interactive: true);
    expect(cloud.calls, calls);
  });

  test('同一個帳號再登入、從雲端取回：全部拿回，圖片也看得到', () async {
    await inCloud();
    await wipeOf(a).signOutAndWipe();
    final before = cloud.snapshot;
    // Signed in again with the same account, on the same phone.
    final auth = AuthService(MemoryStorage()..values['auth_user'] = jsonEncode({'sub': 'u1', 'email': 'u1@example.com'}));
    await auth.init();
    final sync = SyncEngine(store: a.store, auth: auth, cloud: ({required interactive}) => cloud);
    addTearDown(sync.dispose);
    await sync.setNotesOn(true, media: true);
    expect(sync.state, SyncState.ok);
    expect(await a.titles(), ['有圖', '第一則']);
    expect(await a.store.getSetting(Keys.userName), '小明');
    expect(await (await sync.resolve(image))?.readAsString(), 'content of ${image.name}');
    expect(cloud.snapshot, before, reason: 'getting it back takes nothing away from the cloud');
  });

  test('刪到一半被關掉：下次開 App 先確認已登出、同步已關，再刪完', () async {
    await inCloud();
    final before = cloud.snapshot;
    final wipe = wipeOf(a)..afterTables = () async => throw const FileSystemException('closed');
    await expectLater(wipe.signOutAndWipe(), throwsA(isA<FileSystemException>()));
    expect(await a.store.getSetting(AccountWipe.pendingKey), '1');
    expect(a.files.where((f) => f.contains(image.name)), isNotEmpty, reason: 'the files weren\'t reached');
    // The next start: a new sign-in service over the same storage, no sync yet.
    final auth = AuthService(MemoryStorage());
    await auth.init();
    expect(await AccountWipe(store: a.store, auth: auth, noBackupDir: noBackup.path).finishIfCut(), isTrue);
    await expectEmpty(a);
    expect(await a.store.getSetting(AccountWipe.pendingKey), isNull);
    expect(cloud.snapshot, before);
  });

  test('開 App 時有「正在清除」卻還是登入、同步還開著綁著：先登出（同一個交易拿掉帳號、通行證、同步開關與綁定），再刪完，記號不丟', () async {
    await inCloud();
    final before = cloud.snapshot;
    await a.store.setSetting(AccountWipe.pendingKey, '1');
    final events = <String>[];
    a.auth.addListener(() {
      if (a.auth.user == null && !events.contains('signed out')) events.add('signed out');
    });
    final watching = a.store.watchNotes(const NoteFilter()).listen((notes) {
      if (notes.isEmpty && !events.contains('first deletion')) events.add('first deletion');
    });
    addTearDown(watching.cancel);
    final wipe = AccountWipe(store: a.store, auth: a.auth, noBackupDir: noBackup.path)
      ..afterTables = () async {
        expect(await a.store.getSetting(SyncKeys.notes), isNull);
        expect(await a.store.getSetting(SyncKeys.account), isNull);
        expect(await a.store.getSetting(AccountWipe.pendingKey), '1', reason: 'the mark stays until it is done');
      };
    expect(await wipe.finishIfCut(), isTrue);
    expect(events, ['signed out', 'first deletion']);
    await expectEmpty(a);
    expect(await a.store.getSetting(AccountWipe.pendingKey), isNull);
    expect(cloud.snapshot, before);
  });

  test('開 App 時有「正在清除」、已登出但同步還綁著帳號：一樣先拿掉綁定再刪完', () async {
    await inCloud();
    await a.auth.signOut();
    await a.store.setSetting(AccountWipe.pendingKey, '1');
    final auth = AuthService(MemoryStorage());
    await auth.init();
    expect(await AccountWipe(store: a.store, auth: auth, noBackupDir: noBackup.path).finishIfCut(), isTrue);
    await expectEmpty(a);
  });

  test('「只在 Wi‑Fi 上傳圖片與影片」是這支手機的網路設定：刪完還在', () async {
    await inCloud();
    await a.store.setSetting(SyncKeys.mediaWifiOnly, '1');
    await wipeOf(a).signOutAndWipe();
    expect(await a.store.getSetting(SyncKeys.mediaWifiOnly), '1');
  });

  test('一開始登出就全部停住：等正在跑的那一輪時，排在它後面的同步、重試都不會再開始', () async {
    await inCloud();
    await a.write('之後寫的');
    final gate = Completer<void>(), started = Completer<void>();
    cloud.beforeList = () {
      if (!started.isCompleted) started.complete();
      return gate.future;
    };
    final pass = a.sync.syncNow();
    await started.future;
    cloud.beforeList = null;
    // Asked for while that pass runs: it would run right after it.
    await a.sync.syncNow();
    final wiping = wipeOf(a).signOutAndWipe();
    // Asked for while the sign-out waits for the pass (returning to the app, the retry, Wi‑Fi).
    await a.sync.syncNow();
    final listings = cloud.listings;
    gate.complete();
    await pass;
    await wiping;
    expect(cloud.listings, listings, reason: 'no pass after the one under way');
    await expectEmpty(a);
  });

  test('握住同步的那一刻沒有空檔：前一輪剛結束、緊接著來的同步要等清除做完', () async {
    await inCloud();
    await a.write('之後寫的');
    final gate = Completer<void>(), started = Completer<void>();
    cloud.beforeList = () {
      if (!started.isCompleted) started.complete();
      return gate.future;
    };
    final pass = a.sync.syncNow();
    await started.future;
    cloud.beforeList = null;
    // As the running pass lets go of the engine, a pass is asked for right behind it (one microtask
    // later): it must not slip in before the sign-out has taken the engine.
    var asked = false, callsThen = -1;
    void askRightAfter() {
      if (asked || a.sync.busy) return;
      asked = true;
      callsThen = cloud.calls;
      scheduleMicrotask(() => unawaited(a.sync.syncNow()));
    }

    a.sync.addListener(askRightAfter);
    var during = -1;
    final wipe = wipeOf(a)
      ..afterTables = () async {
        final calls = cloud.calls;
        await Future<void>.delayed(const Duration(milliseconds: 50));
        during = cloud.calls - calls;
      };
    final wiping = wipe.signOutAndWipe();
    gate.complete();
    await pass;
    await wiping;
    a.sync.removeListener(askRightAfter);
    expect(asked, isTrue);
    expect(during, 0, reason: 'no pass ran while the tables were empty');
    expect(cloud.calls, callsThen, reason: 'the pass asked for right behind the other never ran');
    await expectEmpty(a);
  });

  test('沒有「正在清除」：開 App 什麼都不做', () async {
    await inCloud();
    expect(await AccountWipe(store: a.store, auth: a.auth, noBackupDir: noBackup.path).finishIfCut(), isFalse);
    expect(await a.titles(), ['有圖', '第一則']);
    expect(a.auth.user, isNotNull);
  });

  test('正在同步時登出：等那一輪做完才開始，不會在它中途刪', () async {
    await inCloud();
    await a.write('之後寫的');
    final gate = Completer<void>();
    cloud.beforeList = () => gate.future;
    final pass = a.sync.syncNow();
    var wiped = false;
    final wiping = wipeOf(a).signOutAndWipe().then((_) => wiped = true);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(wiped, isFalse);
    expect(await a.notes(), hasLength(3), reason: 'nothing is deleted while the pass runs');
    gate.complete();
    cloud.beforeList = null;
    await pass;
    await wiping;
    await expectEmpty(a);
  });

  group('登出前檢查只在這支手機上的東西', () {
    test('全部在雲端：沒有', () async {
      await inCloud();
      final left = await a.sync.beforeSignOut();
      expect(left.nothing, isTrue);
    });

    test('只在 Wi‑Fi 上傳而暫緩的圖片、草稿、沒送出的修改都算；同步失敗也算', () async {
      await inCloud();
      await a.store.setSetting(SyncKeys.mediaWifiOnly, '1');
      a.onWifi = false;
      await a.put(held);
      await a.write('等 Wi‑Fi', withImage(held, '圖'));
      await a.store.saveDraft(key: Store.newDraftKey(), notebookId: await a.store.defaultNotebook(), title: '草稿', body: textBody('x'));
      var left = await a.sync.beforeSignOut();
      expect((left.notes, left.files, left.drafts, left.unsure), (0, 1, 1, null));

      cloud.offline = true;
      await a.write('沒網路時寫的');
      left = await a.sync.beforeSignOut();
      expect(left.unsure, isNotNull);
      expect(left.notes, 1);
      expect(left.nothing, isFalse);
    });

    test('筆記同步開、圖片沒開：筆記用到的圖片全部只在手機上', () async {
      await a.write('第一則');
      await a.put(image);
      await a.write('有圖', withImage(image, '圖'));
      await a.sync.setNotesOn(true);
      final left = await a.sync.beforeSignOut();
      expect((left.notes, left.files, left.unsure), (0, 1, null));
    });

    test('手機只有暫存、雲端那份已經不是這個檔案的圖片：算只在手機上（資料表說雲端有不算數）', () async {
      await inCloud();
      // Looked at lately: a cached copy only.
      await a.sync.resolve(image);
      expect(await a.store.cachedFilesInUse(), hasLength(1));
      expect((await a.store.mediaRow(image.id))?.cloudFileId, isNotNull);
      cloud.tellsMd5[image.name] = 'not-this-one';
      final left = await a.sync.beforeSignOut();
      expect((left.files, left.unsure), (1, null));
    });

    test('答應之後又多了只在手機上的東西：不登出、不刪', () async {
      await inCloud();
      final shown = await a.sync.beforeSignOut();
      cloud.offline = true;
      await a.write('剛剛寫的');
      await expectLater(wipeOf(a).signOutAndWipe(shown: shown), throwsA(isA<SignOutChanged>()));
      expect(a.auth.user, isNotNull);
      expect(await a.notes(), hasLength(3));
    });
  });

  test('保留清單裡的設定都是這支手機的，不是帳號的', () {
    for (final k in [Keys.userName, Keys.defaultNotebook, Keys.dataOwner, Keys.dataOwnerEmail, SyncKeys.account,
      SyncKeys.notes, SyncKeys.media, SyncKeys.lastOk, AuthService.userKey, CheckKeys.checksLeft]) {
      expect(AccountWipe.keptSettings, isNot(contains(k)), reason: k);
    }
  });
}
