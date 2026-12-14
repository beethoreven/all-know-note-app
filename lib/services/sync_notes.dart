part of 'sync_engine.dart';

/// What the local store offers the sync alone.
extension SyncStore on Store {
  /// Forgets what the cloud has: every note and notebook goes up again.
  Future<void> forgetCloudVersions() => db.transaction(() async {
        await db.update(db.notes).write(const NotesCompanion(cloudContentRev: Value(null), cloudMetaRev: Value(null)));
        await (db.update(db.notebooks)..where((t) => t.rev.isNotValue('')))
            .write(const NotebooksCompanion(cloudRev: Value(null)));
      });
}

/// The versions of a note on this phone, without its text.
class _Versions {
  const _Versions(this.id, this.content, this.meta, this.cloudContent, this.cloudMeta, this.deleted);

  final String id, content, meta;
  final String? cloudContent, cloudMeta;
  final bool deleted;

  bool get changed => content != cloudContent || meta != cloudMeta;
}

/// Notes, notebooks and the profile.
///
/// Each is one JSON file in the app's hidden area. The file's properties carry its version names, so one
/// listing tells what changed. See [Notes] for what the two versions of a note are.
extension _SyncNotes on SyncEngine {
  static const prefix = 'akn_';
  static const notePrefix = 'akn_note_';
  static const notebookPrefix = 'akn_notebook_';
  static const profileName = 'akn_profile.json';

  /// The format of the files. One with another number was written by a newer app.
  static const format = 1;
  static const _atOnce = 6;

  /// false when something in the cloud couldn't be read, or changed while the pass ran: then this phone
  /// doesn't have every note, and nothing in the cloud may be judged unused.
  Future<bool> _syncNotes(CloudStore cloud) async {
    await store.defaultNotebook();
    final files = <String, CloudFile>{};
    final doubles = <CloudFile>[];
    for (final f in await cloud.listAppData(prefix)) {
      // Two phones can each create a file that has the same name on both (the profile): the later one
      // counts.
      final other = files[f.name];
      if (other == null) {
        files[f.name] = f;
      } else {
        final later = _at(f) > _at(other) || _at(f) == _at(other) && f.id.compareTo(other.id) > 0;
        files[f.name] = later ? f : other;
        doubles.add(later ? other : f);
      }
    }
    for (final f in doubles) {
      await cloud.delete(f.id);
    }
    var complete = await _syncNotebooks(cloud, files);
    complete = await _syncNoteFiles(cloud, files) && complete;
    await _syncProfile(cloud, files[profileName]);
    if (complete) await store.adoptStrayNotes();
    return complete;
  }

  static int _at(CloudFile f) => int.tryParse(f.props['u'] ?? '') ?? 0;

  static Map<String, CloudFile> _named(Map<String, CloudFile> files, String prefix) => {
        for (final e in files.entries)
          if (e.key.startsWith(prefix) && e.key.endsWith('.json'))
            e.key.substring(prefix.length, e.key.length - 5): e.value,
      };

  /// The content of a cloud file; null when this version can't read it.
  Future<Map<String, Object?>?> _read(CloudStore cloud, CloudFile f) async {
    try {
      final m = (jsonDecode(utf8.decode(await cloud.readAppData(f.id))) as Map).cast<String, Object?>();
      if (m['v'] == format) return m;
    } on FormatException {
      // Not ours, or broken.
    } on TypeError {
      // Likewise.
    } on CloudError catch (e) {
      // Deleted since the listing: the next pass sees what is there.
      if (e.kind != 'not_found') rethrow;
    }
    AppLog.warn('sync.unreadable');
    return null;
  }

  static Uint8List _bytes(Map<String, Object?> m) => Uint8List.fromList(utf8.encode(jsonEncode(m)));

  // ── Notes ──────────────────────────────────────────────────

  Future<bool> _syncNoteFiles(CloudStore cloud, Map<String, CloudFile> all) async {
    final files = _named(all, notePrefix);
    final mine = {for (final v in await _versions()) v.id: v};
    var complete = true, down = 0, up = 0, conflicts = 0;

    final news = [
      for (final e in files.entries)
        if (_isNews(e.value, mine[e.key])) e,
    ];
    Future<void> bring(MapEntry<String, CloudFile> e) async {
      final v = mine[e.key], f = e.value;
      if (v != null && f.props['c'] == v.content && f.props['m'] == v.meta) {
        // Sent before without hearing back.
        return _agreed(v.id, v.content, v.meta);
      }
      final m = await _read(cloud, f);
      final remote = m == null ? null : _decodeNote(m);
      if (remote == null || remote.id != e.key) {
        complete = false;
        return;
      }
      if (remote.contentRev != f.props['c'] || remote.metaRev != f.props['m']) {
        // Written again since the listing, maybe together with a copy the listing doesn't show: see below.
        complete = false;
        _again = true;
        return;
      }
      down++;
      if (await _merge(remote)) conflicts++;
    }

    // ★ What is new before what changed, here and when uploading. Where two texts met, the phone that
    //   noticed keeps one as a new note and changes the other. A phone that got only the change would
    //   think nothing uses the files of the old text any more, and clear one that never went up.
    var arrived = 0;
    Future<void> count(MapEntry<String, CloudFile> e) async {
      await bring(e);
      arriving.value = (done: ++arrived, total: news.length);
    }

    if (news.isNotEmpty) arriving.value = (done: 0, total: news.length);
    try {
      await SyncEngine._together([for (final e in news) if (mine[e.key] == null) e], _atOnce, count);
      await SyncEngine._together([for (final e in news) if (mine[e.key] != null) e], _atOnce, count);
    } finally {
      arriving.value = null;
    }

    // Sent before and gone from the cloud (the user deleted the app's hidden data): they go up again.
    final gone = [for (final v in mine.values) if (v.cloudContent != null && !v.deleted && files[v.id] == null) v.id];
    if (gone.isNotEmpty) {
      await (store.db.update(store.db.notes)..where((t) => t.id.isIn(gone)))
          .write(const NotesCompanion(cloudContentRev: Value(null), cloudMetaRev: Value(null)));
    }

    final changed = [for (final v in await _versions()) if (v.changed) v];
    Future<void> send(_Versions v) async {
      // ★ Read and marked in one: between the two the note could be saved without the file, and the file
      //   deleted, while this text goes to the cloud naming it.
      final row = await store.db.transaction(() async {
        final row = await (store.db.select(store.db.notes)..where((t) => t.id.equals(v.id))).getSingle();
        final files = [for (final f in MediaFile.decode(row.media)) f.id];
        if (files.isNotEmpty) {
          await (store.db.update(store.db.media)..where((t) => t.id.isIn(files)))
              .write(const MediaCompanion(named: Value(true)));
        }
        return row;
      });
      final file = files[v.id];
      if (file == null && row.deleted) {
        // The cloud never had it, or has no trace of it any more.
        return _agreed(row.id, row.contentRev, row.metaRev);
      }
      // Asked once more right before overwriting: another phone may have sent its version meanwhile.
      if (file != null && await _movedOn(cloud, file, row)) {
        complete = false;
        _again = true;
        return;
      }
      final bytes = _bytes(_encodeNote(row));
      final props = {'c': row.contentRev, 'm': row.metaRev, 'd': row.deleted ? '1' : '0', 'u': '${row.updatedAt > row.metaAt ? row.updatedAt : row.metaAt}'};
      file == null
          ? await cloud.createAppData('$notePrefix${row.id}.json', bytes, props: props)
          : await cloud.updateAppData(file.id, bytes, props: props);
      await _agreed(row.id, row.contentRev, row.metaRev);
      up++;
    }

    await SyncEngine._together([for (final v in changed) if (files[v.id] == null) v], _atOnce, send);
    await SyncEngine._together([for (final v in changed) if (files[v.id] != null) v], _atOnce, send);
    if (down > 0) await onNotesChanged?.call();
    AppLog.info('sync.notes', {'down': down, 'up': up, 'conflicts': conflicts, 'complete': complete});
    return complete;
  }

  static bool _isNews(CloudFile f, _Versions? v) => v == null
      // Never had here and deleted for good: nothing to bring in.
      ? f.props['d'] != '1'
      : f.props['c'] != v.cloudContent || f.props['m'] != v.cloudMeta;

  /// Whether the cloud's file has another version by now than the one [row] builds on.
  Future<bool> _movedOn(CloudStore cloud, CloudFile file, NoteRow row) async {
    final now = await cloud.metadata(file.id);
    return now == null || now.props['c'] != row.cloudContentRev || now.props['m'] != row.cloudMetaRev;
  }

  Future<List<_Versions>> _versions() async {
    final n = store.db.notes;
    return [
      for (final r in await (store.db.selectOnly(n)
            ..addColumns([n.id, n.contentRev, n.metaRev, n.cloudContentRev, n.cloudMetaRev, n.deleted]))
          .get())
        _Versions(r.read(n.id)!, r.read(n.contentRev)!, r.read(n.metaRev)!, r.read(n.cloudContentRev),
            r.read(n.cloudMetaRev), r.read(n.deleted)!),
    ];
  }

  /// Notes that the cloud has these versions. A note changed since has newer ones of its own, and goes up
  /// with the next pass.
  Future<void> _agreed(String id, String content, String meta) =>
      (store.db.update(store.db.notes)..where((t) => t.id.equals(id)))
          .write(NotesCompanion(cloudContentRev: Value(content), cloudMetaRev: Value(meta)));

  /// Brings the cloud's version of a note in. Returns whether two versions of the text had to be kept.
  ///
  /// ★ What this phone has is read in the same transaction: the user may have saved the note while the
  ///   cloud's version was on its way, and that is a change like any other.
  ///
  /// - Changed on one side: that side.
  /// - Text changed on both: the later one stays, the other becomes a note of its own.
  /// - Star, notebook, tags, reminder, trash changed on both: the later set.
  /// - Deleted for good on one side, changed on the other without knowing: the note stays.
  Future<bool> _merge(NoteRow remote) => store.db.transaction(() async {
        final db = store.db;
        final mine = await (db.select(db.notes)..where((t) => t.id.equals(remote.id))).getSingleOrNull();
        if (mine == null) {
          if (!remote.deleted) await db.into(db.notes).insert(remote);
          return false;
        }
        final textHere = mine.contentRev != mine.cloudContentRev, metaHere = mine.metaRev != mine.cloudMetaRev;
        final textThere = remote.contentRev != mine.cloudContentRev, metaThere = remote.metaRev != mine.cloudMetaRev;
        var copied = false;
        final NoteRow result;
        if (remote.deleted != mine.deleted) {
          // Deleted here: what the other phone did since is a change this phone didn't know about.
          // Deleted there: the same, when there is one here.
          result = mine.deleted || !(textHere || metaHere) ? remote : mine;
        } else {
          var text = textThere ? remote : mine;
          if (textThere && textHere && !(remote.title == mine.title && remote.body == mine.body)) {
            text = remote.updatedAt > mine.updatedAt ? remote : mine;
            await store.addConflictCopy(identical(text, remote) ? mine : remote);
            copied = true;
          }
          final meta = metaThere && metaHere
              ? (remote.metaAt > mine.metaAt ? remote : mine)
              : metaThere
                  ? remote
                  : mine;
          result = text.copyWith(
            notebookId: meta.notebookId,
            starred: meta.starred,
            tags: meta.tags,
            remindAt: Value(meta.remindAt),
            trashedAt: Value(meta.trashedAt),
            deleted: meta.deleted,
            metaAt: meta.metaAt,
            metaRev: meta.metaRev,
          );
        }
        await db.into(db.notes).insertOnConflictUpdate(result
            .copyWith(cloudContentRev: Value(remote.contentRev), cloudMetaRev: Value(remote.metaRev))
            // toCompanion(false): a row object leaves its null columns out of the update, so a reminder
            // taken away on the other phone would otherwise stay here.
            .toCompanion(false));
        return copied;
      });

  static Map<String, Object?> _encodeNote(NoteRow r) => {
        'v': format,
        'id': r.id,
        'title': r.title,
        'body': r.body,
        'created_at': r.createdAt,
        'updated_at': r.updatedAt,
        'content_rev': r.contentRev,
        'notebook': r.notebookId,
        'starred': r.starred,
        'tags': Store.decodeTags(r.tags),
        'remind_at': r.remindAt,
        'trashed_at': r.trashedAt,
        'deleted': r.deleted,
        'meta_at': r.metaAt,
        'meta_rev': r.metaRev,
      };

  static NoteRow? _decodeNote(Map<String, Object?> m) {
    if (m
        case {
          'id': final String id,
          'title': final String title,
          'body': final String body,
          'created_at': final int createdAt,
          'updated_at': final int updatedAt,
          'content_rev': final String contentRev,
          'notebook': final String notebook,
          'starred': final bool starred,
          'tags': final List<Object?> tags,
          'deleted': final bool deleted,
          'meta_at': final int metaAt,
          'meta_rev': final String metaRev,
        }) {
      final columns = Store.bodyColumns(body);
      return NoteRow(
        id: id,
        notebookId: notebook,
        title: title,
        body: body,
        bodyPlain: columns.bodyPlain.value,
        media: columns.media.value,
        unknown: columns.unknown.value,
        createdAt: createdAt,
        updatedAt: updatedAt,
        contentRev: contentRev,
        cloudContentRev: contentRev,
        starred: starred,
        tags: jsonEncode(tags.whereType<String>().toList()),
        remindAt: m['remind_at'] is int ? m['remind_at'] as int : null,
        trashedAt: m['trashed_at'] is int ? m['trashed_at'] as int : null,
        deleted: deleted,
        metaAt: metaAt,
        metaRev: metaRev,
        cloudMetaRev: metaRev,
      );
    }
    return null;
  }

  // ── Notebooks ──────────────────────────────────────────────

  /// The later change of a notebook wins as a whole.
  Future<bool> _syncNotebooks(CloudStore cloud, Map<String, CloudFile> all) async {
    final db = store.db, files = _named(all, notebookPrefix);
    var complete = true;
    Future<NotebookRow?> row(String id) =>
        (db.select(db.notebooks)..where((t) => t.id.equals(id))).getSingleOrNull();
    for (final MapEntry(key: id, value: f) in files.entries) {
      final mine = await row(id);
      if (mine != null && mine.cloudRev == f.props['r']) continue;
      final m = await _read(cloud, f);
      if (m
          case {
            'id': final String theirId,
            'name': final String name,
            'starred': final bool starred,
            'deleted': final bool deleted,
            'created_at': final int createdAt,
            'changed_at': final int changedAt,
            'rev': final String rev,
          } when theirId == id) {
        await db.transaction(() async {
          final now = await row(id);
          final keep = now != null && now.rev != now.cloudRev && now.changedAt > changedAt;
          await db.into(db.notebooks).insertOnConflictUpdate(keep
              ? now.copyWith(cloudRev: Value(rev))
              : NotebookRow(
                  id: id,
                  name: name,
                  starred: starred,
                  deleted: deleted,
                  createdAt: createdAt,
                  changedAt: changedAt,
                  rev: rev,
                  cloudRev: rev));
        });
      } else {
        complete = false;
      }
    }
    for (final r in await db.select(db.notebooks).get()) {
      final f = files[r.id];
      // The same for both: nothing new; or never sent and deleted since. The first notebook isn't sent
      // until it is changed (its version has no name then).
      if (r.rev == r.cloudRev && (f != null || r.rev.isEmpty || r.deleted)) continue;
      if (f == null && r.deleted) continue;
      final bytes = _bytes({
        'v': format,
        'id': r.id,
        'name': r.name,
        'starred': r.starred,
        'deleted': r.deleted,
        'created_at': r.createdAt,
        'changed_at': r.changedAt,
        'rev': r.rev,
      });
      final props = {'r': r.rev, 'u': '${r.changedAt}'};
      f == null
          ? await cloud.createAppData('$notebookPrefix${r.id}.json', bytes, props: props)
          : await cloud.updateAppData(f.id, bytes, props: props);
      await (db.update(db.notebooks)..where((t) => t.id.equals(r.id)))
          .write(NotebooksCompanion(cloudRev: Value(r.rev)));
    }
    return complete;
  }

  // ── Profile ────────────────────────────────────────────────

  /// The user name and the default notebook. The later choice of each wins.
  Future<void> _syncProfile(CloudStore cloud, CloudFile? file) async {
    const parts = [
      ('user_name', Keys.userName, SyncKeys.userNameAt),
      ('default_notebook', Keys.defaultNotebook, Keys.defaultNotebookAt),
    ];
    final there = file == null ? null : await _read(cloud, file);
    if (file != null && there == null) return;
    final out = <String, Object?>{'v': format};
    var send = false, latest = 0;
    for (final (name, key, atKey) in parts) {
      final value = await store.getSetting(key), at = int.tryParse(await store.getSetting(atKey) ?? '') ?? 0;
      final cloudValue = there?[name], cloudAt = there?['${name}_at'];
      if (cloudValue is String && cloudAt is int && (value == null || cloudAt > at)) {
        if (cloudValue != value || cloudAt != at) {
          await store.setSetting(key, cloudValue);
          await store.setSetting(atKey, '$cloudAt');
        }
        out[name] = cloudValue;
        out['${name}_at'] = cloudAt;
        if (cloudAt > latest) latest = cloudAt;
      } else if (value != null) {
        out[name] = value;
        out['${name}_at'] = at;
        if (at > latest) latest = at;
        if (cloudValue != value || cloudAt != at) send = true;
      }
    }
    if (!send) return;
    final props = {'u': '$latest'};
    file == null
        ? await cloud.createAppData(profileName, _bytes(out), props: props)
        : await cloud.updateAppData(file.id, _bytes(out), props: props);
  }
}
