import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../core/files.dart';
import '../core/log.dart';
import '../core/parallel.dart';
import '../core/time.dart';
import '../data/database.dart';
import '../data/store.dart';
import '../domain/note.dart';
import 'drive_store.dart';
import 'export_crypto.dart';
import 'export_keys.dart';
import 'screen_awake.dart';
import 'sync_engine.dart';
import 'work_notice.dart';

/// What a picked file is ([ExportService.kindOf]).
enum ExportFileKind {
  /// An export of the app (.akn): needs the account that made it.
  encrypted,

  /// A zip: an unencrypted export or a transfer package. Anybody may have written it.
  plain,

  /// Neither: the import refuses it.
  other,
}

class ExportProblem implements Exception {
  const ExportProblem(this.message);

  final String message;

  @override
  String toString() => message;
}

/// A file of [ExportService.importAll] that was left out, and why (a sentence for the user).
class ImportSkipped {
  const ImportSkipped(this.name, this.reason);

  final String name;
  final String reason;
}

/// What an import did, over all its files.
class ImportResult {
  const ImportResult(
      {this.files = 0, this.added = 0, this.updated = 0, this.kept = 0, this.missing = 0, this.skipped = const []});

  /// Files that were imported.
  final int files;
  final int added;

  /// Notes the phone had in an older version.
  final int updated;

  /// Notes the phone has as new or newer.
  final int kept;

  /// Pictures, GIFs and videos the imported notes use that were in no file.
  final int missing;
  final List<ImportSkipped> skipped;

  ImportResult operator +(ImportResult o) => ImportResult(
      files: files + o.files,
      added: added + o.added,
      updated: updated + o.updated,
      kept: kept + o.kept,
      missing: missing + o.missing,
      skipped: [...skipped, ...o.skipped]);
}

/// Export and import.
///
/// - One file holds every note outside the trash, or those of one notebook, with their pictures, GIFs and
///   videos, **encrypted as a whole** (export_crypto.dart). It goes to the user's own Drive folder
///   「全知筆記」. The key lives in the app's hidden Drive area (export_keys.dart); we never see it, so only
///   the same Google account can import the file.
/// - The file inside is a zip: `data.json` and one folder per MediaKind with `<id>.<ext>`.
/// - Import also takes that zip unencrypted (a transfer package): made on a computer to bring notes from
///   another app, or written by the app's unencrypted export ([exportPlain]), which needs no account and
///   so is the way out when the account that exported can't sign in any more. That is the only place the
///   app writes one; its scratch copy goes as soon as it is saved, saved or not. Reading one needs the
///   caller to say that the user has agreed to ([open]'s allowPlain): nobody can tell who wrote it.
class ExportService {
  ExportService(
      {required this.store,
      required this.sync,
      required this.appVersion,
      required this.cloud,
      this.awake,
      this.notice,
      this.signingOut,
      this.freeBytes,
      this.dataJsonMost = dataJsonLimit,
      this.entriesMost = entriesLimit,
      this.retryPause = const Duration(seconds: 5)});

  /// Whether signing out is deleting this phone's data (AccountWipe.wiping): nothing starts then.
  final bool Function()? signingOut;

  /// The phone's free room in bytes, null when it can't be told: an import takes out no more than that
  /// allows ([keepFree]).
  final Future<int?> Function()? freeBytes;

  /// The limits of what an import takes out of a file: [dataJsonLimit] and [entriesLimit]; tests set
  /// smaller ones.
  final int dataJsonMost, entriesMost;

  /// How many files come down at the same time. Most are a few MB at the most: one after another, most of the
  /// time goes to waiting for Drive's answers.
  static const filesAtOnce = 6;

  /// Between two tries of a step that the network broke off ([_patiently]).
  final Duration retryPause;

  /// About ten minutes, like the downloads before and the upload after.
  static const _tries = 120;

  final Store store;
  final SyncEngine sync;
  final String Function() appVersion;

  /// Keeps the screen on while an export or import runs: many phones pause the app when it goes off.
  final ScreenAwake? awake;

  /// Lets it go on when another app is in front.
  final WorkNotice? notice;
  final CloudStore Function({required bool interactive}) cloud;

  static const folder = [SyncEngine.rootFolder];

  /// The format of data.json, counted apart from the app version. An app refuses a newer file and asks for
  /// an update. test/fixtures/export_v1.json is a sample the export is checked against.
  static const formatVersion = 1;

  /// What export or import is doing now (null when neither runs), for the page to show. Kept here,
  /// not in the page: the work goes on after the page is left, and a page opened again must show it
  /// and not start a second run over the same scratch folder.
  final ValueNotifier<String?> step = ValueNotifier(null);

  /// Starts an export or import (app-wide, one at a time). false when one is already running.
  ///
  /// ★ Asked and marked in one step, with no await between: a sign-out asks [step] the same way
  ///   (AccountWipe.signOutAndWipe), so the two can't both start.
  bool begin(String label) {
    if (step.value != null || (signingOut?.call() ?? false)) return false;
    step.value = label;
    unawaited(awake?.hold('transfer', true));
    notice?.say('transfer', label);
    return true;
  }

  void update(String label) {
    if (step.value == null) return;
    step.value = label;
    notice?.say('transfer', label);
  }

  void end() {
    step.value = null;
    unawaited(awake?.hold('transfer', false));
    notice?.say('transfer', null);
  }

  /// Shows [what] with how much of it is done, once per percent.
  void Function(int done, int total) _percent(String what) {
    var shown = -1;
    return (done, total) {
      final p = total == 0 ? 100 : done * 100 ~/ total;
      if (p == shown) return;
      shown = p;
      update('$what，請勿關閉 App（$p%）');
    };
  }

  // ── Export ─────────────────────────────────────────────────

  /// `全知筆記_匯出_<time>.akn`, or with the notebook's name for one notebook. [plain]: the unencrypted
  /// export's, `全知筆記_不加密_<time>.zip` (`全知筆記_不加密_<notebook>_<time>.zip`).
  static String fileName(DateTime local, {String? notebook, bool plain = false}) {
    String two(int v) => v.toString().padLeft(2, '0');
    final book = notebook?.replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1f]'), '_');
    final what = plain ? ['不加密', ?book].join('_') : book ?? '匯出';
    return '全知筆記_${what}_${local.year}${two(local.month)}${two(local.day)}_'
        '${two(local.hour)}${two(local.minute)}${two(local.second)}.${plain ? 'zip' : 'akn'}';
  }

  Future<List<NoteRow>> _notes(String? notebookId) async {
    final def = await store.defaultNotebook();
    final live = {for (final b in await store.watchNotebooks().first) b.id};
    return [
      for (final r in await store.db.select(store.db.notes).get())
        if (!r.deleted &&
            r.trashedAt == null &&
            (notebookId == null || (live.contains(r.notebookId) ? r.notebookId : def) == notebookId))
          r,
    ]..sort((a, b) => a.createdAt != b.createdAt ? a.createdAt.compareTo(b.createdAt) : a.id.compareTo(b.id));
  }

  static Map<String, MediaFile> _files(List<NoteRow> notes) => {
        for (final n in notes)
          for (final f in MediaFile.decode(n.media)) f.id: f,
      };

  /// About how much room an export needs on the phone while it is made: the zip and its encrypted twin.
  Future<int> roomNeeded({String? notebookId}) async {
    final files = _files(await _notes(notebookId)).values;
    return 2 * files.fold(1024 * 1024, (n, f) => n + f.roughBytes);
  }

  Future<Map<String, Object?>> _data(List<NoteRow> notes, String? notebookId) async {
    final settings = await store.allSettings();
    final def = await store.defaultNotebook();
    final books = {
      for (final b in await store.db.select(store.db.notebooks).get())
        if (!b.deleted && (notebookId == null || b.id == notebookId)) b.id: b,
    };
    return {
      'format_version': formatVersion,
      // One notebook says nothing about the rest.
      if (notebookId == null) 'user_name': settings[Keys.userName],
      if (notebookId == null) 'default_notebook': def,
      'notebooks': [
        for (final b in books.values)
          {'id': b.id, 'name': b.name, 'starred': b.starred, 'created_at': b.createdAt, 'changed_at': b.changedAt},
      ],
      'notes': [
        for (final n in notes)
          {
            'id': n.id,
            'notebook': books.containsKey(n.notebookId) ? n.notebookId : notebookId ?? def,
            'title': n.title,
            'body': n.body,
            'created_at': n.createdAt,
            'updated_at': n.updatedAt,
            'starred': n.starred,
            'tags': Store.decodeTags(n.tags),
            'remind_at': n.remindAt,
          },
      ],
    };
  }

  /// Exports to the user's Drive: everything, or one notebook. Returns the file name and how many files of
  /// the notes the cloud doesn't have any more, so that they aren't in it. [tmpDir] is a scratch folder.
  Future<({String name, int missing})> export(Directory tmpDir, {String? notebookId, String? notebookName}) async {
    final drive = cloud(interactive: true);
    final key = await ExportKeys(drive).getOrCreate();
    final notes = await _notes(notebookId);
    final (:zip, :missing) = await _pack(tmpDir, notes, notebookId, plain: false);
    final name = fileName(TimeRules.now().toLocal(), notebook: notebookName);
    final out = File(p.join(tmpDir.path, 'export.akn'));
    final header = AknHeader(
      formatVersion: formatVersion,
      appVersion: appVersion(),
      exportedAt: DateTime.now().toUtc().toIso8601String(),
      keyId: key.id,
      noncePrefix: base64.encode(AknCrypto.randomBytes(8)),
    );
    await AknCrypto.encryptFile(
        plain: zip, out: out, header: header, key: key.bytes, onProgress: _percent('正在加密'));
    await zip.delete();
    final folderId = await _patiently(() => drive.folder(folder));
    update('正在存到雲端硬碟');
    await drive.upload(folderId, name, out, 'application/octet-stream', patient: true, onProgress: _percent('正在存到雲端硬碟'));
    await out.delete();
    AppLog.info('export.done', {'notes': notes.length, 'missing': missing});
    return (name: name, missing: missing);
  }

  /// How many pictures, GIFs and videos of the notes (everything, or one notebook) aren't on the phone:
  /// only the cloud may have them. Looks on the phone only.
  Future<int> onlyInCloud({String? notebookId}) async {
    var n = 0;
    for (final f in _files(await _notes(notebookId)).values) {
      if (!await store.mediaFile(f).exists() && !await store.cachedFile(f).exists()) n++;
    }
    return n;
  }

  /// Added to what went wrong while downloading for the unencrypted export.
  static const onlyOnPhoneHint = '也可以改選「只匯出手機上有的」。';

  static const _noRoomToMake = ExportProblem('手機的空間不足，請先騰出空間再試。做到一半的檔案已經清掉');

  /// The unencrypted export: the same zip that an export encrypts, handed to [save] (the system's "save
  /// as", FilePicker.saveFileFromStream) with its suggested name. Needs no account: no key, no Drive, no
  /// upload.
  ///
  /// The files only in the cloud ([onlyInCloud]) are the user's choice:
  /// - [download] false: the cloud isn't touched at all (no token, no Drive, not even asked whether
  ///   anybody is signed in); they are left out and counted. For an account that is gone: asking for its
  ///   token may fail in ways that look like a network that is away, and end the export only after
  ///   minutes.
  /// - [download] true: they come down as patiently as for an export. One that can't be had for want of
  ///   an account (none, another one, no permission) or that the cloud doesn't have is left out and
  ///   counted. A full phone ends it; so does anything else, with [onlyOnPhoneHint] added.
  ///
  /// [saved] is false when the user closed the "save as" without saving. The zip in [tmpDir] is gone
  /// however it ended: it is every note, readable.
  Future<({String name, int missing, bool saved})> exportPlain(
    Directory tmpDir, {
    String? notebookId,
    String? notebookName,
    required bool download,
    required Future<Uri?> Function(String name, Stream<Uint8List> data) save,
  }) async {
    File? zip;
    try {
      final notes = await _notes(notebookId);
      final ({File zip, int missing}) packed;
      try {
        packed = await _pack(tmpDir, notes, notebookId, plain: true, download: download, onZip: (f) => zip = f);
      } catch (e) {
        if (!download || identical(e, _noRoomToMake) || isNoRoom(e)) rethrow;
        final what = switch (e) {
          ExportProblem(:final message) || CloudError(:final message) => message,
          _ => '有圖片或影片現在下載不到',
        };
        throw ExportProblem('${what.replaceFirst(RegExp(r'[。.]$'), '')}。$onlyOnPhoneHint');
      }
      final name = fileName(TimeRules.now().toLocal(), notebook: notebookName, plain: true);
      update('正在存檔');
      final where = await save(name, _chunks(packed.zip));
      if (where == null) return (name: name, missing: packed.missing, saved: false);
      AppLog.info('export.plain_done', {'notes': notes.length, 'missing': packed.missing});
      return (name: name, missing: packed.missing, saved: true);
    } finally {
      if (zip case final z?) await deleteIfThere(z);
    }
  }

  /// [file] in pieces of 1 MiB: each piece is one call across to Android, and the stream's own 64 KB
  /// would make thousands of them.
  static Stream<Uint8List> _chunks(File file) async* {
    final raf = await file.open();
    try {
      while (true) {
        final chunk = await raf.read(1024 * 1024);
        if (chunk.isEmpty) break;
        yield chunk;
      }
    } finally {
      await raf.close();
    }
  }

  /// The zip of [notes] with their files, in [tmpDir]: data.json and one folder per MediaKind. [onZip] is
  /// told the zip's file before anything is written into it, so that a caller can remove it whatever
  /// happens. [plain]: the unencrypted export's rules for a file that can't be had ([exportPlain]);
  /// [download] false: only what is on the phone, nothing is downloaded.
  Future<({File zip, int missing})> _pack(Directory tmpDir, List<NoteRow> notes, String? notebookId,
      {required bool plain, bool download = true, void Function(File zip)? onZip}) async {
    await tmpDir.create(recursive: true);
    final zipFile = File(p.join(tmpDir.path, 'export.zip'));
    onZip?.call(zipFile);
    final encoder = ZipFileEncoder()..create(zipFile.path);
    var missing = 0;
    try {
      final json = utf8.encode(jsonEncode(await _data(notes, notebookId)));
      encoder.addArchiveFile(ArchiveFile('data.json', json.length, json));
      final files = _files(notes).values.toList();
      var packed = 0;
      void tell() => update('正在匯出，請勿關閉 App（$packed／${files.length} 個圖片與影片）');
      final inTurn = OneAtATime();
      Future<void> pack(MediaFile f) async {
        // ★ They arrive side by side, but go into the zip one after another: two at once would write into each
        //   other. Stored, not compressed again: they all are already.
        Future<void> add(File file) => inTurn(() => encoder.addFile(file, '${f.kind.folder}/${f.name}', ZipFileEncoder.store));
        final got = download ? await sync.withFile(f, tmpDir, add) : await _fromPhone(f, add);
        switch (got) {
          case Fetched.ok:
            break;
          case Fetched.gone:
            missing++;
          // Without an account, or with another one: the unencrypted export is made for exactly that.
          case Fetched.signedOut || Fetched.otherAccount || Fetched.noPermission when plain:
            missing++;
          case Fetched.noRoom:
            throw _noRoomToMake;
          default:
            throw ExportProblem('有${f.kind.label}現在下載不到（${got.why}），請稍後再試');
        }
        packed++;
        tell();
      }

      tell();
      // A video by itself: it fills the connection alone, and takes the phone's room.
      for (final video in [false, true]) {
        await together([for (final f in files) if ((f.kind == MediaKind.video) == video) f], video ? 1 : filesAtOnce, pack);
      }
    } finally {
      await encoder.close();
    }
    return (zip: zipFile, missing: missing);
  }

  /// Runs [use] on the phone's own copy of [f] or the cached one; [Fetched.gone] when it has neither.
  /// Never downloads.
  Future<Fetched> _fromPhone(MediaFile f, Future<void> Function(File file) use) async {
    for (final file in [store.mediaFile(f), store.cachedFile(f)]) {
      if (!await file.exists()) continue;
      try {
        await use(file);
        return Fetched.ok;
      } on PathNotFoundException {
        // Moved or deleted between being found and being opened. It is in the next place.
      }
    }
    return Fetched.gone;
  }

  /// Tries [ask] again while the cloud can't be reached: by now the export has taken long enough that a
  /// moment without a network must not cost all of it.
  Future<T> _patiently<T>(Future<T> Function() ask) async {
    for (var n = 1;; n++) {
      try {
        return await ask();
      } on CloudError catch (e) {
        if (e.kind != 'network' || n == _tries) rethrow;
        update('網路中斷，等恢復後接著做');
        await Future<void>.delayed(retryPause);
      }
    }
  }

  // ── Import ─────────────────────────────────────────────────

  /// What kind of file [file] is, from its first bytes: for the import page to ask what each kind needs
  /// (an account, the user's word) before the import begins, and for [open] to refuse the same way.
  /// [ExportFileKind.other] when it can't be read: [open] says why.
  static Future<ExportFileKind> kindOf(File file) async {
    try {
      if (await AknCrypto.readHeader(file) != null) return ExportFileKind.encrypted;
      if (await _isZip(file)) return ExportFileKind.plain;
    } catch (e) {
      AppLog.warn('import.kind_unknown', {'type': e.runtimeType.toString()});
    }
    return ExportFileKind.other;
  }

  static Future<bool> _isZip(File file) async {
    final raf = await file.open();
    try {
      final head = await raf.read(4);
      return head.length == 4 && head[0] == 0x50 && head[1] == 0x4B && head[2] == 0x03 && head[3] == 0x04;
    } finally {
      await raf.close();
    }
  }

  static const _newer = ExportProblem('這個檔案是新版 App 匯出的，請先更新 App');
  static const _notOurs = ExportProblem('這不是全知筆記的匯出檔');
  static const plainNotAgreed = ExportProblem('這是不加密的匯出檔，需要先確認才能匯入');

  /// Reads an export file or a transfer package. Returns its data and the folder with its files (one
  /// folder per MediaKind inside).
  ///
  /// ★ A file that isn't encrypted ([ExportFileKind.plain]) is refused unless [allowPlain]: the user has
  ///   been told that nobody knows who wrote it, and agreed. Here and not only on the page, so that no way
  ///   in skips the question.
  Future<({Map<String, Object?> data, Directory files})> open(File file, Directory tmpDir, {bool allowPlain = false}) async {
    final parsed = await AknCrypto.readHeader(file);
    final File zipFile;
    if (parsed == null) {
      if (!await _isZip(file)) throw _notOurs;
      if (!allowPlain) throw plainNotAgreed;
      // Read in place and left where it is. When it is a picker's copy and not the user's own file,
      // the import page removes it (cache_leftovers.dart).
      zipFile = file;
      await tmpDir.create(recursive: true);
    } else {
      final (header, _) = parsed;
      if (header.formatVersion > formatVersion) throw _newer;
      final key = await ExportKeys(cloud(interactive: true)).find(header.keyId);
      if (key == null) throw const ExportProblem('這個檔案是用另一個 Google 帳號匯出的，請改用匯出時的帳號登入');
      await tmpDir.create(recursive: true);
      zipFile = File(p.join(tmpDir.path, 'import.zip'));
      try {
        await AknCrypto.decryptFile(akn: file, out: zipFile, key: key.bytes);
      } on AknCorrupted {
        throw const ExportProblem('檔案損壞或被修改過，無法匯入');
      }
    }
    final folders = {for (final k in MediaKind.values) k.folder};
    final files = Directory(p.join(tmpDir.path, 'files'));
    Map<String, Object?>? data;
    // ★ What is taken out is counted as it is written, not taken from the sizes the zip states: anybody may
    //   have made it. data.json is held in memory, so it has a limit of its own; everything together may
    //   not leave the phone with less than [keepFree].
    final room = await _roomToUnpack();
    var unpacked = 0;
    // [most] with [over] when it is the smaller limit; the room left with [_noRoomToUnpack] when that is.
    _Capped capped(OutputStream out, int? most, ExportProblem over) {
      final left = room == null ? null : room - unpacked;
      return most != null && (left == null || most <= left) ? _Capped(out, most, over) : _Capped(out, left, _noRoomToUnpack);
    }
    final input = InputFileStream(zipFile.path);
    try {
      // Only the list of entries: nothing is taken out yet.
      final archive = ZipDecoder().decodeStream(input);
      // ★ Entries counted before anything is taken out, empty ones and folders too: each costs a file and
      //   time, whatever its size.
      if (archive.length > entriesMost) throw _incomplete;
      final json = archive.findFile('data.json');
      if (json != null && json.isFile) {
        final out = capped(OutputMemoryStream(), dataJsonMost, _tooBig);
        json.writeContent(out);
        unpacked += out.written;
        final decoded = jsonDecode(utf8.decode(out.output.getBytes()));
        if (decoded is Map) data = decoded.cast<String, Object?>();
      }
      if (data == null) throw _notOurs;
      // An export holds data.json and the files its notes use, and a package made on a computer may add
      // a few folders: more than that is no export. A Mac's own zip adds `__MACOSX/._<name>` for every
      // file: those count only towards [entriesMost].
      final counted = archive.where((e) => !e.name.startsWith('__MACOSX/')).length;
      if (counted > 1 + _used(data) + entriesSpare) throw _incomplete;
      for (final entry in archive) {
        if (!entry.isFile || entry.name == 'data.json') continue;
        final parts = entry.name.split('/');
        if (parts.length == 2 && folders.contains(parts[0]) && _plainName.hasMatch(parts[1])) {
          final target = File(p.join(files.path, parts[0], parts[1]));
          await target.parent.create(recursive: true);
          // Straight to a file: a video is tens of megabytes.
          final out = capped(OutputFileStream(target.path), null, _incomplete);
          try {
            entry.writeContent(out);
          } finally {
            await out.close();
            unpacked += out.written;
          }
        }
      }
    } on _TooMuch catch (e) {
      throw e.problem;
    } on FormatException {
      throw _incomplete;
    } finally {
      await input.close();
    }
    if (parsed != null) await zipFile.delete();
    final version = data['format_version'];
    if (version is! int || data['notes'] is! List || data['notebooks'] is! List) throw _notOurs;
    if (version > formatVersion) throw _newer;
    return (data: data, files: files);
  }

  static final _plainName = RegExp(r'^[A-Za-z0-9_-]{1,64}\.[a-z0-9]{1,5}$');

  static const _incomplete = ExportProblem('檔案內容不完整，無法匯入');
  static const _tooBig = ExportProblem('檔案太大，無法匯入');
  static const _noRoomToUnpack = ExportProblem('手機的空間不足，請先騰出空間再試');

  /// The most data.json may hold once taken out of the zip: far more than any real export's.
  static const dataJsonLimit = 64 * 1024 * 1024;

  /// The most entries a file to import may have, whatever its data.json says.
  static const entriesLimit = 100000;

  /// Entries a file may have beyond data.json and the files its notes use ([_used]): folders, a note
  /// added by hand.
  static const entriesSpare = 100;

  /// How many pictures, GIFs and videos the notes of [data] use, each counted once.
  static int _used(Map<String, Object?> data) {
    final ids = <String>{};
    for (final n in (data['notes'] is List ? data['notes']! as List : const []).whereType<Map>()) {
      if (n['body'] case final String body) {
        try {
          ids.addAll([for (final f in NoteBody.media(body)) f.id]);
        } catch (_) {
          // A body that can't be read brings no file in either (apply).
        }
      }
    }
    return ids.length;
  }

  /// What an import leaves free on the phone at the least, for the notes' database and everything else.
  static const keepFree = 100 * 1024 * 1024;

  /// How much an import may take out of one file: the phone's free room less [keepFree]. null when the
  /// free room can't be told: then only a full phone stops it.
  Future<int?> _roomToUnpack() async {
    try {
      final free = await freeBytes?.call();
      return free == null ? null : (free - keepFree).clamp(0, free);
    } catch (e) {
      AppLog.warn('import.free_room_unknown', {'type': e.runtimeType.toString()});
      return null;
    }
  }

  /// Imports [files] one after another. A file that can't be imported is left out with its reason
  /// and the next one goes on: one bad file doesn't cost the others.
  ///
  /// - [scratch] gives a fresh folder for one file; it is removed before the next file is read, so
  ///   the phone never holds more than one file taken apart.
  /// - [afterRead] runs once a file has been read or refused, before its notes are brought in:
  ///   the caller removes the picker's copy of it there (cache_leftovers.dart).
  /// - [reason] turns what went wrong into the sentence kept in [ImportResult.skipped].
  /// - [onFile] is told which file is next (0-based), for a progress line.
  /// - [plainApproved]: the paths of the unencrypted files the user agreed to import ([open]).
  Future<ImportResult> importAll(
    List<File> files, {
    required Future<Directory> Function() scratch,
    required String Function(Object error) reason,
    Future<void> Function(File file)? afterRead,
    void Function(int index)? onFile,
    Set<String> plainApproved = const {},
  }) async {
    var all = const ImportResult();
    for (final (i, file) in files.indexed) {
      onFile?.call(i);
      Directory? tmp;
      try {
        final ({Map<String, Object?> data, Directory files}) opened;
        try {
          tmp = await scratch();
          opened = await open(file, tmp, allowPlain: plainApproved.contains(file.path));
        } finally {
          await afterRead?.call(file);
        }
        all += await apply(opened.data, opened.files);
      } catch (e, st) {
        AppLog.error('import.file_skipped', e, st);
        all += ImportResult(skipped: [ImportSkipped(p.basename(file.path), reason(e))]);
      } finally {
        try {
          if (tmp != null && await tmp.exists()) await tmp.delete(recursive: true);
        } catch (e) {
          AppLog.warn('transfer.tmp_cleanup_failed', {'type': e.runtimeType.toString()});
        }
      }
    }
    AppLog.info('import.all_done', {'files': all.files, 'skipped': all.skipped.length, 'missing': all.missing});
    return all;
  }

  /// Brings the notes of a file in. The same note (same id): the newer text wins as a whole. Imported notes
  /// upload with the next sync.
  Future<ImportResult> apply(Map<String, Object?> data, Directory files) async {
    final db = store.db;
    final books = await _bringNotebooks((data['notebooks']! as List).whereType<Map>());
    final def = await store.defaultNotebook();
    var added = 0, updated = 0, kept = 0, missing = 0;
    for (final m in (data['notes']! as List).whereType<Map>()) {
      final id = m['id'], body = m['body'], stated = m['updated_at'];
      if (id is! String || !MediaFile.isId(id) || body is! String || stated is! int) continue;
      // Anybody may have written the file: a time that can't be right becomes now, and doesn't make a note
      // newer than the one that is here.
      final updatedAt = TimeRules.canBePast(stated) ? stated : null;
      Future<NoteRow?> current() => (db.select(db.notes)..where((t) => t.id.equals(id))).getSingleOrNull();
      bool newerHere(NoteRow? had) => had != null && !had.deleted && had.updatedAt >= (updatedAt ?? 0);
      if (newerHere(await current())) {
        kept++;
        continue;
      }
      // The files first: a note never names one that could have been there and isn't.
      final broughtIn = <MediaFile>[];
      for (final f in NoteBody.media(body)) {
        if (await _bringIn(f, files)) {
          broughtIn.add(f);
        } else if (!await store.mediaFile(f).exists() &&
            !await store.cachedFile(f).exists() &&
            (await store.mediaRow(f.id))?.cloudFileId == null) {
          missing++;
        }
      }
      final now = TimeRules.nowMs();
      final row = Store.bodyColumns(body).copyWith(
        id: Value(id),
        notebookId: Value(books[m['notebook']] ?? def),
        title: Value(m['title'] is String ? m['title'] as String : ''),
        createdAt: Value(switch (m['created_at']) {
          final int at when TimeRules.canBePast(at) => at,
          _ => updatedAt ?? now,
        }),
        updatedAt: Value(updatedAt ?? now),
        contentRev: Value(Store.newId()),
        starred: Value(m['starred'] == true),
        tags: Value(jsonEncode(m['tags'] is List ? (m['tags'] as List).whereType<String>().toList() : const [])),
        remindAt: Value(switch (m['remind_at']) { final int at when TimeRules.onCalendar(at) => at, _ => null }),
        trashedAt: const Value(null),
        deleted: const Value(false),
        metaAt: Value(now),
        metaRev: Value(Store.newId()),
      );
      // ★ Read again and written in one: the sync may have brought this note in or changed it while the
      //   files came in, and its version must not be overwritten unseen (nor be the newer one kept).
      final had = await db.transaction(() async {
        final had = await current();
        if (newerHere(had)) return null;
        had == null
            ? await db.into(db.notes).insert(row)
            : await (db.update(db.notes)..where((t) => t.id.equals(id))).write(row);
        // Only now that a note uses them: until then their being new keeps them (Store.cleanupMedia).
        for (final f in broughtIn) {
          await store.markUnseen(f);
        }
        return (had,);
      });
      if (had == null) {
        kept++;
        continue;
      }
      had.$1 == null || had.$1!.deleted ? added++ : updated++;
    }
    final name = data['user_name'], chosen = books[data['default_notebook']];
    if (name is String && name.trim().isNotEmpty && await store.getSetting(Keys.userName) == null) {
      await store.setSetting(Keys.userName, name);
    }
    if (chosen != null && await store.getSetting(Keys.defaultNotebook) == null) await store.setDefaultNotebook(chosen);
    AppLog.info('import.done', {'added': added, 'updated': updated, 'kept': kept, 'missing': missing});
    return ImportResult(files: 1, added: added, updated: updated, kept: kept, missing: missing);
  }

  /// Brings notebooks in, and tells which notebook here each one of the file is: itself, or one that has
  /// the same name.
  Future<Map<Object?, String>> _bringNotebooks(Iterable<Map<dynamic, dynamic>> books) => store.db.transaction(() async {
        final db = store.db;
        await store.defaultNotebook();
        final out = <Object?, String>{};
        for (final m in books) {
          final id = m['id'], name = m['name'], changedAt = m['changed_at'];
          if (id is! String || !MediaFile.isId(id) || name is! String || changedAt is! int) continue;
          final all = await (db.select(db.notebooks)..where((t) => t.deleted.equals(false))).get();
          final had = await (db.select(db.notebooks)..where((t) => t.id.equals(id))).getSingleOrNull();
          // One that the user never touched (Store.defaultNotebook) gives way.
          final untouched = had != null && had.rev.isEmpty;
          if (had == null || had.deleted || untouched) {
            final same = all.where((b) => b.name == name && b.id != id).firstOrNull;
            if (same != null && !untouched) {
              out[id] = same.id;
              continue;
            }
            // Untouched there too: nothing to take over.
            if (!(untouched && changedAt == 0)) {
              await db.into(db.notebooks).insertOnConflictUpdate(NotebookRow(
                  id: id,
                  name: name,
                  starred: m['starred'] == true,
                  deleted: false,
                  createdAt: switch (m['created_at']) {
                    final int at when TimeRules.canBePast(at) => at,
                    _ => TimeRules.nowMs(),
                  },
                  changedAt: TimeRules.nowMs(),
                  rev: Store.newId(),
                  cloudRev: had?.cloudRev));
            }
          }
          out[id] = id;
        }
        return out;
      });

  /// Puts one file of an export in its place on the phone, unless the phone has it. true when it did. A row
  /// saying that the cloud has it is no reason to leave it out: it may be gone there. When it isn't, the
  /// next sync gives the phone's copy up again.
  Future<bool> _bringIn(MediaFile f, Directory from) async {
    final src = File(p.join(from.path, f.kind.folder, f.name));
    final dst = store.mediaFile(f);
    if (!await src.exists() || await dst.exists()) return false;
    await dst.parent.create(recursive: true);
    try {
      // Moved, so the phone doesn't need room for it twice.
      await src.rename(dst.path);
    } on FileSystemException {
      // Another storage. Under a temporary name until complete: a half-copied file at the real name would
      // be shown (and uploaded) as if it were whole.
      final tmp = File('${dst.path}.part');
      try {
        await src.copy(tmp.path);
        await tmp.rename(dst.path);
      } catch (_) {
        await deleteIfThere(tmp); // Most likely the phone is full: half a file would only take more room.
        rethrow;
      }
    }
    await store.addMedia(f);
    return true;
  }
}

/// Thrown by [_Capped]: out of the zip decoder's own handling (it isn't a FormatException).
class _TooMuch implements Exception {
  const _TooMuch(this.problem);

  final ExportProblem problem;
}

/// Passes what is written on to [output], counting it, and throws [_TooMuch] with [over] before more than
/// [most] bytes (null: no limit) would have been written.
class _Capped extends OutputStream {
  _Capped(this.output, this.most, this.over) : super(byteOrder: output.byteOrder);

  final OutputStream output;
  final int? most;
  final ExportProblem over;
  int written = 0;

  void _add(int count) {
    if (most case final most? when written + count > most) throw _TooMuch(over);
    written += count;
  }

  @override
  int get length => output.length;

  @override
  void open() => output.open();

  @override
  Future<void> close() => output.close();

  @override
  void closeSync() => output.closeSync();

  @override
  bool get isOpen => output.isOpen;

  @override
  void clear() => output.clear();

  @override
  void flush() => output.flush();

  @override
  void writeByte(int value) {
    _add(1);
    output.writeByte(value);
  }

  @override
  void writeBytes(List<int> bytes, {int? length}) {
    _add(length ?? bytes.length);
    output.writeBytes(bytes, length: length);
  }

  @override
  void writeRange(Uint8List bytes, int start, int end) {
    _add(end - start);
    output.writeRange(bytes, start, end);
  }

  @override
  void writeStream(InputStream stream) {
    _add(stream.length);
    output.writeStream(stream);
  }

  @override
  void writeBackReference(int distance, int count) {
    _add(count);
    output.writeBackReference(distance, count);
  }

  @override
  Uint8List subset(int start, [int? end]) => output.subset(start, end);
}
