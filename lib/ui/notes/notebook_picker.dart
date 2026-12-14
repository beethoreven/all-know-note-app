// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants.dart';
import '../../domain/note.dart';
import '../../state/providers.dart';
import '../theme.dart';
import '../widgets/type_to_confirm.dart';

/// Asks for a name and makes a notebook. Returns its id.
Future<String?> newNotebook(BuildContext context, WidgetRef ref) async {
  String? id;
  await askText(context,
      title: '新增記事本',
      hint: '記事本名稱',
      maxLength: Limits.notebookNameMaxChars,
      confirm: '新增',
      submit: (name) async => id = await ref.read(storeProvider).createNotebook(name));
  return id;
}

/// Lets the user choose a notebook, or make one. null when they back out.
Future<({String id, String name})?> pickNotebook(BuildContext context, WidgetRef ref,
        {required String title, String? current}) =>
    showModalBottomSheet<({String id, String name})>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _Picker(title: title, current: current),
    );

class _Picker extends ConsumerWidget {
  const _Picker({required this.title, required this.current});

  final String title;
  final String? current;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final books = ref.watch(notebooksProvider).value ?? const <Notebook>[];
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.7),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Padding(
              padding: const EdgeInsets.only(bottom: 8), child: Text(title, style: Theme.of(context).textTheme.titleMedium)),
          Flexible(
            child: ListView(shrinkWrap: true, children: [
              for (final b in books)
                ListTile(
                  leading: Icon(Icons.book_outlined, color: b.id == current ? c.accent : null),
                  title: Text(b.name),
                  subtitle: b.isDefault ? const Text('預設') : null,
                  trailing: b.id == current ? Icon(Icons.check_rounded, color: c.accent) : Text('${b.notes}'),
                  onTap: () => Navigator.pop(context, (id: b.id, name: b.name)),
                ),
              ListTile(
                leading: const Icon(Icons.add_rounded),
                title: const Text('新增記事本'),
                onTap: () async {
                  final id = await newNotebook(context, ref);
                  if (id == null || !context.mounted) return;
                  final made = (await ref.read(storeProvider).watchNotebooks().first).firstWhere((b) => b.id == id);
                  if (context.mounted) Navigator.pop(context, (id: id, name: made.name));
                },
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}
