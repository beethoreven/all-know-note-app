import 'dart:io';

import 'package:all_know_note/data/store.dart';
import 'package:all_know_note/domain/note.dart';
import 'package:all_know_note/services/account_wipe.dart';
import 'package:all_know_note/services/auth_service.dart';
import 'package:all_know_note/services/sync_engine.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:google_sign_in_platform_interface/google_sign_in_platform_interface.dart';

import 'fake_cloud.dart';
import 'phone.dart';

/// 清除期間同步碰不到雲端，靠的是「握住引擎」和「正在清除」的記號，不只是帳號不見了。
///
/// 所以這裡讓同步在沒登入時也照跑（SyncEngine.debugSignedInEvenSignedOut）、把同步開關和綁定打開，
/// 再真的觸發同步：拿掉握住或記號的檢查，這些測試就會失敗。
void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late FakeCloud cloud;
  late Phone a;
  late Directory noBackup;
  const me = SignedInUser(sub: 'u1', email: 'u1@example.com');
  final image = MediaFile('11111111-1111-4111-8111-111111111111', MediaKind.image, 'jpg');

  setUp(() async {
    GoogleSignInPlatform.instance = FakeGoogle();
    cloud = FakeCloud();
    a = await Phone.create(cloud);
    noBackup = Directory.systemTemp.createTempSync('akn_hold_');
    await a.store.setSetting(Keys.userName, '小明');
    await a.write('第一則', textBody('文字'));
    await a.put(image);
    await a.write('有圖', bodyOf(['圖', {NoteBody.imageType: ImageRef(image.id, 1, 1).encode()}]));
    await a.sync.setNotesOn(true, media: true);
    expect(a.sync.state, SyncState.ok);
    // Uploaded long ago, so that a pass that thinks no note uses it puts it in the trash at once.
    for (final f in cloud.files.values) {
      f.createdAt = f.createdAt.subtract(const Duration(days: 30));
    }
  });

  tearDown(() async {
    await a.dispose();
    if (noBackup.existsSync()) noBackup.deleteSync(recursive: true);
  });

  /// Everything a pass needs, back as it was before signing out, as if the account were still there.
  Future<void> asIfSignedIn() async {
    a.sync.debugSignedInEvenSignedOut = me;
    a.sync.debugForgetLastRun();
    await a.store.setSetting(SyncKeys.notes, '1');
    await a.store.setSetting(SyncKeys.media, '1');
    await a.store.setSetting(SyncKeys.account, me.sub);
  }

  /// What starts a pass or a download: returning to the app (maybeSync, its minimum interval forgotten),
  /// the retry timer and Wi‑Fi (syncNow), a tap on 「現在同步」, a picture being looked at.
  Future<void> everythingThatSyncs() async {
    a.sync.debugForgetLastRun();
    await a.sync.maybeSync();
    await a.sync.syncNow();
    await a.sync.syncNow(interactive: true);
    await a.sync.resolve(image);
  }

  test('沒有握住、也沒有記號時，這樣設好確實會同步（證明下面兩個測試有在測東西）', () async {
    await a.store.deleteAllLocalData(keep: AccountWipe.keptSettings);
    await asIfSignedIn();
    final calls = cloud.calls;
    await everythingThatSyncs();
    expect(cloud.calls, greaterThan(calls));
  });

  test('清除期間（資料表已清空、記號暫時拿掉、同步開關與綁定都打開）觸發同步：引擎握著，雲端一次都沒被叫', () async {
    final before = cloud.snapshot;
    final wipe = AccountWipe(store: a.store, auth: a.auth, sync: a.sync, noBackupDir: noBackup.path);
    var during = -1;
    wipe.afterTables = () async {
      expect(await a.notes(), isEmpty);
      await asIfSignedIn();
      // Only the hold is left to keep the passes out.
      await a.store.setSetting(Keys.clearing, null);
      final calls = cloud.calls;
      await everythingThatSyncs();
      during = cloud.calls - calls;
      await a.store.setSetting(Keys.clearing, '1');
      for (final k in [SyncKeys.notes, SyncKeys.media, SyncKeys.account]) {
        await a.store.setSetting(k, null);
      }
    };
    await wipe.signOutAndWipe();
    expect(during, 0);
    expect(cloud.snapshot, before);
  });

  test('「正在清除」的記號在（清除失敗、引擎已放開）時觸發同步：一輪都不跑，雲端一次都沒被叫', () async {
    final before = cloud.snapshot;
    await a.store.deleteAllLocalData(keep: AccountWipe.keptSettings);
    await a.store.setSetting(Keys.clearing, '1');
    await asIfSignedIn();
    final calls = cloud.calls;
    await everythingThatSyncs();
    expect(cloud.calls, calls);
    expect(cloud.snapshot, before);
  });
}
