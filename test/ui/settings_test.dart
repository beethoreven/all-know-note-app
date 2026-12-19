import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:all_know_note/data/store.dart';
import 'package:all_know_note/domain/note.dart';
import 'package:all_know_note/services/api_client.dart';
import 'package:all_know_note/services/daily_check.dart';
import 'package:all_know_note/services/font_manager.dart';
import 'package:all_know_note/services/sync_engine.dart';
import 'package:all_know_note/state/providers.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:google_sign_in_platform_interface/google_sign_in_platform_interface.dart';

import '../services/fake_cloud.dart';
import 'helpers.dart';

void main() {
  setUpUi();

  Finder media() => find.widgetWithText(SwitchListTile, '圖片、GIF 與影片存到雲端');

  appTest('turning a cloud switch on says it is syncing until the upload is done, then that it is done', (tester) async {
    GoogleSignInPlatform.instance = FakeGoogle();
    final cloud = FakeCloud();
    final gate = Completer<void>();
    cloud.beforeList = () => gate.future;
    await pumpApp(tester, signedIn: true, overrides: [syncWith(cloud)]);
    await openMenu(tester, 'App 設定');
    expect(tester.widget<SwitchListTile>(media()).onChanged, isNull, reason: 'only once the notes are in the cloud');
    await tap(tester, '筆記與雲端同步');
    expect(find.text('正在同步筆記，請稍候，不要關閉 App'), findsOneWidget);
    await tester.runAsync(() async {
      gate.complete();
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await settle(tester);
    expect(find.text('正在同步筆記，請稍候，不要關閉 App'), findsNothing);
    expect(find.text('同步完成'), findsOneWidget);
    expect(tester.widget<SwitchListTile>(media()).onChanged, isNotNull);
  });

  Future<void> turnMediaOff(WidgetTester tester, TwoMissing Function(TwoMissing e) set) async {
    const video = VideoRef(id: 'v', coverId: 'c', width: 1, height: 1, durationMs: 1, bytes: 5 * 1024 * 1024);
    await pumpApp(tester, signedIn: true, settings: {
      SyncKeys.notes: '1',
      SyncKeys.media: '1',
    }, before: (s) => addNote(s, '影片', body: bodyOf([{NoteBody.videoType: video.encode()}])), overrides: [
      syncEngineProvider.overrideWith((ref) => set(TwoMissing(
          store: ref.watch(storeProvider), auth: ref.watch(authServiceProvider), cloud: ({required interactive}) => FakeCloud()))),
    ]);
    await openMenu(tester, 'App 設定');
    await tap(tester, media());
    expect(find.textContaining('大約 5.2 MB'), findsOneWidget, reason: 'says how much before it starts');
    await tap(tester, '下載並關閉');
  }

  appTest('turning pictures off says what the cloud didn\'t have any more', (tester) async {
    await turnMediaOff(tester, (e) => e);
    expect(find.textContaining('只有 2 個在雲端硬碟裡找不到'), findsOneWidget);
  });

  appTest('turning it off says so, not what an earlier sync had failed of', (tester) async {
    await turnMediaOff(
        tester,
        (e) => e
          ..missing = 0
          ..state = SyncState.error
          ..lastError = '無法連上 Google 雲端硬碟，請確認網路後再試');
    expect(find.text('已關閉，圖片與影片都在手機上了'), findsOneWidget);
    expect(find.textContaining('無法連上'), findsNothing);
  });

  for (final (answer, delete) in [(200, true), (200, false), (500, false)]) {
    appTest('登出所有裝置 ${answer == 200 ? 'then signs this phone out the way 登出 does (${delete ? 'deleting' : 'kept: signed out all the same, nothing deleted'})' : 'that fails changes nothing here'}',
        (tester) async {
      final asked = <String>[];
      final store = await pumpApp(tester,
          signedIn: true,
          before: (s) => StoreAuthStorage(s, passDir: dir.path).writeAll({
                'auth_app_token': 'akn1.mine',
                'auth_app_token_exp': '${DateTime(2100).millisecondsSinceEpoch ~/ 1000}',
              }),
          api: (auth) => ApiClient(
              baseUrl: 'https://backend.test/all-know-note',
              client: MockClient((req) async {
                // The daily check on opening the app: not this test's.
                if (!req.url.path.endsWith('/revoke-all')) return http.Response('{"code":"x","error":"x"}', 404);
                asked.add('${req.url.path} ${req.headers['Authorization']}');
                return answer == 200
                    ? http.Response('{"status":"ok"}', 200)
                    : http.Response.bytes(utf8.encode('{"code":"x","error":"伺服器忙"}'), 500);
              }))
            ..auth = auth);
      await tap(tester, find.byType(CircleAvatar));
      await tap(tester, '登出所有裝置');
      expect(find.textContaining('每一支手機（包括這支）都要重新登入'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, '登出所有裝置'));
      for (var i = 0; i < 20; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(asked, contains('/all-know-note/api/v1/session/revoke-all Bearer akn1.mine'));
      if (answer == 200) {
        // This phone goes on as 登出 does: the notes aren't synced, so it says that all of them go.
        expect(find.textContaining('登出會刪除手機上的全部資料'), findsOneWidget);
        await tap(tester, delete ? '刪除並登出' : '取消');
      }
      final user = await tester.runAsync(() => store.getSetting('auth_user'));
      if (answer == 200 && delete) {
        expect(user, isNull);
        expect(find.text('已登出，手機上的資料已刪除'), findsOneWidget);
      } else if (answer == 200) {
        expect(user, isNull, reason: 'kept signed in, it would hold a pass that no longer works');
        expect(find.text('其他裝置都已登出。這支手機也已登出，手機上的資料沒有刪除。'), findsOneWidget);
        expect(File('${dir.path}/auth_pass.json').existsSync(), isFalse);
        expect(await tester.runAsync(() => store.getSetting(Keys.userName)), isNotNull, reason: 'nothing deleted');
      } else {
        expect(user, isNotNull, reason: 'the other phones are still signed in, so this one stays too');
        expect(find.textContaining('沒有登出：伺服器忙'), findsOneWidget);
      }
      await tester.pump(const Duration(seconds: 6));
      await settle(tester);
    });
  }

  appTest('字體設定 shows each font\'s source and licence statement on its row, installed or not', (tester) async {
    // The statement the CNS11643 font site asks products to show for its fonts.
    const source = '來源：數位發展部，CNS11643中文標準交換碼全字庫網站，https://www.cns11643.gov.tw';
    const notice = 'Copyright 2021 The Example Project Authors\nSIL Open Font License 1.1';
    final fonts = Directory('${dir.path}/fonts')..createSync();
    File('${fonts.path}/2.otf').writeAsBytesSync([0]); // font 2 is installed
    final store = await pumpApp(tester, overrides: [fontManagerProvider.overrideWithValue(FontManager(fonts))]);
    await tester.runAsync(() => store.setSetting(
        CheckKeys.fonts,
        jsonEncode({
          'version': '20261124000000',
          'content': {
            'fonts': [
              {'id': 1, 'name': '全字庫正楷體', 'sort': 1, 'licensed': true, 'attribution': source, 'font_bytes': 59056348, 'download_bytes': 41589465},
              {'id': 2, 'name': '已安裝的字體', 'sort': 2, 'licensed': true, 'attribution': notice, 'font_bytes': 12000000},
              {'id': 3, 'name': '沒有說明的字體', 'sort': 3, 'licensed': false, 'font_bytes': 9000000, 'download_bytes': 6000000},
            ],
          },
        })));
    await tester.tap(find.byTooltip('更多'));
    await settle(tester);
    await tester.tap(find.text('App 設定'));
    await settle(tester);
    await tester.dragUntilVisible(find.text('字體設定'), find.byType(ListView).last, const Offset(0, -200));
    await settle(tester);
    await tester.tap(find.text('字體設定'));
    await settle(tester);

    expect(find.text('已安裝字體（2）'), findsOneWidget);
    expect(find.text('未安裝字體（2）'), findsOneWidget);
    expect(find.text(source), findsOneWidget, reason: 'shown before installing, where the font is offered');
    expect(find.text(notice), findsOneWidget, reason: 'and kept on the row once installed');
    // A font without a statement gets no empty line: only the two statements are on the page.
    expect(find.textContaining('來源'), findsOneWidget);
    expect(find.textContaining('Copyright'), findsOneWidget);
    // The rest of each row is as before.
    expect(find.text('有授權'), findsNWidgets(2));
    expect(find.text('未確認授權'), findsOneWidget);
    expect(find.byTooltip('安裝字體'), findsNWidgets(2));
    expect(find.byTooltip('刪除字體'), findsOneWidget);
  });

}
