import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants.dart';
import '../../data/store.dart';
import '../../domain/note.dart';
import '../../domain/note_filter.dart';
import '../../state/providers.dart';
import '../shell.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/type_to_confirm.dart';
import 'note_list.dart';
import 'notebook_picker.dart';

/// Opens a notebook in the place of the tab. New notes made there go into it.
void openNotebook(WidgetRef ref, Notebook b) => ref.read(shellProvider.notifier).open(SubPage(
    b.name,
    (_) => NoteListView(
        key: ValueKey(b.id),
        filter: NoteFilter(notebookId: b.id),
        showNotebook: false,
        empty: '這本記事本還沒有筆記\n按右下角的＋開始寫'),
    notebookId: b.id));

/// Every notebook; a tap opens one.
class NotebooksTab extends ConsumerWidget {
  const NotebooksTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final books = ref.watch(notebooksProvider).value;
    if (books == null) return const Center(child: CircularProgressIndicator());
    return ListView(padding: const EdgeInsets.only(bottom: 88), children: [
      SizedBox(
        height: 48,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 4, 0),
          child: Row(children: [
            Expanded(child: Text('${books.length} 本記事本', style: Theme.of(context).textTheme.bodySmall)),
            TextButton.icon(
              onPressed: () async {
                if (await newNotebook(context, ref) != null) unawaited(ref.read(syncEngineProvider).syncNow());
              },
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('新增記事本'),
            ),
          ]),
        ),
      ),
      for (final b in books) NotebookTile(b, key: ValueKey(b.id)),
    ]);
  }
}

enum _Action { star, rename, setDefault, delete }

class NotebookTile extends ConsumerWidget {
  const NotebookTile(this.book, {super.key});

  final Notebook book;

  Future<void> _act(BuildContext context, WidgetRef ref, _Action action) async {
    final store = ref.read(storeProvider);
    switch (action) {
      case _Action.star:
        await store.starNotebook(book.id, !book.starred);
      case _Action.rename:
        final name = await askText(context,
            title: '記事本改名',
            initial: book.name,
            maxLength: Limits.notebookNameMaxChars,
            submit: (name) => store.renameNotebook(book.id, name));
        if (name == null) return;
      case _Action.setDefault:
        await store.setDefaultNotebook(book.id);
        if (context.mounted) toast(context, '新筆記預設會放進「${book.name}」');
      case _Action.delete:
        final to = (ref.read(notebooksProvider).value ?? const <Notebook>[]).firstWhere((b) => b.isDefault);
        final ok = await confirmDeletion(context,
            question: book.notes == 0
                ? '確定要刪除「${book.name}」嗎？裡面沒有筆記。'
                : '確定要刪除「${book.name}」嗎？裡面的 ${book.notes} 則筆記不會刪掉，會移到「${to.name}」。',
            phrase: '刪除記事本');
        if (!ok) return;
        try {
          await store.deleteNotebook(book.id);
        } on InputProblem catch (e) {
          if (context.mounted) toast(context, e.message);
          return;
        }
        if (context.mounted) toast(context, '已刪除「${book.name}」');
    }
    unawaited(ref.read(syncEngineProvider).syncNow());
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    return Material(
      color: c.surface,
      child: ListTile(
        shape: Border(bottom: BorderSide(color: c.border, width: 0.5)),
        contentPadding: const EdgeInsets.only(left: 16, right: 4),
        leading: Icon(Icons.book_outlined, color: c.accent),
        title: Row(children: [
          Flexible(child: Text(book.name, maxLines: 1, overflow: TextOverflow.ellipsis)),
          if (book.starred)
            Padding(
                padding: const EdgeInsets.only(left: 6),
                child: Icon(Icons.star_rounded, size: 18, color: c.star, semanticLabel: '星號')),
        ]),
        subtitle: Text('${book.notes} 則${book.isDefault ? '　預設' : ''}'),
        trailing: PopupMenuButton<_Action>(
          tooltip: '更多',
          color: c.surface2,
          onSelected: (a) => _act(context, ref, a),
          itemBuilder: (_) => [
            PopupMenuItem(value: _Action.star, child: Text(book.starred ? '取消星號' : '加星號')),
            const PopupMenuItem(value: _Action.rename, child: Text('改名')),
            if (!book.isDefault) const PopupMenuItem(value: _Action.setDefault, child: Text('設為預設')),
            if (!book.isDefault) PopupMenuItem(value: _Action.delete, child: Text('刪除', style: TextStyle(color: c.danger))),
          ],
        ),
        onTap: () => openNotebook(ref, book),
      ),
    );
  }
}

/// Starred notebooks, then starred notes.
class StarredTab extends ConsumerWidget {
  const StarredTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final books = [for (final b in ref.watch(notebooksProvider).value ?? const <Notebook>[]) if (b.starred) b];
    return NoteListView(
      filter: const NoteFilter(starred: true),
      empty: books.isEmpty ? '還沒有加星號的筆記或記事本\n打開筆記後按上方的星號就會出現在這裡' : '還沒有加星號的筆記',
      header: books.isEmpty ? null : Column(children: [for (final b in books) NotebookTile(b, key: ValueKey(b.id))]),
    );
  }
}
