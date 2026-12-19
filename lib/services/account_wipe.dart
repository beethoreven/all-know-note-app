import 'dart:io';

import 'package:flutter/foundation.dart';

import '../core/log.dart';
import '../data/store.dart';
import 'auth_service.dart';
import 'cache_leftovers.dart';
import 'daily_check.dart';
import 'diagnostics.dart';
import 'feedback_service.dart';
import 'sync_engine.dart';

/// Signing out from the account sheet (登出, 登出所有裝置) with the sign-in valid: this phone signs out,
/// and then its notes, files and everything else of the account are deleted, so that the next account to
/// sign in starts empty instead of taking them over. The cloud keeps its copy; signing in with the same
/// account again and 「從雲端取回」 brings it back. (With 「登入已過期」 nothing is deleted: only
/// AuthService.signOut.) What the user is asked first is in ui/shell.dart (signOutFlow).
///
/// ★ Signed out first, deleted afterwards, and nothing but this phone touched. The order matters: with the
///   notes gone and the sync still able to run, a pass would take every file in the cloud for unused and
///   put it in the trash, and a note deleted the usual way would be deleted in the cloud too. So:
///   1. The sync is stopped (SyncEngine.stoppedFor): a pass under way is waited for, and none starts until
///      this is over, whatever asks for one (returning to the app, Wi‑Fi, the retry).
///   2. In one transaction: the account, the pass and the sync's switches and account are taken away, and
///      [pendingKey] is set. Then the rest of the sign-out (Google, the pass file, unsent feedback).
///   3. The tables are emptied outright (Store.deleteAllLocalData), not with the app's own deletion, which
///      leaves marks for the sync to carry to the cloud. Then the files.
///   4. [pendingKey] goes.
///   Closed part-way, [finishIfCut] at the next start checks that step 2 holds, does the rest of the
///   sign-out again and finishes the deletion, before the app (and with it the sync) runs at all.
class AccountWipe {
  AccountWipe(
      {required this.store,
      required this.auth,
      required this.noBackupDir,
      this.sync,
      this.appVersion,
      this.leftovers = const CacheLeftovers()});

  /// This app's version, to tell whether an update is required.
  final String Function()? appVersion;

  final Store store;
  final AuthService auth;

  /// Where the unsent feedback is (FeedbackService).
  final String noBackupDir;

  /// Stopped while the work is done; not there at start-up, before the app has made it.
  final SyncEngine? sync;

  /// What pickers and an import the app was closed during left in the cache folder: a picked transfer
  /// package isn't encrypted.
  final CacheLeftovers leftovers;

  /// Set from signing out until everything is deleted (Keys.clearing).
  static const pendingKey = Keys.clearing;

  /// Settings that are this phone's, not the account's, and stay: the look, the order of lists, whether
  /// this phone shows reminders, what the server said about versions, announcements and fonts (a forced
  /// update must not go away by signing out), and the phone's own counts of feedback and crashes. The
  /// rest goes; a setting added later goes too unless it is put here.
  static final keptSettings = <String>{
    pendingKey,
    Keys.theme,
    Keys.sort,
    Keys.reminders,
    CheckKeys.lastOkDay,
    CheckKeys.lastAt,
    CheckKeys.failDay,
    CheckKeys.failCount,
    CheckKeys.failAt,
    CheckKeys.forceMin,
    CheckKeys.forceReason,
    CheckKeys.forceUrl,
    CheckKeys.announcement,
    CheckKeys.announcementSeen,
    CheckKeys.latestVersion,
    CheckKeys.latestNotified,
    CheckKeys.fonts,
    ...FeedbackService.countKeys,
    ...Diagnostics.crashKeys,
  };

  /// Taken away first, together with setting [pendingKey]: signed out, and the sync off and bound to no
  /// account.
  static const _signedOutKeys = [
    AuthService.userKey,
    AuthService.tokenKey,
    AuthService.tokenExpiryKey,
    SyncKeys.notes,
    SyncKeys.media,
    SyncKeys.mediaSwitchingOff,
    SyncKeys.account,
  ];

  /// Tests: runs between emptying the tables and deleting the files.
  @visibleForTesting
  Future<void> Function()? afterTables;

  /// Signs out, then deletes this phone's data. [shown]: what the user was told only this phone has;
  /// should there be more now, nothing happens ([SignOutChanged]).
  ///
  /// Checked again once the sync has stopped, right before signing out: the sign-in must still be valid
  /// (not 「登入已過期」, not stopped by the backend) and no update required. Otherwise nothing happens
  /// ([SignOutChanged]): those never delete anything.
  ///
  /// [wiping] is true from the start until everything is deleted: the app shows nothing else meanwhile,
  /// and nobody can sign in (AuthService.signIn asks [Keys.clearing]).
  Future<void> signOutAndWipe({LeftOnPhone? shown}) async {
    if (wiping.value) throw const SignOutChanged('正在登出，請等它完成');
    wiping.value = true;
    try {
      await sync!.stoppedFor(() async {
        if (auth.state != AuthState.signedIn) {
          throw const SignOutChanged('登入已過期，手機上的資料沒有刪除。要刪除，請先重新登入再登出');
        }
        if (await _updateRequired()) throw const SignOutChanged('要先更新全知筆記，手機上的資料沒有刪除');
        AppLog.info('account_wipe.start');
        await _signOut();
        await _wipe();
      }, shown: shown);
    } finally {
      wiping.value = false;
    }
  }

  /// Signing out and deleting is under way.
  final ValueNotifier<bool> wiping = ValueNotifier(false);

  /// This version is below the minimum the server set (the app shows only the update page then).
  Future<bool> _updateRequired() async {
    final min = await store.getSetting(CheckKeys.forceMin);
    final version = appVersion?.call();
    return min != null && version != null && DailyCheckService.compareVersions(version, min) < 0;
  }

  /// At start-up, before the app runs: finishes a wipe the app was closed during. true when there was one
  /// and it is done.
  ///
  /// ★ Only when it finds the phone signed out, with the sync off and bound to no account, as the first step
  ///   left it (the same transaction set [pendingKey]). Signed in or syncing again means the wipe failed
  ///   earlier and the app went on, and the user signed in again since: what is here now is theirs, and
  ///   isn't deleted without asking. The mark goes then. Either way the sign-out is done again (Google, the
  ///   pass file) before anything is deleted.
  Future<bool> finishIfCut() async {
    if (await store.getSetting(pendingKey) == null) return false;
    final left = [for (final k in _signedOutKeys) if (await store.getSetting(k) != null) k];
    if (auth.user != null || left.isNotEmpty) {
      AppLog.warn('account_wipe.signed_in_again', {'left': left.length, 'user': auth.user != null});
      await store.setSetting(pendingKey, null);
      return false;
    }
    AppLog.info('account_wipe.resumed');
    await _signOut();
    await _wipe();
    return true;
  }

  Future<void> _signOut() async {
    await store.db.transaction(() async {
      await store.setSetting(pendingKey, '1');
      for (final k in _signedOutKeys) {
        await store.setSetting(k, null);
      }
    });
    await auth.signOut();
    try {
      // AuthService.onSignedOut does it too in the app; here as well, so that it doesn't depend on that.
      await FeedbackService.dropQueue(noBackupDir);
    } on FileSystemException catch (e) {
      // Each item names the account it was written under, and is dropped for another one anyway.
      AppLog.warn('account_wipe.feedback_left', {'type': e.runtimeType.toString()});
    }
  }

  Future<void> _wipe() async {
    await store.deleteAllLocalData(keep: keptSettings);
    await afterTables?.call();
    try {
      await store.deleteAllLocalFiles();
    } on FileSystemException catch (e) {
      // ★ Not left for the next start: by then someone may have signed in and written new notes, whose
      //   files the next try would delete. What stays is no note's any more: the clean-up of files
      //   nobody uses takes it (Store.cleanupMedia).
      AppLog.warn('account_wipe.files_left', {'type': e.runtimeType.toString()});
    }
    // No picker is open and nothing is being transferred: signing out waits for those (signOutFlow).
    await leftovers.sweep();
    // The usage log and what native crashes left: feedback sends them along, and the next account's must
    // not carry what was done under this one.
    await AppLog.clear();
    for (final crash in Diagnostics.crashFilesIn(noBackupDir)) {
      try {
        if (await crash.exists()) await crash.delete();
      } on FileSystemException catch (e) {
        AppLog.warn('account_wipe.crash_text_left', {'type': e.runtimeType.toString()});
      }
    }
    await store.setSetting(pendingKey, null);
    try {
      // What was deleted doesn't stay readable in the database file's free pages.
      await store.db.customStatement('VACUUM');
    } catch (e) {
      AppLog.warn('account_wipe.vacuum_failed', {'type': e.runtimeType.toString()});
    }
    AppLog.info('account_wipe.done');
  }
}
