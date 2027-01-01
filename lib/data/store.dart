import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:path/path.dart' as p;

import '../core/constants.dart';
import '../core/files.dart';
import '../core/log.dart';
import '../core/text.dart';
import '../core/text.dart' as text_rules show newId;
import '../core/time.dart';
import '../domain/note.dart';
import '../domain/note_filter.dart';
import 'database.dart';

part 'store_media.dart';

/// Setting keys.
abstract final class Keys {
  static const userName = 'user_name';
  static const theme = 'theme'; // 'system' (default) | 'light' | 'dark'
  static const sort = 'note_sort'; // NoteSort.code

  /// '0': this phone shows no reminders.
  static const reminders = 'reminders';

  /// The notebook new notes go to, and when that was chosen (ms).
  static const defaultNotebook = 'default_notebook';
  static const defaultNotebookAt = 'default_notebook_at';

  /// Whose the notes on this phone are: the Google account (sub) that first signed in with them here, and
  /// its e-mail for telling the user. Another account can't sign in until they are deleted, by signing out
  /// with this one (AuthService.signIn, services/account_wipe.dart). In the database, so they go with the
  /// notes into Android's backup and come back with them.
  static const dataOwner = 'data_owner';
  static const dataOwnerEmail = 'data_owner_email';

  /// Set while signing out deletes this phone's data, from the moment it signs out until the last file is
  /// gone (services/account_wipe.dart). Meanwhile nothing syncs and nobody can sign in, also after the app
  /// was closed in the middle, until the next start has finished it.
  static const clearing = 'sign_out_wipe_pending';
}

/// A user-facing reason a save was refused.
class InputProblem implements Exception {
  const InputProblem(this.message);

  final String message;

  @override
  String toString() => message;
}

/// All reads and writes of local data go through here. The files of notes are in store_media.dart.
class Store {
  Store(this.db, {required this.filesDir, Directory? cacheDir})
      : cacheDir = cacheDir ?? Directory('${filesDir.path}_cache');

  final AppDb db;

  /// Holds one folder per MediaKind with the phone's own files.
  final Directory filesDir;

  /// The same folders for files that are in the cloud and stay on the phone for a while.
  final Directory cacheDir;

  static String newId() => text_rules.newId();

  /// Every phone starts with this notebook, under the same id, so that two phones don't each bring one.
  static const firstNotebook = 'default';
  static const firstNotebookName = '我的記事本';

  // ── Settings ───────────────────────────────────────────────

  Stream<Map<String, String>> watchSettings() =>
      db.select(db.settings).watch().map((rows) => {for (final r in rows) r.key: r.value});

  Future<String?> getSetting(String key) async =>
      (await (db.select(db.settings)..where((t) => t.key.equals(key))).getSingleOrNull())?.value;

  /// Stores a setting; null deletes it.
  ///
  /// The same value again isn't written: every write starts over whatever watches the settings (the note
  /// lists, the reminders, the screens), and the sync and the daily check note down a lot that rarely
  /// changes. Read and written in one transaction, so a later call can't be skipped for an earlier one.
  Future<void> setSetting(String key, String? value) => db.transaction(() async {
        if (await getSetting(key) == value) return;
        value == null
            ? await deleteSetting(key)
            : await db.into(db.settings).insertOnConflictUpdate(SettingsCompanion.insert(key: key, value: value));
      });

  Future<void> deleteSetting(String key) => (db.delete(db.settings)..where((t) => t.key.equals(key))).go();

  Future<Map<String, String>> allSettings() async =>
      {for (final r in await db.select(db.settings).get()) r.key: r.value};

  // ── Notebooks ──────────────────────────────────────────────

  SimpleSelectStatement<$NotebooksTable, NotebookRow> _liveNotebooks() =>
      db.select(db.notebooks)..where((t) => t.deleted.equals(false));

  /// Where new notes go, and where notes belong whose own notebook is gone: the chosen notebook, or the
  /// first one, or the oldest. Makes the first one when there is none.
  Future<String> defaultNotebook() => db.transaction(() async {
        final live = {for (final r in await _liveNotebooks().get()) r.id: r};
        final chosen = await getSetting(Keys.defaultNotebook);
        if (chosen != null && live.containsKey(chosen)) return chosen;
        if (live.containsKey(firstNotebook)) return firstNotebook;
        if (live.isNotEmpty) {
          return live.values.reduce((a, b) => a.createdAt <= b.createdAt ? a : b).id;
        }
        // changedAt 0 and no version name of its own: it gives way to whatever the cloud or an import has
        // under this id, and isn't sent anywhere until the user changes it.
        await db.into(db.notebooks).insertOnConflictUpdate(NotebooksCompanion.insert(
            id: firstNotebook,
            name: firstNotebookName,
            createdAt: 0,
            changedAt: 0,
            rev: '',
            cloudRev: const Value(''),
            deleted: const Value(false)));
        return firstNotebook;
      });

  Stream<List<Notebook>> watchNotebooks() async* {
    await defaultNotebook();
    yield* db
        .customSelect(
          'SELECT b.id, b.name, b.starred, b.created_at, '
          '(SELECT value FROM settings WHERE key = ?) AS chosen, '
          '(SELECT COUNT(*) FROM notes n WHERE n.deleted = 0 AND n.trashed_at IS NULL AND n.notebook_id = b.id) AS held, '
          '(SELECT COUNT(*) FROM notes n WHERE n.deleted = 0 AND n.trashed_at IS NULL AND n.notebook_id NOT IN '
          '(SELECT id FROM notebooks WHERE deleted = 0)) AS stray '
          'FROM notebooks b WHERE b.deleted = 0 ORDER BY b.created_at, b.id',
          variables: [Variable.withString(Keys.defaultNotebook)],
          readsFrom: {db.notebooks, db.notes, db.settings},
        )
        .watch()
        .map((rows) {
      final ids = [for (final r in rows) r.read<String>('id')];
      final chosen = rows.isEmpty ? null : rows.first.readNullable<String>('chosen');
      final def = ids.contains(chosen) ? chosen : (ids.contains(firstNotebook) ? firstNotebook : ids.firstOrNull);
      return [
        for (final r in rows)
          Notebook(
            id: r.read<String>('id'),
            name: r.read<String>('name'),
            starred: r.read<bool>('starred'),
            isDefault: r.read<String>('id') == def,
            notes: r.read<int>('held') + (r.read<String>('id') == def ? r.read<int>('stray') : 0),
          ),
      ];
    });
  }

  Future<String> _notebookName(String name, {String? except}) async {
    final clean = TextRules.clean(name);
    if (clean.isEmpty) throw const InputProblem('請輸入記事本名稱');
    if (TextRules.length(clean) > Limits.notebookNameMaxChars) {
      throw const InputProblem('記事本名稱最多 ${Limits.notebookNameMaxChars} 個字');
    }
    final same = await (_liveNotebooks()..where((t) => t.name.equals(clean) & t.id.equals(except ?? '').not())).get();
    if (same.isNotEmpty) throw const InputProblem('已經有同名的記事本');
    return clean;
  }

  Future<String> createNotebook(String name) => db.transaction(() async {
        // Before any other: it is there on every phone.
        await defaultNotebook();
        final clean = await _notebookName(name);
        final id = newId(), now = TimeRules.nowMs();
        await db
            .into(db.notebooks)
            .insert(NotebooksCompanion.insert(id: id, name: clean, createdAt: now, changedAt: now, rev: newId()));
        return id;
      });

  Future<void> _changeNotebook(String id, NotebooksCompanion change) => (db.update(db.notebooks)
        ..where((t) => t.id.equals(id)))
      .write(change.copyWith(changedAt: Value(TimeRules.nowMs()), rev: Value(newId())));

  Future<void> renameNotebook(String id, String name) => db.transaction(
      () async => _changeNotebook(id, NotebooksCompanion(name: Value(await _notebookName(name, except: id)))));

  Future<void> starNotebook(String id, bool starred) =>
      _changeNotebook(id, NotebooksCompanion(starred: Value(starred)));

  Future<void> setDefaultNotebook(String id) => db.transaction(() async {
        // The notes that only show up in the current default stay with it.
        await adoptStrayNotes();
        await setSetting(Keys.defaultNotebook, id);
        await setSetting(Keys.defaultNotebookAt, '${TimeRules.nowMs()}');
      });

  /// Deletes a notebook; its notes, those in the trash too, go to the default one, which itself can't
  /// be deleted.
  Future<void> deleteNotebook(String id) => db.transaction(() async {
        final def = await defaultNotebook();
        if (id == def) throw const InputProblem('預設記事本不能刪除');
        await _changeNotebook(id, const NotebooksCompanion(deleted: Value(true), starred: Value(false)));
        await adoptStrayNotes();
      });

  /// Moves the notes of deleted notebooks to the default one: another phone can delete a notebook while
  /// this one adds notes to it. A notebook this phone merely doesn't know yet is left alone; its notes
  /// show in the default one meanwhile ([watchNotes]).
  Future<void> adoptStrayNotes() => db.transaction(() async {
        final def = await defaultNotebook();
        final gone = [for (final r in await (db.select(db.notebooks)..where((t) => t.deleted)).get()) r.id];
        final ids = [
          for (final r in await (db.selectOnly(db.notes)
                ..addColumns([db.notes.id])
                ..where(db.notes.deleted.equals(false) & db.notes.notebookId.isIn(gone)))
              .get())
            r.read(db.notes.id)!,
        ];
        if (ids.isNotEmpty) await changeNotes(ids, NotesCompanion(notebookId: Value(def)));
      });

  // ── Notes: reading ─────────────────────────────────────────

  static List<String> decodeTags(String json) => (jsonDecode(json) as List).cast<String>();

  static Note toNote(NoteRow r) => Note(
        id: r.id,
        notebookId: r.notebookId,
        title: r.title,
        body: r.body,
        createdAt: r.createdAt,
        updatedAt: r.updatedAt,
        contentRev: r.contentRev,
        starred: r.starred,
        tags: decodeTags(r.tags),
        remindAt: r.remindAt,
        trashedAt: r.trashedAt,
      );

  SimpleSelectStatement<$NotesTable, NoteRow> _one(String id) =>
      db.select(db.notes)..where((t) => t.id.equals(id) & t.deleted.equals(false));

  Future<Note?> byId(String id) async {
    final r = await _one(id).getSingleOrNull();
    return r == null ? null : toNote(r);
  }

  /// The note as it changes; null once it is deleted for good.
  Stream<Note?> watchNote(String id) => _one(id).watchSingleOrNull().map((r) => r == null ? null : toNote(r));

  static const _snippetChars = 160;

  /// Whether a note uses a file of a kind, the covers of animations and videos not counted.
  static String _has(MediaKind kind) =>
      "EXISTS (SELECT 1 FROM json_each(n.media) WHERE json_extract(value, '\$.k') = '${kind.code}' "
      "AND json_extract(value, '\$.c') IS NULL)";

  /// The notes that pass [filter], newest first (or by creation; by title is the caller's to order,
  /// SQLite doesn't know Chinese).
  Stream<List<NoteSummary>> watchNotes(NoteFilter filter, {NoteSort sort = NoteSort.updated}) {
    final where = <String>['n.deleted = 0', filter.trashed ? 'n.trashed_at IS NOT NULL' : 'n.trashed_at IS NULL'];
    final args = <Variable>[];
    void and(String sql, [List<Variable> values = const []]) {
      where.add(sql);
      args.addAll(values);
    }

    final q = filter.query;
    if (q.isNotEmpty) {
      // LIKE ignores case for English letters.
      final like = Variable.withString('%${q.replaceAllMapped(RegExp(r'[\\%_]'), (m) => '\\${m[0]}')}%');
      const title = r"n.title LIKE ? ESCAPE '\'", body = r"n.body_plain LIKE ? ESCAPE '\'";
      switch (filter.scope) {
        case SearchScope.title:
          and(title, [like]);
        case SearchScope.body:
          and(body, [like]);
        case SearchScope.all:
          and('($title OR $body)', [like, like]);
      }
    }
    if (filter.notebookId case final id?) {
      // The default notebook also shows the notes whose own notebook isn't there.
      and(
          '(n.notebook_id = ? OR (? = ($_defaultSql) AND n.notebook_id NOT IN (SELECT id FROM notebooks WHERE deleted = 0)))',
          [Variable.withString(id), Variable.withString(id)]);
    }
    if (filter.tag case final tag?) {
      and('EXISTS (SELECT 1 FROM json_each(n.tags) WHERE value = ?)', [Variable.withString(tag)]);
    }
    for (final (column, range) in [('created_at', filter.created), ('updated_at', filter.updated)]) {
      if (range?.startMs case final from?) and('n.$column >= ?', [Variable.withInt(from)]);
      if (range?.endMs case final to?) and('n.$column < ?', [Variable.withInt(to)]);
    }
    if (filter.starred) and('n.starred = 1');
    if (filter.hasReminder) and('n.remind_at IS NOT NULL');
    if (filter.media.isNotEmpty) and('(${filter.media.map(_has).join(' OR ')})');
    final order = filter.trashed
        ? 'n.trashed_at DESC'
        : sort == NoteSort.created
            ? 'n.created_at DESC'
            : 'n.updated_at DESC';
    return db
        .customSelect(
          'SELECT n.id, n.notebook_id, n.title, substr(n.body_plain, 1, $_snippetChars) AS snippet, n.created_at, '
          'n.updated_at, n.starred, n.remind_at, n.trashed_at, '
          '${_has(MediaKind.image)} AS image, ${_has(MediaKind.animation)} AS animation, ${_has(MediaKind.video)} AS video '
          'FROM notes n WHERE ${where.join(' AND ')} ORDER BY $order, n.id',
          variables: args,
          readsFrom: {db.notes, db.notebooks, db.settings},
        )
        .watch()
        .map((rows) => [
              for (final r in rows)
                NoteSummary(
                  id: r.read<String>('id'),
                  notebookId: r.read<String>('notebook_id'),
                  title: r.read<String>('title'),
                  snippet: r.read<String>('snippet'),
                  createdAt: r.read<int>('created_at'),
                  updatedAt: r.read<int>('updated_at'),
                  starred: r.read<bool>('starred'),
                  remindAt: r.readNullable<int>('remind_at'),
                  trashedAt: r.readNullable<int>('trashed_at'),
                  hasImage: r.read<bool>('image'),
                  hasAnimation: r.read<bool>('animation'),
                  hasVideo: r.read<bool>('video'),
                ),
            ]);
  }

  /// [defaultNotebook] as a query.
  static const _defaultSql = "SELECT b.id FROM notebooks b WHERE b.deleted = 0 ORDER BY "
      "b.id = (SELECT value FROM settings WHERE key = '${Keys.defaultNotebook}') DESC, "
      "b.id = '$firstNotebook' DESC, b.created_at, b.id LIMIT 1";

  // ── Notes: writing ─────────────────────────────────────────

  /// The columns that follow from a body. The only place they are worked out.
  static NotesCompanion bodyColumns(String body) => NotesCompanion(
        body: Value(body),
        bodyPlain: Value(NoteBody.plainText(body)),
        media: Value(MediaFile.encode(NoteBody.media(body))),
        unknown: Value(NoteBody.hasUnknown(body)),
      );

  /// Saves a new or edited note and drops its draft. Throws [InputProblem] when there is nothing in it
  /// or the title is too long.
  ///
  /// When the note was changed elsewhere since the edit began (a sync brought another phone's version),
  /// that version is kept as a copy. When it was deleted or put in the trash meanwhile, it is back.
  Future<Note> save(NoteInput input, {String? draftKey}) async {
    final title = TextRules.clean(input.title);
    if (TextRules.length(title) > Limits.titleMaxChars) {
      throw const InputProblem('標題最多 ${Limits.titleMaxChars} 個字');
    }
    if (title.isEmpty && !NoteBody.hasContent(input.body)) throw const InputProblem('標題和內文都是空的，沒有東西可以儲存');
    final now = TimeRules.nowMs();
    final id = input.id ?? newId();
    final note = await db.transaction(() async {
      final had = await (db.select(db.notes)..where((t) => t.id.equals(id))).getSingleOrNull();
      if (had == null) {
        await defaultNotebook();
        await db.into(db.notes).insert(bodyColumns(input.body).copyWith(
              id: Value(id),
              notebookId: Value(input.notebookId),
              title: Value(title),
              createdAt: Value(now),
              updatedAt: Value(now),
              contentRev: Value(newId()),
              metaAt: Value(now),
              metaRev: Value(newId()),
            ));
      } else {
        final same = had.title == title && had.body == input.body && !had.deleted;
        if (!same) {
          final elsewhere = input.baseRev != null && had.contentRev != input.baseRev && !had.deleted;
          if (elsewhere) await addConflictCopy(had);
          await (db.update(db.notes)..where((t) => t.id.equals(id))).write(bodyColumns(input.body)
              .copyWith(title: Value(title), updatedAt: Value(now), contentRev: Value(newId())));
        }
        if (had.deleted || had.trashedAt != null) {
          await changeNotes([id], const NotesCompanion(trashedAt: Value(null)), revive: true);
        }
      }
      if (draftKey != null) await deleteDraft(draftKey);
      return toNote(await (db.select(db.notes)..where((t) => t.id.equals(id))).getSingle());
    });
    await tidyUp();
    return note;
  }

  static const conflictSuffix = '（衝突副本）';

  /// Keeps the content of [of] as a note of its own, next to the one that wins.
  ///
  /// [id]: the copy's id when it must be the same however often it is made (a pass that is tried again,
  /// two phones keeping the same text): one that is there already stays as it is.
  Future<String> addConflictCopy(NoteRow of, {String? id}) async {
    final copyId = id ?? newId(), now = TimeRules.nowMs();
    const room = Limits.titleMaxChars - conflictSuffix.length;
    final base = of.title.isEmpty ? NoteBody.plainText(of.body).split('\n').first.trim() : of.title;
    await db.into(db.notes).insert(
        mode: id == null ? InsertMode.insert : InsertMode.insertOrIgnore,
        bodyColumns(of.body).copyWith(
          id: Value(copyId),
          notebookId: Value(of.notebookId),
          title: Value('${TextRules.take(base, room)}$conflictSuffix'),
          tags: Value(of.tags),
          createdAt: Value(of.createdAt),
          updatedAt: Value(of.updatedAt),
          contentRev: Value(newId()),
          metaAt: Value(now),
          metaRev: Value(newId()),
        ));
    AppLog.info('store.conflict_copy');
    return copyId;
  }

  /// Changes what isn't content: notebook, star, tags, reminder, trash. Doesn't count as an edit.
  /// Notes deleted for good stay deleted unless [revive].
  Future<void> changeNotes(Iterable<String> ids, NotesCompanion change, {bool revive = false}) =>
      db.transaction(() async {
        for (final id in ids) {
          await (db.update(db.notes)
                ..where((t) => t.id.equals(id) & (revive ? const Constant(true) : t.deleted.equals(false))))
              .write(change.copyWith(
            deleted: const Value(false),
            metaAt: Value(TimeRules.nowMs()),
            metaRev: Value(newId()),
          ));
        }
      });

  Future<void> starNote(String id, bool starred) => changeNotes([id], NotesCompanion(starred: Value(starred)));

  Future<void> moveNotes(Iterable<String> ids, String notebookId) =>
      changeNotes(ids, NotesCompanion(notebookId: Value(notebookId)));

  Future<void> setReminder(String id, int? at) => changeNotes([id], NotesCompanion(remindAt: Value(at)));

  /// ★ The time put on them is the later of this phone's clock and the server's: other phones count 30 days
  ///   from it, and a phone whose clock runs behind would otherwise put one there that they find a month
  ///   old, and delete for good at once. Never the earlier: the server may only hold the emptying back.
  Future<void> trashNotes(Iterable<String> ids) async {
    final local = TimeRules.nowMs(), byServer = await _byServerClock(local);
    final at = byServer != null && byServer > local ? byServer : local;
    await db.transaction(() async {
      await changeNotes(ids, NotesCompanion(trashedAt: Value(at)));
      for (final id in ids) {
        await deleteDraft(editDraftKey(id));
      }
    });
  }

  Future<void> restoreNotes(Iterable<String> ids) =>
      changeNotes(ids, const NotesCompanion(trashedAt: Value(null)));

  /// Deletes notes for good. An emptied row stays (see [Notes.deleted]): it keeps nothing the user wrote.
  Future<void> deleteForGood(Iterable<String> ids) async {
    await db.transaction(() async {
      await changeNotes(ids, emptied);
      for (final id in ids) {
        await (db.update(db.notes)..where((t) => t.id.equals(id))).write(
            // A new version of the text too: the old name must not stand for an emptied one.
            NotesCompanion(deleted: const Value(true), contentRev: Value(newId())));
        await deleteDraft(editDraftKey(id));
      }
    });
    await tidyUp();
  }

  static final emptied = bodyColumns(NoteBody.empty).copyWith(
    title: const Value(''),
    tags: const Value('[]'),
    starred: const Value(false),
    remindAt: const Value(null),
    trashedAt: const Value(null),
  );

  /// Deletes for good what has been in the trash for [Timing.trashKeep].
  ///
  /// ★ Judged by the server's clock where this phone's may be wrong ([_trashNow]): a phone whose clock
  ///   runs a month fast would otherwise delete for good, on every phone, what another one has only just
  ///   put in the trash. A time in the trash later than now counts for nothing (it is never older).
  Future<void> emptyOldTrash() async {
    final now = await _trashNow();
    if (now == null) return;
    final before = now - Timing.trashKeep.inMilliseconds;
    final due = [
      for (final r in await (db.selectOnly(db.notes)
            ..addColumns([db.notes.id])
            ..where(db.notes.deleted.equals(false) & db.notes.trashedAt.isSmallerThanValue(before)))
          .get())
        r.read(db.notes.id)!,
    ];
    if (due.isEmpty) return;
    await deleteForGood(due);
    AppLog.info('store.trash_emptied', {'n': due.length});
  }

  /// How long a reading of the server's clock is trusted to correct this phone's: the daily check reads it
  /// again each day the app is used. Older, the phone's clock may have been changed since.
  static const serverClockTrusted = Duration(days: 3);

  /// The server's clock as the daily check last read it, beside this phone's at that moment. In files/,
  /// not files/db/: it says something about this phone only, so it doesn't come back with a backup.
  File get _serverClockFile => File('${filesDir.path}/server_clock.json');

  Future<void> noteServerTime(DateTime server) async {
    final f = _serverClockFile;
    await f.parent.create(recursive: true);
    final tmp = File('${f.path}.tmp');
    await tmp.writeAsString(jsonEncode({'server': server.millisecondsSinceEpoch, 'local': TimeRules.nowMs()}), flush: true);
    await tmp.rename(f.path);
  }

  Future<({int server, int local})?> _serverClock() async {
    try {
      final m = jsonDecode(await _serverClockFile.readAsString()) as Map;
      final server = m['server'], local = m['local'];
      return server is int && local is int ? (server: server, local: local) : null;
    } catch (_) {
      return null;
    }
  }

  /// [local] by the server's clock, when it was read lately enough to vouch for this phone's; else null.
  Future<int?> _byServerClock(int local) async {
    final clock = await _serverClock();
    if (clock == null) return null;
    final since = local - clock.local;
    if (since <= -const Duration(hours: 1).inMilliseconds || since >= serverClockTrusted.inMilliseconds) return null;
    return local + clock.server - clock.local;
  }

  /// "Now" for the trash, in ms; null: nothing can be emptied for now.
  ///
  /// ★ The server's clock may only hold the emptying back, never bring it forward (the earlier of the two
  ///   clocks): a wrong or compromised server must not empty every phone's trash.
  Future<int?> _trashNow() async {
    final local = TimeRules.nowMs();
    final byServer = await _byServerClock(local);
    if (byServer != null) return byServer < local ? byServer : local;
    final clock = await _serverClock();
    // No note from another phone (sync of notes off): this phone's clock put them all in the trash.
    if (await getSetting(_syncNotesKey) != '1') return local;
    // From other phones, and this phone's clock not vouched for lately (set forward or back since, or a
    // restored phone that hasn't checked yet): only what was due when the server last told the time,
    // nothing when it never did. The rest goes after the next daily check.
    return clock == null ? null : (clock.server < local ? clock.server : local);
  }

  /// SyncKeys.notes (services/sync_engine.dart), which the data layer doesn't import.
  static const _syncNotesKey = 'sync_notes';

  /// Whether any note holds something this version can't read ([NoteBody.hasUnknown]).
  Future<bool> anyUnknown() async => (await (db.selectOnly(db.notes)
            ..addColumns([db.notes.id])
            ..where(db.notes.unknown & db.notes.deleted.equals(false))
            ..limit(1))
          .get())
      .isNotEmpty;

  // ── Tags ───────────────────────────────────────────────────

  /// Every tag in use outside the trash with its number of notes, by name.
  Stream<Map<String, int>> watchTags() => db
      .customSelect(
        'SELECT t.value AS tag, COUNT(*) AS held FROM notes n, json_each(n.tags) t '
        'WHERE n.deleted = 0 AND n.trashed_at IS NULL GROUP BY t.value ORDER BY t.value',
        readsFrom: {db.notes},
      )
      .watch()
      .map((rows) => {for (final r in rows) r.read<String>('tag'): r.read<int>('held')});

  static String cleanTag(String tag) {
    final clean = TextRules.clean(tag);
    if (clean.isEmpty) throw const InputProblem('請輸入標籤');
    if (TextRules.length(clean) > Limits.tagMaxChars) throw const InputProblem('標籤最多 ${Limits.tagMaxChars} 個字');
    return clean;
  }

  Future<void> setTags(String id, List<String> tags) async {
    final clean = {for (final t in tags) cleanTag(t)}.toList();
    if (clean.length > Limits.tagsPerNote) throw const InputProblem('一則筆記最多 ${Limits.tagsPerNote} 個標籤');
    await changeNotes([id], NotesCompanion(tags: Value(jsonEncode(clean))));
  }

  /// Renames a tag on every note that has it, or takes it off with [to] null.
  Future<void> replaceTag(String from, String? to) => db.transaction(() async {
        final name = to == null ? null : cleanTag(to);
        if (name == from) return;
        for (final r in await (db.select(db.notes)..where((t) => t.deleted.equals(false))).get()) {
          final tags = decodeTags(r.tags);
          if (!tags.contains(from)) continue;
          final next = {for (final t in tags) t == from ? name : t}.nonNulls.toList();
          await changeNotes([r.id], NotesCompanion(tags: Value(jsonEncode(next))));
        }
      });

  // ── Drafts ─────────────────────────────────────────────────

  static String newDraftKey() => 'new:${newId()}';

  static String editDraftKey(String noteId) => 'edit:$noteId';

  Future<void> saveDraft(
          {required String key,
          String? noteId,
          required String notebookId,
          required String title,
          required String body,
          String? baseRev}) =>
      db.into(db.drafts).insertOnConflictUpdate(DraftsCompanion.insert(
            key: key,
            noteId: Value(noteId),
            notebookId: notebookId,
            title: title,
            body: body,
            media: Value(MediaFile.encode(NoteBody.media(body))),
            baseRev: Value(baseRev),
            updatedAt: TimeRules.nowMs(),
          ));

  Future<DraftRow?> draft(String key) => (db.select(db.drafts)..where((t) => t.key.equals(key))).getSingleOrNull();

  Future<List<DraftRow>> drafts() => (db.select(db.drafts)..orderBy([(t) => OrderingTerm.desc(t.updatedAt)])).get();

  Future<void> deleteDraft(String key) => (db.delete(db.drafts)..where((t) => t.key.equals(key))).go();

  // ── Signing out ────────────────────────────────────────────

  /// What this phone has changed that the cloud doesn't have yet: notes and notebooks whose version isn't
  /// the cloud's, and every draft (drafts never sync). Those deleted for good aren't counted: what would be
  /// lost is a deletion, not something written.
  Future<({int notes, int notebooks, int drafts})> notSentToCloud() async {
    final r = await db.customSelect(
      'SELECT (SELECT COUNT(*) FROM notes WHERE deleted = 0 AND '
      '(content_rev IS NOT cloud_content_rev OR meta_rev IS NOT cloud_meta_rev)) AS notes, '
      // The first notebook has no version name until it is changed, and isn't sent before.
      "(SELECT COUNT(*) FROM notebooks WHERE deleted = 0 AND rev != '' AND rev IS NOT cloud_rev) AS notebooks, "
      '(SELECT COUNT(*) FROM drafts) AS drafts',
    ).getSingle();
    return (notes: r.read<int>('notes'), notebooks: r.read<int>('notebooks'), drafts: r.read<int>('drafts'));
  }

  /// Deletes every note, notebook, draft and file record, and every setting but [keep], in one transaction.
  /// Signing out only (services/account_wipe.dart), and only once nothing can sync any more.
  ///
  /// ★ Rows are taken out, not marked deleted ([deleteForGood] leaves marks that a sync would carry to the
  ///   cloud). Through drift's own delete, so that what watches the tables hears of it: the gate goes back
  ///   to the first-launch page, the reminders are taken off the phone.
  Future<void> deleteAllLocalData({required Set<String> keep}) => db.transaction(() async {
        await db.delete(db.drafts).go();
        await db.delete(db.notes).go();
        await db.delete(db.notebooks).go();
        await db.delete(db.media).go();
        await (db.delete(db.settings)..where((t) => t.key.isNotIn(keep))).go();
        // As on a phone that never had any: the lists already open (the notebooks) don't ask for it again.
        await defaultNotebook();
      });

  /// The phone's own files and the cached ones, the versions kept per cloud account, and the server's clock
  /// (deleteAllLocalData). Throws when one can't be deleted: the wipe is finished at the next start.
  Future<void> deleteAllLocalFiles() async {
    for (final base in [filesDir, cacheDir]) {
      for (final kind in MediaKind.values) {
        final folder = Directory('${base.path}/${kind.folder}');
        if (await folder.exists()) await folder.delete(recursive: true);
      }
    }
    if (await _downloads.exists()) await _downloads.delete(recursive: true);
    final versions = Directory('${filesDir.path}/cloud_versions');
    if (await versions.exists()) await versions.delete(recursive: true);
    for (final f in [_serverClockFile, File('${_serverClockFile.path}.tmp')]) {
      if (await f.exists()) await f.delete();
    }
  }

  // ── Numbers ────────────────────────────────────────────────

  /// Counts for the feedback snapshot (numbers only, never titles or text).
  Future<Map<String, int>> counts() async {
    final r = await db.customSelect(
      'SELECT (SELECT COUNT(*) FROM notes WHERE deleted = 0 AND trashed_at IS NULL) AS notes, '
      '(SELECT COUNT(*) FROM notes WHERE deleted = 0 AND trashed_at IS NOT NULL) AS notes_in_trash, '
      '(SELECT COUNT(*) FROM notes WHERE content_rev IS NOT cloud_content_rev OR meta_rev IS NOT cloud_meta_rev) '
      'AS notes_unsynced, '
      '(SELECT COUNT(*) FROM notebooks WHERE deleted = 0) AS notebooks, '
      '(SELECT COUNT(*) FROM drafts) AS drafts, '
      '(SELECT COUNT(*) FROM media) AS files, '
      '(SELECT COUNT(*) FROM media WHERE has_local = 1 AND cloud_file_id IS NULL) AS files_not_uploaded',
    ).getSingle();
    return r.data.map((k, v) => MapEntry(k, v as int));
  }
}
