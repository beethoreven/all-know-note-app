import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants.dart';
import '../../core/time.dart';
import '../../domain/note.dart';
import '../../domain/note_filter.dart';
import '../../state/providers.dart';
import '../editor/note_page.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'note_list.dart';

/// 垃圾桶: what was deleted in the last 30 days, to be put back or deleted for good.
class TrashPage extends ConsumerWidget {
  const TrashPage({super.key});

  Future<void> _deleteForGood(BuildContext context, WidgetRef ref, List<NoteSummary> notes) async {
    final ok = await confirmDialog(context,
        message: notes.length == 1 ? '要永久刪除「${notes.single.heading}」嗎？刪除後無法還原。' : '要永久刪除垃圾桶裡的 ${notes.length} 則筆記嗎？刪除後無法還原。',
        confirm: '永久刪除',
        danger: true);
    if (!ok) return;
    await ref.read(storeProvider).deleteForGood([for (final n in notes) n.id]);
    unawaited(ref.read(syncEngineProvider).syncNow());
  }

  static int _daysLeft(NoteSummary n) {
    final left = n.trashedAt! + Timing.trashKeep.inMilliseconds - TimeRules.nowMs();
    return (left / Duration.millisecondsPerDay).ceil().clamp(0, Timing.trashKeep.inDays);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final notes = ref.watch(notesProvider((const NoteFilter(trashed: true), NoteSort.updated))).value;
    if (notes == null) return const Center(child: CircularProgressIndicator());
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 4, 4),
        child: Row(children: [
          Expanded(child: Text('刪除的筆記留在這裡 ${Timing.trashKeep.inDays} 天，到期自動永久刪除', style: t.bodySmall)),
          TextButton(
            onPressed: notes.isEmpty ? null : () => _deleteForGood(context, ref, notes),
            child: Text('清空', style: TextStyle(color: notes.isEmpty ? c.muted : c.danger)),
          ),
        ]),
      ),
      Expanded(
        child: notes.isEmpty
            ? Center(child: Text('垃圾桶是空的', style: t.bodyMedium!.copyWith(color: c.muted)))
            : ListView.builder(
                itemCount: notes.length,
                itemBuilder: (context, i) {
                  final n = notes[i];
                  return Row(key: ValueKey(n.id), children: [
                    Expanded(
                      child: NoteTile(
                          note: n,
                          sort: NoteSort.updated,
                          notebook: null,
                          footer: '還有 ${_daysLeft(n)} 天自動刪除',
                          onTap: () => openNote(context, id: n.id)),
                    ),
                    IconButton(
                        tooltip: '還原',
                        onPressed: () async {
                          await ref.read(storeProvider).restoreNotes([n.id]);
                          unawaited(ref.read(syncEngineProvider).syncNow());
                          if (context.mounted) toast(context, '已還原');
                        },
                        icon: const Icon(Icons.restore_from_trash_rounded)),
                    IconButton(
                        tooltip: '永久刪除',
                        onPressed: () => _deleteForGood(context, ref, [n]),
                        icon: Icon(Icons.delete_forever_outlined, color: c.danger)),
                  ]);
                },
              ),
      ),
    ]);
  }
}
