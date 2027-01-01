import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:all_know_note/app.dart';
import 'package:all_know_note/core/time.dart';
import 'package:all_know_note/data/database.dart';
import 'package:all_know_note/data/store.dart';
import 'package:all_know_note/domain/note.dart';
import 'package:all_know_note/domain/note_filter.dart';
import 'package:all_know_note/services/api_client.dart';
import 'package:all_know_note/services/auth_service.dart';
import 'package:all_know_note/services/diagnostics.dart';
import 'package:all_know_note/services/housekeeping.dart';
import 'package:all_know_note/services/photo_album.dart';
import 'package:all_know_note/services/reminder_service.dart';
import 'package:all_know_note/services/sync_engine.dart';
import 'package:all_know_note/state/providers.dart';
import 'package:all_know_note/ui/editor/media_source.dart';
import 'package:all_know_note/ui/settings/import_export_page.dart' show plainImportWarning;
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:file_picker/file_picker.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:google_sign_in_platform_interface/google_sign_in_platform_interface.dart';
import 'package:image_picker/image_picker.dart' show XFile;
import 'package:path/path.dart' as p;
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:url_launcher_platform_interface/link.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

import '../services/fake_cloud.dart';
import '../services/fake_reminders.dart';

export '../services/phone.dart' show bodyOf, textBody;

/// "Now" in tests: 2026-11-11 12:00 in Taipei, whatever the computer's time zone.
final fixedNow = DateTime.utc(2026, 11, 11, 4);

/// The phone's storage in the test that is running.
late Directory dir;

/// Its notifications.
late FakeReminders notifications;

/// Call first in main().
void setUpUi() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  setUp(() {
    GoogleSignInPlatform.instance = NoGoogle();
    TimeRules.now = () => fixedNow;
    dir = Directory.systemTemp.createTempSync('akn_ui_');
    notifications = FakeReminders();
  });
  tearDown(() {
    TimeRules.now = DateTime.now;
    dir.deleteSync(recursive: true);
  });
}

Future<Store> pumpApp(
  WidgetTester tester, {
  String? name = '小明',
  Future<void> Function(Store store)? before,
  bool signedIn = false,
  List<Override> overrides = const [],
  Map<String, String> settings = const {},
  Size size = const Size(1080, 2400),
  ApiClient Function(AuthService auth)? api,
  Store Function(AppDb db, Directory filesDir, Directory cacheDir)? storeOf,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  final store = (storeOf ?? (db, files, cache) => Store(db, filesDir: files, cacheDir: cache))(
      AppDb(NativeDatabase.memory()), Directory('${dir.path}/files'), Directory('${dir.path}/cache'));
  final auth = AuthService(StoreAuthStorage(store, passDir: dir.path));
  await tester.runAsync(() async {
    if (name != null) await store.setSetting(Keys.userName, name);
    for (final e in settings.entries) {
      await store.setSetting(e.key, e.value);
    }
    await before?.call(store);
    if (signedIn) {
      await store.setSetting('auth_user', jsonEncode({'sub': 'u1', 'email': 'me@example.com', 'name': '小明'}));
    }
    await auth.init();
  });
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        storeProvider.overrideWithValue(store),
        authServiceProvider.overrideWithValue(auth),
        diagnosticsProvider.overrideWithValue(Diagnostics(store)..noBackupDir = dir.path),
        // No backend in UI tests: the daily check and feedback stay off the network.
        apiClientProvider.overrideWithValue(api?.call(auth) ?? ApiClient(baseUrl: '')),
        reminderServiceProvider.overrideWith((ref) {
          final reminders = ReminderService(store, platform: notifications);
          ref.onDispose(reminders.dispose);
          return reminders;
        }),
        // No phone to ask about its network.
        wifiArrivedProvider.overrideWithValue(const Stream<void>.empty()),
        ...overrides,
      ],
      child: const AllKnowNoteApp(),
    ),
  );
  await settle(tester);
  return store;
}

/// Saves a note as it was written on [at].
Future<Note> addNote(Store store, String title, {String body = NoteBody.empty, String? notebook, DateTime? at}) async {
  TimeRules.now = () => at ?? fixedNow;
  try {
    return await store.save(NoteInput(notebookId: notebook ?? await store.defaultNotebook(), title: title, body: body));
  } finally {
    TimeRules.now = () => fixedNow;
  }
}

Future<List<NoteSummary>> notesIn(WidgetTester tester, Store store, [NoteFilter f = const NoteFilter()]) async =>
    (await tester.runAsync(() => store.watchNotes(f).first))!;

Future<Note> onlyNote(WidgetTester tester, Store store) async =>
    (await tester.runAsync(() async => store.byId((await store.watchNotes(const NoteFilter()).first).single.id)))!;

/// Taps and waits for what it does.
Future<void> tap(WidgetTester tester, Object what) async {
  final f = what is String ? find.text(what) : what as Finder;
  await tester.tap(f);
  await settle(tester);
}

/// Does [work] on the store the way a sync does: next to the running app, whose own database work gets its
/// turns meanwhile (inside runAsync it would get none, and each would wait for the other).
Future<void> meanwhile(WidgetTester tester, Future<void> Function() work) async {
  var done = false;
  Object? failed;
  await tester.runAsync(() async {
    unawaited(work().then((_) => done = true, onError: (Object e) {
      failed = e;
      return done = true;
    }));
  });
  for (var i = 0; i < 100 && !done; i++) {
    await settle(tester);
  }
  expect((done, failed), (true, null));
}

/// Types 匯入 under the warning about a file that isn't encrypted, and confirms. Doesn't wait for the
/// import: a spinner shows while it runs.
Future<void> agreeToPlain(WidgetTester tester) async {
  final dialog = find.byType(AlertDialog);
  // The picker's copy is moved and looked into first, which takes more turns than one tap gets.
  for (var i = 0; i < 10 && dialog.evaluate().isEmpty; i++) {
    await settle(tester);
  }
  expect(find.descendant(of: dialog, matching: find.text(plainImportWarning)), findsOneWidget);
  await tester.enterText(find.descendant(of: dialog, matching: find.byType(TextField)), '匯入');
  await tester.pump();
  await tester.tap(find.descendant(of: dialog, matching: find.widgetWithText(FilledButton, '匯入')));
  await tester.pump();
}

/// Opens an entry of the ⋮ menu at the top.
Future<void> openMenu(WidgetTester tester, String entry) async {
  await tap(tester, find.byTooltip('更多').first);
  await tap(tester, entry);
}

Finder titleField() => find.widgetWithText(TextField, '標題（可以不填）');

T read<T>(WidgetTester tester, dynamic provider) =>
    ProviderScope.containerOf(tester.element(find.byType(AllKnowNoteApp)), listen: false).read(provider) as T;

Override syncWith(FakeCloud cloud) => syncEngineProvider.overrideWith((ref) {
      final engine = SyncEngine(
          store: ref.watch(storeProvider), auth: ref.watch(authServiceProvider), cloud: ({required interactive}) => cloud);
      ref.onDispose(engine.dispose);
      return engine;
    });

/// testWidgets plus the drift clean-up: drift schedules a zero-length timer when its streams are
/// cancelled, so the app is unmounted and that timer run inside the test, then the database closed.
void appTest(String description, Future<void> Function(WidgetTester tester) body) {
  testWidgets(description, (tester) async {
    await body(tester);
    final store = ProviderScope.containerOf(tester.element(find.byType(AllKnowNoteApp)), listen: false).read(storeProvider);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 10));
    await tester.runAsync(store.db.close);
  });
}

/// Pumps frames while letting real async work (the database, files) finish: some rounds at least, and on
/// while something still moves, like the spinner of work under way.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 50 || (i < 250 && tester.binding.hasScheduledFrame); i++) {
    await tester.runAsync(() => Future<void>.delayed(Duration(milliseconds: i < 50 ? 4 : 10)));
    await tester.pump(const Duration(milliseconds: 40));
  }
}

/// What 「存到手機相簿」 hands to the phone from here on; it answers with [code] when given (a failure).
List<Map<Object?, Object?>> albumOf(WidgetTester tester, {String? code}) {
  const channel = MethodChannel('tw.com.tutorarthur.allknownote/album');
  final given = <Map<Object?, Object?>>[];
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
    given.add(call.arguments as Map);
    if (code != null) throw PlatformException(code: code);
    return null;
  });
  addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));
  return given;
}

/// Files looked up by [find] instead of on the phone and in the cloud.
class FilesFrom {
  FilesFrom(this.find, {this.have, this.why});

  Future<File?> Function(MediaFile f) find;

  /// What is told to be on the phone already.
  final Future<File?> Function(MediaFile f)? have;

  /// Why a file can't be had.
  final Fetched? why;

  Override get override => mediaSourceProvider.overrideWith((ref) {
        final real = MediaSource.of(ref.watch(syncEngineProvider), keepScreenOn: (_) async {});
        return MediaSource(
            resolve: (f) => find(f),
            onPhone: (f) async => have?.call(f),
            progress: real.progress,
            whyNot: (f) => (why ?? Fetched.unreachable).why,
            playing: real.playing,
            keepScreenOn: real.keepScreenOn,
            copyToAlbum: (f) => const PhotoAlbum().save(() => find(f), ext: f.ext, mime: f.mime));
      });
}

/// A sync engine that finds two files missing in the cloud when the switch is turned off.
class TwoMissing extends SyncEngine {
  TwoMissing({required super.store, required super.auth, required super.cloud});

  var missing = 2;

  @override
  Future<int> setMediaOn(bool on) async => missing;
}

class CountingHousekeeping extends Housekeeping {
  CountingHousekeeping({required super.store, required super.fonts, required super.diagnostics});

  var returns = 0;

  @override
  Future<void> onReturn() async => returns++;
}

/// The phone's folders in tests: the cache folder at [cache], and the app's own in [dir].
class CacheFolder extends PathProviderPlatform {
  CacheFolder(this.cache);

  final String cache;

  @override
  Future<String?> getTemporaryPath() async => cache;

  @override
  Future<String?> getApplicationSupportPath() async => '${dir.path}/support';
}

/// The system file picker: hands over the file at [next], or nothing.
class FakeFilePicker extends FilePickerPlatform {
  String? next;

  /// Several files picked at once; when set, it is what the picker hands over.
  List<String>? all;

  @override
  Future<List<PlatformFile>> pickFiles({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    int compressionQuality = 0,
    AndroidOptions androidOptions = const AndroidOptions(),
    DarwinOptions darwinOptions = const DarwinOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) async => [for (final path in all ?? [?next]) _PickedFile(path)];

  /// Where "save as" writes what it is handed; null: the user closes it without saving.
  String? saveTo;

  /// The name "save as" suggested, and its MIME type.
  String? suggested, mimeType;

  @override
  bool get supportsSaveFileFromStream => true;

  @override
  Future<Uri?> saveFileFromStream({
    required String fileName,
    required Stream<Uint8List> data,
    required String mimeType,
    String? dialogTitle,
    String? initialDirectory,
    Function(FilePickerStatus)? onFileSaving,
    DarwinOptions darwinOptions = const DarwinOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) async {
    suggested = fileName;
    this.mimeType = mimeType;
    final to = saveTo;
    if (to == null) return null;
    final sink = File(to).openWrite();
    try {
      await sink.addStream(data);
    } finally {
      await sink.close();
    }
    return Uri.file(to);
  }
}

final class _PickedFile extends PlatformFile {
  _PickedFile(this._path);

  final String _path;

  @override
  String get name => p.basename(_path);

  @override
  Uri get uri => Uri.file(_path);

  @override
  XFile get xFile => XFile(_path);

  @override
  int? lengthSync() => File(_path).lengthSync();

  @override
  Future<int?> length() => File(_path).length();

  @override
  Future<Uint8List> readAsBytes() => File(_path).readAsBytes();

  @override
  Stream<Uint8List> readAsByteStream() => File(_path).openRead().map(Uint8List.fromList);
}

/// No real Google in tests; counts silent sign-in attempts, which the app must never make on launch.
class NoGoogle extends GoogleSignInPlatform with MockPlatformInterfaceMixin {
  int lightweightCalls = 0;

  @override
  Future<void> init(InitParameters params) async {}

  @override
  Future<AuthenticationResults?>? attemptLightweightAuthentication(AttemptLightweightAuthenticationParameters params) {
    lightweightCalls++;
    return Future.value(null);
  }

  @override
  bool supportsAuthenticate() => true;

  @override
  Future<AuthenticationResults> authenticate(AuthenticateParameters params) => throw UnimplementedError();

  @override
  bool authorizationRequiresUserInteraction() => false;

  @override
  Future<ClientAuthorizationTokenData?> clientAuthorizationTokensForScopes(
    ClientAuthorizationTokensForScopesParameters params,
  ) async => null;

  @override
  Future<ServerAuthorizationTokenData?> serverAuthorizationTokensForScopes(
    ServerAuthorizationTokensForScopesParameters params,
  ) async => null;

  @override
  Future<void> clearAuthorizationToken(ClearAuthorizationTokenParams params) async {}

  @override
  Future<void> signOut(SignOutParams params) async {}

  @override
  Future<void> disconnect(DisconnectParams params) async {}
}

class FakeLauncher extends UrlLauncherPlatform with MockPlatformInterfaceMixin {
  final opened = <String>[];

  @override
  LinkDelegate? get linkDelegate => null;

  @override
  Future<bool> launchUrl(String url, LaunchOptions options) async {
    opened.add(url);
    return true;
  }
}
