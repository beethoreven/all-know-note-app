part of 'store.dart';

/// The files of notes: pictures, originals, animations, videos.
///
/// A file is in one of two places on the phone. `files/` holds the phone's own: the cloud doesn't have
/// it, or isn't known to. The cache holds copies of what the cloud has: what was just uploaded, and
/// what was downloaded to be looked at. Android clears the cache when storage runs low, or when the app
/// wasn't opened for months; that is no end to rely on, so the app ends these files itself. It goes by
/// the files in the folder, not by the media table: one another phone uploaded has no row here.
extension StoreMedia on Store {
  File mediaFile(MediaFile f) => File('${filesDir.path}/${f.kind.folder}/${f.name}');

  File cachedFile(MediaFile f) => File('${cacheDir.path}/${f.kind.folder}/${f.name}');

  /// Where a download to [target] is written until it is whole, a new name each time. One for the cache
  /// folder is made in the work folder: when storage runs low, Android empties the cache every minute or so,
  /// and a long download would never end.
  File partOf(File target) {
    final name = '${Store.newId()}.part';
    return p.isWithin(cacheDir.path, target.path)
        ? File('${_downloads.path}/$name')
        : File('${target.path}.$name');
  }

  Directory get _downloads => Directory('${filesDir.path}/work/download');

  // ── The table ──────────────────────────────────────────────

  Future<void> addMedia(MediaFile f) => db.into(db.media).insertOnConflictUpdate(MediaCompanion.insert(
      id: f.id, kind: f.kind.code, ext: f.ext, createdAt: TimeRules.nowMs(), hasLocal: const Value(true)));

  Future<MediaRow?> mediaRow(String id) => (db.select(db.media)..where((t) => t.id.equals(id))).getSingleOrNull();

  Future<List<MediaRow>> mediaRows() => db.select(db.media).get();

  /// Notes where a file is in the cloud. [md5] is what the cloud reported for its copy; null when it
  /// reported none. false when the file has no row (any more).
  Future<bool> setMediaCloud(String id, {required String fileId, required String? md5}) async =>
      await (db.update(db.media)..where((t) => t.id.equals(id)))
          .write(MediaCompanion(cloudFileId: Value(fileId), cloudMd5: Value(md5))) >
      0;

  Future<void> setMediaLocal(String id, bool hasLocal) =>
      (db.update(db.media)..where((t) => t.id.equals(id))).write(MediaCompanion(hasLocal: Value(hasLocal)));

  /// Forgets where files are in the cloud: every file's place, or only that of [id].
  Future<void> forgetMediaCloud([String? id]) {
    final rows = db.update(db.media);
    if (id != null) rows.where((t) => t.id.equals(id));
    return rows.write(const MediaCompanion(cloudFileId: Value(null), cloudMd5: Value(null)));
  }

  Future<void> deleteMediaRow(String id) => (db.delete(db.media)..where((t) => t.id.equals(id))).go();

  static MediaFile? fileOf(MediaRow r) {
    final kind = MediaKind.tryParse(r.kind);
    return kind == null || !kind.types.containsKey(r.ext) ? null : MediaFile(r.id, kind, r.ext);
  }

  // ── What is in use ─────────────────────────────────────────

  /// The files that notes use, those in the trash included, and the files drafts use.
  ///
  /// ★ Both as of the same moment. Saving a note moves its text out of the draft: read one after the
  ///   other, a new note could be in neither, and its files would count as unused.
  Future<({Map<String, MediaFile> notes, Map<String, MediaFile> drafts})> filesInUse() => db.transaction(() async {
        Map<String, MediaFile> collect(Iterable<String?> lists) => {
              for (final json in lists)
                for (final f in MediaFile.decode(json!)) f.id: f,
            };
        final n = db.notes, d = db.drafts;
        return (
          notes: collect([
            for (final r in await (db.selectOnly(n)
                  ..addColumns([n.media])
                  ..where(n.deleted.equals(false) & n.media.equals('[]').not()))
                .get())
              r.read(n.media),
          ]),
          drafts: collect([for (final r in await (db.selectOnly(d)..addColumns([d.media])).get()) r.read(d.media)]),
        );
      });

  Future<Map<String, MediaFile>> mediaInUse() async {
    final used = await filesInUse();
    return {...used.drafts, ...used.notes};
  }

  // ── Clean-up ───────────────────────────────────────────────

  /// Once a note is saved or deleted: the files it no longer uses.
  ///
  /// ★ Never fails. The note is stored by now, and an error here would say that it isn't.
  Future<void> tidyUp() async {
    try {
      await cleanupMedia();
    } catch (e) {
      AppLog.warn('store.tidy_up_failed', {'type': e.runtimeType.toString()});
    }
  }

  /// Makes the table say what really is in files/: a file without a row gets one (an import the app was
  /// closed during), and a row that says "only in the cloud" although the file is here is corrected
  /// (the app was closed while bringing it back). Otherwise the sync would never upload such a file, or
  /// never free it.
  Future<void> recordLocalFiles() async {
    final known = {for (final r in await mediaRows()) r.id: r};
    for (final (f, _) in await _mediaIn(filesDir)) {
      final row = known[f.id];
      if (row == null) {
        await addMedia(f);
      } else if (!row.hasLocal) {
        await setMediaLocal(f.id, true);
      }
    }
  }

  /// Deletes the phone's copies of files no note or draft uses. Files touched in the last minute are
  /// kept: the editor may hold a just-added one that isn't in a draft yet. Files in the cache that
  /// nothing uses go too, however new they are. The cloud's copies aren't touched (SyncEngine).
  ///
  /// ★ One that a text in the cloud names although it never went up itself stays for [Timing.cacheKeep]
  ///   after its last use. Another phone may have changed that text at the same time and keep it as a
  ///   conflict copy, and this is the only copy of the file anywhere.
  ///
  /// ★ Not for a moment when a note may be open for editing (returning to the app, a sync pass, the end
  ///   of an import): a picture taken out of the text is in no draft any more, but undo can still bring
  ///   it back. With [onlyOld] it is safe then too: it leaves everything that was added or looked at
  ///   within [Timing.cacheKeep], as what an open note shows was.
  Future<void> cleanupMedia({bool onlyOld = false}) async {
    final cutoff = DateTime.now().subtract(onlyOld ? Timing.cacheKeep : const Duration(minutes: 1));
    final abandoned = DateTime.now().subtract(Timing.partAbandoned);
    // ★ The folders first, then what is in use: a file that came after this list isn't touched, and
    //   whatever came before is in a note or a draft by the time they are read, or too new. Their times
    //   are read now for the same reason: an imported one gets an old time once a note uses it
    //   (markUnseen), and must not look unused and old because of it.
    final files = <(File, DateTime)>[];
    for (final file in await _filesIn(filesDir)) {
      try {
        files.add((file, await file.lastModified()));
      } on FileSystemException {
        // Gone meanwhile: an import or a download under way gave its `.part` file the final name.
      }
    }
    final cached = await _mediaIn(cacheDir);
    final keep = (await mediaInUse()).keys.toSet();
    final wanted = [
      for (final r in await (db.select(db.media)..where((t) => t.unusedAt.isNotNull())).get())
        if (keep.contains(r.id)) r.id,
    ];
    if (wanted.isNotEmpty) {
      await (db.update(db.media)..where((t) => t.id.isIn(wanted))).write(const MediaCompanion(unusedAt: Value(null)));
    }
    for (final (file, modified) in files) {
      try {
        if (file.path.endsWith('.part')) {
          // Left by a download back to the phone or by shrinking a video that the app was closed during.
          if (modified.isBefore(abandoned)) await file.delete();
          continue;
        }
        final id = _parse(file)?.id;
        if (id == null || keep.contains(id)) continue;
        if (await _onlyCopyOfNamed(id) || modified.isAfter(cutoff)) continue;
        await file.delete();
        // ★ Whether the cloud has it is asked in the statement itself: an upload may be writing that into
        //   the row right now.
        await (db.delete(db.media)..where((t) => t.id.equals(id) & t.cloudFileId.isNull())).go();
        await setMediaLocal(id, false);
      } on FileSystemException {
        // Gone meanwhile.
      }
    }
    for (final (f, file) in cached) {
      // The phone's own copy is always used first.
      if (keep.contains(f.id) && !await mediaFile(f).exists()) continue;
      if (onlyOld && !await isDue(f)) continue;
      await deleteIfThere(file);
    }
  }

  /// Whether an unused file has to wait, see [cleanupMedia]; the wait starts when this is first asked.
  Future<bool> _onlyCopyOfNamed(String id) async {
    final row = await mediaRow(id);
    if (row == null || !row.named || row.cloudFileId != null) return false;
    final now = DateTime.now();
    if (row.unusedAt case final since?) {
      return now.difference(DateTime.fromMillisecondsSinceEpoch(since)).abs() < Timing.cacheKeep;
    }
    await (db.update(db.media)..where((t) => t.id.equals(id)))
        .write(MediaCompanion(unusedAt: Value(now.millisecondsSinceEpoch)));
    return true;
  }

  /// Deletes what downloads for the cache folder left that the app was closed during (up to 2.0.0 in that
  /// folder itself).
  Future<void> dropAbandonedDownloads() async {
    final abandoned = DateTime.now().subtract(Timing.partAbandoned);
    final files = [
      ...await _filesIn(cacheDir),
      if (await _downloads.exists()) ...(await _downloads.list().toList()).whereType<File>(),
    ];
    for (final file in files) {
      if (!file.path.endsWith('.part')) continue;
      try {
        if ((await file.lastModified()).isBefore(abandoned)) await file.delete();
      } on FileSystemException {
        // Gone meanwhile: a download got its final name, or Android cleared the folder.
      }
    }
  }

  // ── Copies of what the cloud has ───────────────────────────

  /// Notes that a file is being looked at now (its modified time is when it was added or last looked
  /// at). false when it isn't there any more.
  Future<bool> markSeen(File file) async {
    try {
      await file.setLastModified(DateTime.now());
      return true;
    } on FileSystemException {
      return file.exists();
    }
  }

  /// Notes that nobody has looked at the phone's own file: it came in with many others (an import, the
  /// cloud switch turned off). Once the cloud has it, it doesn't stay for a while like one just added.
  Future<void> markUnseen(MediaFile f) async {
    try {
      await mediaFile(f).setLastModified(DateTime(2000));
    } on FileSystemException {
      // Gone, or it keeps its time: then it stays a while after all.
    }
  }

  /// Gives up the phone's own file, which the cloud has: it becomes a cached one, or goes at once when
  /// nobody has looked at it for [Timing.cacheKeep].
  ///
  /// A move, so no room is needed: a full phone is what the cloud switch is turned on for. Where the
  /// cache folder is storage of its own and nothing can be moved there, the file just goes.
  Future<void> giveUpOwn(MediaFile f) async {
    final own = mediaFile(f), cached = cachedFile(f);
    try {
      if (DateTime.now().difference(await own.lastModified()) <= Timing.cacheKeep) {
        await cached.parent.create(recursive: true);
        await own.rename(cached.path);
      }
    } on FileSystemException catch (e) {
      AppLog.warn('store.not_kept_cached', {'type': e.runtimeType.toString()});
    }
    if (await own.exists()) await own.delete();
    await setMediaLocal(f.id, false);
  }

  /// The cached files nobody has looked at for [Timing.cacheKeep].
  ///
  /// ★ Being old is no reason to delete one that a note uses: it may be the last copy there is. The
  ///   sync asks the cloud first (SyncEngine).
  Future<List<MediaFile>> dueCached() async {
    final now = DateTime.now();
    final due = <MediaFile>[];
    for (final (f, file) in await _mediaIn(cacheDir)) {
      try {
        final unseen = now.difference(await file.lastModified());
        if (unseen > Timing.cacheKeep) due.add(f);
        // The phone's clock was ahead then: counts from now, or it would stay until that day.
        if (unseen < const Duration(minutes: -1)) await file.setLastModified(now);
      } on FileSystemException {
        // Gone meanwhile.
      }
    }
    return due;
  }

  Future<List<MediaFile>> allCached() async => [for (final (f, _) in await _mediaIn(cacheDir)) f];

  /// Whether that (still) holds for one of them: somebody may have opened it since.
  Future<bool> isDue(MediaFile f) async {
    try {
      return DateTime.now().difference(await cachedFile(f).lastModified()) > Timing.cacheKeep;
    } on FileSystemException {
      return false;
    }
  }

  Future<void> dropCached(MediaFile f) => deleteIfThere(cachedFile(f));

  /// Gives the phone a file of its own from the cached one. false when none is cached. With [move] the
  /// cached one is gone afterwards, and no room is needed for a second one. Without, it stays until the
  /// next clean-up.
  Future<bool> takeFromCache(MediaFile f, {bool move = false}) async {
    final cached = cachedFile(f), own = mediaFile(f);
    if (!await cached.exists()) return false;
    await own.parent.create(recursive: true);
    if (move) {
      try {
        await cached.rename(own.path);
        await addMedia(f);
        return true;
      } on FileSystemException {
        // Android may count the cache folder as storage of its own, where nothing moves out of.
      }
    }
    // Under a temporary name until it is whole, like every other file that comes in.
    final part = File('${own.path}.${Store.newId()}.part');
    try {
      await cached.copy(part.path);
      await part.rename(own.path);
    } on PathNotFoundException {
      return false; // Android cleared the folder just now.
    } finally {
      await deleteIfThere(part);
    }
    await addMedia(f);
    if (move) await deleteIfThere(cached);
    return true;
  }

  // ── Before signing out ─────────────────────────────────────

  /// The files that would be lost with the phone's own copies, for signing out: those a note or a draft
  /// uses, and those the cloud's text names but which never went up themselves (kept for a conflict copy
  /// on another phone, see [cleanupMedia]). The cloud isn't asked: a file that is still the phone's own
  /// wasn't given up, so the cloud's copy was never found to be this one.
  Future<List<MediaFile>> ownFilesToKeep() async {
    final used = await mediaInUse();
    final rows = {for (final r in await mediaRows()) r.id: r};
    return [
      for (final (f, _) in await _mediaIn(filesDir))
        if (used.containsKey(f.id) || _namedNeverUp(rows[f.id])) f,
    ];
  }

  static bool _namedNeverUp(MediaRow? r) => r != null && r.named && r.cloudFileId == null;

  /// The files a note or a draft uses that are on the phone only as a cached copy. The cloud is to have
  /// them; whether it does has to be asked (SyncEngine.beforeSignOut).
  Future<List<MediaFile>> cachedFilesInUse() async {
    final used = await mediaInUse();
    return [
      for (final (f, _) in await _mediaIn(cacheDir))
        if (used.containsKey(f.id) && !await mediaFile(f).exists()) f,
    ];
  }

  // ── The space they take ────────────────────────────────────

  /// Bytes of the phone's own files and of the cached ones.
  Future<({int own, int cached})> mediaBytes() async => (own: await _bytesIn(filesDir), cached: await _bytesIn(cacheDir));

  Future<int> _bytesIn(Directory dir) async {
    var sum = 0;
    for (final file in await _filesIn(dir)) {
      try {
        sum += await file.length();
      } on FileSystemException {
        // Gone meanwhile.
      }
    }
    return sum;
  }

  // ── Folders ────────────────────────────────────────────────

  /// The files of notes under [base]. Not the `.part` files of work under way.
  static Future<List<(MediaFile, File)>> _mediaIn(Directory base) async => [
        for (final file in await _filesIn(base))
          if (_parse(file) case final f?) (f, file),
      ];

  /// What a file in one of the folders is, by its folder and name; null when it isn't one of ours.
  static MediaFile? _parse(File file) {
    final segments = file.uri.pathSegments;
    if (segments.length < 2) return null;
    final kind = MediaKind.values.where((k) => k.folder == segments[segments.length - 2]).firstOrNull;
    final name = segments.last, dot = name.indexOf('.');
    if (kind == null || dot < 1) return null;
    final id = name.substring(0, dot), ext = name.substring(dot + 1);
    return kind.types.containsKey(ext) && MediaFile.isId(id) ? MediaFile(id, kind, ext) : null;
  }

  /// The files in the folders of every kind under [base]; none where a folder isn't there.
  static Future<List<File>> _filesIn(Directory base) async {
    final out = <File>[];
    for (final kind in MediaKind.values) {
      try {
        await for (final e in Directory('${base.path}/${kind.folder}').list(followLinks: false)) {
          if (e is File) out.add(e);
        }
      } on FileSystemException {
        // No such folder yet.
      }
    }
    return out;
  }
}
