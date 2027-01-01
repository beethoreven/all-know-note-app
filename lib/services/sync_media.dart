part of 'sync_engine.dart';

/// The files of notes: uploading them, ending the phone's copies, getting them back, and keeping the
/// cloud's folders in step with the notes.
extension SyncMedia on SyncEngine {
  static const _uploadsAtOnce = 4;

  // ── The cloud's copy ───────────────────────────────────────

  /// The cloud's copy of a file as it is now: the one the table names or, when that is gone or in the
  /// trash, or the table names none (another phone uploaded it), the one with its name. null when there
  /// is none.
  Future<CloudFile?> _cloudCopy(CloudStore cloud, MediaFile f) async {
    final known = (await store.mediaRow(f.id))?.cloudFileId;
    if (known != null) {
      final copy = await cloud.metadata(known);
      if (copy != null && !copy.trashed) return copy;
    }
    final named = await cloud.findByName(f.name);
    if (named != null && known != null) await store.setMediaCloud(f.id, fileId: named.id, md5: named.md5);
    return named;
  }

  /// The file's MD5, read in pieces: a video is tens of megabytes.
  static Future<String> _md5Of(File file) async => (await md5.bind(file.openRead()).first).toString();

  // ── Ending cached copies ───────────────────────────────────

  /// Ends the cached files nobody has looked at for a while (Store.dueCached), all of them. Never throws:
  /// what can't be settled now is asked about again with the next pass.
  ///
  /// ★ One that a note uses goes only when the cloud has it. Otherwise it is the last copy there is (the
  ///   user deleted the cloud's), so it becomes the phone's own again and uploads like a new one.
  Future<void> _endCached() async {
    try {
      final due = await store.dueCached();
      if (due.isNotEmpty) await _end(due, store.isDue);
    } catch (e) {
      AppLog.warn('sync.cached_not_ended', {'type': e.runtimeType.toString()});
    }
  }

  /// Clears every cached file now, however new, by the same rule. Throws when the cloud can't be asked.
  Future<void> clearCached() async {
    if (auth.user == null) throw const NotSignedIn();
    if (!await _rightAccount()) throw const SyncProblem('目前登入的帳號跟雲端同步的帳號不同，請換回原本的帳號');
    await _hold();
    try {
      await _end(await store.allCached(), (_) async => true);
    } finally {
      _release();
    }
  }

  /// Whether the cloud has [file] itself: a copy that tells its MD5, and the same one.
  Future<bool> _sameInCloud(CloudStore cloud, MediaFile f, File file) async {
    final copy = await _cloudCopy(cloud, f);
    return copy != null && copy.md5 != null && copy.md5 == await _md5Of(file);
  }

  /// [still]: whether a file is to go, asked right before it does.
  Future<void> _end(List<MediaFile> files, Future<bool> Function(MediaFile f) still) async {
    final cloud = _cloud(interactive: false);
    final used = await store.mediaInUse();
    var kept = 0;
    await together(files, _uploadsAtOnce, (f) async {
      try {
        // ★ The cloud's copy must be this one, as when the phone's own goes (_freeLocal): a copy of the same
        //   name that is another file, or tells no MD5, would leave no copy of this one anywhere.
        final needless = !used.containsKey(f.id) || await _sameInCloud(cloud, f, store.cachedFile(f));
        // Looked at only now: asking took a while, and it may have been opened meanwhile.
        if (playing.contains(f.id) || !await still(f)) return;
        if (needless) {
          await store.dropCached(f);
        } else if (await store.takeFromCache(f, move: true)) {
          await store.forgetMediaCloud(f.id);
          kept++;
        }
      } on FileSystemException catch (e) {
        // No room for it, or Android cleared the folder just now. It stays for a later pass.
        AppLog.warn('sync.last_copy_stays_cached', {'type': e.runtimeType.toString()});
      } on CloudError catch (e) {
        if (e.kind == 'network') rethrow;
        // The cloud had no answer about this one: the others needn't wait for it.
        AppLog.warn('sync.one_not_ended', {'kind': e.kind});
      }
    });
    AppLog.info('sync.cached_ended', {'n': files.length, 'last_copies': kept});
  }

  // ── Uploading ──────────────────────────────────────────────

  /// Uploads what notes use and the cloud doesn't have, then gives the phone's own file up. [free]:
  /// whether it goes (not while the switch is being turned off, see [_switchingOff]). What only a draft
  /// uses stays on the phone.
  Future<void> _uploadMedia(CloudStore cloud, {required bool free}) async {
    _folderInTrash = false;
    await _lookAtTrashedFolder(cloud);
    await store.recordLocalFiles();
    final used = await store.filesInUse();
    final toUpload = <MediaFile>[], toFree = <MediaFile>[];
    for (final row in await store.mediaRows()) {
      final f = used.notes[row.id];
      if (f == null || !row.hasLocal) continue;
      if (row.cloudFileId == null) {
        toUpload.add(f);
      } else if (free && !used.drafts.containsKey(row.id)) {
        // In the cloud already, and still on the phone: switched off and on again, the app closed before
        // the phone's copy was given up, a file that was being played then, or the cloud told no MD5.
        toFree.add(f);
      }
    }
    await together(toFree, _uploadsAtOnce, (f) async {
      try {
        if (!await _freeIfInCloud(cloud, f)) toUpload.add(f);
      } on CloudError catch (e) {
        if (e.kind == 'network') rethrow;
        // No answer about this one: it stays on the phone, and keeps nothing from being uploaded.
        AppLog.warn('sync.media_not_freed', {'kind': e.kind});
      }
    });
    // Only uploads are held back for Wi‑Fi. Everything above went ahead, and so do downloads: they are
    // what the user is looking at.
    final hold = toUpload.isNotEmpty && await _on(SyncKeys.mediaWifiOnly) && !await _onWifi();
    heldForWifi = hold ? toUpload.length : 0;
    if (toUpload.isEmpty || hold) return;
    // Several small ones at a time: one after another most of the time goes to waiting for Drive's
    // answers. The others alone: they fill the connection by themselves.
    var up = 0, gone = 0;
    final long = toUpload.fold(0, (n, f) => n + f.roughBytes) >= SyncEngine._longFromBytes;
    void tell() {
      if (long) onLongWork?.call('正在上傳圖片與影片（$gone／${toUpload.length}）');
    }

    tell();
    try {
      for (final small in [true, false]) {
        final batch = [for (final f in toUpload) if ((f.kind == MediaKind.image) == small) f];
        await together(batch, small ? _uploadsAtOnce : 1, (f) async {
          try {
            if (await _upload(cloud, f, free: free)) up++;
            gone++;
            tell();
          } catch (_) {
            // Its note was deleted just now, and the file with it: there is nothing to upload any more.
            if (await store.mediaFile(f).exists()) rethrow;
          }
        });
      }
    } finally {
      if (long) onLongWork?.call(null);
    }
    AppLog.info('sync.media', {'up': up});
  }

  /// Uploads the phone's file, then gives it up. false when there was nothing to upload or the upload was
  /// thrown away.
  Future<bool> _upload(CloudStore cloud, MediaFile f, {required bool free}) async {
    final file = store.mediaFile(f);
    if (!await file.exists()) return false;
    final md5Local = await _md5Of(file);
    // The cloud may have it already: another phone's, or this one's from before the app was installed
    // again, or sent without hearing back.
    final there = await _cloudCopy(cloud, f);
    if (there != null && there.md5 == md5Local) {
      await store.setMediaCloud(f.id, fileId: there.id, md5: there.md5);
      if (free) await _freeLocal(f, there.md5);
      return false;
    }
    // Found in the trash by another upload of this pass: none of the others looks for (and makes) a new
    // folder before the user has had a say.
    if (_folderInTrash) throw const CloudError('folder_trashed', _folderTrashed);
    final path = SyncEngine.folderOf(f.kind);
    final key = path.join('/');
    final cached = _folders[key];
    final folder = cached ?? (_folders[key] = await cloud.folder(path));
    CloudFile uploaded;
    try {
      uploaded = await cloud.upload(folder, f.name, file, f.mime);
    } on CloudError catch (e) {
      if (e.kind != 'not_found') rethrow;
      // Deleted for good since it was looked up: looked up (and made) again now, once, so this pass doesn't
      // fail for a folder only this phone remembered.
      _folders.remove(key);
      if (cached == null) rethrow;
      uploaded = await cloud.upload(_folders[key] = await cloud.folder(path), f.name, file, f.mime);
    }
    if (uploaded.trashed) {
      // The folder went to the trash while this pass was running, and everything put into it with it.
      // The pass ends here; the next one looks for the folder again and makes a new one. The user is told
      // until they take the folder out or empty the trash: only they decide about what is in it.
      _folderInTrash = true;
      _folders.remove(key);
      await store.setSetting(SyncKeys.folderTrashed, uploaded.id);
      throw const CloudError('folder_trashed', _folderTrashed);
    }
    if (uploaded.md5 != null && uploaded.md5 != md5Local) {
      // Corrupted on the way: remove the bad copy, keep ours, try again next time.
      AppLog.warn('sync.media_md5_mismatch', {'kind': f.kind.code});
      await cloud.delete(uploaded.id);
      return false;
    }
    if (!await store.setMediaCloud(f.id, fileId: uploaded.id, md5: uploaded.md5)) {
      // Its note was deleted while it was going up, and the phone's file and row with it.
      await cloud.delete(uploaded.id);
      return false;
    }
    if (free) await _freeLocal(f, uploaded.md5);
    return true;
  }

  static const _folderTrashed = '雲端硬碟的「${SyncEngine.rootFolder}」資料夾在垃圾桶裡，圖片與影片只剩那裡的一份。'
      '請到雲端硬碟的垃圾桶把它還原';

  /// What the settings page says while [SyncKeys.folderTrashed] is set.
  static const folderTrashedNotice = _folderTrashed;

  /// Asks about the file that showed the folder in the trash: out of the trash, or gone with an emptied
  /// trash, and the notice goes. Not reachable now: it stays for a later pass.
  Future<void> _lookAtTrashedFolder(CloudStore cloud) async {
    final id = await store.getSetting(SyncKeys.folderTrashed);
    if (id == null) return;
    try {
      final now = await cloud.metadata(id);
      if (now == null || !now.trashed) await store.setSetting(SyncKeys.folderTrashed, null);
    } on CloudError catch (e) {
      if (e.kind == 'network') rethrow;
    }
  }

  /// Gives up a file that the table says is in the cloud. false when the cloud doesn't have it any more;
  /// then it uploads again.
  Future<bool> _freeIfInCloud(CloudStore cloud, MediaFile f) async {
    if (!await store.mediaFile(f).exists()) {
      await store.setMediaLocal(f.id, false);
      return true;
    }
    final copy = await _cloudCopy(cloud, f);
    if (copy == null) {
      AppLog.warn('sync.media_gone_from_cloud', {'kind': f.kind.code});
      await store.forgetMediaCloud(f.id);
      return false;
    }
    return _freeLocal(f, copy.md5);
  }

  /// Gives up the phone's own file (Store.giveUpOwn), and only when [cloudMd5] — what the cloud itself
  /// just reported for its copy — is this file's.
  ///
  /// ★ The cloud's copy is the only one from here on. Nothing reported means nothing was checked: the
  ///   phone's copy stays, and the next pass asks again (_freeIfInCloud).
  ///
  /// false when the cloud's copy turned out to be another file: then the phone's is to go up.
  Future<bool> _freeLocal(MediaFile f, String? cloudMd5) async {
    final file = store.mediaFile(f);
    if (!await file.exists()) {
      await store.setMediaLocal(f.id, false);
      return true;
    }
    if (cloudMd5 == null) {
      AppLog.warn('sync.media_kept', {'kind': f.kind.code, 'checked': false});
      return true;
    }
    if (await _md5Of(file) != cloudMd5) {
      // The cloud's file is another one (one of the same name, or damaged): the phone's goes up again, as
      // when a cached one is found so (_end). Kept until then; read through only this once.
      AppLog.warn('sync.media_kept', {'kind': f.kind.code, 'checked': true});
      await store.forgetMediaCloud(f.id);
      return false;
    }
    // Being played: its file is read again all the time. It goes with a later pass.
    if (playing.contains(f.id)) return true;
    await store.giveUpOwn(f);
    return true;
  }

  // ── In step with the notes ─────────────────────────────────

  /// Once a day, after a pass in which every note arrived: compares the files in the user's Drive with
  /// what the notes use, whichever phone uploaded them.
  ///
  /// - Not used, and there for [Timing.cloudUnusedKeep]: into Drive's trash, where it can still be got
  ///   back for 30 days. A newer one may belong to a note another phone hasn't sent yet. Only once: one that
  ///   the user took out of the trash is left to them.
  /// - Used, but in the trash: taken out again.
  /// - Used, and nowhere in the cloud: uploads again when this phone has it.
  ///
  /// The trash, conflict copies and drafts count as using. Files that aren't a note's (exports, anything
  /// the user put there) are left alone.
  ///
  /// [now]: the user asked for it, so also when today's is done already. Everything else stays as it is.
  Future<void> _reconcile(CloudStore cloud, {required bool now}) async {
    final today = '${TimeRules.today()}';
    if (!now && await store.getSetting(SyncKeys.reconciledDay) == today) return;
    if (await store.anyUnknown()) {
      AppLog.info('sync.reconcile_skipped');
      return;
    }
    // ★ The files first, then what is in use: a file that came after this list isn't judged.
    final live = <String, CloudFile>{}, trashed = <String, CloudFile>{};
    for (final f in await cloud.listFiles()) {
      if (_noteFile(f.name) case final m?) (f.trashed ? trashed : live)[m.id] = f;
    }
    final used = await store.filesInUse();
    final before = DateTime.now().subtract(Timing.cloudUnusedKeep);
    var cleared = 0, restored = 0, again = 0, lost = 0;
    for (final MapEntry(key: id, value: f) in live.entries) {
      if (used.notes.containsKey(id) || used.drafts.containsKey(id)) continue;
      if (f.createdAt == null || f.createdAt!.isAfter(before)) continue;
      // Cleared before and here all the same: the user took it out of the trash, and means to keep it.
      if (f.props.containsKey(clearedMark)) continue;
      await cloud.setTrashed(f.id, true);
      if ((await store.mediaRow(id))?.hasLocal == false) await store.deleteMediaRow(id);
      cleared++;
    }
    for (final f in used.notes.values) {
      if (live[f.id] case final there?) {
        // In use again: once nothing uses it any more it is to go like any other.
        if (there.props.containsKey(clearedMark)) await cloud.setTrashed(there.id, false);
        continue;
      }
      if (trashed[f.id] case final there?) {
        await cloud.setTrashed(there.id, false);
        if ((await cloud.metadata(there.id))?.trashed ?? false) {
          // Still there: it went with its folder, which only the user can take out.
          await store.setSetting(SyncKeys.folderTrashed, there.id);
          throw const CloudError('folder_trashed', _folderTrashed);
        }
        restored++;
        continue;
      }
      final row = await store.mediaRow(f.id);
      if (await store.mediaFile(f).exists() || await store.takeFromCache(f, move: !playing.contains(f.id))) {
        // Here, and the table thinks the cloud has it (or knew nothing of it): it doesn't.
        if (row == null || row.cloudFileId != null) {
          await store.forgetMediaCloud(f.id);
          again++;
        }
      } else {
        lost++;
      }
    }
    await store.setSetting(SyncKeys.mediaLost, lost == 0 ? null : '$lost');
    await store.setSetting(SyncKeys.reconciledDay, today);
    if (again > 0) _againForCloud();
    AppLog.info('sync.reconciled', {'cleared': cleared, 'restored': restored, 'again': again, 'lost': lost});
  }

  /// What a file in the user's Drive is by its name; null when it isn't a note's.
  static MediaFile? _noteFile(String name) {
    final dot = name.lastIndexOf('.');
    if (dot < 1) return null;
    final id = name.substring(0, dot), ext = name.substring(dot + 1);
    if (!_ours.hasMatch(id)) return null;
    final kind = MediaKind.values.where((k) => k.types.containsKey(ext)).firstOrNull;
    return kind == null ? null : MediaFile(id, kind, ext);
  }

  /// The ids the app and the conversion tool make are UUIDs. A picture the user put into the folder
  /// (the app can't see those anyway) or an export isn't named like one.
  static final _ours = RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$');

  // ── Turning it off ─────────────────────────────────────────

  Future<List<MediaFile>> _elsewhere() async => [
        for (final f in (await store.mediaInUse()).values)
          if (!await store.mediaFile(f).exists()) f,
      ];

  /// About how many bytes turning the switch off downloads.
  Future<int> bytesToBringBack() async {
    var sum = 0;
    for (final f in await _elsewhere()) {
      if (!await store.cachedFile(f).exists()) sum += f.roughBytes;
    }
    return sum;
  }

  /// Whether turning the switch off broke off a short while ago: until then nothing is given up on the
  /// phone, or the next try would start from nothing.
  Future<bool> _switchingOff() async {
    final at = int.tryParse(await store.getSetting(SyncKeys.mediaSwitchingOff) ?? '');
    if (at == null) return false;
    final since = DateTime.now().difference(DateTime.fromMillisecondsSinceEpoch(at));
    return since.abs() < Timing.switchOffGoesOn;
  }

  /// Every file back on the phone, then the switch off. Returns how many the cloud doesn't have.
  ///
  /// Without a network it stops where it is and goes on from there next time. Without room on the phone
  /// what this run brought goes again (the cloud has it) and the switch stays on: the phone would
  /// otherwise be left full.
  Future<int> _bringAllBack() async {
    // By what the notes use, not what the table lists: a file uploaded by another phone has no row.
    final elsewhere = await _elsewhere();
    if (elsewhere.isNotEmpty && !await _rightAccount()) throw const SyncProblem(SyncEngine._inOtherAccount);
    final cloud = _cloud(interactive: true);
    final brought = <(MediaFile, bool cached)>[];
    var missing = 0;
    try {
      await store.recordLocalFiles();
      for (final (i, f) in elsewhere.indexed) {
        onLongWork?.call('正在把圖片與影片下載回手機（${i + 1}／${elsewhere.length}）');
        // Copied only while it is being played; the cached one then goes with the next clean-up.
        final cached = await store.takeFromCache(f, move: !playing.contains(f.id));
        if (!cached) {
          if (!await _get(cloud, f, store.mediaFile(f))) {
            missing++;
            continue;
          }
          brought.add((f, false));
          await store.addMedia(f);
        } else {
          brought.add((f, true));
        }
        await store.markUnseen(f);
        // Every time, not once at the start: bringing back many videos can take longer than a day.
        await store.setSetting(SyncKeys.mediaSwitchingOff, '${DateTime.now().millisecondsSinceEpoch}');
      }
      await store.setSetting(SyncKeys.media, null);
      await store.setSetting(SyncKeys.mediaSwitchingOff, null);
      AppLog.info('sync.media_off', {'missing': missing});
      return missing;
    } catch (e, st) {
      if (e is CloudError || e is SyncProblem || e is NotSignedIn || e is DriveNotAuthorized) rethrow;
      AppLog.error('sync.media_off_failed', e, st);
      for (final (f, cached) in brought) {
        if (cached) {
          await store.markSeen(store.mediaFile(f));
          await store.giveUpOwn(f);
        } else {
          await deleteIfThere(store.mediaFile(f));
        }
      }
      // With room again the table can be written.
      for (final (f, _) in brought) {
        // ★ One that another phone uploaded had no row until it was brought here. Left behind, its row would
        //   say that the file is neither here nor in the cloud (_anyOnlyInCloud).
        (await store.mediaRow(f.id))?.cloudFileId == null
            ? await store.deleteMediaRow(f.id)
            : await store.setMediaLocal(f.id, false);
      }
      await store.setSetting(SyncKeys.mediaSwitchingOff, null);
      throw const SyncProblem('下載失敗，手機的空間不足，所以沒有關閉。這次下載的檔案已經清掉，圖片與影片都還在雲端。請先騰出空間再試');
    } finally {
      onLongWork?.call(null);
    }
  }

  Future<bool> _anyOnlyInCloud() async {
    final rows = {for (final r in await store.mediaRows()) r.id: r};
    for (final f in await _elsewhere()) {
      final row = rows[f.id];
      // No row at all: uploaded by another phone, or by this one before the app was installed again.
      if (row == null || row.cloudFileId != null) return true;
    }
    return false;
  }

  // ── Showing files ──────────────────────────────────────────

  /// The file to show or play: the phone's own, the cached one, or a fresh download. null when it can't
  /// be had ([notHad] says why). [progress] tells how far a download is.
  Future<File?> resolve(MediaFile f) async {
    if (await onPhone(f) case final file?) return file;
    // One download per file at a time. ★ Block body: an arrow returning map.remove(id) would return
    // the stored future itself, and the future would wait on itself forever (whenComplete waits for
    // a Future its callback returns).
    return _resolving.putIfAbsent(f.id, () => _toCache(f).whenComplete(() {
          _resolving.remove(f.id);
          _progress[f.id]?.value = null;
        }));
  }

  /// The file when it is on the phone, without downloading; counts as looking at it.
  Future<File?> onPhone(MediaFile f) async {
    for (final file in [store.mediaFile(f), store.cachedFile(f)]) {
      if (await store.markSeen(file)) return file;
    }
    return null;
  }

  /// How much of a file's download has arrived (0–1), null while there is nothing to tell.
  ValueListenable<double?> progress(String id) => _progress.putIfAbsent(id, () => ValueNotifier(null));

  Future<File?> _toCache(MediaFile f) async {
    final progress = _progress.putIfAbsent(f.id, () => ValueNotifier(null));
    final target = store.cachedFile(f);
    final got = await _fetch(f, target,
        onProgress: (received, total) => progress.value = total == null || total <= 0 ? null : received / total);
    return got == Fetched.ok ? target : null;
  }

  /// Runs [use] on a file, for an export: the phone's own, the cached one, or else one downloaded into
  /// [scratch] that goes again right after. Nobody is looking at it, so a cached one stays no longer for
  /// it. A download is tried for several minutes: an export needs every one of them, and a change
  /// from Wi‑Fi to mobile data in the middle of an hour's work must not cost all of it.
  Future<Fetched> withFile(MediaFile f, Directory scratch, Future<void> Function(File file) use) async {
    for (final file in [store.mediaFile(f), store.cachedFile(f)]) {
      if (!await file.exists()) continue;
      try {
        await use(file);
        return Fetched.ok;
      } on PathNotFoundException {
        // Moved or deleted between being found and being opened. It is in the next place.
      }
    }
    final file = File('${scratch.path}/${f.name}');
    final got = await _fetch(f, file, tries: SyncEngine._triesForExport);
    if (got != Fetched.ok) return got;
    try {
      await use(file);
    } finally {
      await deleteIfThere(file);
    }
    return Fetched.ok;
  }

  /// Downloads a file to [target], for showing or packing it.
  Future<Fetched> _fetch(MediaFile f, File target,
      {int tries = 1, void Function(int received, int? total)? onProgress}) async {
    final got = await _tryFetch(f, target, tries, onProgress);
    got == Fetched.ok ? notHad.remove(f.id) : notHad[f.id] = got;
    return got;
  }

  Future<Fetched> _tryFetch(
      MediaFile f, File target, int tries, void Function(int received, int? total)? onProgress) async {
    if (_user == null || _stopping || await store.getSetting(Keys.clearing) != null) return Fetched.signedOut;
    if (!await _rightAccount()) return Fetched.otherAccount;
    for (var n = 1;; n++) {
      try {
        final got = await _get(_cloud(interactive: false), f, target,
            // For an export nobody sits in front of one file: as long as it moves it may take its time.
            limit: tries > 1 ? null : (f.kind == MediaKind.image ? imageLimit : fileLimit),
            onProgress: onProgress);
        return got ? Fetched.ok : Fetched.gone;
      } on NotSignedIn {
        return Fetched.signedOut;
      } on DriveNotAuthorized {
        return Fetched.noPermission;
      } catch (e) {
        AppLog.warn('sync.media_download_failed', {'kind': f.kind.code, 'type': e.runtimeType.toString()});
        if (isNoRoom(e)) return Fetched.noRoom;
        // Waiting doesn't bring a permission back.
        final refused = e is CloudError && e.kind == 'unauthorized';
        if (n == tries || refused && n >= 3) return refused ? Fetched.noPermission : Fetched.unreachable;
        await Future<void>.delayed(retryPause * (n > 4 ? 15 : 1 << (n - 1)));
      }
    }
  }

  /// Gets a file from the cloud to [target], there only once it is whole. false when the cloud doesn't
  /// have it; throws when that can't be told now.
  Future<bool> _get(CloudStore cloud, MediaFile f, File target,
      {Duration? limit, void Function(int received, int? total)? onProgress}) async {
    // Straight by the id in the table: asking first whether it is still there would double the wait for
    // every picture of a note.
    final row = await store.mediaRow(f.id);
    if (row?.cloudFileId case final known?) {
      try {
        await _transfer(cloud, known, row?.cloudMd5, target, limit, onProgress);
        return true;
      } on CloudError catch (e) {
        if (e.kind != 'not_found') rethrow;
      }
    }
    final copy = await _cloudCopy(cloud, f);
    if (copy == null) return false;
    await _transfer(cloud, copy.id, copy.md5, target, limit, onProgress);
    return true;
  }

  Future<void> _transfer(CloudStore cloud, String fileId, String? expected, File target, Duration? limit,
      void Function(int received, int? total)? onProgress) async {
    await target.parent.create(recursive: true);
    // Never in the cache folder, which Android may empty in the middle of it (Store.partOf).
    //
    // A temporary file of its own per attempt: on timeout the download is abandoned but keeps
    // writing, and with a shared name it would write into the next attempt's file — after that
    // one was renamed, into the target itself.
    final tmp = store.partOf(target);
    await tmp.parent.create(recursive: true);
    final generation = _generation;
    final transfer = cloud.downloadToFile(fileId, tmp, onProgress: onProgress);
    try {
      await (limit == null ? transfer : transfer.timeout(limit));
      if (expected != null && await _md5Of(tmp) != expected) {
        throw const CloudError('other', '下載的檔案不完整');
      }
      // Signed out meanwhile, and this phone's data deleted or being deleted: the file was the account's.
      if (generation != _generation || _stopping) throw const NotSignedIn();
      await moveFile(tmp, target);
    } catch (_) {
      await deleteIfThere(tmp);
      // Given up on, the transfer still goes on, and when the cloud hadn't answered yet it only now
      // creates its file: that goes once the transfer ends.
      unawaited(transfer.then((_) {}, onError: (Object _) {}).whenComplete(() => deleteIfThere(tmp)));
      rethrow;
    }
  }
}
