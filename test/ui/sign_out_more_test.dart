import 'dart:async';
import 'dart:io';

import 'package:all_know_note/core/log.dart';
import 'package:all_know_note/services/account_wipe.dart';
import 'package:all_know_note/services/auth_service.dart';
import 'package:all_know_note/services/export_service.dart';
import 'package:all_know_note/state/providers.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

/// 主動登出：用到新介面的畫面測試（sign_out_test.dart 只用舊版也有的，讓它在舊程式上是斷言失敗）。
/// 意見回饋附上的使用記錄也在這裡：記錄的寫入隊伍是全域的（AppLog.debugRestart）。
void main() {
  setUpUi();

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

  Future<void> signOutTapped(WidgetTester tester) async {
    await tap(tester, find.byType(CircleAvatar));
    await tap(tester, '登出');
  }

  appTest('刪除期間整個畫面只有「正在登出」，刪完才出現第一次開啟的畫面', (tester) async {
    final store = await pumpApp(tester, signedIn: true, before: (s) => addNote(s, '只在手機上'));
    final hold = Completer<void>();
    var importStarted = true;
    read<AccountWipe>(tester, accountWipeProvider).afterTables = () {
      // An import asked for now: refused, the deletion would take its notes with it.
      importStarted = read<ExportService>(tester, exportServiceProvider).begin('正在匯入，請勿關閉 App');
      return hold.future;
    };
    await signOutTapped(tester);
    await tester.tap(find.text('刪除並登出'));
    for (var i = 0; i < 30; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
      await tester.pump(const Duration(milliseconds: 40));
    }
    expect(await notesIn(tester, store), isEmpty, reason: 'the tables are emptied by now');
    expect(find.text('正在登出並刪除手機上的資料，請勿關閉 App…'), findsOneWidget);
    expect(find.text('設定名字'), findsNothing);
    expect(find.byTooltip('用 Google 帳號登入'), findsNothing);
    expect(importStarted, isFalse);
    hold.complete();
    await settle(tester);
    expect(find.text('設定名字'), findsOneWidget);
  });

  group('意見回饋附上的使用記錄', () {
    late Directory logs;
    setUpAll(() => logs = Directory.systemTemp.createTempSync('akn_logs_'));
    tearDownAll(() async {
      await AppLog.debugRestart(null);
      logs.deleteSync(recursive: true);
    });

    /// The log written to files, its queue started in this test.
    Future<void> logging(WidgetTester tester) => tester.runAsync(() => AppLog.debugRestart(logs.path));

    /// Writes [code] to the log and waits until it is in the file.
    Future<void> logged(WidgetTester tester, String code) => tester.runAsync(() async {
          AppLog.info(code);
          await AppLog.prune();
        });

    /// What the log files hold, read straight from them.
    String inLog() => [
          for (final f in Directory('${logs.path}/diagnostics').listSync().whereType<File>()) f.readAsStringSync(),
        ].join();

    /// What native crashes left, which feedback sends along too.
    List<File> crashFiles() => [File('${dir.path}/native_crash.txt'), File('${dir.path}/last_native_crash.txt')];

    Future<void> crashed(WidgetTester tester) => tester.runAsync(() async {
          for (final f in crashFiles()) {
            await f.writeAsString('crash under the account signed in');
          }
        });

    appTest('登出刪資料時一起刪記錄與當機資訊：下一個帳號送意見回饋，不會帶到前一個帳號做過的事', (tester) async {
      // Written before the app runs: its own lines queue up in the test's fake time.
      await logging(tester);
      await logged(tester, 'before.sign_out');
      await pumpApp(tester, signedIn: true);
      await crashed(tester);
      expect(inLog(), contains('before.sign_out'));
      await signOutTapped(tester);
      await wipeBy(tester, '刪除並登出');
      expect(inLog(), isNot(contains('before.sign_out')));
      expect([for (final f in crashFiles()) if (f.existsSync()) f.path], isEmpty);
    });

    appTest('登入已過期時登出（不刪資料）：記錄與當機資訊留著', (tester) async {
      await logging(tester);
      await logged(tester, 'before.expired_sign_out');
      await pumpApp(tester, signedIn: true);
      await expire(tester);
      await crashed(tester);
      await signOutTapped(tester);
      await tap(tester, find.widgetWithText(FilledButton, '登出'));
      expect(read<AuthService>(tester, authServiceProvider).user, isNull);
      expect(inLog(), contains('before.expired_sign_out'));
      expect([for (final f in crashFiles()) if (f.existsSync()) f.path], hasLength(2));
    });
  });
}
