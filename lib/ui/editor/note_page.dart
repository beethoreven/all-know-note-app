import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants.dart';
import '../../core/log.dart';
import '../../core/text.dart';
import '../../core/time.dart';
import '../../data/database.dart';
import '../../data/store.dart';
import '../../domain/font_catalog.dart';
import '../../domain/note.dart';
import '../../domain/trim.dart';
import '../../services/image_service.dart';
import '../../services/video_service.dart';
import '../../state/providers.dart';
import '../links.dart';
import '../notes/note_list.dart';
import '../notes/notebook_picker.dart';
import '../notes/tags_page.dart';
import 'reminder_picker.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/type_to_confirm.dart';
import 'body_editor.dart';
import 'media_source.dart';
import 'picture_progress.dart';
import 'toolbar.dart';
import 'video_progress.dart';
import 'video_trim_page.dart';

/// Opens the note screen over everything, bottom bar included.
/// [id] null → a new note in [notebookId] (the default one when that is null too); otherwise that note,
/// for viewing. [resume] continues an unsaved draft found at start-up.
Future<void> openNote(BuildContext context, {String? id, String? notebookId, DraftRow? resume}) =>
    Navigator.of(context, rootNavigator: true).push(MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (_) => NotePage(id: id, notebookId: notebookId, resume: resume),
    ));

enum _Mode { create, view, edit }

/// Writing changes the title and the text. The notebook, star, tags and reminder of a saved note are
/// changed while viewing it and count at once; they are no edit.
class NotePage extends ConsumerStatefulWidget {
  const NotePage({super.key, this.id, this.notebookId, this.resume});

  final String? id;
  final String? notebookId;
  final DraftRow? resume;

  /// How many times the draft timer has read what is being written (for tests: not when nothing changed).
  @visibleForTesting
  static int draftReads = 0;

  @override
  ConsumerState<NotePage> createState() => _NotePageState();
}

class _NotePageState extends ConsumerState<NotePage> with WidgetsBindingObserver {
  late final Store _store = ref.read(storeProvider);
  final _title = TextEditingController();
  final _focus = FocusNode();
  final _scroll = ScrollController();
  QuillController? _body;
  Timer? _draftTimer;
  StreamSubscription<Note?>? _watch;

  _Mode _mode = _Mode.create;

  /// The note as stored, followed as it changes.
  Note? _saved;

  /// Where a new note goes.
  String? _notebookId;
  bool _loading = true;
  bool _busy = false;

  /// A save is in flight. Draft writes stop meanwhile: a draft written after the save's
  /// transaction deleted it would be offered again as "unsaved" next launch.
  bool _saving = false;

  /// What the content was when editing started, and which version that was; "changed" compares against
  /// this.
  String _baseTitle = '';
  String _baseBody = NoteBody.empty;
  String? _baseRev;
  String? _lastDraftSig;

  /// Something may have changed since the draft timer last looked. The timer reads (serializes) the whole
  /// body only then: the 3 seconds of the spec stay, an open note nobody types in costs nothing.
  bool _draftDirty = false;
  StreamSubscription<DocChange>? _bodyChanges;
  String _titleSeen = '';

  /// The app is in the background: no draft timer then (the draft was written on leaving).
  bool _away = false;
  late String _newKey = widget.resume?.key ?? Store.newDraftKey();

  bool get _editing => _mode != _Mode.view;

  String get _draftKey => _mode == _Mode.edit ? Store.editDraftKey(_saved!.id) : _newKey;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final now = WidgetsBinding.instance.lifecycleState;
    _away = now == AppLifecycleState.hidden || now == AppLifecycleState.paused;
    _title.addListener(_titleChanged);
    _load();
  }

  void _titleChanged() {
    // The listener also hears the cursor move; only a new text counts.
    if (_title.text == _titleSeen) return;
    _titleSeen = _title.text;
    _draftDirty = true;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _draftTimer?.cancel();
    _watch?.cancel();
    _typing?.cancel();
    _bodyChanges?.cancel();
    _body?.dispose();
    _title.dispose();
    _focus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.inactive:
        // Leaving the app (home button, a phone call): write the draft now rather than in 3 seconds.
        _writeDraft();
      case AppLifecycleState.hidden || AppLifecycleState.paused:
        _writeDraft();
        // Nothing is typed in the background: no timer until the app is back.
        _away = true;
        _draftTimer?.cancel();
        _draftTimer = null;
      case AppLifecycleState.resumed:
        _away = false;
        if (_draftTimer == null) _startDraftTimer();
      case AppLifecycleState.detached:
        break;
    }
  }

  // ── Fonts ────────────────────────────────────────

  FontCatalog _catalog = FontCatalog.empty;
  final Map<String, FontInfo> _installed = {};
  StreamSubscription<DocChange>? _typing;
  String _lastMissing = '';

  List<(String, String)> get _fontChoices => [
        (EditorSpec.defaultFontFamily, EditorSpec.defaultFontName),
        for (final f in _catalog.fonts)
          if (_installed.containsKey(f.family)) (f.family, f.name),
      ];

  String _fontName(String family) => _catalog.byFamily(family)?.name ?? '已移除的字體';

  Future<void> _loadFonts() async {
    _catalog = await ref.read(dailyCheckProvider).fontCatalog();
    final manager = ref.read(fontManagerProvider);
    for (final f in _catalog.fonts) {
      if (await manager.isInstalled(f)) _installed[f.family] = f;
    }
  }

  /// Loads the installed fonts a body uses; says which ones aren't on this phone.
  Future<void> _prepareFonts(String body) async {
    final used = NoteBody.fontFamilies(body);
    final missing = <String>[];
    for (final family in used) {
      final f = _installed[family];
      if (f == null || !await ref.read(fontManagerProvider).ensureLoaded(f)) missing.add(_fontName(family));
    }
    if (missing.isNotEmpty && mounted) {
      AppLog.warn('font.not_installed', {'n': missing.length});
      toast(context, '這則筆記用到未安裝的字體：${missing.join('、')}，先用預設字體顯示', duration: const Duration(seconds: 4));
    }
  }

  /// After a font is picked: load it, and say which selected characters it doesn't have.
  Future<void> _onFontPicked(String? family) async {
    if (family == null) return;
    final f = _installed[family];
    if (f == null) return;
    await ref.read(fontManagerProvider).ensureLoaded(f);
    if (!mounted) return;
    final body = _body;
    if (body == null || body.selection.isCollapsed) return;
    final text = body.document.getPlainText(body.selection.start, body.selection.end - body.selection.start);
    await _reportMissing(f, text);
  }

  Future<void> _reportMissing(FontInfo f, String text) async {
    final coverage = await ref.read(fontManagerProvider).coverage(f);
    final missing = coverage?.missingIn(text) ?? const [];
    if (missing.isEmpty || !mounted) return;
    final shown = missing.take(10).join('、') + (missing.length > 10 ? '…' : '');
    if (shown == _lastMissing) return;
    _lastMissing = shown;
    AppLog.warn('font.missing_glyphs', {'font': f.id, 'n': missing.length});
    toast(context, '「${f.name}」沒有這些字，會用預設字體顯示：$shown', duration: const Duration(seconds: 4));
  }

  /// Typing in a downloaded font: check what was just typed.
  void _watchTyping(QuillController body) {
    _typing?.cancel();
    if (body.readOnly) return;
    _typing = body.document.changes.listen((change) {
      if (change.source != ChangeSource.local) return;
      var index = 0;
      for (final op in change.change.toList()) {
        if (op.isRetain) {
          // A font applied to what was just typed (the toolbar's font, or a selection) arrives as a
          // retain carrying the font attribute.
          final family = op.attributes?['font'];
          final f = family is String ? _installed[family] : null;
          final length = op.length ?? 0;
          if (f != null && length > 0) unawaited(_reportMissing(f, body.document.getPlainText(index, length)));
          index += length;
        }
        if (op.isInsert && op.data is String) {
          final text = op.data as String;
          final family = body.document.collectStyle(index, text.length).attributes['font']?.value;
          final f = family is String ? _installed[family] : null;
          if (f != null) unawaited(_reportMissing(f, text));
          index += text.length;
        }
      }
    });
  }

  // ── Opening ────────────────────────────────────────────────

  Future<void> _load() async {
    await _loadFonts();
    final resume = widget.resume;
    final id = widget.id ?? resume?.noteId;
    final note = id == null ? null : await _store.byId(id);
    if (!mounted) return;
    if (note == null && resume == null && id != null) {
      Navigator.pop(context);
      toast(context, '這則筆記已經不存在了');
      return;
    }
    _notebookId = note?.notebookId ?? resume?.notebookId ?? widget.notebookId ?? await _store.defaultNotebook();
    if (!mounted) return;
    if (note == null) {
      // A draft of a note that was deleted for good meanwhile goes on as a new one.
      _enter(_Mode.create, title: resume?.title ?? '', body: resume?.body ?? NoteBody.empty);
    } else {
      _saved = note;
      _follow(note.id);
      if (resume != null) {
        _enter(_Mode.edit, title: resume.title, body: resume.body, baseRev: resume.baseRev);
      } else {
        _enter(_Mode.view, title: note.title, body: note.body);
      }
    }
    await _prepareFonts(_bodyNow);
    if (mounted) setState(() => _loading = false);
  }

  /// Keeps up with the stored note: its star and so on, and while viewing also a text another phone sent.
  void _follow(String id) {
    _watch?.cancel();
    _watch = _store.watchNote(id).listen((note) {
      if (!mounted) return;
      if (note == null) {
        if (_mode != _Mode.view || _busy) return; // Saving brings it back.
        Navigator.pop(context);
        toast(context, '這則筆記已經刪除了');
        return;
      }
      final newText = note.contentRev != _saved?.contentRev;
      setState(() => _saved = note);
      if (newText && _mode == _Mode.view && !_busy) _enter(_Mode.view, title: note.title, body: note.body);
    });
  }

  /// Switches mode and loads content. In edit the baseline is the stored note.
  void _enter(_Mode mode, {required String title, required String body, String? baseRev}) {
    _body?.dispose();
    _mode = mode;
    _title.text = title;
    _body = controllerFor(body,
        readOnly: mode == _Mode.view,
        onPictureDropped: () => toast(context, '貼上的圖片沒有加入，請用工具列的「加上圖片或 GIF」', duration: const Duration(seconds: 4)));
    _watchTyping(_body!);
    // Every change of the text, typed or not (a picture added, a format applied).
    _bodyChanges?.cancel();
    _bodyChanges = _body!.document.changes.listen((_) => _draftDirty = true);
    _baseTitle = mode == _Mode.create ? '' : _saved!.title;
    // As the editor writes it: a body from elsewhere may be the same text written another way.
    _baseBody = mode == _Mode.create ? NoteBody.empty : _normal(_saved!.body);
    _baseRev = mode == _Mode.create ? null : baseRev ?? _saved!.contentRev;
    _lastDraftSig = null;
    _draftDirty = true;
    _startDraftTimer();
    if (mounted) setState(() {});
  }

  void _startDraftTimer() {
    _draftTimer?.cancel();
    _draftTimer = _editing && !_away ? Timer.periodic(Timing.draftSaveInterval, (_) => _writeDraft()) : null;
  }

  static String _normal(String body) {
    final c = controllerFor(body, readOnly: true);
    final out = bodyOf(c);
    c.dispose();
    return out;
  }

  // ── State of the content ────────────────────────────────────

  String get _bodyNow => _body == null ? NoteBody.empty : bodyOf(_body!);

  /// New note: anything written. Edit: anything different from the stored one.
  bool get _hasUnsaved {
    if (!_editing || _body == null) return false;
    if (_mode == _Mode.create) return TextRules.clean(_title.text).isNotEmpty || NoteBody.hasContent(_bodyNow);
    return _title.text != _baseTitle || _bodyNow != _baseBody;
  }

  Future<void> _writeDraft() async {
    if (!_editing || _body == null || _saving || !_draftDirty) return;
    _draftDirty = false;
    NotePage.draftReads++;
    final key = _draftKey, body = _bodyNow;
    final sig = '$_notebookId|${_title.text}|$body';
    if (sig == _lastDraftSig) return;
    _lastDraftSig = sig;
    if (_hasUnsaved) {
      await _store.saveDraft(
          key: key, noteId: _saved?.id, notebookId: _notebookId!, title: _title.text, body: body, baseRev: _baseRev);
    } else {
      await _store.deleteDraft(key);
    }
  }

  // ── Buttons ─────────────────────────────────────────────────

  void _syncSoon() => unawaited(ref.read(syncEngineProvider).syncNow());

  Future<void> _save() async {
    if (_busy) return;
    setState(() => _busy = true);
    _saving = true;
    try {
      final saved = await _store.save(
        NoteInput(id: _saved?.id, notebookId: _notebookId!, title: _title.text, body: _bodyNow, baseRev: _baseRev),
        draftKey: _draftKey,
      );
      if (!mounted) return;
      _saved = saved;
      _newKey = Store.newDraftKey();
      _follow(saved.id);
      _enter(_Mode.view, title: saved.title, body: saved.body);
      toast(context, '已儲存');
      // Upload right away when cloud backup is on (does nothing otherwise).
      _syncSoon();
    } on InputProblem catch (e) {
      if (mounted) toast(context, e.message);
    } catch (e, st) {
      AppLog.error('note.save_failed', e, st);
      // Any other failure (e.g. the database): say so; the writing stays on screen and in the draft.
      if (mounted) toast(context, '儲存沒有成功，請再試一次');
    } finally {
      // Every exit clears the flags, so a failed save never leaves autosave switched off
      // (the draft timer itself keeps running while still editing).
      _saving = false;
      if (mounted) setState(() => _busy = false);
    }
  }

  /// 『取消』 and the system back gesture while writing.
  Future<void> _cancel() async {
    if (_hasUnsaved) {
      final discard = await confirmDialog(context,
          message: _mode == _Mode.create ? '要放棄這則還沒儲存的筆記嗎？' : '要放棄這次的修改嗎？', confirm: '放棄', cancel: '繼續寫');
      if (!discard || !mounted) return;
    }
    _draftTimer?.cancel();
    await _store.deleteDraft(_draftKey);
    if (!mounted) return;
    if (_mode == _Mode.edit) {
      final saved = await _store.byId(_saved!.id);
      if (!mounted) return;
      if (saved != null) {
        _saved = saved;
        _enter(_Mode.view, title: saved.title, body: saved.body);
        return;
      }
    }
    Navigator.pop(context);
  }

  Future<void> _startEdit() async {
    final saved = _saved!;
    _enter(_Mode.edit, title: saved.title, body: saved.body);
    final draft = await _store.draft(_draftKey);
    if (draft == null || !mounted) return;
    final resume =
        await confirmDialog(context, message: '要接著寫上次沒儲存的內容嗎？', confirm: '接著寫', cancel: '不要');
    if (!mounted) return;
    if (resume) {
      _enter(_Mode.edit, title: draft.title, body: draft.body, baseRev: draft.baseRev);
    } else {
      await _store.deleteDraft(draft.key);
    }
  }

  Future<void> _delete() async {
    final messenger = ScaffoldMessenger.of(context);
    if (!await trashNotes(context, ref, [_saved!.id]) || !mounted) return;
    Navigator.pop(context);
    messenger.showSnackBar(const SnackBar(content: Text('筆記已放進垃圾桶')));
  }

  Future<void> _restore() async {
    await _store.restoreNotes([_saved!.id]);
    _syncSoon();
    if (mounted) toast(context, '已還原');
  }

  Future<void> _pickNotebook() async {
    final to = await pickNotebook(context, ref,
        title: _mode == _Mode.create ? '存到哪一本？' : '搬到哪一本？', current: _saved?.notebookId ?? _notebookId);
    if (to == null || !mounted) return;
    setState(() => _notebookId = to.id);
    _draftDirty = true;
    if (_saved case final note?) {
      await _store.moveNotes([note.id], to.id);
      _syncSoon();
    }
  }

  Future<void> _star() async {
    await _store.starNote(_saved!.id, !_saved!.starred);
    _syncSoon();
  }

  Future<void> _tags() async {
    final tags = await pickTags(context, ref, _saved!);
    if (tags == null) return;
    try {
      await _store.setTags(_saved!.id, tags);
      _syncSoon();
    } on InputProblem catch (e) {
      if (mounted) toast(context, e.message);
    }
  }

  Future<void> _remind() async {
    final to = await pickReminder(context, _saved!.remindAt);
    if (to == null || !mounted) return;
    await _store.setReminder(_saved!.id, to.at);
    _syncSoon();
    if (to.at == null) return;
    // Asked only once there is something to remind of, when it is plain what for.
    final ok = await ref.read(reminderServiceProvider).ensureAllowed();
    if (mounted && ok) toast(context, '會在 ${momentText(to.at!)} 提醒');
  }

  // ── Putting things in ───────────────────────────────────────

  Size get _screen {
    final mq = MediaQuery.of(context);
    return Size(mq.size.width * mq.devicePixelRatio, mq.size.height * mq.devicePixelRatio);
  }

  /// Puts an embed where the cursor was at [at].
  void _insert(TextSelection at, String type, String data) {
    final body = _body!;
    final start = at.isValid ? at.start : body.document.length - 1;
    final length = at.isValid ? at.end - at.start : 0;
    body.replaceText(start, length, CustomBlockEmbed(type, data), TextSelection.collapsed(offset: start + 1));
  }

  void _addDivider() {
    final body = _body;
    if (body == null || _busy) return;
    _insert(body.selection, NoteBody.dividerType, '');
  }

  Future<void> _addLink() async {
    final body = _body;
    if (body == null || _busy) return;
    final link = QuillTextLink.prepare(body);
    final at = body.selection;
    String? address;
    final typed = await askText(context,
        title: link.link == null ? '加上連結' : '修改連結（清空就拿掉）',
        initial: link.link ?? '',
        hint: '網址，例如 https://example.com',
        maxLength: 2000, submit: (text) async {
      if (text.trim().isEmpty) return;
      address = addressOf(text)?.toString();
      if (address == null) throw const InputProblem('這不是可以打開的網址');
    });
    if (typed == null || !mounted) return;
    body.updateSelection(at, ChangeSource.local);
    if (address == null) {
      body.formatSelection(const LinkAttribute(null));
    } else if (link.text.trim().isEmpty || at.isCollapsed && link.link == null) {
      // Nothing selected: the address itself becomes the text.
      final start = at.isValid ? at.start : body.document.length - 1;
      body.replaceText(start, 0, typed.trim(), TextSelection.collapsed(offset: start + typed.trim().length));
      body.formatText(start, typed.trim().length, LinkAttribute(address));
    } else {
      QuillTextLink(link.text, address).submit(body);
    }
  }

  /// Adds pictures from the photo library where the cursor is, in the order they were chosen.
  Future<void> _addImages() async {
    final body = _body;
    if (body == null || _busy) return;
    final screen = _screen, at = body.selection;
    final images = ref.read(imageServiceProvider);
    setState(() => _busy = true);
    var picked = const PickedPictures([]);
    try {
      picked = await images.pick();
      if (!mounted) return;
      var problems = picked.problems, added = 0;
      if (picked.pictures.isNotEmpty) {
        final still = [for (final p in picked.pictures) if (!p.moving) p];
        final full = still.isEmpty ? false : await _askFull(still);
        if (full == null || !mounted) return;
        final result = await runWithPictureProgress(context,
            total: picked.pictures.length,
            work: (onDone) => images.addAll(picked.pictures, screen, full: full, onDone: onDone));
        if (result == null || !mounted) return;
        var to = at;
        for (final picture in result.added) {
          _insert(to, picture.type, picture.data);
          to = body.selection;
        }
        added = result.added.length;
        problems = [...problems, ...result.problems];
      }
      final text = ImageProblem.summary(added: added, problems: problems, over: picked.over);
      if (text != null) toast(context, text, duration: const Duration(seconds: 4));
    } catch (e, st) {
      AppLog.error('image.add_failed', e, st);
      if (mounted) toast(context, ImageProblem.unknown.message);
    } finally {
      for (final p in picked.pictures) {
        await images.discard(p);
      }
      if (mounted) setState(() => _busy = false);
    }
  }

  /// 壓縮圖片 or 完整圖片, once for all of [pictures]? null when backed out.
  Future<bool?> _askFull(List<PickedPicture> pictures) {
    final keep = [for (final p in pictures) if (p.canKeepOriginal) p];
    final size = sizeText(keep.isEmpty
        ? pictures.fold(0, (sum, p) => sum + p.bytes)
        : keep.fold(0, (sum, p) => sum + p.bytes));
    final cannot = pictures.length - keep.length;
    return showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            leading: const Icon(Icons.photo_size_select_small_rounded),
            title: const Text('壓縮圖片'),
            subtitle: const Text('只存縮小的版本，最省空間'),
            onTap: () => Navigator.pop(ctx, false),
          ),
          ListTile(
            enabled: keep.isNotEmpty,
            leading: const Icon(Icons.photo_size_select_large_rounded),
            title: Text(pictures.length == 1 ? '完整圖片（原檔 $size）' : '完整圖片（原檔共 $size）'),
            subtitle: Text(keep.isEmpty
                ? '這個格式或大小不能保留原檔'
                : '筆記裡顯示縮小的，點開看原檔。原檔會保留拍攝地點等資訊'
                    '${cannot == 0 ? '' : '。其中 $cannot 張的格式或大小不能保留原檔，會用壓縮圖片加入'}'),
            onTap: () => Navigator.pop(ctx, true),
          ),
        ]),
      ),
    );
  }

  /// Adds a video from the photo library: one longer than the limit is trimmed first, then it is
  /// shrunk (which can take minutes, under a progress dialog) and put where the cursor is.
  Future<void> _addVideo() async {
    final body = _body;
    if (body == null || _busy) return;
    final screen = _screen, at = body.selection;
    final videos = ref.read(videoServiceProvider);
    if (videos.working) {
      // Started from a screen that has since been left; it is still being shrunk.
      toast(context, '上一段影片還在處理，請稍後再試');
      return;
    }
    setState(() => _busy = true);
    try {
      final picked = await videos.pick();
      if (picked == null || !mounted) return;
      TrimWindow? part;
      if (picked.needsTrim) {
        part = await Navigator.of(context, rootNavigator: true).push<TrimWindow>(MaterialPageRoute(
          fullscreenDialog: true,
          builder: (_) => VideoTrimPage(video: picked, platform: videos.platform),
        ));
        if (part == null || !mounted) return;
      }
      final video = await runWithVideoProgress<VideoRef>(
        context,
        work: (onProgress) =>
            videos.add(picked, screen, startMs: part?.startMs, endMs: part?.endMs, onProgress: onProgress),
        cancel: videos.cancel,
      );
      if (video == null || !mounted) return;
      _insert(at, NoteBody.videoType, video.encode());
    } on VideoProblem catch (e) {
      if (!mounted) return;
      toast(context, e.code == VideoProblem.busy ? '上一段影片還在處理，請稍後再試' : '加入影片沒有成功，請再試一次');
    } catch (_) {
      if (mounted) toast(context, '加入影片沒有成功，請再試一次');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // ── Layout ──────────────────────────────────────────────────

  late final MediaSource _media = ref.read(mediaSourceProvider);

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final body = _body;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        // Back while saving (or adding a picture or video): the buttons are disabled then, and so is this —
        // otherwise 「要放棄嗎？」 would appear over a save that is going to succeed anyway.
        if (didPop || _busy) return;
        _editing ? _cancel() : Navigator.pop(context);
      },
      child: Scaffold(
        backgroundColor: c.surface,
        body: SafeArea(
          child: _loading || body == null
              ? const Center(child: CircularProgressIndicator())
              : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  _topRow(context),
                  if (_editing)
                    NoteToolbar(
                        controller: body,
                        onAddImage: _addImages,
                        onAddVideo: _addVideo,
                        onAddDivider: _addDivider,
                        onLink: _addLink,
                        fonts: _fontChoices,
                        onFontPicked: _onFontPicked),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                    child: _editing
                        ? TextField(
                            controller: _title,
                            maxLines: 1,
                            maxLength: Limits.titleMaxChars,
                            inputFormatters: [TextRules.blockControl],
                            textInputAction: TextInputAction.next,
                            onSubmitted: (_) => _focus.requestFocus(),
                            style: weight(t.titleMedium!, 600),
                            decoration: const InputDecoration(hintText: '標題（可以不填）', counterText: ''),
                          )
                        : _heading(context),
                  ),
                  Expanded(child: BodyEditor(controller: body, media: _media, focusNode: _focus, scroll: _scroll)),
                ]),
        ),
        // In the bottom bar slot (not the body) so toasts float above the buttons instead of covering them.
        bottomNavigationBar: _loading || body == null ? null : SafeArea(top: false, child: _buttons(context)),
      ),
    );
  }

  /// The notebook and, for a saved note that is being viewed, what can be changed without editing it.
  Widget _topRow(BuildContext context) {
    final c = context.colors;
    final books = ref.watch(notebooksProvider).value ?? const <Notebook>[];
    final id = _saved?.notebookId ?? _notebookId;
    final name = (books.where((b) => b.id == id).firstOrNull ?? books.where((b) => b.isDefault).firstOrNull)?.name ?? '';
    final note = _saved;
    final view = _mode == _Mode.view && note != null && !note.trashed;
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 4, 4, 0),
      child: Row(children: [
        Expanded(
          child: Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: _busy || _mode == _Mode.edit || (note?.trashed ?? false) ? null : _pickNotebook,
              icon: const Icon(Icons.book_outlined, size: 18),
              label: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
          ),
        ),
        if (view) ...[
          IconButton(
              tooltip: note.starred ? '取消星號' : '加星號',
              onPressed: _star,
              icon: Icon(note.starred ? Icons.star_rounded : Icons.star_outline_rounded,
                  color: note.starred ? c.star : c.text2)),
          IconButton(
              tooltip: note.remindAt == null ? '設定提醒' : '修改提醒',
              onPressed: _remind,
              icon: Icon(note.remindAt == null ? Icons.alarm_add_rounded : Icons.alarm_on_rounded,
                  color: note.remindAt == null ? c.text2 : c.accent)),
          IconButton(tooltip: '標籤', onPressed: _tags, icon: Icon(Icons.label_outline_rounded, color: c.text2)),
        ],
      ]),
    );
  }

  Widget _heading(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final note = _saved!;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 4, children: [
      if (note.title.isNotEmpty) SelectableText(note.title, style: weight(t.titleMedium!.copyWith(fontSize: 18), 600)),
      if (note.trashed)
        Text('這則筆記在垃圾桶裡', style: t.bodySmall!.copyWith(color: c.danger))
      else if (note.tags.isNotEmpty)
        Wrap(spacing: 8, children: [
          for (final tag in note.tags) Text('#$tag', style: t.bodySmall!.copyWith(color: c.accent)),
        ]),
      if (note.remindAt case final at? when !note.trashed) ReminderLine(at: at),
      Text('建立 ${momentText(note.createdAt)}　修改 ${momentText(note.updatedAt)}',
          style: t.labelSmall!.copyWith(color: c.muted)),
    ]);
  }

  Widget _buttons(BuildContext context) {
    final c = context.colors;
    Widget button(String text, VoidCallback? onPressed, {bool filled = false, bool danger = false}) => Expanded(
        child: filled
            ? FilledButton(onPressed: onPressed, child: Text(text))
            : OutlinedButton(
                style: danger
                    ? OutlinedButton.styleFrom(foregroundColor: c.danger, side: BorderSide(color: c.danger))
                    : null,
                onPressed: onPressed,
                child: Text(text)));
    final buttons = _editing
        ? [button('取消', _busy ? null : _cancel), button('儲存', _busy ? null : _save, filled: true)]
        : [
            button('返回', () => Navigator.pop(context)),
            if (_saved!.trashed)
              button('還原', _restore, filled: true)
            else ...[
              button('編輯', _startEdit, filled: true),
              button('刪除', _delete, danger: true),
            ],
          ];
    return Container(
      decoration: BoxDecoration(color: c.surface, border: Border(top: BorderSide(color: c.border))),
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      child: Row(spacing: 12, children: buttons),
    );
  }
}
