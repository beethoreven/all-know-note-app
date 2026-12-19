import 'package:all_know_note/data/store.dart';
import 'package:all_know_note/domain/note.dart';
import 'package:all_know_note/services/auth_service.dart';
import 'package:all_know_note/services/export_service.dart';
import 'package:all_know_note/services/sync_engine.dart';
import 'package:all_know_note/state/providers.dart';
import 'package:all_know_note/ui/shell.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_sign_in_platform_interface/google_sign_in_platform_interface.dart';

import '../services/fake_cloud.dart';
import 'helpers.dart';

/// 主動登出與換帳號。設定的名稱寫成字串，讓這些測試在沒有這些功能的版本上是「失敗」而不是編譯不過。
void main() {
  setUpUi();

  const me = (sub: 'u1', email: 'me@example.com');
  const other = (sub: 'u2', email: 'other@example.com');

  Future<String?> setting(WidgetTester tester, Store store, String key) =>
      tester.runAsync(() => store.getSetting(key)).then((v) => v);

  Future<List<String>> titles(WidgetTester tester, Store store) async =>
      [for (final n in await notesIn(tester, store)) n.heading]..sort();

  /// The sign-in of u1 has expired: the backend is set and there is no pass.
  Future<void> expire(WidgetTester tester) async {
    final auth = read<AuthService>(tester, authServiceProvider);
    auth.exchange = (_) async => throw const SessionRefused();
    await tester.runAsync(() => auth.invalidateBackendToken());
    await settle(tester);
    expect(auth.state, AuthState.sessionExpired);
  }

  /// Taps what deletes and signs out, and waits until it has all been done: the first-launch page is there
  /// as soon as the tables are emptied, before the files are deleted; the dialog that says it is under way
  /// goes last.
  Future<void> wipeBy(WidgetTester tester, Object what) async {
    await tap(tester, what);
    bool done() =>
        find.textContaining('正在登出並刪除手機上的資料').evaluate().isEmpty && find.text('設定名字').evaluate().isNotEmpty;
    for (var i = 0; i < 40 && !done(); i++) {
      await settle(tester);
    }
    expect(done(), isTrue);
  }

  const notCleared = '已經登出，但這支手機上的資料還沒刪除完。刪除完之後才能繼續使用。';

  Future<void> signOutTapped(WidgetTester tester) async {
    await tap(tester, find.byType(CircleAvatar));
    await tap(tester, '登出');
  }

  group('誰的資料', () {
    appTest('資料屬於 A，用 B 登入：不讓登入、不記住 B、Google 登出、資料還在、說明要怎麼換', (tester) async {
      final google = SigningGoogle(other);
      GoogleSignInPlatform.instance = google;
      final store = await pumpApp(tester,
          settings: {'data_owner': me.sub, 'data_owner_email': me.email}, before: (s) => addNote(s, '我的筆記'));
      await tap(tester, find.byTooltip('用 Google 帳號登入'));
      expect(find.text('這支手機上的資料屬於 me@example.com。要換帳號，請先用原本的帳號登入，再登出。'), findsOneWidget);
      expect(await setting(tester, store, 'auth_user'), isNull);
      expect(read<AuthService>(tester, authServiceProvider).user, isNull);
      expect(google.signOuts, 1, reason: 'the next 登入 asks which account again');
      await tap(tester, '好');
      expect(find.text('我的筆記'), findsOneWidget);
      expect(await setting(tester, store, 'data_owner'), me.sub);
    });

    appTest('舊版只知道同步綁定的帳號：一樣擋下，說「另一個 Google 帳號」', (tester) async {
      GoogleSignInPlatform.instance = SigningGoogle(other);
      final store = await pumpApp(tester, settings: {SyncKeys.notes: '1', SyncKeys.account: me.sub});
      await tap(tester, find.byTooltip('用 Google 帳號登入'));
      expect(find.textContaining('這支手機上的資料屬於 另一個 Google 帳號'), findsOneWidget);
      expect(await setting(tester, store, 'auth_user'), isNull);
    });

    appTest('「登入已過期」時重新登入卻選了別的帳號：一樣擋下，原本的帳號照舊記著', (tester) async {
      GoogleSignInPlatform.instance = SigningGoogle(other);
      final store = await pumpApp(tester, signedIn: true, before: (s) => addNote(s, '我的筆記'));
      await expire(tester);
      var exchanged = 0;
      read<AuthService>(tester, authServiceProvider).exchange = (_) async {
        exchanged++;
        throw const SessionRefused();
      };
      await tap(tester, find.byType(CircleAvatar));
      await tap(tester, '重新登入');
      expect(find.textContaining('這支手機上的資料屬於 me@example.com'), findsOneWidget);
      await tap(tester, '好');
      expect(read<AuthService>(tester, authServiceProvider).user?.sub, me.sub);
      expect(await setting(tester, store, 'auth_user'), contains('"u1"'));
      expect(exchanged, 0, reason: 'no pass is asked for with the other account');
      expect(await setting(tester, store, 'data_owner'), me.sub);
      expect(await titles(tester, store), ['我的筆記']);
    });

    appTest('沒有主人時登入：主人設成這個帳號，之前寫的就是它的', (tester) async {
      GoogleSignInPlatform.instance = SigningGoogle(other);
      final store = await pumpApp(tester, before: (s) => addNote(s, '還沒登入時寫的'));
      await tap(tester, find.byTooltip('用 Google 帳號登入'));
      expect(find.text('已登入'), findsOneWidget);
      expect(await setting(tester, store, 'data_owner'), other.sub);
      expect(await setting(tester, store, 'data_owner_email'), other.email);
      expect(await titles(tester, store), ['還沒登入時寫的']);
    });

    appTest('開 App 時還有沒刪完的登出：整個 App 停在那一頁，不能登入、不能看或寫筆記；按「重試」先登出再刪完', (tester) async {
      final store = await pumpApp(tester,
          signedIn: true,
          settings: {'sign_out_wipe_pending': '1', SyncKeys.notes: '1', SyncKeys.account: me.sub},
          before: (s) => addNote(s, '前一個帳號的'));
      expect(find.text(notCleared), findsOneWidget);
      expect(find.text('前一個帳號的'), findsNothing);
      expect(find.byTooltip('新增筆記'), findsNothing);
      expect(find.byTooltip('用 Google 帳號登入'), findsNothing);
      await tap(tester, '重試');
      for (var i = 0; i < 20 && find.text('設定名字').evaluate().isEmpty; i++) {
        await settle(tester);
      }
      expect(find.text('設定名字'), findsOneWidget);
      expect(await notesIn(tester, store), isEmpty);
      expect(await setting(tester, store, 'auth_user'), isNull);
      expect(await setting(tester, store, SyncKeys.notes), isNull);
      expect(await setting(tester, store, 'sign_out_wipe_pending'), isNull);
    });

    appTest('舊版升級上來、已經登入：主人設成目前的帳號', (tester) async {
      final store = await pumpApp(tester, signedIn: true);
      expect(await setting(tester, store, 'data_owner'), me.sub);
    });
  });

  group('登入已過期時登出', () {
    appTest('不刪資料、只登出，主人不變；之後別的帳號被擋，原帳號登入資料都在', (tester) async {
      final google = SigningGoogle(other);
      GoogleSignInPlatform.instance = google;
      final cloud = FakeCloud();
      final store = await pumpApp(tester,
          signedIn: true, settings: {SyncKeys.notes: '1', SyncKeys.account: me.sub}, overrides: [syncWith(cloud)],
          before: (s) => addNote(s, '我的筆記'));
      await expire(tester);
      final calls = cloud.calls;
      await signOutTapped(tester);
      expect(find.text('登入已過期，這次登出不會刪除手機上的資料；要刪除，請先重新登入再登出。'), findsOneWidget);
      await tap(tester, find.widgetWithText(FilledButton, '登出'));
      expect(read<AuthService>(tester, authServiceProvider).user, isNull);
      expect(await titles(tester, store), ['我的筆記']);
      expect(await setting(tester, store, 'data_owner'), me.sub);
      expect(cloud.calls, calls, reason: 'no pass for the check: nothing is deleted');

      await tap(tester, find.byTooltip('用 Google 帳號登入'));
      expect(find.textContaining('這支手機上的資料屬於 me@example.com'), findsOneWidget);
      await tap(tester, '好');
      expect(read<AuthService>(tester, authServiceProvider).user, isNull);

      google.next = me;
      await tap(tester, find.byTooltip('用 Google 帳號登入'));
      expect(read<AuthService>(tester, authServiceProvider).user?.sub, me.sub);
      expect(find.text('我的筆記'), findsOneWidget);
    });
  });

  group('雲端同步有開', () {
    /// Signed in as u1 with two notes in the cloud.
    Future<(Store, FakeCloud)> synced(WidgetTester tester) async {
      GoogleSignInPlatform.instance = SigningGoogle(me);
      final cloud = FakeCloud();
      final store = await pumpApp(tester, signedIn: true, overrides: [syncWith(cloud)], before: (s) async {
        await addNote(s, '第一則');
        await addNote(s, '第二則');
      });
      await meanwhile(tester, () => read<SyncEngine>(tester, syncEngineProvider).setNotesOn(true, media: true));
      expect(cloud.files.values.where((f) => f.name.startsWith('akn_note_')), hasLength(2));
      return (store, cloud);
    }

    appTest('全部在雲端：說明後按確認，資料全刪、回到第一次開啟的畫面、雲端不動；同帳號「從雲端取回」全部拿回', (tester) async {
      final (store, cloud) = await synced(tester);
      final before = cloud.snapshot;
      await signOutTapped(tester);
      expect(find.text('登出後，這支手機上的筆記、圖片與影片會刪除；雲端硬碟裡的保留，之後用同一個帳號登入可以取回。'), findsOneWidget);
      await wipeBy(tester, find.widgetWithText(FilledButton, '登出'));
      expect(find.text('設定名字'), findsOneWidget, reason: 'the first-launch page');
      expect(await notesIn(tester, store), isEmpty);
      expect(await setting(tester, store, 'auth_user'), isNull);
      expect(await setting(tester, store, SyncKeys.notes), isNull);
      expect(await setting(tester, store, 'data_owner'), isNull);
      expect(await setting(tester, store, Keys.userName), isNull);
      expect(cloud.snapshot, before);

      await tap(tester, '從雲端取回');
      await tap(tester, '登入');
      expect(find.text('小明的筆記'), findsOneWidget);
      expect(await titles(tester, store), ['第一則', '第二則']);
      expect(await setting(tester, store, 'data_owner'), me.sub);
    });

    appTest('有沒送出的修改（同步失敗）：列出數量，預設取消不刪；按「仍要刪除並登出」才刪', (tester) async {
      final (store, cloud) = await synced(tester);
      cloud.offline = true;
      await meanwhile(tester, () => addNote(store, '沒網路時寫的'));
      await signOutTapped(tester);
      expect(find.textContaining('這次沒有同步成功'), findsOneWidget);
      expect(find.textContaining('至少還有 1 則筆記、0 個圖片與影片只在這支手機上'), findsOneWidget);
      // A tap beside the dialog: nothing happens.
      await tester.tapAt(const Offset(10, 10));
      await settle(tester);
      expect(find.textContaining('這次沒有同步成功'), findsNothing);
      expect(await titles(tester, store), ['沒網路時寫的', '第一則', '第二則']);
      expect(read<AuthService>(tester, authServiceProvider).user, isNotNull);

      await signOutTapped(tester);
      await tap(tester, '取消');
      expect(await notesIn(tester, store), hasLength(3));

      await signOutTapped(tester);
      await wipeBy(tester, '仍要刪除並登出');
      expect(await notesIn(tester, store), isEmpty);
      expect(find.text('設定名字'), findsOneWidget);
    });

    appTest('圖片沒存到雲端：筆記用到的圖片算只在手機上，說出幾個', (tester) async {
      GoogleSignInPlatform.instance = SigningGoogle(me);
      final cloud = FakeCloud();
      final image = MediaFile('33333333-3333-4333-8333-333333333333', MediaKind.image, 'jpg');
      final store = await pumpApp(tester, signedIn: true, overrides: [syncWith(cloud)], before: (s) async {
        final file = s.mediaFile(image);
        await file.create(recursive: true);
        await file.writeAsString('x');
        await s.addMedia(image);
        await addNote(s, '有圖', body: bodyOf([{NoteBody.imageType: ImageRef(image.id, 1, 1).encode()}]));
      });
      await meanwhile(tester, () => read<SyncEngine>(tester, syncEngineProvider).setNotesOn(true));
      await signOutTapped(tester);
      expect(find.text('還有 0 則筆記、1 個圖片與影片只在這支手機上，現在登出會永久遺失。'), findsOneWidget);
      await tap(tester, '取消');
      expect(await titles(tester, store), ['有圖']);
      expect(store.mediaFile(image).existsSync(), isTrue);
    });

    appTest('匯出或匯入進行中：不能登出', (tester) async {
      final (store, _) = await synced(tester);
      final export = read<ExportService>(tester, exportServiceProvider);
      expect(export.begin('正在匯出，請勿關閉 App'), isTrue);
      await signOutTapped(tester);
      expect(find.text('正在匯出或匯入，請等它完成再登出'), findsOneWidget);
      export.end();
      expect(await notesIn(tester, store), hasLength(2));
      await tester.pump(const Duration(seconds: 5));
    });
  });

  group('雲端同步沒開', () {
    appTest('警告會刪除全部；取消不刪，「先去匯出」打開匯出頁，「刪除並登出」才刪', (tester) async {
      final store = await pumpApp(tester, signedIn: true, before: (s) => addNote(s, '只在手機上'));
      await signOutTapped(tester);
      expect(find.text('這支手機的筆記沒有同步到雲端。登出會刪除手機上的全部資料，沒有匯出備份就救不回來。'), findsOneWidget);
      await tap(tester, '取消');
      expect(await titles(tester, store), ['只在手機上']);

      await signOutTapped(tester);
      await tap(tester, '先去匯出');
      expect(find.text('匯出'), findsWidgets);
      expect(await titles(tester, store), ['只在手機上']);
      expect(read<AuthService>(tester, authServiceProvider).user, isNotNull);

      await signOutTapped(tester);
      await wipeBy(tester, '刪除並登出');
      expect(await notesIn(tester, store), isEmpty);
      expect(read<AuthService>(tester, authServiceProvider).user, isNull);
      expect(find.text('設定名字'), findsOneWidget);
    });

    appTest('從子頁登出：清完之後不停在前一個帳號的頁面', (tester) async {
      await pumpApp(tester, signedIn: true);
      await openMenu(tester, 'App 設定');
      expect(read<ShellState>(tester, shellProvider).sub, isNotNull);
      await signOutTapped(tester);
      await wipeBy(tester, '刪除並登出');
      expect(find.text('設定名字'), findsOneWidget);
      expect(read<AuthService>(tester, authServiceProvider).user, isNull);
      expect(read<ShellState>(tester, shellProvider).sub, isNull);
    });

    appTest('刪完重新開始：設定名字後「記事本」有「我的記事本」，前一個帳號的筆記不在', (tester) async {
      await pumpApp(tester, signedIn: true, before: (s) => addNote(s, '前一個帳號的'));
      await tap(tester, '記事本');
      expect(find.text('我的記事本'), findsOneWidget);
      await signOutTapped(tester);
      await wipeBy(tester, '刪除並登出');
      await tap(tester, '設定名字');
      await tester.enterText(find.byType(TextField), '小美');
      await tester.pump();
      await tap(tester, '確定');
      await tap(tester, '先不要');
      expect(find.text('小美的筆記'), findsOneWidget);
      await tap(tester, '記事本');
      expect(find.text('我的記事本'), findsOneWidget);
      expect(find.text('前一個帳號的'), findsNothing);
    });

    appTest('刪除失敗：整個 App 停在「還沒刪除完」，看不到舊筆記、不能寫新的；恢復後按「重試」刪完', (tester) async {
      late _FailingStore failing;
      final store = await pumpApp(tester,
          signedIn: true,
          before: (s) => addNote(s, '前一個帳號的'),
          storeOf: (db, files, cache) => failing = _FailingStore(db, filesDir: files, cacheDir: cache));
      failing.failures = 2;
      await signOutTapped(tester);
      await tap(tester, '刪除並登出');
      for (var i = 0; i < 20 && find.text(notCleared).evaluate().isEmpty; i++) {
        await settle(tester);
      }
      expect(find.text(notCleared), findsOneWidget);
      expect(find.text('前一個帳號的'), findsNothing);
      expect(find.byTooltip('新增筆記'), findsNothing);
      expect(find.text('設定名字'), findsNothing);
      expect(read<AuthService>(tester, authServiceProvider).user, isNull, reason: 'signed out before deleting');
      expect(await titles(tester, store), ['前一個帳號的'], reason: 'not deleted yet');
      await tap(tester, '重試');
      for (var i = 0; i < 20 && find.text('設定名字').evaluate().isEmpty; i++) {
        await settle(tester);
      }
      expect(find.text('設定名字'), findsOneWidget);
      expect(await notesIn(tester, store), isEmpty);
    });

    appTest('問要不要刪的時候有匯入開始了：按下刪除也不刪、不登出', (tester) async {
      final store = await pumpApp(tester, signedIn: true, before: (s) => addNote(s, '只在手機上'));
      await signOutTapped(tester);
      final export = read<ExportService>(tester, exportServiceProvider);
      expect(export.begin('正在匯入，請勿關閉 App'), isTrue);
      await tap(tester, '刪除並登出');
      expect(find.text('正在匯出或匯入，請等它完成再登出'), findsOneWidget);
      expect(await titles(tester, store), ['只在手機上']);
      expect(read<AuthService>(tester, authServiceProvider).user, isNotNull);
      export.end();
      await tester.pump(const Duration(seconds: 6));
    });

    appTest('這支手機的設定（主題、要不要跳提醒、只在 Wi‑Fi 上傳）留著', (tester) async {
      final store = await pumpApp(tester,
          signedIn: true, settings: {Keys.theme: 'dark', Keys.reminders: '0', SyncKeys.mediaWifiOnly: '1'});
      await signOutTapped(tester);
      await wipeBy(tester, '刪除並登出');
      expect(await setting(tester, store, Keys.theme), 'dark');
      expect(await setting(tester, store, Keys.reminders), '0');
      expect(await setting(tester, store, SyncKeys.mediaWifiOnly), '1');
    });
  });

  appTest('刪掉的筆記的提醒也從手機上拿掉', (tester) async {
    final store = await pumpApp(tester, signedIn: true, before: (s) async {
      final n = await addNote(s, '要提醒');
      await s.setReminder(n.id, fixedNow.add(const Duration(days: 1)).millisecondsSinceEpoch);
    });
    expect(notifications.pending, isNotEmpty);
    await signOutTapped(tester);
    await wipeBy(tester, '刪除並登出');
    expect(await notesIn(tester, store), isEmpty);
    expect(notifications.pending, isEmpty);
  });
}

/// A store whose deletion of everything fails [failures] times first, as a database that can't be written.
class _FailingStore extends Store {
  _FailingStore(super.db, {required super.filesDir, super.cacheDir});

  int failures = 0;

  @override
  Future<void> deleteAllLocalData({required Set<String> keep}) async {
    if (failures > 0) {
      failures--;
      throw StateError('database is locked');
    }
    return super.deleteAllLocalData(keep: keep);
  }
}
