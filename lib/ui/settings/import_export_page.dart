import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import '../../core/files.dart';
import '../../core/log.dart';
import '../../data/store.dart';
import '../../domain/note.dart';
import '../../services/auth_service.dart';
import '../../services/cache_leftovers.dart';
import '../../services/drive_store.dart';
import '../../services/export_service.dart';
import '../../state/providers.dart';
import '../shell.dart';
import '../widgets/common.dart';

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

/// 從匯出檔匯入: from the 匯入/匯出 page and from the first-launch page. Progress shows through
/// ExportService.step.
///
/// The picker lets several files be picked: they are imported one after another, a file that can't
/// be imported is left out, and the end says which ones and why (ExportService.importAll).
Future<void> importFlow(BuildContext context, WidgetRef ref) async {
  if (!await ensureSignedIn(context, ref, _signInFirst) || !context.mounted) return;
  final picked = await FilePicker.pickFiles(type: FileType.any);
  final paths = [for (final f in picked) if (f.path != null) f.path!];
  if (paths.isEmpty) return;
  const leftovers = CacheLeftovers();
  try {
    if (context.mounted) await _importPicked(context, ref, [for (final path in paths) File(path)], leftovers);
  } finally {
    // What was picked are the picker's copies in the cache folder (cache_leftovers.dart), and a
    // transfer package isn't encrypted: they go however the import ended, the ones it never got to
    // included. The user's own files stay.
    for (final path in paths) {
      await leftovers.removePicked(path);
    }
  }
}

Future<void> _importPicked(BuildContext context, WidgetRef ref, List<File> files, CacheLeftovers leftovers) async {
  final service = ref.read(exportServiceProvider);
  if (!_begin(context, service, '正在讀取匯出檔')) return;
  // Taken before the first await: the import goes on when the page is left (the notes are written
  // either way), and after that `ref` can no longer be read. Without these the images and videos would
  // never be synced, and nobody would hear which files were left out.
  final sync = ref.read(syncEngineProvider);
  final messenger = ScaffoldMessenger.maybeOf(context);
  void say(String text) => messenger
    ?..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text), duration: const Duration(seconds: 8)));
  final many = files.length > 1;
  try {
    final result = await service.importAll(
      files,
      scratch: _tmp,
      reason: _message,
      onFile: (i) => service.update(many ? '正在匯入第 ${i + 1}／${files.length} 個檔案' : '正在讀取匯出檔'),
      // Everything the import needs is in the scratch folder by now. The copy goes before the
      // notes are brought in, not only at the end: with it, the phone would hold the file's
      // images and videos three times over (the copy, the scratch folder, the notes).
      afterRead: (file) async {
        await leftovers.removePicked(file.path);
        if (!many) service.update('正在匯入');
      },
    );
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
    service.end();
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
    service.end();
  }
}

/// 匯入/匯出: exports go to the user's own Drive folder
/// 「全知筆記」, encrypted; importing needs the Google account that exported the file.
///
/// ★ Whether an export or import is running lives in ExportService, not in this page: leaving the
///   page doesn't stop the work, and the page opened again must show it rather than offer a second
///   run over the same scratch folder.
class ImportExportPage extends ConsumerStatefulWidget {
  const ImportExportPage({super.key});

  @override
  ConsumerState<ImportExportPage> createState() => _ImportExportPageState();
}

class _ImportExportPageState extends ConsumerState<ImportExportPage> {
  /// Everything, or one notebook; always one file.
  Future<void> _choose() async {
    final books = ref.read(notebooksProvider).value ?? const <Notebook>[];
    final i = await showChoices<int>(context,
        title: '要匯出什麼？',
        items: [-1, for (var i = 0; i < books.length; i++) i],
        selected: -1,
        label: (i) => i < 0 ? '全部筆記' : '${books[i].name}（${books[i].notes} 則）');
    if (i == null || !mounted) return;
    final book = i < 0 ? null : books[i];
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

  Future<void> _import() => importFlow(context, ref);

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return ValueListenableBuilder<String?>(
      valueListenable: ref.watch(exportServiceProvider).step,
      builder: (context, step, _) {
        final busy = step != null;
        return ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 24), children: [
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
          if (busy) ...[
            const SizedBox(height: 16),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
              const SizedBox(width: 10),
              Flexible(child: Text('$step…', style: t.bodyMedium)),
            ]),
          ],
        ]);
      },
    );
  }
}
