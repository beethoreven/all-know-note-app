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

/// 標籤: every tag in use; a tap shows its notes.
class TagsPage extends ConsumerWidget {
  const TagsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final tags = ref.watch(tagsProvider).value;
    if (tags == null) return const Center(child: CircularProgressIndicator());
    if (tags.isEmpty) {
      return Center(
          child: Text('還沒有標籤\n打開筆記後按上方的標籤圖示就能加',
              textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodyMedium!.copyWith(color: c.muted)));
    }
    return ListView(children: [
      for (final MapEntry(key: tag, value: n) in tags.entries)
        ListTile(
          key: ValueKey(tag),
          leading: const Icon(Icons.label_outline_rounded),
          title: Text(tag),
          subtitle: Text('$n 則'),
          trailing: PopupMenuButton<bool>(
            tooltip: '更多',
            color: c.surface2,
            onSelected: (rename) async {
              final store = ref.read(storeProvider);
              if (rename) {
                final to = await askText(context,
                    title: '標籤改名',
                    initial: tag,
                    maxLength: Limits.tagMaxChars,
                    submit: (to) => store.replaceTag(tag, to));
                if (to == null) return;
              } else {
                final ok = await confirmDialog(context,
                    message: '要從 $n 則筆記拿掉「$tag」嗎？筆記本身不會刪除。', confirm: '刪除標籤', danger: true);
                if (!ok) return;
                await store.replaceTag(tag, null);
              }
              unawaited(ref.read(syncEngineProvider).syncNow());
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: true, child: Text('改名')),
              PopupMenuItem(value: false, child: Text('刪除標籤')),
            ],
          ),
          onTap: () => ref
              .read(shellProvider.notifier)
              .open(SubPage('標籤：$tag', (_) => NoteListView(key: ValueKey(tag), filter: NoteFilter(tag: tag)))),
        ),
    ]);
  }
}

/// Lets the user tick a note's tags and add new ones. null when nothing is to be changed.
Future<List<String>?> pickTags(BuildContext context, WidgetRef ref, Note note) => showDialog<List<String>>(
    context: context,
    builder: (_) => _TagsDialog(had: note.tags, known: (ref.read(tagsProvider).value ?? const {}).keys.toList()));

class _TagsDialog extends StatefulWidget {
  const _TagsDialog({required this.had, required this.known});

  final List<String> had;
  final List<String> known;

  @override
  State<_TagsDialog> createState() => _TagsDialogState();
}

class _TagsDialogState extends State<_TagsDialog> {
  late final _on = {...widget.had};
  late final _all = {...widget.had, ...widget.known};
  final _text = TextEditingController();
  String? _problem;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  /// Takes what is typed as a tag. false when it can't be one.
  bool _add() {
    if (_text.text.trim().isEmpty) return true;
    try {
      final tag = Store.cleanTag(_text.text);
      setState(() {
        _all.add(tag);
        _on.add(tag);
        _problem = null;
        _text.clear();
      });
      return true;
    } on InputProblem catch (e) {
      setState(() => _problem = e.message);
      return false;
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('標籤'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(
                child: TextField(
                  controller: _text,
                  maxLines: 1,
                  maxLength: Limits.tagMaxChars,
                  onSubmitted: (_) => _add(),
                  decoration: InputDecoration(hintText: '新標籤', counterText: '', errorText: _problem),
                ),
              ),
              IconButton(tooltip: '加入標籤', onPressed: _add, icon: const Icon(Icons.add_rounded)),
            ]),
            const SizedBox(height: 12),
            Wrap(spacing: 8, runSpacing: 4, children: [
              for (final tag in _all)
                FilterChip(
                    label: Text(tag),
                    selected: _on.contains(tag),
                    onSelected: (on) => setState(() => on ? _on.add(tag) : _on.remove(tag))),
            ]),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('取消')),
          FilledButton(
              onPressed: () {
                if (_add()) Navigator.pop(context, _on.toList());
              },
              child: const Text('確定')),
        ],
      );
}
