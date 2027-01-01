import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../core/log.dart';
import '../data/store.dart';

/// Files being worked on, and what picking a file and transferring notes leave behind.
///
/// ★ Whatever the app still needs lives in its own folder, `<support>/work/`, never in the cache folder:
///   when storage runs low Android empties every app's cache about once a minute, files written seconds ago
///   and the app on screen included. The cache only holds what can be had again.
///
/// On Android a picker never hands over the user's own file: it copies it into the cache folder and
/// gives that copy's path, and nothing removes the copy afterwards.
///
/// - Picking a file to import (file_picker): `<cache>/file_picker/<uuid>/<name>`. A transfer package
///   isn't encrypted, so its copy would keep every note in it readable, including notes deleted
///   later.
/// - Picking a picture (image_picker): `<cache>/<uuid>/<name>`, the full-size original with its
///   EXIF; a note keeps only the shrunk picture without it.
/// - Saving the unencrypted export over a file that is already there (file_picker's
///   saveFileFromStream): `<cache>/file_picker_save/save<n>.tmp`, a whole readable copy until the
///   save is done. The plugin removes it then, but not when the app is closed mid-way.
///
/// So a copy is moved to the work folder as soon as it is handed over ([take]), removed as soon as it has
/// been read ([removePicked]), and whatever an earlier run left behind goes at start-up ([sweep]): the app
/// was closed mid-way, or an earlier version didn't clean up. Only things inside these two folders are ever
/// removed; the user's own file is never touched. The work folder isn't in the automatic backup, which
/// takes `db/` only.
///
/// The layouts are the plugins' own (android_file_picker 2.4.1, image_picker_android 0.8.13):
/// check them when upgrading either.
class CacheLeftovers {
  const CacheLeftovers([this._cache, this._support]);

  /// The app's cache folder (`Context.getCacheDir` on Android, where both pickers put their copies), and its
  /// own one (`Context.getFilesDir`). Tests pass their own.
  final Future<Directory> Function()? _cache, _support;

  /// The work folder, under the app's own.
  static const workFolder = 'work';

  /// In the work folder: the pickers' copies.
  static const _pickedFolder = 'picked';

  /// In the work folder: the scratch folder of an export or import (import_export_page.dart), with the plain
  /// zip and the images and videos taken out of it.
  static const _transferFolder = 'transfer';

  /// Where that was up to 2.0.0, in the cache folder.
  static const _oldTransferFolder = 'akn_transfer';

  static const _filePickerFolder = 'file_picker';
  static const _filePickerSaveFolder = 'file_picker_save';

  static final _uuid = RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$', caseSensitive: false);

  Future<Directory> _root() => (_cache ?? getTemporaryDirectory)();

  Future<Directory> _work(String name) async =>
      Directory(p.join((await (_support ?? getApplicationSupportDirectory)()).path, workFolder, name));

  /// A fresh scratch folder for an export or import, not made yet. Only one of them runs at a time
  /// (ExportService.begin), so whatever an earlier one left behind goes.
  Future<Directory> transferScratch() async {
    final parent = await _work(_transferFolder);
    if (await parent.exists()) await parent.delete(recursive: true);
    return Directory(p.join(parent.path, Store.newId()));
  }

  /// Moves a picker's copy out of the cache folder, keeping its name, and returns where it is now. A file
  /// outside the cache folder is the user's own: it stays, and is used where it is. Throws when the copy is
  /// gone already or can't be moved.
  Future<File> take(String path) async {
    final cache = await _root();
    if (!await cache.exists()) return File(path);
    final root = await cache.resolveSymbolicLinks(), copy = await File(path).resolveSymbolicLinks();
    if (!p.isWithin(root, copy)) return File(path);
    final to = File(p.join((await _work(_pickedFolder)).path, Store.newId(), p.basename(copy)));
    await to.parent.create(recursive: true);
    try {
      await File(copy).rename(to.path);
    } on FileSystemException {
      // The cache folder may be storage of its own, which nothing moves out of.
      try {
        await File(copy).copy(to.path);
      } catch (_) {
        await to.parent.delete(recursive: true);
        rethrow;
      }
      await File(copy).delete();
    }
    await _removeEmptyParents(copy, root);
    return to;
  }

  static Future<void> _removeEmptyParents(String path, String root) async {
    for (var dir = p.dirname(path); p.isWithin(root, dir); dir = p.dirname(dir)) {
      // Not recursive: a folder that holds anything else stays.
      try {
        await Directory(dir).delete();
      } on FileSystemException {
        break;
      }
    }
  }

  /// Removes [path] when it is a picker's copy: a file inside the cache folder, or moved by [take]. The
  /// folders made for that one file go with it. A path anywhere else is the user's own file and stays. Never
  /// throws: a copy that can't be removed now goes with the next [sweep].
  Future<void> removePicked(String path) async {
    try {
      final file = File(path);
      if (!await file.exists()) return;
      // Compared after resolving links: Android reaches the cache folder through one
      // (/data/user/0 → /data/data), and file_picker reports its copy by the resolved path.
      final copy = await file.resolveSymbolicLinks();
      for (final folder in [() => _work(_pickedFolder), _root]) {
        final dir = await folder();
        if (!await dir.exists()) continue;
        final root = await dir.resolveSymbolicLinks();
        if (!p.isWithin(root, copy)) continue;
        await File(copy).delete();
        await _removeEmptyParents(copy, root);
        return;
      }
    } catch (e) {
      AppLog.warn('cache.picked_not_removed', {'type': e.runtimeType.toString()});
    }
  }

  /// Removes what earlier runs left behind: the pickers' copies and the scratch folder of an export
  /// or import. For start-up, when no picker is open and nothing is being transferred; at any other
  /// time only with [olderThan], so that nothing in use is among them. Never throws.
  Future<void> sweep({Duration? olderThan}) async {
    try {
      // Listed in full before anything is removed: a copy made after this moment belongs to this
      // run and isn't in the list.
      final found = <FileSystemEntity>[
        for (final name in [_transferFolder, _pickedFolder]) ...await _listed(await _work(name)),
        for (final e in await _listed(await _root()))
          if (e is Directory && _isLeftover(p.basename(e.path))) e,
      ];
      var removed = 0, failed = 0;
      for (final entry in found) {
        try {
          if (olderThan != null && DateTime.now().difference((await entry.stat()).modified) <= olderThan) continue;
          await entry.delete(recursive: true);
          removed++;
        } on FileSystemException {
          failed++;
        }
      }
      if (removed > 0 || failed > 0) AppLog.info('cache.swept', {'removed': removed, 'failed': failed});
    } catch (e) {
      AppLog.warn('cache.sweep_failed', {'type': e.runtimeType.toString()});
    }
  }

  static bool _isLeftover(String name) =>
      name == _oldTransferFolder || name == _filePickerFolder || name == _filePickerSaveFolder || _uuid.hasMatch(name);

  static Future<List<FileSystemEntity>> _listed(Directory dir) async =>
      await dir.exists() ? await dir.list(followLinks: false).toList() : const [];
}
