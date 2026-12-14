// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants.dart';
import '../../core/text.dart';
import '../../core/time.dart';
import '../../domain/note.dart';
import '../../domain/note_filter.dart';
import '../../state/providers.dart';
import '../notes/note_list.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// Search: a scope menu (全部／標題／內文), a one-line text box and a magnifier that runs it, and filters that
/// count at once. Either is enough.
class SearchTab extends ConsumerStatefulWidget {
  const SearchTab({super.key});

  @override
  ConsumerState<SearchTab> createState() => _SearchTabState();
}

class _SearchTabState extends ConsumerState<SearchTab> {
  final _text = TextEditingController();
  SearchScope _scope = SearchScope.all;

  /// The text last searched for.
  String _query = '';
  Notebook? _notebook;
  String? _tag;
  DayRange? _created, _updated;
  bool _starred = false, _reminder = false;
  final _media = <MediaKind>{};

  NoteFilter get _filter => NoteFilter(
      text: _query,
      scope: _scope,
      notebookId: _notebook?.id,
      tag: _tag,
      created: _created,
      updated: _updated,
      starred: _starred,
      hasReminder: _reminder,
      media: {..._media});

  bool get _filtered => !NoteFilter(
          notebookId: _notebook?.id,
          tag: _tag,
          created: _created,
          updated: _updated,
          starred: _starred,
          hasReminder: _reminder,
          media: _media)
      .isEmpty;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _run() {
    if (TextRules.clean(_text.text).isEmpty && !_filtered) {
      toast(context, '請輸入要搜尋的文字，或選一個篩選條件');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() => _query = _text.text);
  }

  void _clear() => setState(() {
        _text.clear();
        _query = '';
        _notebook = null;
        _tag = null;
        _created = _updated = null;
        _starred = _reminder = false;
        _media.clear();
      });

  Future<void> _pickNotebook() async {
    final books = ref.read(notebooksProvider).value ?? const <Notebook>[];
    final i = await showChoices<int>(context,
        title: '記事本',
        items: [-1, for (var i = 0; i < books.length; i++) i],
        selected: books.indexWhere((b) => b.id == _notebook?.id),
        label: (i) => i < 0 ? '不限' : books[i].name);
    if (i != null) setState(() => _notebook = i < 0 ? null : books[i]);
  }

  Future<void> _pickTag() async {
    final tags = (ref.read(tagsProvider).value ?? const <String, int>{}).keys.toList();
    if (tags.isEmpty) return toast(context, '還沒有標籤');
    final i = await showChoices<int>(context,
        title: '標籤',
        items: [-1, for (var i = 0; i < tags.length; i++) i],
        selected: tags.indexOf(_tag ?? ''),
        label: (i) => i < 0 ? '不限' : tags[i]);
    if (i != null) setState(() => _tag = i < 0 ? null : tags[i]);
  }

  Future<void> _pickDays(String title, DayRange? now, void Function(DayRange? r) set) async {
    final today = TimeRules.today();
    final quick = <(String, DayRange?)>[
      ('不限', null),
      ('今天', DayRange(today, today)),
      ('最近 7 天', DayRange(today.addDays(-6), today)),
      ('最近 30 天', DayRange(today.addDays(-29), today)),
      ('今年', DayRange(Day(today.year, 1, 1), today)),
      ('自己選日期…', now),
    ];
    final i = await showChoices<int>(context,
        title: title,
        items: [for (var i = 0; i < quick.length; i++) i],
        selected: quick.indexWhere((q) => q.$2 == now),
        label: (i) => quick[i].$1);
    if (i == null || !mounted) return;
    if (i < quick.length - 1) return setState(() => set(quick[i].$2));
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(1990),
      lastDate: DateTime(today.year + 1, 12, 31),
      initialDateRange: now?.from != null && now?.to != null
          ? DateTimeRange(
              start: DateTime(now!.from!.year, now.from!.month, now.from!.day),
              end: DateTime(now.to!.year, now.to!.month, now.to!.day))
          : null,
    );
    if (picked != null) setState(() => set(DayRange(Day.of(picked.start), Day.of(picked.end))));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    // A notebook renamed or deleted meanwhile.
    if (_notebook case final had?) {
      final books = ref.watch(notebooksProvider).value;
      if (books != null) _notebook = books.where((b) => b.id == had.id).firstOrNull;
    }
    Widget menu(String label, String? value, VoidCallback onTap) => ActionChip(
        label: Text(value == null ? label : '$label：$value', overflow: TextOverflow.ellipsis),
        avatar: const Icon(Icons.expand_more_rounded, size: 16),
        backgroundColor: value == null ? null : c.accentSoft,
        onPressed: onTap);
    Widget flag(String label, bool on, void Function(bool on) set) =>
        FilterChip(label: Text(label), selected: on, onSelected: (v) => setState(() => set(v)));
    Widget kind(String label, MediaKind k) =>
        flag(label, _media.contains(k), (on) => on ? _media.add(k) : _media.remove(k));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(
        color: c.surface,
        padding: const EdgeInsets.fromLTRB(12, 10, 4, 4),
        child: Row(children: [
          PickerButton(
            text: _scope.label,
            onTap: () async {
              final s = await showChoices<SearchScope>(context,
                  title: '搜尋範圍', items: SearchScope.values, selected: _scope, label: (s) => s.label);
              if (s != null) setState(() => _scope = s);
            },
          ),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: _text,
              maxLines: 1,
              maxLength: Limits.searchMaxChars,
              inputFormatters: [TextRules.blockControl],
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => _run(),
              decoration: const InputDecoration(hintText: '搜尋文字', counterText: ''),
            ),
          ),
          IconButton(tooltip: '搜尋', onPressed: _run, icon: const Icon(Icons.search_rounded)),
        ]),
      ),
      Container(
        color: c.surface,
        height: 52,
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
          children: [
            for (final chip in [
              if (_filtered || _query.isNotEmpty)
                ActionChip(label: const Text('清除'), avatar: const Icon(Icons.close_rounded, size: 16), onPressed: _clear),
              menu('記事本', _notebook?.name, _pickNotebook),
              menu('標籤', _tag, _pickTag),
              menu('建立日期', _created?.label, () => _pickDays('建立日期', _created, (r) => _created = r)),
              menu('修改日期', _updated?.label, () => _pickDays('修改日期', _updated, (r) => _updated = r)),
              flag('星號', _starred, (on) => _starred = on),
              flag('有提醒', _reminder, (on) => _reminder = on),
              kind('有圖片', MediaKind.image),
              kind('有 GIF', MediaKind.animation),
              kind('有影片', MediaKind.video),
            ])
              Padding(padding: const EdgeInsets.only(right: 8), child: Center(child: chip)),
          ],
        ),
      ),
      Divider(height: 1, color: c.border),
      Expanded(
        child: _filter.isEmpty
            ? const SizedBox.shrink()
            : NoteListView(filter: _filter),
      ),
    ]);
  }
}
