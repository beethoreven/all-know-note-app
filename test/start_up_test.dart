import 'dart:io';
import 'dart:ui' show PlatformDispatcher;

import 'package:all_know_note/data/database.dart';
import 'package:all_know_note/data/store.dart';
import 'package:all_know_note/domain/note.dart';
import 'package:all_know_note/main.dart' as app;
import 'package:all_know_note/state/providers.dart';
import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_sign_in_platform_interface/google_sign_in_platform_interface.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

import 'services/fake_cloud.dart';

/// The phone's folders, under [root].
class _Folders extends PathProviderPlatform {
  _Folders(this.root);

  final String root;

  @override
  Future<String?> getApplicationSupportPath() async => '$root/files';

  @override
  Future<String?> getApplicationCachePath() async => '$root/cache';

  @override
  Future<String?> getTemporaryPath() async => '$root/cache';
}

/// A phone's folders under a new temporary one, and what main() asks the phone for.
Directory _phone(WidgetTester tester) {
  final dir = Directory.systemTemp.createTempSync('akn_main_');
  for (final d in ['files', 'cache', 'no_backup']) {
    Directory('${dir.path}/$d').createSync();
  }
  PathProviderPlatform.instance = _Folders(dir.path);
  GoogleSignInPlatform.instance = FakeGoogle();
  PackageInfo.setMockInitialValues(
      appName: '全知筆記', packageName: 'x', version: '2.1.0', buildNumber: '1', buildSignature: '');
  final messenger = tester.binding.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(const MethodChannel('tw.com.tutorarthur.allknownote/diagnostics'),
      (call) async => call.method == 'noBackupDir' ? '${dir.path}/no_backup' : null);
  messenger.setMockMethodCallHandler(SystemChannels.platform, (_) async => null);
  messenger.setMockStreamHandler(const EventChannel('dev.fluttercommunity.plus/connectivity_status'),
      MockStreamHandler.inline(onListen: (_, _) {}));
  return dir;
}

/// Runs main(), putting the test's error handlers back afterwards.
Future<void> _start(WidgetTester tester, [Future<void> Function()? then]) async {
  final onError = FlutterError.onError, uncaught = PlatformDispatcher.instance.onError;
  await tester.runAsync(() async {
    await app.main();
    FlutterError.onError = onError;
    PlatformDispatcher.instance.onError = uncaught;
    await then?.call();
  });
}

/// Unmounts the app and closes its database, then deletes the phone's folders.
Future<void> _end(WidgetTester tester, Directory dir) async {
  final scope = ProviderScope.containerOf(tester.element(find.byType(Directionality).first), listen: false);
  final store = scope.read(storeProvider);
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(milliseconds: 10));
  await tester.runAsync(store.db.close);
  dir.deleteSync(recursive: true);
}

void main() {
  testWidgets('main() finishes a sign-out that deleted this phone\'s data and was cut off, before the app runs',
      (tester) async {
    final dir = _phone(tester);
    final image = File('${dir.path}/files/images/11111111-1111-4111-8111-111111111111.jpg')
      ..createSync(recursive: true)
      ..writeAsStringSync('x');
    // As the app closed it: signed out and the sync off (one transaction with the mark), notes still there.
    await tester.runAsync(() async {
      Directory('${dir.path}/files/db').createSync(recursive: true);
      final store = Store(AppDb(NativeDatabase(File('${dir.path}/files/db/notes.sqlite'))),
          filesDir: Directory('${dir.path}/files'), cacheDir: Directory('${dir.path}/cache'));
      await store.save(NoteInput(notebookId: await store.defaultNotebook(), title: '前一個帳號的筆記', body: NoteBody.empty));
      await store.setSetting(Keys.userName, '小明');
      await store.setSetting('sign_out_wipe_pending', '1');
      await store.db.close();
    });
    await _start(tester);
    final scope = ProviderScope.containerOf(tester.element(find.byType(Directionality).first), listen: false);
    final store = scope.read(storeProvider);
    final left = await tester.runAsync(() async => (
          notes: (await store.counts())['notes'],
          name: await store.getSetting(Keys.userName),
          mark: await store.getSetting('sign_out_wipe_pending'),
        ));
    expect(left, (notes: 0, name: null, mark: null));
    expect(image.existsSync(), isFalse);
    await _end(tester, dir);
  });

  testWidgets('main() clears what earlier runs left, and the app goes on with that same clean-up', (tester) async {
    final dir = _phone(tester);

    File put(String path, Duration ago) => File('${dir.path}/$path')
      ..createSync(recursive: true)
      ..writeAsStringSync('x')
      ..setLastModifiedSync(DateTime.now().subtract(ago));
    const hour = Duration(hours: 1), day = Duration(days: 1);
    final leftovers = [
      put('files/images/unused.jpg', hour),
      put('files/fonts/3.otf.part', hour),
      put('cache/images/unused.jpg', hour),
      put('cache/images/x.jpg.0e9d5f7e-1111-2222-3333-444455556666.part', hour * 2),
      put('cache/file_picker/0e9d5f7e-1111-2222-3333-444455556666/old.akn', hour),
      put('no_backup/last_native_crash.txt', day * 8),
    ];
    final kept = put('files/fonts/3.otf', day * 30);

    // main() puts its own handlers in place; the test's have to be back before anything is checked.
    await _start(tester, () async {
      for (var i = 0; i < 100 && leftovers.any((f) => f.existsSync()); i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
    });
    expect([for (final f in leftovers) if (f.existsSync()) f.path.substring(dir.path.length + 1)], isEmpty);
    expect(kept.existsSync(), isTrue);

    // The start counts as a check: a return right after looks at nothing.
    await tester.pump();
    final late = put('cache/images/y.jpg.0e9d5f7e-1111-2222-3333-444455556666.part', hour * 2);
    final scope = ProviderScope.containerOf(tester.element(find.byType(Directionality).first), listen: false);
    await tester.runAsync(() => scope.read(housekeepingProvider).onReturn());
    expect(late.existsSync(), isTrue);

    await _end(tester, dir);
  });
}
