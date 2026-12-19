import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter/foundation.dart';

import '../core/constants.dart';
import '../core/files.dart';
import '../core/log.dart';
import '../core/parallel.dart';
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

  /// The user put the app's Drive folder in the trash: the id of a file found there with it. The notice
  /// stays until that file is out of the trash (the folder taken out) or gone (the trash emptied); a pass
  /// that succeeds into a new folder says nothing about the old one.
  static const folderTrashed = 'sync_folder_trashed';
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

/// What only this phone has, as far as could be told before signing out ([SyncEngine.beforeSignOut]).
class LeftOnPhone {
  const LeftOnPhone({this.notes = 0, this.notebooks = 0, this.files = 0, this.drafts = 0, this.unsure});

  /// Notes and notebooks with changes the cloud doesn't have.
  final int notes, notebooks;

  /// Pictures, GIFs and videos the cloud isn't known to have.
  final int files;

  /// Writing that was never saved: drafts never sync.
  final int drafts;

  /// Why it couldn't be made sure of (the sync failed, no network); null when it could.
  final String? unsure;

  /// Everything is in the cloud.
  bool get nothing => unsure == null && notes + notebooks + files + drafts == 0;

  /// Something here that [shown] didn't count: the user agreed to lose less than this.
  bool isMoreThan(LeftOnPhone shown) =>
      notes > shown.notes || notebooks > shown.notebooks || files > shown.files || drafts > shown.drafts;
}

/// Something only this phone has was added after the user agreed to sign out ([SyncEngine.stoppedFor]).
/// Also when, right before deleting, the sign-in turns out expired or an update is required: nothing is
/// deleted then ([message] says why).
class SignOutChanged implements Exception {
  const SignOutChanged([this.message = '手機上的資料剛剛有變動，沒有登出。請再按一次登出']);

  final String message;

  @override
  String toString() => message;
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
    bool Function()? inFront,
  })  : _cloud = cloud, // ignore: prefer_initializing_formals
        _onWifi = onWifi ?? _always,
        _inFront = inFront ?? _yes;

  static Future<bool> _always() async => true;
  static bool _yes() => true;

  /// Whether the app is in front. The retry after a failure waits for that: returning to the app syncs
  /// anyway, and in the background a pass would only use the battery and the network.
  final bool Function() _inFront;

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

  /// This pass found the cloud changing under it and asked for another itself ([_againForCloud]).
  bool _cloudMoved = false;

  /// Somebody asked for a pass while this one ran (a note saved, a switch turned): that one always runs.
  bool _askedMeanwhile = false;

  /// Passes in a row that asked for another themselves. A file that always reads as changed (broken, or
  /// written by something else) would otherwise keep the sync going round for as long as the app is open.
  int _cloudMovedRuns = 0;
  static const _cloudMovedMost = 3;

  /// The Drive folders' ids as last looked up, by path: not asked again on every pass that uploads. Gone
  /// when the folder turns out to be in the trash or deleted, and with another account.
  final Map<String, String> _folders = {};

  /// This pass found the app's Drive folder in the trash (_SyncMedia._upload).
  bool _folderInTrash = false;

  /// The profile file as last read or written (its id and version) with what this phone had then: the
  /// same again needs no download (_SyncNotes._syncProfile).
  String? _profileKnown;

  /// Another pass, because the cloud changed while this one ran.
  void _againForCloud() {
    _again = true;
    _cloudMoved = true;
  }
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

  /// ★ The look and the taking in one go, with no await between them: waiting for [whenIdle] and taking
  ///   it afterwards left a moment in which a pass asked for meanwhile could take it too.
  Future<void> _hold() async {
    while (_held) {
      await (_released ??= Completer<void>()).future;
    }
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
    // Another account's Drive: everything goes up like new, unless this phone synced with it before.
    if (previous != null) await store.setAsideCloudVersions(previous);
    final kept = await store.keptCloudVersions(user.sub);
    _folders.clear();
    _profileKnown = null;
    await store.setSetting(SyncKeys.folderTrashed, null);

    // ★ All or nothing: stopped half-way with the account still the old one, the next try would keep
    //   these versions as the old account's, and that cloud's older texts would later win over newer ones.
    await store.db.transaction(() async {
      await store.forgetMediaCloud();
      await store.forgetCloudVersions();
      if (kept != null) await store.takeUpCloudVersions(kept);
      await store.setSetting(SyncKeys.reconciledDay, null);
      await store.setSetting(SyncKeys.account, user.sub);
    });
    await store.dropKeptCloudVersions(user.sub);
  }

  static const _inOtherAccount = '有圖片或影片只存在另一個 Google 帳號的雲端硬碟。請先登入原本的帳號，'
      '把「圖片、GIF 與影片存到雲端」關掉，讓它們下載回手機';

  /// Whether the signed-in account is the one the cloud data belongs to.
  ///
  /// ★ Asked with another account, Drive answers "not found" for every file, as if all were deleted.
  Future<bool> _rightAccount() async {
    final account = await store.getSetting(SyncKeys.account);
    return account == null || account == _user?.sub;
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
    // Signing out is stopping the engine (stoppedFor): no pass after the one it waits for, not even one
    // asked for while that one ran.
    if (_stopping) return;
    // Taken before the first await, so two callers can't both start a pass.
    if (_held) {
      _again = true;
      _askedMeanwhile = true;
      return;
    }
    _held = true;
    _cloudMoved = false;
    _askedMeanwhile = false;
    _lastPassOk = false;
    try {
      final user = _user;
      if (user == null) return;
      // Signing out is deleting this phone's data, or was cut off doing it (AccountWipe): with the notes
      // going, a pass would take what the cloud has for unused.
      if (await store.getSetting(Keys.clearing) != null) return;
      if (!await notesOn) {
        _lastRun = DateTime.now();
        // Nothing syncs, but what is in the cache ends all the same.
        if (await _rightAccount()) await _endCached();
        return;
      }
      if (await store.getSetting(SyncKeys.account) != user.sub) {
        await _fail('目前登入的帳號跟雲端同步的帳號不同，請換回原本的帳號');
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
        _lastPassOk = true;
        // Not while the cloud keeps changing under the passes: the retries are what is left then, and
        // their limit must hold (see the end of syncNow).
        if (!_cloudMoved) {
          _retries = 0;
          // A retry still waiting has nothing left to do.
          _retry?.cancel();
          _retry = null;
        }
        await store.setSetting(SyncKeys.lastOk, '${DateTime.now().millisecondsSinceEpoch}');
        await store.setSetting(SyncKeys.lastError, null);
        AppLog.info('sync.ok', {'complete': complete});
      } on DriveNotAuthorized {
        await _fail('需要雲端硬碟的權限，請到 App 設定按「現在同步」');
      } on NotSignedIn {
        await _fail('請先用 Google 帳號登入');
      } on CloudError catch (e) {
        await _fail(e.message);
        _scheduleRetry();
      } catch (e, st) {
        AppLog.error('sync.error', e, st);
        await _fail('同步沒有成功，稍後會自動重試');
        _scheduleRetry();
      } finally {
        if (state == SyncState.running) state = SyncState.error;
      }
    } finally {
      _release();
      notifyListeners();
    }
    if (!_again) {
      _cloudMovedRuns = 0;
      return;
    }
    if (!_cloudMoved || _askedMeanwhile) {
      _cloudMovedRuns = 0;
    } else if (++_cloudMovedRuns > _cloudMovedMost) {
      // Not at once again: the retry, a later return to the app or the next change will.
      _again = false;
      _cloudMovedRuns = 0;
      AppLog.warn('sync.again_stopped');
      _scheduleRetry();
      return;
    }
    _again = false;
    await syncNow();
  }

  /// A sync pass or a switch change is running.
  bool get busy => _held;

  // ── Signing out (account_wipe.dart) ────────────────────────

  /// Before signing out with 「筆記與雲端同步」 on: one pass now (the user is looking, so Google may ask for
  /// access), then what only this phone has. Nothing in the cloud or here is changed by the counting.
  ///
  /// ★ A file the phone keeps only a cached copy of counts unless the cloud's copy is this very one (its
  ///   MD5): the table saying that the cloud has it is no proof (the user may have deleted it there).
  Future<LeftOnPhone> beforeSignOut() async {
    // A pass of its own (interactive), not merged into one that was running: syncNow takes the engine
    // before its first await, so nothing can take it between the look and the call.
    while (true) {
      await whenIdle();
      if (_held) continue;
      await syncNow(interactive: true);
      break;
    }
    await _hold();
    try {
      // How the last pass ended, ours or one that ran right after it. Only a pass that went all the way
      // through counts: one that stopped early (no account, another account's Drive) checked nothing.
      var unsure = _lastPassOk && state == SyncState.ok ? null : (lastError ?? '同步沒有完成');
      final here = await _leftHere();
      var files = here.files;
      final cached = await store.cachedFilesInUse();
      if (unsure != null) {
        files += cached.length;
      } else {
        final cloud = _cloud(interactive: false);
        for (final f in cached) {
          try {
            if (!await _sameInCloud(cloud, f, store.cachedFile(f))) files++;
          } on FileSystemException {
            // Gone from the cache meanwhile: the cloud is all there is of it now, whatever happens here.
          } catch (e) {
            files++;
            unsure ??= e is CloudError ? e.message : '沒辦法確認圖片與影片都在雲端';
          }
        }
      }
      AppLog.info('sync.before_sign_out', {
        'notes': here.notes,
        'notebooks': here.notebooks,
        'files': files,
        'drafts': here.drafts,
        'unsure': unsure != null,
      });
      return LeftOnPhone(
          notes: here.notes, notebooks: here.notebooks, files: files, drafts: here.drafts, unsure: unsure);
    } finally {
      _release();
    }
  }

  /// What only this phone has by its own records, without asking the cloud: unsent changes, drafts, and
  /// the phone's own files ([StoreMedia.ownFilesToKeep]).
  Future<LeftOnPhone> _leftHere() async {
    final unsent = await store.notSentToCloud();
    return LeftOnPhone(
        notes: unsent.notes,
        notebooks: unsent.notebooks,
        drafts: unsent.drafts,
        files: (await store.ownFilesToKeep()).length);
  }

  /// Runs [work] (signing out, then deleting this phone's data) with the sync stopped: a pass under way
  /// is waited for, the retry is called off, and nothing starts until [work] is over (a pass asked for
  /// meanwhile, by returning to the app, Wi‑Fi or the retry, does nothing). Afterwards the engine knows
  /// nothing of the account any more.
  ///
  /// [shown]: what the user was told would be lost. Something more of it here now (a note saved meanwhile)
  /// stops it before [work] with [SignOutChanged].
  ///
  /// ★ Downloads for showing a file run outside the passes. One under way when this starts (or given up on
  ///   by a time limit and still going) doesn't put its file in place any more ([_generation]), and none
  ///   starts meanwhile ([_stopping]): what the account had must not turn up after the wipe.
  Future<void> stoppedFor(Future<void> Function() work, {LeftOnPhone? shown}) async {
    // ★ Everything stops at once, before anything is waited for: new passes (also one asked for while the
    //   running one ends), the retry, new downloads. Only then the pass under way is waited for.
    _stopping = true;
    _again = false;
    _retry?.cancel();
    _retry = null;
    try {
      await _hold();
      // From here on what downloads land is deleted with the rest, or doesn't land at all.
      _generation++;
      try {
        if (shown != null && (await _leftHere()).isMoreThan(shown)) throw const SignOutChanged();
        await work();
      } finally {
        _forgetAccount();
        _release();
      }
    } finally {
      _generation++;
      _stopping = false;
      notifyListeners();
    }
  }

  /// Tests: passes and downloads go on as if this account were signed in when nobody is, so that what
  /// keeps them from the cloud while signing out is seen to be the engine being stopped, and
  /// [Keys.clearing], not merely the account being gone.
  @visibleForTesting
  SignedInUser? debugSignedInEvenSignedOut;

  /// Tests: forgets when the last pass ran, so that [maybeSync] isn't held back by its minimum interval.
  @visibleForTesting
  void debugForgetLastRun() => _lastRun = null;

  SignedInUser? get _user => auth.user ?? debugSignedInEvenSignedOut;

  /// [stoppedFor] is running.
  bool _stopping = false;

  /// Counts [stoppedFor]s begun and ended: a download that began under another one doesn't put its file
  /// in place (_SyncMedia._transfer).
  int _generation = 0;

  /// The last pass went all the way through and ended well.
  bool _lastPassOk = false;

  /// What the engine remembers of the account and its cloud.
  void _forgetAccount() {
    _retry?.cancel();
    _retry = null;
    _retries = 0;
    _again = false;
    _cloudMoved = false;
    _askedMeanwhile = false;
    _cloudMovedRuns = 0;
    _folders.clear();
    _folderInTrash = false;
    _profileKnown = null;
    _lastRun = null;
    heldForWifi = 0;
    notHad.clear();
    arriving.value = null;
    state = SyncState.idle;
    lastError = null;
  }

  Future<void> _fail(String message) async {
    state = SyncState.error;
    lastError = message;
    AppLog.warn('sync.failed');
    notifyListeners();
    // Waited for: the pass isn't over until what it says is stored.
    try {
      await store.setSetting(SyncKeys.lastError, message);
    } catch (e) {
      AppLog.warn('sync.error_not_stored', {'type': e.runtimeType.toString()});
    }
  }

  /// Every 5 minutes after a failure, at most 10 times per half day, while the app is open.
  void _scheduleRetry() {
    if (DateTime.now().difference(_retryWindow) > const Duration(hours: 12)) {
      _retryWindow = DateTime.now();
      _retries = 0;
    }
    if (_retries >= Timing.syncRetriesPerHalfDay || (_retry?.isActive ?? false)) return;
    _retries++;
    _retry = Timer(Timing.syncRetryInterval, () {
      if (_inFront()) unawaited(syncNow());
    });
  }

  @override
  void dispose() {
    _retry?.cancel();
    super.dispose();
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
