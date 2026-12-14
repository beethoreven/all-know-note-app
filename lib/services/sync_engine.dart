import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter/foundation.dart';

import '../core/constants.dart';
import '../core/files.dart';
import '../core/log.dart';
import '../core/time.dart';
import '../data/database.dart';
import '../data/store.dart';
import '../domain/note.dart';
import 'auth_service.dart';
import 'drive_store.dart';

part 'sync_media.dart';
part 'sync_notes.dart';

abstract final class SyncKeys {
  /// 「筆記與雲端同步」: '1' when on.
  static const notes = 'sync_notes';

  /// 「圖片、GIF 與影片存到雲端」: '1' when on. Only together with [notes].
  static const media = 'sync_media';

  /// 「只在 Wi‑Fi 上傳圖片與影片」: '1' when on. Off unless the user turns it on.
  static const mediaWifiOnly = 'sync_media_wifi_only';

  /// Set while 「圖片、GIF 與影片存到雲端」 is being turned off: when a file last came back (ms).
  static const mediaSwitchingOff = 'sync_media_switching_off';

  /// The Google account (sub) the cloud data belongs to.
  static const account = 'sync_account';
  static const lastOk = 'sync_last_ok';
  static const lastError = 'sync_last_error';

  /// When the user name was last changed on this phone (ms), to compare with the cloud copy.
  static const userNameAt = 'user_name_at';

  /// The Taiwan day the cloud's files were last compared with the notes (_reconcile).
  static const reconciledDay = 'sync_reconciled_day';

  /// How many files notes use that are neither in the cloud nor here, as of that day.
  static const mediaLost = 'sync_media_lost';
}

enum SyncState { idle, running, ok, error }

/// How getting a file from the cloud ended.
enum Fetched {
  ok(''),
  signedOut('要先登入 Google 帳號才能顯示'),
  otherAccount('存在另一個 Google 帳號的雲端硬碟'),
  noPermission('需要雲端硬碟的權限，請到 App 設定按「現在同步」'),
  noRoom('手機的空間不足'),
  gone('雲端硬碟裡找不到這個檔案'),
  unreachable('需要網路才能顯示');

  const Fetched(this.why);

  /// What to tell the user in the file's place.
  final String why;
}

/// Thrown when turning a cloud switch on or off can't proceed; the message is for the user.
class SyncProblem implements Exception {
  const SyncProblem(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Cloud backup in the user's own Drive. Two switches, the second only together with the first:
///
/// - **筆記與雲端同步** (sync_notes.dart): notes, notebooks and the user name, one file each in the app's
///   hidden Drive area. The phone keeps a full copy of the text.
/// - **圖片、GIF 與影片存到雲端** (sync_media.dart): the files go to visible folders; once the cloud copy's
///   MD5 matches, the phone's own file is given up. It stays in the cache until nobody has looked at it
///   for Timing.cacheKeep, like one downloaded to be looked at.
///
/// ★ Why the second needs the first: any phone may clear files from the cloud that no note uses
///   (_reconcile), and only a phone that has every note can tell.
///
/// Nothing on the phone is deleted unless the cloud step it depends on verifiably succeeded.
class SyncEngine extends ChangeNotifier {
  SyncEngine({
    required this.store,
    required this.auth,
    required CloudStore Function({required bool interactive}) cloud,
    Future<bool> Function()? onWifi,
    this.onNotesChanged,
    this.onLongWork,
    this.retryPause = const Duration(seconds: 2),
    this.imageLimit = ImageSpec.loadTimeout,
    this.fileLimit = VideoSpec.loadTimeout,
  })  : _cloud = cloud, // ignore: prefer_initializing_formals
        _onWifi = onWifi ?? _always;

  static Future<bool> _always() async => true;

  /// Whether the phone is on Wi‑Fi now (network.dart). Only asked when
  /// 「只在 Wi‑Fi 上傳圖片與影片」 is on and there is something to upload.
  final Future<bool> Function() _onWifi;

  /// Called after a pass that brought changes to this phone's notes.
  final Future<void> Function()? onNotesChanged;

  /// Between the tries of a download an export needs.
  final Duration retryPause;

  /// Told what is going on while it takes long (many files going up or coming back); null when it is over.
  final void Function(String? text)? onLongWork;

  /// From here on it counts as long.
  static const _longFromBytes = 20 * 1024 * 1024;

  /// How many of the notes that another phone or an earlier install left in the cloud have arrived in this
  /// pass; null while none are on their way.
  final ValueNotifier<({int done, int total})?> arriving = ValueNotifier(null);

  /// How long showing a picture, or any other file, waits for its download.
  final Duration imageLimit, fileLimit;

  /// Files the last pass left on the phone because 「只在 Wi‑Fi 上傳圖片與影片」 is on and the phone wasn't on
  /// Wi‑Fi. They go up with a pass made on Wi‑Fi.
  int heldForWifi = 0;

  final Store store;
  final AuthService auth;
  final CloudStore Function({required bool interactive}) _cloud;

  static const rootFolder = '全知筆記';

  static List<String> folderOf(MediaKind kind) => [rootFolder, kind.label];

  SyncState state = SyncState.idle;
  String? lastError;
  bool _again = false;
  DateTime? _lastRun;
  Timer? _retry;
  int _retries = 0;
  DateTime _retryWindow = DateTime.now();

  /// A sync pass or a switch change holds the engine; only one at a time. ★ A switch change must not
  /// overlap a pass: turning the files' switch off brings them back while a pass (started by returning to
  /// the app, the retry timer or saving a note) would free them again, leaving the switch off with files
  /// only in the cloud.
  bool _held = false;
  Completer<void>? _released;

  Future<void> _hold() async {
    await whenIdle();
    _held = true;
  }

  /// Completes once no sync pass or switch change is running (including a pass queued meanwhile).
  Future<void> whenIdle() async {
    while (_held) {
      await (_released ??= Completer<void>()).future;
    }
  }

  void _release() {
    _held = false;
    final waiting = _released;
    _released = null;
    waiting?.complete();
  }

  /// Runs a switch change while holding the engine. The screen shows 「正在同步」 meanwhile, so the
  /// switches and 「現在同步」 stay disabled even on a settings page opened again.
  Future<void> _switching(Future<void> Function() change) async {
    await _hold();
    final before = state;
    state = SyncState.running;
    notifyListeners();
    try {
      await change();
    } finally {
      if (state == SyncState.running) state = before == SyncState.running ? SyncState.idle : before;
      _release();
      notifyListeners();
    }
  }

  Future<bool> _on(String key) async => await store.getSetting(key) == '1';

  Future<bool> get notesOn => _on(SyncKeys.notes);

  Future<bool> get mediaOn => _on(SyncKeys.media);

  // ── Switches ───────────────────────────────────────────────

  /// Turns 「筆記與雲端同步」 on or off. Turning on asks for Drive access (a user tap) and binds the cloud
  /// data to the signed-in account. [media]: the other switch along with it (getting notes back on a new
  /// phone).
  Future<void> setNotesOn(bool on, {bool media = false}) async {
    if (!on) {
      if (await mediaOn) throw const SyncProblem('請先關閉「圖片、GIF 與影片存到雲端」');
      await _switching(() async {
        await store.setSetting(SyncKeys.notes, null);
        AppLog.info('sync.notes_off');
      });
      return;
    }
    await _switching(() async {
      await _bindAccount();
      await store.setSetting(SyncKeys.notes, '1');
      if (media) await store.setSetting(SyncKeys.media, '1');
      AppLog.info('sync.notes_on');
    });
    _again = false; // the pass below covers anything asked for meanwhile
    await syncNow(interactive: true);
  }

  /// Turns 「圖片、GIF 與影片存到雲端」 on or off. Turning off first downloads every file that is only in the
  /// cloud back to the phone, and only switches off once all of them are back (otherwise they'd be
  /// unreachable). Returns how many the cloud doesn't have any more, which nothing can bring back.
  Future<int> setMediaOn(bool on) async {
    if (on) {
      if (!await notesOn) throw const SyncProblem('請先打開「筆記與雲端同步」');
      await _switching(() async {
        await _bindAccount();
        await store.setSetting(SyncKeys.media, '1');
        await store.setSetting(SyncKeys.mediaSwitchingOff, null);
        AppLog.info('sync.media_on');
      });
      _again = false;
      await syncNow(interactive: true);
      return 0;
    }
    var missing = 0;
    try {
      await _switching(() async => missing = await _bringAllBack());
    } finally {
      // A pass asked for while switching (e.g. a note saved meanwhile) runs now.
      if (_again) {
        _again = false;
        unawaited(syncNow());
      }
    }
    return missing;
  }

  Future<void> _bindAccount() async {
    final user = auth.user;
    if (user == null) throw const SyncProblem('請先用 Google 帳號登入');
    // Asks for Drive access now, while the user is looking (never from a background sync).
    try {
      await auth.driveAccessToken(interactive: true);
    } on DriveNotAuthorized {
      throw const SyncProblem('需要雲端硬碟的權限才能開啟');
    }
    final previous = await store.getSetting(SyncKeys.account);
    if (previous == user.sub) return;
    if (previous != null && await _anyOnlyInCloud()) throw const SyncProblem(_inOtherAccount);
    // Another account's Drive: nothing is there yet, so everything goes up like new.
    await store.forgetMediaCloud();
    await store.forgetCloudVersions();
    await store.setSetting(SyncKeys.reconciledDay, null);
    await store.setSetting(SyncKeys.account, user.sub);
  }

  static const _inOtherAccount = '有圖片或影片只存在另一個 Google 帳號的雲端硬碟。請先登入原本的帳號，'
      '把「圖片、GIF 與影片存到雲端」關掉，讓它們下載回手機';

  /// Whether the signed-in account is the one the cloud data belongs to.
  ///
  /// ★ Asked with another account, Drive answers "not found" for every file, as if all were deleted.
  Future<bool> _rightAccount() async {
    final account = await store.getSetting(SyncKeys.account);
    return account == null || account == auth.user?.sub;
  }

  // ── Running ────────────────────────────────────────────────

  /// On opening the app or returning to it: at most once a minute.
  Future<void> maybeSync() async {
    final last = _lastRun;
    if (last != null && DateTime.now().difference(last) < Timing.syncMinInterval) return;
    await syncNow();
  }

  /// One sync pass. Never shows a Google screen unless [interactive] (a user tap).
  Future<void> syncNow({bool interactive = false}) async {
    // Taken before the first await, so two callers can't both start a pass.
    if (_held) {
      _again = true;
      return;
    }
    _held = true;
    try {
      final user = auth.user;
      if (user == null) return;
      if (!await notesOn) {
        _lastRun = DateTime.now();
        // Nothing syncs, but what is in the cache ends all the same.
        if (await _rightAccount()) await _endCached();
        return;
      }
      if (await store.getSetting(SyncKeys.account) != user.sub) {
        _fail('目前登入的帳號跟雲端同步的帳號不同，請換回原本的帳號');
        return;
      }
      state = SyncState.running;
      _lastRun = DateTime.now();
      notifyListeners();
      try {
        final cloud = _cloud(interactive: interactive);
        final bool complete;
        try {
          complete = await _syncNotes(cloud);
        } finally {
          // Whatever stops the notes or the uploads (a full Drive, say) must not keep these from ending.
          await _endCached();
        }
        if (await mediaOn) await _uploadMedia(cloud, free: !await _switchingOff());
        if (complete) await _reconcile(cloud, now: interactive);
        state = SyncState.ok;
        lastError = null;
        _retries = 0;
        await store.setSetting(SyncKeys.lastOk, '${DateTime.now().millisecondsSinceEpoch}');
        await store.setSetting(SyncKeys.lastError, null);
        AppLog.info('sync.ok', {'complete': complete});
      } on DriveNotAuthorized {
        _fail('需要雲端硬碟的權限，請到 App 設定按「現在同步」');
      } on NotSignedIn {
        _fail('請先用 Google 帳號登入');
      } on CloudError catch (e) {
        _fail(e.message);
        _scheduleRetry();
      } catch (e, st) {
        AppLog.error('sync.error', e, st);
        _fail('同步沒有成功，稍後會自動重試');
        _scheduleRetry();
      } finally {
        if (state == SyncState.running) state = SyncState.error;
      }
    } finally {
      _release();
      notifyListeners();
    }
    if (_again) {
      _again = false;
      await syncNow();
    }
  }

  void _fail(String message) {
    state = SyncState.error;
    lastError = message;
    unawaited(store.setSetting(SyncKeys.lastError, message));
    AppLog.warn('sync.failed');
    notifyListeners();
  }

  /// Every 5 minutes after a failure, at most 10 times per half day, while the app is open.
  void _scheduleRetry() {
    if (DateTime.now().difference(_retryWindow) > const Duration(hours: 12)) {
      _retryWindow = DateTime.now();
      _retries = 0;
    }
    if (_retries >= Timing.syncRetriesPerHalfDay || (_retry?.isActive ?? false)) return;
    _retries++;
    _retry = Timer(Timing.syncRetryInterval, () => unawaited(syncNow()));
  }

  @override
  void dispose() {
    _retry?.cancel();
    super.dispose();
  }

  /// Runs [run] over [items], at most [atOnce] at a time. After a failure nothing new starts; the
  /// ones in flight finish (each upload frees the phone's copy only after its own check), then
  /// the first failure is thrown, as it would be one at a time.
  static Future<void> _together<T>(List<T> items, int atOnce, Future<void> Function(T item) run) async {
    var next = 0;
    (Object, StackTrace)? failure;
    Future<void> worker() async {
      while (failure == null && next < items.length) {
        final item = items[next++];
        try {
          await run(item);
        } catch (e, st) {
          failure ??= (e, st);
        }
      }
    }

    await Future.wait([for (var i = 0; i < atOnce && i < items.length; i++) worker()]);
    final failed = failure;
    if (failed != null) Error.throwWithStackTrace(failed.$1, failed.$2);
  }

  // ── Showing files ──────────────────────────────────────────

  /// With [retryPause] growing to half a minute, about six minutes without a network.
  static const _triesForExport = 24;

  final Map<String, Future<File?>> _resolving = {};
  final Map<String, ValueNotifier<double?>> _progress = {};

  /// Ids of the files being played now: they stay on the phone meanwhile.
  final Set<String> playing = {};

  /// Why files couldn't be had when they were last asked for, by id.
  final Map<String, Fetched> notHad = {};
}
