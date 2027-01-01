import 'dart:convert';
import 'dart:io';

import 'package:all_know_note/app.dart';
import 'package:all_know_note/core/time.dart';
import 'package:all_know_note/domain/note.dart';
import 'package:all_know_note/services/export_crypto.dart';
import 'package:all_know_note/services/export_service.dart';
import 'package:all_know_note/state/providers.dart';
import 'package:all_know_note/ui/settings/import_export_page.dart';
import 'package:archive/archive.dart';
import 'package:file_picker/file_picker.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

import 'helpers.dart';

void main() {
  setUpUi();

  late FakeFilePicker picker;
  late Directory cache, elsewhere;

  setUp(() {
    // The app's cache folder, where Android's picker puts a copy of whatever is picked and where the
    // export's scratch folder is; and somewhere else, where the user saves.
    cache = Directory.systemTemp.createTempSync('akn_ui_cache_');
    elsewhere = Directory.systemTemp.createTempSync('akn_ui_saved_');
    final paths = PathProviderPlatform.instance, pickers = FilePickerPlatform.instance;
    picker = FakeFilePicker();
    PathProviderPlatform.instance = CacheFolder(cache.path);
    FilePickerPlatform.instance = picker;
    addTearDown(() {
      PathProviderPlatform.instance = paths;
      FilePickerPlatform.instance = pickers;
      cache.deleteSync(recursive: true);
      elsewhere.deleteSync(recursive: true);
    });
  });

  /// What is left of the work: in the cache folder, and in the app's own work folder.
  List<String> workFiles() => [
        for (final d in [cache, Directory('${dir.path}/support/work')])
          if (d.existsSync())
            for (final f in d.listSync(recursive: true)) if (f is File) p.basename(f.path),
      ];

  ExportService exports(WidgetTester tester) =>
      ProviderScope.containerOf(tester.element(find.byType(AllKnowNoteApp)), listen: false).read(exportServiceProvider);

  /// Gives the running work real time until [done]; a spinner shows meanwhile, so no pumpAndSettle.
  Future<void> until(WidgetTester tester, bool Function() done) async {
    for (var i = 0; i < 300 && !done(); i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(done(), isTrue);
  }

  Finder blank() => find.byKey(ImportExportPage.blankKey);

  /// The unencrypted export's button (FilledButton.icon is a subtype, which byType doesn't match).
  Finder plainButton() =>
      find.ancestor(of: find.text('不加密匯出'), matching: find.byWidgetPredicate((w) => w is FilledButton));
  final card = find.text('不加密匯出');

  /// Taps the empty space [n] times, each [apart] by the clock after the tap before it.
  Future<void> tapBlank(WidgetTester tester, int n, {Duration apart = const Duration(milliseconds: 100)}) async {
    for (var i = 0; i < n; i++) {
      final at = TimeRules.now().add(apart);
      TimeRules.now = () => at;
      await tester.tap(blank());
      await tester.pump();
    }
  }

  Future<void> leaveAndReturn(WidgetTester tester) async {
    await tap(tester, find.byTooltip('返回'));
    await openMenu(tester, '匯入/匯出');
  }

  group('the hidden way in', () {
    appTest('19 taps show nothing, nor do 20 spread over 11 seconds; 20 within 10 seconds do, counted back from '
        'the last tap; leaving the page hides it again', (tester) async {
      await pumpApp(tester);
      await openMenu(tester, '匯入/匯出');
      expect(card, findsNothing);

      await tapBlank(tester, 19);
      expect(card, findsNothing);
      // The 20th, but long after the first.
      await tapBlank(tester, 1, apart: const Duration(seconds: 11));
      expect(card, findsNothing);

      await leaveAndReturn(tester);
      await tapBlank(tester, 20, apart: const Duration(milliseconds: 11000 ~/ 19 + 1));
      expect(card, findsNothing, reason: 'the 20 span 11 seconds');

      // A stray tap, then 20 quick ones that begin 9.5 seconds after it: a count started by the stray tap
      // and reset 10 seconds later would never reach 20.
      await leaveAndReturn(tester);
      await tapBlank(tester, 1);
      await tapBlank(tester, 1, apart: const Duration(milliseconds: 9500));
      await tapBlank(tester, 18);
      expect(card, findsNothing, reason: 'the 20 counted back reach the stray tap, 11.3 seconds before');
      await tapBlank(tester, 1);
      expect(plainButton(), findsOneWidget);

      final button = tester.widget<FilledButton>(plainButton());
      expect(button.style!.backgroundColor!.resolve({}), plainExportColor);
      expect(button.style!.foregroundColor!.resolve({}), Colors.white);
      expect(button.onPressed, isNotNull);
      expect(find.descendant(of: plainButton(), matching: find.byIcon(Icons.lock_open_rounded)), findsOneWidget);

      await leaveAndReturn(tester);
      expect(card, findsNothing);
    });

    appTest('the empty space is there on a small screen with large text too', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await pumpApp(tester, size: const Size(960, 1440));
      await openMenu(tester, '匯入/匯出');
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -3000));
      await settle(tester);
      expect(tester.getSize(blank()).height, greaterThanOrEqualTo(160));
      await tapBlank(tester, 20);
      await tester.pump();
      expect(plainButton(), findsOneWidget);
    });
  });

  group('the unencrypted export', () {
    Future<void> start(WidgetTester tester) async {
      await openMenu(tester, '匯入/匯出');
      await tapBlank(tester, 20);
      await tap(tester, plainButton());
      await tap(tester, find.text('全部筆記').last);
      expect(find.textContaining('任何人都能打開、拿去用。要用這種方式匯出，請三思。'), findsWidgets);
      await tester.tap(find.widgetWithText(FilledButton, '我了解，仍要匯出'));
    }

    const cloudOnly = '有 1 個圖片或影片只在雲端。要先下載放進來（需要能連上雲端硬碟），還是只匯出手機上有的？';
    Finder inChoice(String text) => find.descendant(
        of: find.ancestor(of: find.text(cloudOnly), matching: find.byType(AlertDialog)), matching: find.text(text));

    appTest('needs no account: it is saved where the user chose, and nothing of it stays in the app', (tester) async {
      picker.saveTo = p.join(elsewhere.path, 'saved.zip');
      await pumpApp(tester, before: (s) => addNote(s, '一則'));
      await start(tester);
      await until(tester, () => exports(tester).step.value == null && find.text('匯出完成').evaluate().isNotEmpty);
      expect(find.text(cloudOnly), findsNothing, reason: 'nothing only in the cloud: no choice to make');
      expect(find.textContaining('已存成不加密的檔案：\n${picker.suggested}'), findsOneWidget);
      expect(find.textContaining('請妥善保管，這個檔案任何人都能打開。'), findsOneWidget);
      expect(find.textContaining('只有用這個 Google 帳號'), findsNothing);
      expect(find.textContaining('登入'), findsNothing, reason: 'no sign-in was asked for');
      expect(picker.suggested, matches(RegExp(r'^全知筆記_不加密_\d{8}_\d{6}\.zip$')));
      expect(picker.mimeType, 'application/zip');
      final saved = File(picker.saveTo!);
      expect(saved.readAsBytesSync().sublist(0, 4), [0x50, 0x4B, 0x03, 0x04]);
      final data = jsonDecode(utf8.decode(ZipDecoder().decodeBytes(saved.readAsBytesSync()).findFile('data.json')!.content));
      expect([for (final n in (data['notes'] as List).cast<Map>()) n['title']], ['一則']);
      expect(workFiles(), isEmpty, reason: 'the readable zip doesn\'t stay');
      await tap(tester, '好');
    });

    appTest('pictures only in the cloud: the user chooses; only what is on the phone, and they are counted',
        (tester) async {
      picker.saveTo = p.join(elsewhere.path, 'saved.zip');
      const id = '00000000-0000-4000-8000-000000000001';
      await pumpApp(tester,
          before: (s) => addNote(s, '有圖', body: bodyOf([{NoteBody.imageType: const ImageRef(id, 10, 10).encode()}])));
      await start(tester);
      await until(tester, () => find.text(cloudOnly).evaluate().isNotEmpty);
      expect(inChoice('取消'), findsOneWidget);
      expect(inChoice('下載後放進來'), findsOneWidget);
      await tester.tap(inChoice('只匯出手機上有的'));
      await until(tester, () => exports(tester).step.value == null && find.text('匯出完成').evaluate().isNotEmpty);
      expect(find.textContaining('有 1 個圖片或影片手機上沒有，沒有放進這個檔案。'), findsOneWidget);
      expect(File(picker.saveTo!).existsSync(), isTrue);
      await tap(tester, '好');
    });

    appTest('cancelled at the choice: nothing is made', (tester) async {
      picker.saveTo = p.join(elsewhere.path, 'saved.zip');
      const id = '00000000-0000-4000-8000-000000000001';
      await pumpApp(tester,
          before: (s) => addNote(s, '有圖', body: bodyOf([{NoteBody.imageType: const ImageRef(id, 10, 10).encode()}])));
      await start(tester);
      await until(tester, () => find.text(cloudOnly).evaluate().isNotEmpty);
      await tap(tester, inChoice('取消'));
      expect(picker.suggested, isNull);
      expect(exports(tester).step.value, isNull);
      expect(workFiles(), isEmpty);
    });

    appTest('the user closing the "save as": it says nothing was saved, and the zip is gone', (tester) async {
      picker.saveTo = null;
      await pumpApp(tester, before: (s) => addNote(s, '一則'));
      await start(tester);
      await until(tester, () => exports(tester).step.value == null && find.text('沒有存檔').evaluate().isNotEmpty);
      expect(find.text('匯出完成'), findsNothing);
      expect(picker.suggested, isNotNull, reason: 'the "save as" was opened');
      expect(workFiles(), isEmpty);
    });
  });

  group('importing a file that isn\'t encrypted', () {
    File pickedCopy(String name, List<int> bytes) =>
        File(p.join(cache.path, 'file_picker', '3f2b8c1e-9a4d-4c7b-8e21-0d5f6a7b8c9d', name))
          ..createSync(recursive: true)
          ..writeAsBytesSync(bytes);

    List<int> package(String id, String title) {
      final data = utf8.encode(jsonEncode({
        'format_version': ExportService.formatVersion,
        'notebooks': const [],
        'notes': [
          {'id': id, 'title': title, 'body': NoteBody.empty, 'created_at': 1, 'updated_at': 2},
        ],
      }));
      return ZipEncoder().encode(Archive()..addFile(ArchiveFile('data.json', data.length, data)));
    }

    /// The start of an export of the app: enough to be told apart.
    List<int> encrypted() => [
          ...AknCrypto.buildHeader(const AknHeader(
              formatVersion: 1, appVersion: '1.0.0', exportedAt: '2026-12-01T00:00:00Z', keyId: 'k', noncePrefix: 'AAAAAAAAAAA=')),
          ...List.filled(64, 7),
        ];

    Finder dialog() => find.byType(AlertDialog);
    Finder confirm() => find.descendant(of: dialog(), matching: find.widgetWithText(FilledButton, '匯入'));

    Future<void> pickAndImport(WidgetTester tester) =>
        tap(tester, find.ancestor(of: find.text('匯入'), matching: find.byWidgetPredicate((w) => w is ButtonStyleButton)));

    appTest('asks for 匯入 to be typed, and no sign-in; cancelled, nothing comes in', (tester) async {
      final store = await pumpApp(tester);
      await openMenu(tester, '匯入/匯出');
      var copy = pickedCopy('notes.zip', package('d-1', '別人給的'));
      picker.next = copy.path;
      await pickAndImport(tester);
      expect(find.textContaining('需要先登入'), findsNothing);
      expect(find.descendant(of: dialog(), matching: find.text(plainImportWarning)), findsOneWidget);
      expect(find.descendant(of: dialog(), matching: find.text('・notes.zip')), findsOneWidget);
      final field = find.descendant(of: dialog(), matching: find.byType(TextField));
      expect(find.descendant(of: dialog(), matching: find.text('請輸入「匯入」')), findsOneWidget);
      expect(tester.widget<FilledButton>(confirm()).onPressed, isNull);
      for (final wrong in ['匯', '匯入吧', '确认']) {
        await tester.enterText(field, wrong);
        await tester.pump();
        expect(tester.widget<FilledButton>(confirm()).onPressed, isNull, reason: wrong);
      }
      await tester.enterText(field, ' 匯入 ');
      await tester.pump();
      expect(tester.widget<FilledButton>(confirm()).onPressed, isNotNull);
      await tap(tester, find.descendant(of: dialog(), matching: find.text('取消')));
      expect(find.text('沒有確認，沒有匯入'), findsOneWidget);
      expect(await notesIn(tester, store), isEmpty);
      expect(copy.existsSync(), isFalse, reason: 'the picker\'s copy goes, refused or not');

      copy = pickedCopy('notes.zip', package('d-1', '別人給的'));
      picker.next = copy.path;
      await pickAndImport(tester);
      await agreeToPlain(tester);
      await until(tester, () => exports(tester).step.value == null && find.textContaining('匯入完成').evaluate().isNotEmpty);
      expect(find.text('匯入完成：新增 1 則'), findsOneWidget);
      expect((await onlyNote(tester, store)).title, '別人給的');
      expect(copy.existsSync(), isFalse);
      await settle(tester);
    });

    appTest('with an encrypted file among them sign-in is still asked for; declined, only that one is left out',
        (tester) async {
      final store = await pumpApp(tester);
      await openMenu(tester, '匯入/匯出');
      final files = [pickedCopy('mine.akn', encrypted()), pickedCopy('a.zip', package('d-1', '一')), pickedCopy('b.zip', package('d-2', '二'))];
      picker.all = [for (final f in files) f.path];
      await pickAndImport(tester);
      expect(find.text('匯出與匯入需要先登入 Google 帳號（金鑰存在你的雲端硬碟）。要現在登入嗎？'), findsOneWidget);
      await tap(tester, find.descendant(of: dialog(), matching: find.text('取消')));
      expect(find.descendant(of: dialog(), matching: find.text('以下 2 個檔案不是加密的：')), findsOneWidget);
      expect(find.descendant(of: dialog(), matching: find.text('・a.zip')), findsOneWidget);
      expect(find.descendant(of: dialog(), matching: find.text('・b.zip')), findsOneWidget);
      await agreeToPlain(tester);
      await until(tester, () => exports(tester).step.value == null && find.textContaining('匯入完成').evaluate().isNotEmpty);
      expect(find.textContaining('匯入了 2 個檔案：新增 2 則'), findsOneWidget);
      expect(find.textContaining('・mine.akn：需要先登入'), findsOneWidget);
      await tap(tester, '好');
      expect({for (final n in await notesIn(tester, store)) n.title}, {'一', '二'});
      expect(workFiles(), isEmpty);
    });

    appTest('the first-launch page goes the same way: the warning, and no sign-in', (tester) async {
      final store = await pumpApp(tester, name: null);
      final copy = pickedCopy('notes.zip', package('d-1', '搬過來的'));
      picker.next = copy.path;
      await tap(tester, find.ancestor(of: find.text('從匯出檔匯入'), matching: find.byWidgetPredicate((w) => w is ButtonStyleButton)));
      expect(find.textContaining('需要先登入'), findsNothing);
      await agreeToPlain(tester);
      await until(tester, () => exports(tester).step.value == null && !copy.existsSync());
      await settle(tester);
      expect((await onlyNote(tester, store)).title, '搬過來的');
    });
  });
}
