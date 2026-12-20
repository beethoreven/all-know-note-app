import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../core/files.dart';
import '../../core/log.dart';
import '../../core/time.dart';
import '../../data/store.dart';
import '../../domain/note.dart';
import '../../services/auth_service.dart';
import '../../services/cache_leftovers.dart';
import '../../services/drive_store.dart';
import '../../services/export_service.dart';
import '../../state/providers.dart';
import '../shell.dart';
import '../widgets/common.dart';
import '../widgets/type_to_confirm.dart';

/// A fresh scratch folder for this run. Only one run at a time (ExportService.begin), so whatever
/// an earlier run left behind (the app closed mid-way) can go.
Future<Directory> _tmp() async {
  final parent = Directory('${(await getTemporaryDirectory()).path}/${CacheLeftovers.transferFolder}');
  if (await parent.exists()) await parent.delete(recursive: true);
  return Directory('${parent.path}/${Store.newId()}');
}

/// The decrypted import (zip, images, videos) and the export's plain zip don't stay on the phone.
Future<void> _removeTmp(Directory? dir) async {
  try {
    if (dir != null && await dir.exists()) await dir.delete(recursive: true);
  } catch (e) {
    AppLog.warn('transfer.tmp_cleanup_failed', {'type': e.runtimeType.toString()});
  }
}

String _message(Object e) => switch (e) {
      ExportProblem() => e.message,
      CloudError() => e.message,
      DriveNotAuthorized() => '需要雲端硬碟的權限才能匯出或匯入',
      NotSignedIn() => '請先用 Google 帳號登入',
      _ when isNoRoom(e) => '手機的空間不足，請先騰出空間再試',
      _ => '沒有成功，請稍後再試',
    };

bool _begin(BuildContext context, ExportService service, String label) {
  if (service.begin(label)) return true;
  toast(context, '正在匯出或匯入，請等它完成');
  return false;
}

const _signInFirst = '匯出與匯入需要先登入 Google 帳號（金鑰存在你的雲端硬碟）。要現在登入嗎？';

/// Shown, word for word, before a file that isn't encrypted is imported.
@visibleForTesting
const plainImportWarning = '這是一個不加密的匯出檔，內容可能不是由你本人撰寫，會不會有危害手機的內容，我們並不知道，是否確定要匯入';

/// What has to be typed to import a file that isn't encrypted.
const _plainImportWord = '匯入';

/// 從匯出檔匯入: from the 匯入/匯出 page and from the first-launch page. Progress shows through
/// ExportService.step.
///
/// The picker lets several files be picked: they are imported one after another, a file that can't
/// be imported is left out, and the end says which ones and why (ExportService.importAll).
///
/// What a file needs is asked after picking, from its first bytes (ExportService.kindOf): an encrypted
/// one needs the Google account (its key is in that account's Drive), so only then is signing in asked
/// for; one that isn't encrypted needs the user to type 匯入 under [plainImportWarning]. What is
/// refused there is left out and named at the end like a file that can't be imported.
Future<void> importFlow(BuildContext context, WidgetRef ref) async {
  final picked = await FilePicker.pickFiles(type: FileType.any);
  final paths = [for (final f in picked) if (f.path != null) f.path!];
  if (paths.isEmpty) return;
  const leftovers = CacheLeftovers();
  try {
    if (context.mounted) await _askAndImport(context, ref, paths, leftovers);
  } finally {
    // What was picked are the picker's copies in the cache folder (cache_leftovers.dart), and a
    // transfer package isn't encrypted: they go however the import ended, the ones it never got to
    // or that were refused before it began included. The user's own files stay.
    for (final path in paths) {
      await leftovers.removePicked(path);
    }
  }
}

Future<void> _askAndImport(BuildContext context, WidgetRef ref, List<String> paths, CacheLeftovers leftovers) async {
  final kinds = {for (final path in paths) path: await ExportService.kindOf(File(path))};
  List<String> of(ExportFileKind kind) => [for (final e in kinds.entries) if (e.value == kind) e.key];
  final encrypted = of(ExportFileKind.encrypted), plain = of(ExportFileKind.plain);
  final refused = <String, String>{};
  if (!context.mounted) return;
  if (encrypted.isNotEmpty && !await ensureSignedIn(context, ref, _signInFirst)) {
    for (final path in encrypted) {
      refused[path] = '需要先登入';
    }
  }
  if (!context.mounted) return;
  if (plain.isNotEmpty) {
    final t = Theme.of(context).textTheme;
    final ok = await typeToConfirm(context,
        above: [
          if (plain.length > 1) Text('以下 ${plain.length} 個檔案不是加密的：', style: t.bodyMedium),
          for (final path in plain) Text('・${p.basename(path)}', style: t.bodyMedium),
          const SizedBox(height: 8),
          Text(plainImportWarning, style: t.bodyMedium),
        ],
        phrase: _plainImportWord,
        hint: '請輸入「$_plainImportWord」',
        confirm: '匯入');
    if (!ok) {
      for (final path in plain) {
        refused[path] = '沒有確認，沒有匯入';
      }
    }
  }
  if (!context.mounted) return;
  await _importPicked(context, ref,
      files: [for (final path in paths) if (!refused.containsKey(path)) File(path)],
      plainApproved: {for (final path in plain) if (!refused.containsKey(path)) path},
      refused: [for (final path in paths) if (refused[path] case final why?) ImportSkipped(p.basename(path), why)],
      many: paths.length > 1,
      leftovers: leftovers);
}

/// Imports [files]; [refused] were picked too, but left out before the import began.
Future<void> _importPicked(BuildContext context, WidgetRef ref,
    {required List<File> files,
    required Set<String> plainApproved,
    required List<ImportSkipped> refused,
    required bool many,
    required CacheLeftovers leftovers}) async {
  final service = ref.read(exportServiceProvider);
  // Nothing to import: nothing begins (another run's state isn't touched), but why still has to be told.
  final runs = files.isNotEmpty;
  if (runs && !_begin(context, service, '正在讀取匯出檔')) return;
  // Taken before the first await: the import goes on when the page is left (the notes are written
  // either way), and after that `ref` can no longer be read. Without these the images and videos would
  // never be synced, and nobody would hear which files were left out.
  final sync = ref.read(syncEngineProvider);
  final messenger = ScaffoldMessenger.maybeOf(context);
  void say(String text) => messenger
    ?..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text), duration: const Duration(seconds: 8)));
  try {
    final result = ImportResult(skipped: refused) +
        (!runs
            ? const ImportResult()
            : await service.importAll(
                files,
                scratch: _tmp,
                reason: _message,
                plainApproved: plainApproved,
                onFile: (i) =>
                    service.update(files.length > 1 ? '正在匯入第 ${i + 1}／${files.length} 個檔案' : '正在讀取匯出檔'),
                // Everything the import needs is in the scratch folder by now. The copy goes before the
                // notes are brought in, not only at the end: with it, the phone would hold the file's
                // images and videos three times over (the copy, the scratch folder, the notes).
                afterRead: (file) async {
                  await leftovers.removePicked(file.path);
                  if (files.length == 1) service.update('正在匯入');
                },
              ));
    // Not waited for: with cloud storage on, this pass uploads every imported image and video,
    // which can take hours. The import itself is done; the sync shows its own state.
    if (result.files > 0) unawaited(sync.syncNow());
    final parts = [
      '新增 ${result.added} 則',
      if (result.updated > 0) '更新 ${result.updated} 則',
      if (result.kept > 0) '手機上已有相同或更新版本的 ${result.kept} 則',
    ].join('、');
    final lines = [
      '匯入了 ${result.files} 個檔案${result.files > 0 ? '：$parts' : ''}。',
      if (result.missing > 0) '有 ${result.missing} 個圖片或影片不在檔案裡，手機上也沒有。',
      if (result.skipped.isNotEmpty) ...[
        '',
        '沒有匯入的 ${result.skipped.length} 個檔案：',
        for (final s in result.skipped) '・${s.name}：${s.reason}',
      ],
    ];
    if (!context.mounted) {
      // The page was left meanwhile: the summary still has to be told, on whatever screen is showing.
      say(['匯入完成。', ...lines.where((l) => l.isNotEmpty)].join('\n'));
      return;
    }
    if (!many && result.skipped.isEmpty && result.missing == 0) {
      toast(context, '匯入完成：$parts', duration: const Duration(seconds: 4));
      return;
    }
    if (!many && result.skipped.isNotEmpty) {
      toast(context, result.skipped.single.reason, duration: const Duration(seconds: 5));
      return;
    }
    // The work is over: the page stops showing it as running while the summary is read.
    if (runs) service.end();
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(result.skipped.isEmpty ? '匯入完成' : '匯入完成，有檔案沒有匯入'),
        content: SingleChildScrollView(child: Text(lines.join('\n'))),
        actions: [FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('好'))],
      ),
    );
  } catch (e, st) {
    AppLog.error('import.failed', e, st);
    if (context.mounted) {
      toast(context, _message(e), duration: const Duration(seconds: 5));
    } else {
      say('匯入沒有完成。${_message(e)}');
    }
  } finally {
    if (runs) service.end();
  }
}

/// The colour of the unencrypted export's button: wine red, apart from every other button.
@visibleForTesting
const plainExportColor = Color(0xFF7B1E2B);

/// 匯入/匯出: exports go to the user's own Drive folder
/// 「全知筆記」, encrypted; importing needs the Google account that exported the file.
///
/// ★ Whether an export or import is running lives in ExportService, not in this page: leaving the
///   page doesn't stop the work, and the page opened again must show it rather than offer a second
///   run over the same scratch folder.
///
/// ★ The empty space under the cards is a hidden way to the unencrypted export (ExportService.exportPlain),
///   for when the account that exported can't sign in any more: 20 taps there within 10 seconds show its
///   card until the page is left. Nothing tells of it beforehand, on purpose: no ripple, no sound, nothing
///   for a screen reader.
class ImportExportPage extends ConsumerStatefulWidget {
  const ImportExportPage({super.key});

  /// The empty space under the cards, for tests.
  @visibleForTesting
  static const blankKey = ValueKey('import_export.blank');

  @override
  ConsumerState<ImportExportPage> createState() => _ImportExportPageState();
}

class _ImportExportPageState extends ConsumerState<ImportExportPage> {
  static const _tapsNeeded = 20;
  static const _tapsWithin = Duration(seconds: 10);

  /// The times of the latest taps on the empty space, at most [_tapsNeeded].
  final _taps = <DateTime>[];
  bool _plainShown = false;

  /// A sliding window: the card shows once a tap is the 20th within 10 seconds, counted back from it.
  void _blankTapped() {
    if (_plainShown) return;
    final now = TimeRules.now();
    _taps.add(now);
    if (_taps.length > _tapsNeeded) _taps.removeAt(0);
    if (_taps.length == _tapsNeeded && now.difference(_taps.first) < _tapsWithin) setState(() => _plainShown = true);
  }

  /// Everything, or one notebook: (null,) for everything, null when nothing was chosen.
  Future<(Notebook?,)?> _scope() async {
    final books = ref.read(notebooksProvider).value ?? const <Notebook>[];
    final i = await showChoices<int>(context,
        title: '要匯出什麼？',
        items: [-1, for (var i = 0; i < books.length; i++) i],
        selected: -1,
        label: (i) => i < 0 ? '全部筆記' : '${books[i].name}（${books[i].notes} 則）');
    if (i == null) return null;
    return (i < 0 ? null : books[i],);
  }

  /// Everything, or one notebook; always one file.
  Future<void> _choose() async {
    final scope = await _scope();
    if (scope == null || !mounted) return;
    final (book,) = scope;
    final room = await ref.read(exportServiceProvider).roomNeeded(notebookId: book?.id);
    if (!mounted) return;
    final ok = await confirmDialog(context,
        message: '要把${book == null ? '全部筆記' : '「${book.name}」'}匯出成一個檔嗎？\n\n製作時手機上大約需要 ${sizeText(room)} 的空間，'
            '完成後會清掉。只在雲端的圖片與影片要先下載，請接上 Wi‑Fi。',
        confirm: '匯出');
    if (ok && mounted) await _export(book);
  }

  Future<void> _export(Notebook? book) async {
    if (!await ensureSignedIn(context, ref, _signInFirst) || !mounted) return;
    final service = ref.read(exportServiceProvider);
    if (!_begin(context, service, '正在匯出，請勿關閉 App')) return;
    // Kept from the start: the export goes on when this page is left, and how it ended must be told then
    // too. A file that lacks something, or none at all, would otherwise pass for a complete one.
    final messenger = ScaffoldMessenger.maybeOf(context);
    void say(String text) => messenger
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text), duration: const Duration(seconds: 8)));
    Directory? tmp;
    try {
      final String name;
      final int missing;
      try {
        tmp = await _tmp();
        (:name, :missing) = await service.export(tmp, notebookId: book?.id, notebookName: book?.name);
      } finally {
        // Before the result is shown: that stays until somebody looks, and until then the phone would be kept
        // awake and the notification would say that it is still at work.
        await _removeTmp(tmp);
        service.end();
      }
      final lacks = missing == 0 ? '' : '有 $missing 個圖片或影片在雲端硬碟裡找不到，沒有放進這個檔案。';
      if (mounted) {
        await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('匯出完成'),
            content: Text('已存到你的 Google 雲端硬碟「全知筆記」資料夾：\n$name\n\n'
                '這個檔案已加密，只有用這個 Google 帳號登入全知筆記才能匯入。'
                '${lacks.isEmpty ? '' : '\n\n$lacks'}'),
            actions: [FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('好'))],
          ),
        );
      } else {
        say('匯出完成，已存到你的 Google 雲端硬碟「全知筆記」資料夾。$lacks');
      }
    } catch (e, st) {
      AppLog.error('export.failed', e, st);
      say(mounted ? _message(e) : '匯出沒有完成。${_message(e)}');
    }
  }

  static const _plainWarning = '這個檔案不會加密，也不綁任何 Google 帳號：檔案一旦外流，任何人都能打開、拿去用。要用這種方式匯出，請三思。';

  /// The unencrypted export: the same choice as an export, the warning once more, then no account at all.
  Future<void> _choosePlain() async {
    final scope = await _scope();
    if (scope == null || !mounted) return;
    final (book,) = scope;
    final room = await ref.read(exportServiceProvider).roomNeeded(notebookId: book?.id);
    if (!mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('不加密匯出'),
        content: SingleChildScrollView(
          child: Text('要把${book == null ? '全部筆記' : '「${book.name}」'}匯出成一個不加密的檔案嗎？\n\n$_plainWarning\n\n'
              '製作時手機上大約需要 ${sizeText(room)} 的空間，完成後會清掉。'),
        ),
        actions: [
          TextButton(autofocus: true, onPressed: () => Navigator.pop(ctx, false), child: const Text('取消')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: plainExportColor, foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('我了解，仍要匯出'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    // Counted on the phone only: the account that has them may be gone.
    final cloudOnly = await ref.read(exportServiceProvider).onlyInCloud(notebookId: book?.id);
    if (!mounted) return;
    var download = false;
    if (cloudOnly > 0) {
      final choice = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          content: Text('有 $cloudOnly 個圖片或影片只在雲端。要先下載放進來（需要能連上雲端硬碟），還是只匯出手機上有的？'),
          actions: [
            TextButton(autofocus: true, onPressed: () => Navigator.pop(ctx), child: const Text('取消')),
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('只匯出手機上有的')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('下載後放進來')),
          ],
        ),
      );
      if (choice == null || !mounted) return;
      download = choice;
    }
    await _exportPlain(book, download: download);
  }

  Future<void> _exportPlain(Notebook? book, {required bool download}) async {
    // Android's picker can (android_file_picker 2.4.1); the whole file in memory instead could end the app.
    if (!FilePicker.supportsSaveFileFromStream) {
      toast(context, '這支手機不能用這種方式存檔', duration: const Duration(seconds: 5));
      return;
    }
    final service = ref.read(exportServiceProvider);
    if (!_begin(context, service, '正在匯出，請勿關閉 App')) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    void say(String text) => messenger
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text), duration: const Duration(seconds: 8)));
    Directory? tmp;
    try {
      final ({String name, int missing, bool saved}) out;
      try {
        tmp = await _tmp();
        out = await service.exportPlain(tmp,
            notebookId: book?.id,
            notebookName: book?.name,
            download: download,
            save: (name, data) => FilePicker.saveFileFromStream(fileName: name, data: data, mimeType: 'application/zip'));
      } finally {
        // The zip is every note, readable: it goes before anything else happens.
        await _removeTmp(tmp);
        service.end();
      }
      if (!out.saved) {
        say('沒有存檔');
        return;
      }
      final lacks = out.missing == 0
          ? ''
          : '有 ${out.missing} 個圖片或影片${download ? '拿不到' : '手機上沒有'}，沒有放進這個檔案。';
      if (mounted) {
        await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('匯出完成'),
            content: Text('已存成不加密的檔案：\n${out.name}\n\n請妥善保管，這個檔案任何人都能打開。'
                '${lacks.isEmpty ? '' : '\n\n$lacks'}'),
            actions: [FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('好'))],
          ),
        );
      } else {
        say('匯出完成，已存成不加密的檔案。請妥善保管，這個檔案任何人都能打開。$lacks');
      }
    } catch (e, st) {
      AppLog.error('export.plain_failed', e, st);
      say(mounted ? _message(e) : '匯出沒有完成。${_message(e)}');
    }
  }

  Future<void> _import() => importFlow(context, ref);

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return ValueListenableBuilder<String?>(
      valueListenable: ref.watch(exportServiceProvider).step,
      builder: (context, step, _) {
        final busy = step != null;
        return CustomScrollView(slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            sliver: SliverList.list(children: [
              AppCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Text('匯出', style: t.titleSmall),
                  const SizedBox(height: 6),
                  Text('把全部筆記，或其中一本記事本（含圖片、GIF 與影片），存成一個加密檔，放到你的 Google 雲端硬碟「全知筆記」資料夾。'
                      '只有用同一個 Google 帳號才能匯入。垃圾桶裡的不會匯出。', style: t.bodyMedium),
                  const SizedBox(height: 8),
                  FilledButton.icon(onPressed: busy ? null : _choose, icon: const Icon(Icons.upload_rounded), label: const Text('匯出')),
                ]),
              ),
              const SizedBox(height: 12),
              AppCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Text('匯入', style: t.titleSmall),
                  const SizedBox(height: 6),
                  Text('選全知筆記的匯出檔（.akn），可以一次選好幾個。選檔畫面可以直接開雲端硬碟的「全知筆記」資料夾。'
                      '同一則筆記保留比較新的版本。', style: t.bodyMedium),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(onPressed: busy ? null : _import, icon: const Icon(Icons.download_rounded), label: const Text('匯入')),
                ]),
              ),
              if (_plainShown) ...[
                const SizedBox(height: 12),
                AppCard(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Text('不加密匯出', style: t.titleSmall),
                    const SizedBox(height: 6),
                    Text('把全部筆記，或其中一本記事本（含圖片、GIF 與影片），存成一個不加密的檔案，存到你選的位置。$_plainWarning',
                        style: t.bodyMedium),
                    const SizedBox(height: 8),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(backgroundColor: plainExportColor, foregroundColor: Colors.white),
                      onPressed: busy ? null : _choosePlain,
                      icon: const Icon(Icons.lock_open_rounded),
                      label: const Text('不加密匯出'),
                    ),
                  ]),
                ),
              ],
              if (busy) ...[
                const SizedBox(height: 16),
                Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                  const SizedBox(width: 10),
                  Flexible(child: Text('$step…', style: t.bodyMedium)),
                ]),
              ],
            ]),
          ),
          // The rest of the screen, and never less than 160 points: a small screen or a large text size
          // still leaves room to tap.
          SliverFillRemaining(
            hasScrollBody: false,
            child: GestureDetector(
              key: ImportExportPage.blankKey,
              behavior: HitTestBehavior.opaque,
              excludeFromSemantics: true,
              onTap: _blankTapped,
              child: ConstrainedBox(constraints: const BoxConstraints(minHeight: 160)),
            ),
          ),
        ]);
      },
    );
  }
}
