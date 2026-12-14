// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../domain/note.dart';
import '../editor/note_page.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// The result list shared by the filter and search tabs: date and title, oldest
/// first; tapping a row opens that day's note. Empty → "沒有結果".
class NoteList extends StatelessWidget {
  const NoteList({super.key, required this.notes});

  final List<Note> notes;

  @override
  Widget build(BuildContext context) {
    if (notes.isEmpty) return const NoResults();
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    return ListView.separated(
      padding: const EdgeInsets.symmetric(vertical: 8),
      itemCount: notes.length,
      separatorBuilder: (_, _) => Divider(height: 1, indent: 16, endIndent: 16, color: c.border),
      itemBuilder: (context, i) {
        final d = notes[i];
        return ListTile(
          title: Text(d.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: weight(t.bodyLarge!, 500)),
          subtitle: Text(d.day.label, style: t.bodySmall),
          trailing: Icon(Icons.chevron_right_rounded, color: c.muted),
          onTap: () => openNote(context, day: d.day, noteId: d.id),
        );
      },
    );
  }
}
