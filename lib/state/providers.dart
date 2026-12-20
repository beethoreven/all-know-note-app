import 'dart:async';
import 'dart:convert';
import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../core/log.dart';
import '../data/store.dart';
import '../domain/note.dart';
import '../domain/note_filter.dart';
import '../services/account_wipe.dart';
import '../services/api_client.dart';
import '../services/auth_service.dart';
import '../services/daily_check.dart';
import '../services/diagnostics.dart';
import '../services/drive_store.dart';
import '../services/export_service.dart';
import '../services/feedback_service.dart';
import '../services/font_manager.dart';
import '../services/housekeeping.dart';
import '../services/image_service.dart';
import '../services/network.dart';
import '../services/platform.dart';
import '../services/reminder_service.dart';
import '../services/screen_awake.dart';
import '../services/sync_engine.dart';
import '../services/text_order.dart';
import '../services/video_service.dart';
import '../services/work_notice.dart';

/// Replaced in main() with the real store; tests pass one on an in-memory database.
final storeProvider = Provider<Store>((ref) => throw UnimplementedError('storeProvider must be overridden in main'));

final imageServiceProvider = Provider<ImageService>((ref) => ImageService(ref.watch(storeProvider)));

final videoServiceProvider = Provider<VideoService>((ref) => VideoService(ref.watch(storeProvider)));

final workNoticeProvider = Provider<WorkNotice>((ref) => WorkNotice());

final screenAwakeProvider =
    Provider<ScreenAwake>((ref) => ScreenAwake(ref.watch(videoServiceProvider).platform.keepScreenOn));

/// Replaced in main() with the initialized service (its sign-in is restored from storage there).
final authServiceProvider =
    Provider<AuthService>((ref) => throw UnimplementedError('authServiceProvider must be overridden in main'));

/// The signed-in account, rebuilt whenever the sign-in changes.
final authUserProvider = Provider<SignedInUser?>((ref) {
  final auth = ref.watch(authServiceProvider);
  void listener() => ref.invalidateSelf();
  auth.addListener(listener);
  ref.onDispose(() => auth.removeListener(listener));
  return auth.user;
});

/// The sign-in state (signed out / signed in / pass expired), rebuilt with it.
final authStateProvider = Provider<AuthState>((ref) {
  ref.watch(authUserProvider);
  final auth = ref.watch(authServiceProvider);
  void listener() => ref.invalidateSelf();
  auth.addListener(listener);
  ref.onDispose(() => auth.removeListener(listener));
  return auth.state;
});

/// Install id and unexpected-exit detection; created and initialized in main().
final diagnosticsProvider =
    Provider<Diagnostics>((ref) => throw UnimplementedError('diagnosticsProvider must be overridden in main'));

/// Downloaded fonts (files/fonts/); replaced in main() with the real folder.
final fontManagerProvider = Provider<FontManager>((ref) => FontManager(Directory('${Directory.systemTemp.path}/akn_fonts')));

/// Cleans up temporary files; replaced in main() with the one that already ran at start-up.
final housekeepingProvider = Provider<Housekeeping>((ref) => Housekeeping(
      store: ref.watch(storeProvider),
      fonts: ref.watch(fontManagerProvider),
      diagnostics: ref.watch(diagnosticsProvider),
    ));

/// The phone's reminders; started by the gate.
final reminderServiceProvider = Provider<ReminderService>((ref) {
  final reminders = ReminderService(ref.watch(storeProvider));
  ref.onDispose(reminders.dispose);
  return reminders;
});

/// The app's version (x.y.z) and build number, read once at start-up in main().
final appVersionProvider = Provider<String>((ref) => '0.0.0');
final buildNumberProvider = Provider<String>((ref) => '0');

final feedbackServiceProvider = Provider<FeedbackService>((ref) => FeedbackService(
      store: ref.watch(storeProvider),
      api: ref.watch(apiClientProvider),
      auth: ref.watch(authServiceProvider),
      diagnostics: ref.watch(diagnosticsProvider),
      appVersion: () => ref.read(appVersionProvider),
      buildNumber: () => ref.read(buildNumberProvider),
      fonts: () => ref.read(dailyCheckProvider).fontCatalog(),
    ));

final apiClientProvider = Provider<ApiClient>((ref) => ApiClient()..auth = ref.watch(authServiceProvider));

final dailyCheckProvider = Provider<DailyCheckService>((ref) => DailyCheckService(
      store: ref.watch(storeProvider),
      auth: ref.watch(authServiceProvider),
      api: ref.watch(apiClientProvider),
      appVersion: () => ref.read(appVersionProvider),
    ));

/// Each time the phone gets onto Wi‑Fi. Its own provider so tests, which have no phone to ask,
/// can put a stream of their own here.
final wifiArrivedProvider = Provider<Stream<void>>((ref) => Network.wifiArrived);

final syncEngineProvider = Provider<SyncEngine>((ref) {
  final auth = ref.watch(authServiceProvider);
  final engine = SyncEngine(
    store: ref.watch(storeProvider),
    auth: auth,
    cloud: ({required interactive}) => GoogleDriveStore(auth, interactive: interactive),
    onWifi: Network.onWifi,
    onLongWork: (text) => ref.read(workNoticeProvider).say(WorkNotice.sync, text),
    inFront: () => switch (WidgetsBinding.instance.lifecycleState) {
      null || AppLifecycleState.resumed || AppLifecycleState.inactive => true,
      _ => false,
    },
  );
  // What was held back for Wi‑Fi goes up as soon as the phone is on it, not at the next pass
  // something else happens to start.
  final wifi = ref.watch(wifiArrivedProvider).listen((_) {
    if (engine.heldForWifi > 0) unawaited(engine.syncNow());
  }, onError: (_) {});
  ref.onDispose(wifi.cancel);
  ref.onDispose(engine.dispose);
  return engine;
});

/// Signing out with the sign-in valid: out first, then this phone's data deleted (account_wipe.dart).
final Provider<AccountWipe> accountWipeProvider = Provider<AccountWipe>((ref) => AccountWipe(
      store: ref.watch(storeProvider),
      auth: ref.watch(authServiceProvider),
      sync: ref.watch(syncEngineProvider),
      noBackupDir: ref.watch(diagnosticsProvider).noBackupDir,
      appVersion: () => ref.read(appVersionProvider),
      transferring: () => ref.read(exportServiceProvider).step.value != null,
    ));

final Provider<ExportService> exportServiceProvider = Provider<ExportService>((ref) {
  final auth = ref.watch(authServiceProvider);
  return ExportService(
    store: ref.watch(storeProvider),
    sync: ref.watch(syncEngineProvider),
    appVersion: () => ref.read(appVersionProvider),
    cloud: ({required interactive}) => GoogleDriveStore(auth, interactive: interactive),
    awake: ref.watch(screenAwakeProvider),
    notice: ref.watch(workNoticeProvider),
    signingOut: () => ref.read(accountWipeProvider).wiping.value,
    freeBytes: () async {
      final mb = (await PlatformInfo.state())['storage_free_mb'];
      return mb is int ? mb * 1024 * 1024 : null;
    },
  );
});

/// Rebuilds when the sync state changes (running / ok / error).
final syncStateProvider = Provider<SyncState>((ref) {
  final engine = ref.watch(syncEngineProvider);
  void listener() => ref.invalidateSelf();
  engine.addListener(listener);
  ref.onDispose(() => engine.removeListener(listener));
  return engine.state;
});

/// Keeps the sign-in on the phone, so it lasts through closing and reopening the app.
///
/// - Which account: Store's settings table (files/db/, which Android's backup takes), so a phone restored
///   from the backup knows the account and only asks for one tap on 登入 (「登入已過期」).
/// - The app pass and its expiry: a file in noBackupFilesDir. ★ Not back in the database: it is a
///   credential and must not travel to another phone with the cloud backup or a device transfer.
///   Versions up to 0.1.7 kept it in the settings table; it is moved out when first read (written to the
///   file first, then removed from the table), so an update doesn't sign anyone out.
///
/// Also whose the notes are ([DataOwners]): Keys.dataOwner, or when not noted yet (1.0.0 and before),
/// the account the cloud sync is bound to.
class StoreAuthStorage implements AuthStorage, AuthStorageAllAtOnce, DataOwners {
  /// [passDir] is for tests; the app asks Android for its no-backup folder.
  StoreAuthStorage(this.store, {this._passDir});

  final Store store;
  final String? _passDir;
  Map<String, String>? _pass;

  static const _passKeys = {AuthService.tokenKey, AuthService.tokenExpiryKey};
  static const fileName = 'auth_pass.json';

  Future<File> _file() async => File(p.join(_passDir ?? await PlatformInfo.noBackupDir(), fileName));

  @override
  Future<bool> clearing() async => await store.getSetting(Keys.clearing) != null;

  @override
  Future<({String sub, String? email})?> dataOwner() async {
    final noted = await store.getSetting(Keys.dataOwner);
    if (noted != null) return (sub: noted, email: await store.getSetting(Keys.dataOwnerEmail));
    final synced = await store.getSetting(SyncKeys.account);
    return synced == null ? null : (sub: synced, email: null);
  }

  /// Notes [user] as the owner when there is none noted, and keeps the e-mail up to date. An owner known
  /// only from the sync is replaced: an older version left that, and the account signed in is what that
  /// version went by (the sync itself refuses another account's Drive).
  @override
  Future<void> claimData(SignedInUser user) => store.db.transaction(() async {
        final noted = await store.getSetting(Keys.dataOwner);
        if (noted != null && noted != user.sub) {
          AppLog.warn('auth.data_owner_kept');
          return;
        }
        if (noted == null) AppLog.info('auth.data_owner_noted');
        await store.setSetting(Keys.dataOwner, user.sub);
        await store.setSetting(Keys.dataOwnerEmail, user.email);
      });

  @override
  Future<String?> read(String key) async {
    if (!_passKeys.contains(key)) return store.getSetting(key);
    try {
      return (await _load())[key];
    } catch (e) {
      // Not readable: the account stays signed in, as 「登入已過期」 at worst.
      AppLog.warn('auth.pass_unreadable', {'type': e.runtimeType.toString()});
      return null;
    }
  }

  /// Pass writes one after another: each rewrites the whole file, and a refused pass can be dropped
  /// while a renewed one is being kept.
  Future<void> _writing = Future.value();

  @override
  Future<void> write(String key, String? value) => writeAll({key: value});

  /// The pass and its expiry in one write of the file; anything else goes to the settings.
  @override
  Future<void> writeAll(Map<String, String?> values) async {
    for (final e in values.entries) {
      if (!_passKeys.contains(e.key)) await store.setSetting(e.key, e.value);
    }
    final pass = {for (final e in values.entries) if (_passKeys.contains(e.key)) e.key: e.value};
    if (pass.isEmpty) return;
    final run = _writing.then((_) => _writePass(pass));
    _writing = run.catchError((Object _) {});
    return run;
  }

  Future<void> _writePass(Map<String, String?> values) async {
    final pass = {...await _load()};
    for (final e in values.entries) {
      final value = e.value;
      value == null ? pass.remove(e.key) : pass[e.key] = value;
    }
    await _save(pass);
    _pass = pass;
  }

  Future<Map<String, String>> _load() async {
    final known = _pass;
    if (known != null) return known;
    var pass = <String, String>{};
    final f = await _file();
    if (await f.exists()) {
      try {
        final raw = jsonDecode(await f.readAsString()) as Map;
        pass = {for (final e in raw.entries) if (e.key is String && e.value is String) e.key as String: e.value as String};
      } catch (e) {
        // A broken file says nothing; the sign-in shows as 「登入已過期」.
        AppLog.warn('auth.pass_file_broken', {'type': e.runtimeType.toString()});
      }
    }
    // Kept in the settings by 0.1.7 and before (which go into Android's backup): moved here once. Only a
    // whole pass, and only when the file has none: what the file has is newer, and half a pass (the app
    // closed while moving it) is worth nothing. Can go once no phone runs 0.1.7 or before.
    final legacy = {for (final k in _passKeys) k: await store.getSetting(k)};
    if (legacy.values.any((v) => v != null)) {
      if (!pass.containsKey(AuthService.tokenKey) && legacy.values.every((v) => v != null)) {
        pass = {for (final e in legacy.entries) e.key: e.value!};
        await _save(pass);
        AppLog.info('auth.pass_moved');
      }
      await store.db.transaction(() async {
        for (final k in _passKeys) {
          await store.setSetting(k, null);
        }
      });
    }
    return _pass = pass;
  }

  Future<void> _save(Map<String, String> pass) async {
    final f = await _file();
    if (pass.isEmpty) {
      // With what a write cut short left behind: it may hold a pass too.
      for (final gone in [f, File('${f.path}.tmp')]) {
        if (await gone.exists()) await gone.delete();
      }
      return;
    }
    await f.parent.create(recursive: true);
    // Whole or not at all: closing the app halfway through must not leave half a pass.
    final tmp = File('${f.path}.tmp');
    await tmp.writeAsString(jsonEncode(pass), flush: true);
    await tmp.rename(f.path);
  }
}

/// Wires the auth service to the backend exchange (none when the backend address isn't set), and clears
/// the account's unsent feedback on signing out. [noBackupDir] is for tests.
AuthService createAuthService(Store store, {ApiClient? api, String? noBackupDir}) {
  final client = api ?? ApiClient();
  return AuthService(StoreAuthStorage(store, passDir: noBackupDir))
    ..exchange = client.configured
        ? (idToken) async {
            try {
              return await client.createSession(idToken);
            } on ApiError catch (e) {
              if (e.status == 401) throw SessionRefused(e.code);
              rethrow;
            }
          }
        : null
    ..onSignedOut = () async => FeedbackService.dropQueue(noBackupDir ?? await PlatformInfo.noBackupDir());
}

class AppSettings {
  const AppSettings(this.raw);

  final Map<String, String> raw;

  String? get userName {
    final v = raw[Keys.userName]?.trim();
    return v == null || v.isEmpty ? null : v;
  }

  /// Follows the system unless the user picked one.
  ThemeMode get themeMode => switch (raw[Keys.theme]) {
        'light' => ThemeMode.light,
        'dark' => ThemeMode.dark,
        _ => ThemeMode.system,
      };

  String get themeCode => raw[Keys.theme] ?? 'system';
}

final settingsProvider =
    StreamProvider<AppSettings>((ref) => ref.watch(storeProvider).watchSettings().map(AppSettings.new));

AppSettings settingsOf(WidgetRef ref) => ref.watch(settingsProvider).value ?? const AppSettings({});

/// The order lists are shown in, kept on this phone.
NoteSort sortOf(WidgetRef ref) => NoteSort.parse(settingsOf(ref).raw[Keys.sort]);

/// The notes of a list, in the chosen order.
final notesProvider = StreamProvider.autoDispose.family<List<NoteSummary>, (NoteFilter, NoteSort)>((ref, key) {
  final (filter, sort) = key;
  final notes = ref.watch(storeProvider).watchNotes(filter, sort: sort);
  return sort == NoteSort.title && !filter.trashed
      ? notes.asyncMap((list) => TextOrder.sorted(list, (n) => n.heading))
      : notes;
});

final notebooksProvider = StreamProvider<List<Notebook>>((ref) =>
    ref.watch(storeProvider).watchNotebooks().asyncMap((all) async {
      // The default one first, then by name.
      final rest = await TextOrder.sorted([for (final b in all) if (!b.isDefault) b], (b) => b.name);
      return [...all.where((b) => b.isDefault), ...rest];
    }));

final tagsProvider = StreamProvider<Map<String, int>>((ref) => ref.watch(storeProvider).watchTags());

final noteProvider =
    StreamProvider.autoDispose.family<Note?, String>((ref, id) => ref.watch(storeProvider).watchNote(id));
