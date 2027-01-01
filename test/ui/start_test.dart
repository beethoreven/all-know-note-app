import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:all_know_note/app.dart';
import 'package:all_know_note/data/store.dart';
import 'package:all_know_note/domain/note.dart';
import 'package:all_know_note/services/daily_check.dart';
import 'package:all_know_note/services/drive_store.dart';
import 'package:all_know_note/services/export_service.dart';
import 'package:all_know_note/services/sync_engine.dart';
import 'package:all_know_note/state/providers.dart';
import 'package:archive/archive.dart';
import 'package:file_picker/file_picker.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:google_sign_in_platform_interface/google_sign_in_platform_interface.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

import '../services/fake_cloud.dart';
import '../services/phone.dart' show Phone;
import 'helpers.dart';

void main() {
  setUpUi();

  appTest('first launch asks for a name, offers the cloud, then shows「名字的筆記」and the tabs', (tester) async {
    await pumpApp(tester, name: null);
    expect(find.text('從匯出檔匯入'), findsOneWidget);
    expect(find.text('從雲端取回'), findsOneWidget);
    await tap(tester, '設定名字');
    await tester.enterText(find.byType(TextField), '  小美  ');
    await tester.pump();
    await tap(tester, '確定');
    expect(find.textContaining('要打開雲端嗎？'), findsOneWidget);
    await tap(tester, '先不要');
    expect(find.text('小美的筆記'), findsOneWidget);
    for (final tab in ['筆記', '記事本', '星號', '搜尋']) {
      expect(find.text(tab), findsOneWidget);
    }
  });

  appTest('a small screen with text at twice the size: the tab bar does not overflow on any tab', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pumpApp(tester, size: const Size(720, 1280));
    expect(tester.takeException(), isNull);
    for (final tab in ['筆記', '記事本', '星號', '搜尋']) {
      expect(find.text(tab), findsOneWidget);
    }
    for (final tab in ['記事本', '星號', '搜尋', '筆記']) {
      await tap(tester, tab);
      expect(tester.takeException(), isNull, reason: '選到「$tab」時圖示變大、字變粗');
    }
  });

  appTest('first launch → name → 打開: both cloud switches are on', (tester) async {
    GoogleSignInPlatform.instance = FakeGoogle();
    final store = await pumpApp(tester, name: null, signedIn: true, overrides: [syncWith(FakeCloud())]);
    await tap(tester, '設定名字');
    await tester.enterText(find.byType(TextField), '小美');
    await tester.pump();
    await tap(tester, '確定');
    await tap(tester, '打開');
    final s = (await tester.runAsync(store.allSettings))!;
    expect((s[SyncKeys.notes], s[SyncKeys.media]), ('1', '1'));
  });

  appTest('first launch → 從雲端取回: the name and the notes come back, then the main screen opens', (tester) async {
    GoogleSignInPlatform.instance = FakeGoogle(); // Drive access granted
    final cloud = FakeCloud();
    await tester.runAsync(() async {
      final other = await Phone.create(cloud);
      await other.store.setSetting(Keys.userName, '小美');
      await other.write('雲端的筆記', textBody('內容'));
      await other.sync.setNotesOn(true, media: true);
      await other.dispose();
    });
    final store = await pumpApp(tester, name: null, signedIn: true, overrides: [syncWith(cloud)]);
    await tap(tester, '從雲端取回');
    expect(find.text('小美的筆記'), findsOneWidget);
    expect(find.text('雲端的筆記'), findsOneWidget);
    final s = (await tester.runAsync(store.allSettings))!;
    expect((s[SyncKeys.notes], s[SyncKeys.media]), ('1', '1'), reason: 'both stay on');
  });

  appTest('while the notes come back it says how many of them are there', (tester) async {
    GoogleSignInPlatform.instance = FakeGoogle();
    final cloud = FakeCloud();
    await tester.runAsync(() async {
      final other = await Phone.create(cloud);
      await other.store.setSetting(Keys.userName, '小美');
      for (var i = 0; i < 3; i++) {
        await other.write('第 $i');
      }
      await other.sync.setNotesOn(true);
      await other.dispose();
    });
    final gate = Completer<void>();
    cloud.beforeRead = () => gate.future;
    await pumpApp(tester, name: null, signedIn: true, overrides: [syncWith(cloud)]);
    await tap(tester, '從雲端取回');
    expect(find.textContaining('（0／3 則）'), findsOneWidget);
    gate.complete();
    await settle(tester);
    expect(find.text('3 則筆記'), findsOneWidget);
  });

  appTest('first launch → 從雲端取回 with nothing in the cloud: says so and stays on the first page', (tester) async {
    GoogleSignInPlatform.instance = FakeGoogle();
    await pumpApp(tester, name: null, signedIn: true, overrides: [syncWith(FakeCloud())]);
    await tap(tester, '從雲端取回');
    expect(find.textContaining('雲端上沒有找到之前同步的筆記'), findsOneWidget);
    await tap(tester, '好');
    expect(find.text('設定名字'), findsOneWidget);
  });

  group('forced update', () {
    const release = 'https://github.com/beethoreven/all-know-note-app/releases/latest';
    late FakeLauncher launcher;

    setUp(() => UrlLauncherPlatform.instance = launcher = FakeLauncher());

    Future<void> blocked(WidgetTester tester, String url,
        {String reason = '', Size? size, bool signedIn = false, List<Override> overrides = const []}) async {
      await pumpApp(tester,
          signedIn: signedIn,
          overrides: [appVersionProvider.overrideWithValue('1.0.0'), ...overrides],
          size: size ?? const Size(1080, 2400),
          settings: {
        CheckKeys.forceMin: '9.0.0',
        CheckKeys.forceUrl: url,
        CheckKeys.forceReason: reason,
      });
      expect(find.text('請更新全知筆記'), findsOneWidget);
    }

    appTest('still lets you export', (tester) async {
      await blocked(tester, release);
      await tester.tap(find.text('匯出筆記'));
      await settle(tester);
      expect(find.text('匯入／匯出'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, '匯出'), findsOneWidget);
    });

    appTest('our release link opens from the button and from the address, and can be copied', (tester) async {
      final copied = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') copied.add((call.arguments as Map)['text'] as String);
        return null;
      });
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
      await blocked(tester, release);
      await tester.tap(find.text('前往更新'));
      await tester.pump();
      await tester.tap(find.text(release));
      await tester.pump();
      expect(launcher.opened, [release, release]);
      await tester.tap(find.byTooltip('複製更新網址'));
      await tester.pump();
      expect(copied, [release]);
      expect(find.text('已複製更新網址'), findsOneWidget);
      await settle(tester);
    });

    appTest('a link that is not ours is neither shown nor opened: the website is', (tester) async {
      await blocked(tester, 'https://example.com/all-know-note.apk');
      expect(find.textContaining('example.com'), findsNothing);
      expect(find.text(UpdateLinks.website), findsOneWidget);
      await tester.tap(find.text('前往更新'));
      await tester.pump();
      expect(launcher.opened, [UpdateLinks.website]);
      expect(find.textContaining('更新網址不對'), findsOneWidget);
      await settle(tester);
    });

    appTest('not signed in (or the sign-in expired): the page has a sign-in button, as checking again needs one',
        (tester) async {
      await blocked(tester, release);
      expect(find.text('登入 Google 帳號'), findsOneWidget);
    });

    appTest('signed in: no sign-in button', (tester) async {
      await blocked(tester, release, signedIn: true);
      expect(find.text('登入 Google 帳號'), findsNothing);
    });

    appTest('opening the app on this page checks by itself, and so does returning to it', (tester) async {
      late _CountingCheck check;
      await blocked(tester, release, overrides: [
        dailyCheckProvider.overrideWith((ref) => check = _CountingCheck(
            store: ref.watch(storeProvider),
            auth: ref.watch(authServiceProvider),
            api: ref.watch(apiClientProvider),
            appVersion: () => '1.0.0')),
      ]);
      expect(check.runs, 1, reason: 'the minimum may have been lowered since: without this only 重新檢查 would find out');
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await settle(tester);
      expect(check.runs, 2, reason: 'how often it really asks the server is up to DailyCheckService.maybeRun');
    });

    appTest('no link set: the website', (tester) async {
      await blocked(tester, '');
      await tester.tap(find.text(UpdateLinks.website));
      await tester.pump();
      expect(launcher.opened, [UpdateLinks.website]);
      expect(find.textContaining('更新網址不對'), findsNothing);
    });

    appTest('the smallest screen at a large text size: no overflow, every button reachable', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.15;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await blocked(tester, release,
          reason: '這是一段比較長的更新原因，用來確認小螢幕放大字級時版面不會超出畫面。', size: const Size(960, 1920));
      expect(tester.takeException(), isNull);
      for (final f in [
        find.text('前往更新'),
        find.byTooltip('複製更新網址'),
        find.text('重新檢查'),
        find.text('登入 Google 帳號'),
        find.text('匯出筆記'),
      ]) {
        await tester.scrollUntilVisible(f, 50, scrollable: find.byType(Scrollable).first);
        expect(f.hitTestable(), findsOneWidget);
      }
    });
  });

  appTest('signed out shows the Google sign-in button', (tester) async {
    await pumpApp(tester);
    expect(find.byTooltip('用 Google 帳號登入'), findsOneWidget);
  });

  appTest('a remembered account is signed in on launch (restart test at the UI level)', (tester) async {
    await pumpApp(tester, signedIn: true);
    expect(find.byTooltip('用 Google 帳號登入'), findsNothing);
    expect(find.byTooltip('me@example.com'), findsOneWidget);
    expect((GoogleSignInPlatform.instance as NoGoogle).lightweightCalls, 0);
  });

  appTest('the ⋮ menu opens the terms and the privacy policy', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.byTooltip('更多'));
    await settle(tester);
    await tester.tap(find.text('隱私權政策'));
    await settle(tester);
    expect(find.textContaining('你寫的筆記、圖片、GIF 與影片只存在你的手機'), findsOneWidget);
    await tester.tap(find.byTooltip('返回'));
    await settle(tester);
    await tester.tap(find.byTooltip('更多'));
    await settle(tester);
    await tester.tap(find.text('使用者條款'));
    await settle(tester);
    expect(find.textContaining('歡迎使用「全知筆記」'), findsOneWidget);
  });

  appTest('an export still running after leaving the page: opened again, it shows that and offers no second run',
      (tester) async {
    await pumpApp(tester);
    final container = ProviderScope.containerOf(tester.element(find.byType(AllKnowNoteApp)), listen: false);
    final service = container.read(exportServiceProvider);
    expect(service.begin('正在匯出，請勿關閉 App'), isTrue); // started on an earlier visit to the page
    await tester.tap(find.byIcon(Icons.more_vert_rounded));
    await settle(tester);
    await tester.tap(find.text('匯入/匯出'));
    // A spinner is showing, so no pumpAndSettle.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    Finder button(String label) =>
        find.ancestor(of: find.text(label), matching: find.byWidgetPredicate((w) => w is ButtonStyleButton));
    expect(find.text('正在匯出，請勿關閉 App…'), findsOneWidget);
    expect(tester.widget<ButtonStyleButton>(button('匯出')).onPressed, isNull);
    expect(tester.widget<ButtonStyleButton>(button('匯入')).onPressed, isNull);
    expect(service.begin('正在讀取匯出檔'), isFalse, reason: 'one export or import at a time');
    service.end();
    await tester.pump();
    expect(tester.widget<ButtonStyleButton>(button('匯出')).onPressed, isNotNull);
  });

  appTest('importing a transfer package from the page brings its notes in; the copy the picker made of the file '
      'doesn\'t stay, imported or refused', (tester) async {
    GoogleSignInPlatform.instance = FakeGoogle();
    // The app's cache folder, where Android's picker puts a copy of whatever is picked.
    final cache = Directory.systemTemp.createTempSync('akn_ui_cache_');
    final paths = PathProviderPlatform.instance, pickers = FilePickerPlatform.instance;
    final picker = FakeFilePicker();
    PathProviderPlatform.instance = CacheFolder(cache.path);
    FilePickerPlatform.instance = picker;
    addTearDown(() {
      PathProviderPlatform.instance = paths;
      FilePickerPlatform.instance = pickers;
      cache.deleteSync(recursive: true);
    });
    File copyOf(String name, Map<String, List<int>> entries) {
      final archive = Archive();
      entries.forEach((n, bytes) => archive.addFile(ArchiveFile(n, bytes.length, bytes)));
      return File(p.join(cache.path, 'file_picker', '3f2b8c1e-9a4d-4c7b-8e21-0d5f6a7b8c9d', name))
        ..createSync(recursive: true)
        ..writeAsBytesSync(ZipEncoder().encode(archive));
    }

    final store = await pumpApp(tester, signedIn: true, overrides: [syncWith(FakeCloud())]);
    final service =
        ProviderScope.containerOf(tester.element(find.byType(AllKnowNoteApp)), listen: false).read(exportServiceProvider);
    await openMenu(tester, '匯入/匯出');

    /// Picks [file] for 匯入 and waits until the import has said [message] and finished with the file.
    Future<void> importFile(File file, String message) async {
      picker.next = file.path;
      await tap(tester, find.ancestor(of: find.text('匯入'), matching: find.byWidgetPredicate((w) => w is ButtonStyleButton)));
      // None of them is encrypted: the user agrees to each.
      await agreeToPlain(tester);
      // The import reads and writes real files, so it gets turns until it is done. A spinner shows
      // meanwhile, so no pumpAndSettle.
      var said = false;
      for (var i = 0; i < 300 && !(said && service.step.value == null && !file.existsSync()); i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
        await tester.pump(const Duration(milliseconds: 50));
        said = said || find.textContaining(message).evaluate().isNotEmpty;
      }
      expect(said, isTrue, reason: 'the page should say「$message」');
      expect(service.step.value, isNull);
      await settle(tester);
    }

    final package = copyOf('transfer.zip', {
      'data.json': utf8.encode(jsonEncode({
        'format_version': ExportService.formatVersion,
        'user_name': null,
        'default_notebook': null,
        'notebooks': const [],
        'notes': [
          {'id': 'd-moved', 'title': '搬過來的', 'body': NoteBody.empty, 'created_at': 1, 'updated_at': 2},
        ],
      })),
    });
    await importFile(package, '匯入完成：新增 1 則');
    expect((await onlyNote(tester, store)).title, '搬過來的');
    expect(package.existsSync(), isFalse, reason: 'a transfer package is not encrypted: its copy must not stay');

    final photos = copyOf('photos.zip', {'a.jpg': [1, 2]});
    await importFile(photos, '這不是全知筆記的匯出檔');
    expect(photos.existsSync(), isFalse, reason: 'a refused file\'s copy doesn\'t stay either');
    expect(Directory(p.join(cache.path, 'file_picker')).existsSync(), isFalse);

    // Several files picked at once: the one that can't be imported is named with its reason, the
    // others come in, and no copy stays.
    Map<String, List<int>> noteOf(String id, String title) => {
          'data.json': utf8.encode(jsonEncode({
            'format_version': ExportService.formatVersion,
            'notebooks': const [],
            'notes': [
              {'id': id, 'title': title, 'body': NoteBody.empty, 'created_at': 1, 'updated_at': 2},
            ],
          })),
        };
    final batch = [
      copyOf('first.zip', noteOf('d-1', '第一包')),
      copyOf('holiday.zip', {'a.jpg': [1, 2]}),
      copyOf('third.zip', noteOf('d-3', '第三包')),
    ];
    picker.all = [for (final f in batch) f.path];
    await importFile(batch.last, '匯入了 2 個檔案：新增 2 則');
    expect(find.textContaining('holiday.zip：這不是全知筆記的匯出檔'), findsOneWidget);
    await tester.tap(find.text('好'));
    await settle(tester);
    expect({for (final n in await notesIn(tester, store)) n.title}, {'搬過來的', '第一包', '第三包'});
    expect(Directory(p.join(cache.path, 'file_picker')).existsSync(), isFalse);
  });

  appTest('an import goes on when its page is left: the notes still sync, and how it ended is still told',
      (tester) async {
    GoogleSignInPlatform.instance = FakeGoogle();
    final cache = Directory.systemTemp.createTempSync('akn_ui_cache_');
    final paths = PathProviderPlatform.instance, pickers = FilePickerPlatform.instance;
    final picker = FakeFilePicker();
    PathProviderPlatform.instance = CacheFolder(cache.path);
    FilePickerPlatform.instance = picker;
    addTearDown(() {
      PathProviderPlatform.instance = paths;
      FilePickerPlatform.instance = pickers;
      cache.deleteSync(recursive: true);
    });
    final archive = Archive();
    final data = utf8.encode(jsonEncode({
      'format_version': ExportService.formatVersion,
      'notebooks': const [],
      'notes': [
        for (var i = 0; i < 300; i++)
          {'id': 'left-$i', 'title': '第 $i 則', 'body': NoteBody.empty, 'created_at': 1, 'updated_at': 2},
      ],
    }));
    archive.addFile(ArchiveFile('data.json', data.length, data));
    final package = File(p.join(cache.path, 'file_picker', 'a1b2c3d4-0000-4000-8000-000000000001', 'transfer.zip'))
      ..createSync(recursive: true)
      ..writeAsBytesSync(ZipEncoder().encode(archive));

    final cloud = FakeCloud();
    final store =
        await pumpApp(tester, signedIn: true, settings: {SyncKeys.notes: '1', SyncKeys.account: 'u1'}, overrides: [syncWith(cloud)]);
    final service =
        ProviderScope.containerOf(tester.element(find.byType(AllKnowNoteApp)), listen: false).read(exportServiceProvider);
    await openMenu(tester, '匯入/匯出');
    final before = cloud.files.length;
    picker.next = package.path;
    await tap(tester, find.ancestor(of: find.text('匯入'), matching: find.byWidgetPredicate((w) => w is ButtonStyleButton)));
    await agreeToPlain(tester);
    // Left as soon as the import has begun.
    for (var i = 0; i < 100 && service.step.value == null; i++) {
      await tester.pump(const Duration(milliseconds: 1));
    }
    expect(service.step.value, isNotNull);
    await tester.binding.handlePopRoute(); // Android's back
    var said = false;
    for (var i = 0; i < 400 && !(said && service.step.value == null && cloud.files.length > before); i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
      await tester.pump(const Duration(milliseconds: 50));
      said = said || find.textContaining('匯入完成').evaluate().isNotEmpty;
    }
    expect(find.text('匯入/匯出'), findsNothing, reason: 'the page was left');
    expect(said, isTrue, reason: 'how the import ended is told on the screen that shows');
    expect(service.step.value, isNull);
    expect((await notesIn(tester, store)).length, 300);
    expect(cloud.files.length, greaterThan(before), reason: 'the imported notes are synced');
    await settle(tester);
  });

  for (final fails in [true, false]) {
    appTest('an export that ${fails ? 'fails' : 'is done'} leaves none of its work files on the phone, and is over '
        'before anybody has read how it ended', (tester) async {
      GoogleSignInPlatform.instance = FakeGoogle();
      final cache = Directory.systemTemp.createTempSync('akn_ui_cache_');
      final paths = PathProviderPlatform.instance;
      PathProviderPlatform.instance = CacheFolder(cache.path);
      addTearDown(() {
        PathProviderPlatform.instance = paths;
        cache.deleteSync(recursive: true);
      });
      List<String> left() => [
            for (final folder in [cache, Directory('${dir.path}/support')])
              if (folder.existsSync())
                for (final f in folder.listSync(recursive: true))
                  if (f is File) p.basename(f.path)
          ];
      // It breaks off at the very end, when the whole file is there.
      var there = const <String>[];
      final cloud = FakeCloud()
        ..beforeUpload = (_) async {
          there = left();
          if (fails) throw const CloudError('network', '連不上雲端');
        };
      await pumpApp(tester, signedIn: true, before: (s) => addNote(s, '一則'), overrides: [
        syncWith(cloud),
        exportServiceProvider.overrideWith((ref) => ExportService(
            store: ref.watch(storeProvider),
            sync: ref.watch(syncEngineProvider),
            appVersion: () => '0.1.0',
            cloud: ({required interactive}) => cloud)),
      ]);
      final service =
          ProviderScope.containerOf(tester.element(find.byType(AllKnowNoteApp)), listen: false).read(exportServiceProvider);
      await openMenu(tester, '匯入/匯出');
      await tap(tester, find.widgetWithText(FilledButton, '匯出'));
      await tap(tester, find.text('全部筆記').last);
      await tester.tap(find.descendant(of: find.byType(AlertDialog), matching: find.byType(FilledButton)));
      var said = false;
      for (var i = 0; i < 300 && !(said && service.step.value == null); i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
        await tester.pump(const Duration(milliseconds: 50));
        said = said || find.textContaining(fails ? '連不上雲端' : '已存到你的 Google 雲端硬碟').evaluate().isNotEmpty;
      }
      expect(said, isTrue);
      expect(service.step.value, isNull);
      expect(there, ['export.akn']);
      expect(left(), isEmpty);
      await settle(tester);
    });
  }

  for (final (page, name, settings, shows) in [
    ('the main screen', '小明', const <String, String>{}, '小明的筆記'),
    ('the first-launch page', null, const <String, String>{}, '設定名字'),
    ('the forced-update page', '小明', const {CheckKeys.forceMin: '9.0.0'}, '請更新全知筆記'),
  ]) {
    appTest('returning to the app on $page checks for temporary files that are over', (tester) async {
      late CountingHousekeeping housekeeping;
      await pumpApp(tester, name: name, settings: settings, overrides: [
        appVersionProvider.overrideWithValue('2.0.0'),
        housekeepingProvider.overrideWith((ref) => housekeeping = CountingHousekeeping(
            store: ref.watch(storeProvider),
            fonts: ref.watch(fontManagerProvider),
            diagnostics: ref.watch(diagnosticsProvider))),
      ]);
      expect(find.text(shows), findsOneWidget);
      // Leaving the app and coming back, in the order a phone sends it.
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await settle(tester);
      expect(housekeeping.returns, 1);
    });
  }

}

/// Counts the checks the app starts by itself (opening, returning); asks no server.
class _CountingCheck extends DailyCheckService {
  _CountingCheck({required super.store, required super.auth, required super.api, required super.appVersion});

  var runs = 0;

  @override
  Future<void> maybeRun() async => runs++;
}
