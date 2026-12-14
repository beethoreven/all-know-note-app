import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/time.dart';
import '../../data/store.dart';
import '../../domain/note.dart';
import '../../domain/note_filter.dart';
import '../../state/providers.dart';
import '../editor/note_page.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/type_to_confirm.dart';
import 'notebook_picker.dart';

/// Puts notes in the trash after the two steps. true when done.
Future<bool> trashNotes(BuildContext context, WidgetRef ref, List<String> ids) async {
  final many = ids.length > 1;
  final ok = await confirmDeletion(context,
      question: many ? '確定要刪除這 ${ids.length} 則筆記嗎？' : '確定要刪除這則筆記嗎？',
      phrase: '刪除筆記',
      note: '${many ? '這 ${ids.length} 則筆記' : '筆記'}會先進垃圾桶，30 天內可以還原。');
  if (!ok) return false;
  await ref.read(storeProvider).trashNotes(ids);
  unawaited(ref.read(syncEngineProvider).syncNow());
  return true;
}

/// A list of notes: how many, the order, and the rows. A long press starts picking several, to move or
/// delete them together. No thumbnails: scrolling a list must not download pictures.
class NoteListView extends ConsumerStatefulWidget {
  const NoteListView({super.key, required this.filter, this.header, this.empty, this.showNotebook = true});

  final NoteFilter filter;

  /// Above the notes, scrolling with them.
  final Widget? header;
  final String? empty;

  /// Whether rows say which notebook they are in.
  final bool showNotebook;

  @override
  ConsumerState<NoteListView> createState() => _NoteListViewState();
}

class _NoteListViewState extends ConsumerState<NoteListView> {
  final _picked = <String>{};

  void _toggle(String id) => setState(() => _picked.contains(id) ? _picked.remove(id) : _picked.add(id));

  Future<void> _move() async {
    final to = await pickNotebook(context, ref, title: '搬到哪一本？');
    if (to == null) return;
    final n = _picked.length;
    await ref.read(storeProvider).moveNotes([..._picked], to.id);
    unawaited(ref.read(syncEngineProvider).syncNow());
    if (!mounted) return;
    setState(_picked.clear);
    toast(context, '已把 $n 則筆記搬到「${to.name}」');
  }

  Future<void> _delete() async {
    final n = _picked.length;
    if (!await trashNotes(context, ref, [..._picked]) || !mounted) return;
    setState(_picked.clear);
    toast(context, '$n 則筆記已放進垃圾桶');
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final sort = sortOf(ref);
    final async = ref.watch(notesProvider((widget.filter, sort)));
    final notes = async.value;
    if (notes == null) return const Center(child: CircularProgressIndicator());
    // Those deleted or moved away meanwhile aren't picked any more.
    if (_picked.isNotEmpty) _picked.retainAll({for (final n in notes) n.id});
    final books = {for (final b in ref.watch(notebooksProvider).value ?? const <Notebook>[]) b.id: b};
    final fallback = books.values.where((b) => b.isDefault).firstOrNull;
    final picking = _picked.isNotEmpty;
    return PopScope(
      canPop: !picking,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(_picked.clear);
      },
      child: Column(children: [
        Container(
          color: picking ? c.accentSoft : null,
          padding: const EdgeInsets.fromLTRB(16, 0, 4, 0),
          height: 48,
          child: picking
              ? Row(children: [
                  IconButton(tooltip: '取消選取', onPressed: () => setState(_picked.clear), icon: const Icon(Icons.close_rounded)),
                  Expanded(child: Text('已選 ${_picked.length} 則', style: weight(t.bodyMedium!, 600))),
                  IconButton(
                      tooltip: '全選',
                      onPressed: () => setState(() => _picked.addAll([for (final n in notes) n.id])),
                      icon: const Icon(Icons.select_all_rounded)),
                  IconButton(tooltip: '搬到別本', onPressed: _move, icon: const Icon(Icons.drive_file_move_outlined)),
                  IconButton(
                      tooltip: '刪除', onPressed: _delete, icon: Icon(Icons.delete_outline_rounded, color: c.danger)),
                ])
              : Row(children: [
                  Expanded(child: Text('${notes.length} 則筆記', style: t.bodySmall)),
                  TextButton.icon(
                    onPressed: () async {
                      final s = await showChoices<NoteSort>(context,
                          title: '排序', items: NoteSort.values, selected: sort, label: (s) => s.label);
                      if (s != null) await ref.read(storeProvider).setSetting(Keys.sort, s.code);
                    },
                    icon: const Icon(Icons.sort_rounded, size: 18),
                    label: Text(sort.label),
                  ),
                ]),
        ),
        Expanded(
          child: notes.isEmpty
              ? ListView(children: [
                  ?widget.header,
                  Padding(
                    padding: const EdgeInsets.only(top: 96),
                    child: widget.empty == null
                        ? const NoResults()
                        : Center(child: Text(widget.empty!, textAlign: TextAlign.center, style: t.bodyMedium!.copyWith(color: c.muted))),
                  ),
                ])
              : ListView.builder(
                  padding: const EdgeInsets.only(bottom: 88),
                  itemCount: notes.length + 1,
                  itemBuilder: (context, i) {
                    if (i == 0) return widget.header ?? const SizedBox.shrink();
                    final n = notes[i - 1];
                    return NoteTile(
                      key: ValueKey(n.id),
                      note: n,
                      sort: sort,
                      notebook: widget.showNotebook ? (books[n.notebookId] ?? fallback)?.name : null,
                      picked: picking ? _picked.contains(n.id) : null,
                      onTap: () => picking ? _toggle(n.id) : openNote(context, id: n.id),
                      onLongPress: () => _toggle(n.id),
                    );
                  },
                ),
        ),
      ]),
    );
  }
}

class NoteTile extends StatelessWidget {
  const NoteTile(
      {super.key,
      required this.note,
      required this.sort,
      required this.notebook,
      required this.onTap,
      this.onLongPress,
      this.picked,
      this.footer});

  final NoteSummary note;
  final NoteSort sort;
  final String? notebook;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  /// null while nothing is being picked.
  final bool? picked;

  /// Instead of the date and notebook.
  final String? footer;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final at = sort == NoteSort.created ? note.createdAt : note.updatedAt;
    final icons = [
      if (note.hasReminder) (Icons.alarm_rounded, '有提醒'),
      if (note.hasImage) (Icons.image_outlined, '有圖片'),
      if (note.hasAnimation) (Icons.gif_box_outlined, '有 GIF'),
      if (note.hasVideo) (Icons.videocam_outlined, '有影片'),
    ];
    return Material(
      color: picked ?? false ? c.accentSoft : c.surface,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        child: Container(
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.border, width: 0.5))),
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: Row(children: [
            if (picked != null) ...[
              Icon(picked! ? Icons.check_circle_rounded : Icons.circle_outlined, color: picked! ? c.accent : c.muted),
              const SizedBox(width: 12),
            ],
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 3, children: [
                Row(children: [
                  Expanded(
                      child: Text(note.heading,
                          maxLines: 1, overflow: TextOverflow.ellipsis, style: weight(t.bodyLarge!, 600))),
                  if (note.starred) Icon(Icons.star_rounded, size: 18, color: c.star, semanticLabel: '星號'),
                ]),
                if (note.preview.isNotEmpty)
                  Text(note.preview,
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: t.bodyMedium!.copyWith(color: c.text2)),
                Row(children: [
                  Expanded(
                    child: Text(footer ?? [momentText(at), ?notebook].join('　'),
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: t.bodySmall!.copyWith(color: c.muted)),
                  ),
                  for (final (icon, label) in icons)
                    Padding(
                        padding: const EdgeInsets.only(left: 6),
                        child: Icon(icon, size: 16, color: c.muted, semanticLabel: label)),
                ]),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}
