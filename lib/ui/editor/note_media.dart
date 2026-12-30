import 'dart:async';
import 'dart:io';
import 'dart:math';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../domain/note.dart';
import '../theme.dart';
import 'media_source.dart';
import 'save_to_album.dart';

/// One shrunk picture. When it's only in the cloud and can't be fetched now, a box of the same size says
/// so; it stays in the text (moving with it) and appears once online.
///
/// ★ In a note it needs a key made of its id: the editor gives its lines none, so when a picture is taken
///   out (or a line is added above) Flutter would hand this one's state, with the file it looked up, to
///   the next picture, which then shows the wrong one.
class NoteImage extends StatefulWidget {
  const NoteImage({super.key, required this.file, required this.media, required this.onTap, this.shown, this.dark = false});

  final MediaFile file;
  final MediaSource media;

  /// What a tap does, with the file that is showing (null when it can't be shown). A picture that couldn't
  /// be shown is looked up again afterwards.
  final FutureOr<void> Function(File? shown)? onTap;

  /// The file it is being shown from already, on the page this one was opened from. It is still in memory
  /// there, so it shows even when the file is gone by now and there is no network.
  final File? shown;

  /// On a black page instead of the note's paper.
  final bool dark;

  @override
  State<NoteImage> createState() => _NoteImageState();
}

class _NoteImageState extends State<NoteImage> {
  late Future<File?> _file = widget.shown == null ? widget.media.resolve(widget.file) : Future.value(widget.shown);

  /// Whether a file that couldn't be drawn has been looked up again without being asked.
  bool _lookedAgain = false;

  void _retry() {
    setState(() {
      _file = widget.media.resolve(widget.file);
    });
  }

  /// After [file] couldn't be drawn.
  ///
  /// ★ Flutter keeps a failed load in its image cache under the file's path, and would go on failing
  ///   after the file is back: it has to be forgotten first.
  Future<void> _retryAfter(File file) async {
    await FileImage(file).evict();
    if (mounted) _retry();
  }

  Future<void> _tap(File? shown) async {
    if (widget.onTap case final tap?) await tap(shown);
    if (shown == null && mounted) _retry();
  }

  @override
  Widget build(BuildContext context) {
    final paper = Paper.of(context);
    Widget box(String text, {VoidCallback? onTap}) => GestureDetector(
          onTap: onTap,
          child: ColoredBox(
            color: widget.dark ? Colors.black : paper.placeholderBox,
            child: Center(
                child: Text(text,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: widget.dark ? Colors.white70 : paper.hint, fontSize: 12))),
          ),
        );
    return FutureBuilder<File?>(
      future: _file,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) return box('載入中…');
        final file = snap.data;
        if (file == null) return box('${widget.media.whyNot(widget.file)}\n（點一下重試）', onTap: () => _tap(null));
        return GestureDetector(
          onTap: widget.onTap == null ? null : () => _tap(file),
          child: Image.file(file, fit: BoxFit.contain, errorBuilder: (_, _, _) {
            // The file found can go away before it is drawn: the sync gives an uploaded one up, and Android
            // may clear the cache. Looked up again once by itself; one that is there and can't be drawn
            // says so.
            if (!_lookedAgain) {
              _lookedAgain = true;
              unawaited(_retryAfter(file));
              return box('載入中…');
            }
            return box('無法顯示這張圖片\n（點一下重試）', onTap: () {
              // A broken cover says nothing about the video or GIF behind it.
              if (widget.file.cover) unawaited(Future.value(widget.onTap?.call(null)));
              unawaited(_retryAfter(file));
            });
          }),
        );
      },
    );
  }
}

/// A mark in the corner or the middle of a picture. Fixed sizes: it belongs to the picture, not to the
/// body's text sizes.
Widget _mark(Widget child, {bool round = false}) => IgnorePointer(
      child: DecoratedBox(
        decoration: BoxDecoration(
            color: Colors.black54,
            shape: round ? BoxShape.circle : BoxShape.rectangle,
            borderRadius: round ? null : BorderRadius.circular(4)),
        child: Padding(
            padding: round ? const EdgeInsets.all(6) : const EdgeInsets.symmetric(horizontal: 6, vertical: 2), child: child),
      ),
    );

Widget cornerMark(String text) => Positioned(
    right: 6,
    bottom: 6,
    child: _mark(Text(text, textScaler: TextScaler.noScaling, style: const TextStyle(color: Colors.white, fontSize: 12))));

Widget playMark() => Center(child: _mark(const Icon(Icons.play_arrow_rounded, color: Colors.white, size: 36), round: true));

/// A moving picture. It moves by itself when its file is on the phone, and stands still while it is
/// scrolled out of sight. When only the cloud has it, its cover shows until a tap downloads it; the same
/// when the phone is set to remove animations.
class NoteAnimation extends StatefulWidget {
  const NoteAnimation({super.key, required this.ref, required this.media, required this.scroll, this.savable = false});

  final AnimationRef ref;
  final MediaSource media;

  /// Full screen, it can be saved to the phone's album.
  final bool savable;

  /// Scrolls the note.
  final ScrollController scroll;

  @override
  State<NoteAnimation> createState() => _NoteAnimationState();
}

class _NoteAnimationState extends State<NoteAnimation> {
  File? _file;
  bool _loading = false, _failed = false, _inSight = true;

  /// Started by a tap: moves even where animations are off.
  bool _asked = false;

  @override
  void initState() {
    super.initState();
    widget.scroll.addListener(_look);
    WidgetsBinding.instance.addPostFrameCallback((_) => _look());
    unawaited(widget.media.onPhone(widget.ref.file).then((f) {
      if (mounted && f != null) setState(() => _file = f);
    }));
  }

  @override
  void dispose() {
    widget.scroll.removeListener(_look);
    widget.media.playing(widget.ref.id, false);
    super.dispose();
  }

  /// The editor lays out the whole note at once, so being built says nothing about being in sight.
  void _look() {
    if (!mounted) return;
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return;
    final top = box.localToGlobal(Offset.zero).dy;
    final inSight = top < MediaQuery.sizeOf(context).height && top + box.size.height > 0;
    if (inSight != _inSight) setState(() => _inSight = inSight);
  }

  Future<void> _load() async {
    if (_loading) return;
    setState(() {
      _asked = true;
      _loading = true;
      _failed = false;
    });
    final file = await widget.media.resolve(widget.ref.file);
    if (!mounted) return;
    setState(() {
      _file = file;
      _loading = false;
      _failed = file == null;
    });
  }

  /// The file went away, or can't be drawn.
  Future<void> _lost(File file) async {
    await FileImage(file).evict();
    if (!mounted) return;
    setState(() {
      _file = null;
      _failed = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final file = _file;
    final still = MediaQuery.disableAnimationsOf(context) && !_asked;
    final moves = file != null && !still;
    widget.media.playing(widget.ref.id, moves);
    final cover = NoteImage(
        key: ValueKey(widget.ref.coverId),
        file: MediaFile(widget.ref.coverId, MediaKind.image, 'jpg', cover: true),
        media: widget.media,
        onTap: (_) => _load());
    return Stack(fit: StackFit.expand, children: [
      if (!moves) cover,
      if (moves)
        MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: false),
          child: TickerMode(
            enabled: _inSight,
            child: GestureDetector(
              onTap: () => unawaited(Navigator.of(context, rootNavigator: true).push(MaterialPageRoute<void>(
                  fullscreenDialog: true,
                  builder: (_) => _FullScreen(
                      title: 'GIF',
                      save: widget.savable ? () => widget.media.saveToAlbum(widget.ref.file) : null,
                      savable: widget.savable,
                      child: Image.file(file))))),
              child: Image.file(file, fit: BoxFit.contain, gaplessPlayback: true, errorBuilder: (_, _, _) {
                WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_lost(file)));
                return cover;
              }),
            ),
          ),
        ),
      if (!moves) ...[
        if (_loading)
          Center(
            child: ValueListenableBuilder<double?>(
                valueListenable: widget.media.progress(widget.ref.id),
                builder: (_, v, _) => CircularProgressIndicator(value: v)),
          )
        else
          playMark(),
        cornerMark(_failed
            ? widget.media.whyNot(widget.ref.file)
            : 'GIF ${(widget.ref.bytes / 1024 / 1024).toStringAsFixed(1)} MB'),
      ],
    ]);
  }
}

/// A picture over the whole screen, to be zoomed. With an original it starts with the shrunk one and
/// changes over once the original is there.
class PicturePage extends StatefulWidget {
  const PicturePage({super.key, required this.image, required this.media, this.shown, this.savable = false});

  final ImageRef image;
  final MediaSource media;

  /// What the note is showing it from.
  final File? shown;

  /// It can be saved to the phone's album.
  final bool savable;

  @override
  State<PicturePage> createState() => _PicturePageState();
}

class _PicturePageState extends State<PicturePage> {
  File? _original;
  bool _loading = false;
  String? _problem;

  MediaFile? get _file {
    final o = widget.image.original;
    return o == null ? null : MediaFile(o.id, MediaKind.original, o.ext, bytes: o.bytes);
  }

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final f = _file;
    if (f == null) return;
    setState(() {
      _loading = true;
      _problem = null;
    });
    final file = await widget.media.resolve(f);
    if (!mounted) return;
    setState(() {
      _loading = false;
      _original = file;
      _problem = file == null ? '原圖：${widget.media.whyNot(f)}' : null;
    });
  }

  /// Saves what is on the screen: the original, or the shrunk one where there is no original or it can't be had.
  Future<String> _save() {
    if (_original != null) return widget.media.saveToAlbum(_file!);
    final shrunk = MediaFile(widget.image.id, MediaKind.image, 'jpg');
    return widget.image.original == null
        ? widget.media.saveToAlbum(shrunk)
        : widget.media.saveToAlbum(shrunk, saved: '原圖現在拿不到，已把縮小的圖片存到手機相簿');
  }

  /// At most this many pixels on the long side: all of a 50-megapixel photo would take 200 MB of memory,
  /// and text is readable long before.
  static const _longEdge = 4096;

  @override
  Widget build(BuildContext context) {
    final image = widget.image, original = _original;
    final landscape = image.width >= image.height;
    return _FullScreen(
      title: image.original == null ? '圖片' : '原圖',
      savable: widget.savable,
      // Not while the original is on its way: the shrunk one would be saved in its place.
      save: _loading ? null : _save,
      bottom: _loading
          ? ValueListenableBuilder<double?>(
              valueListenable: widget.media.progress(image.original!.id),
              builder: (_, v, _) => Text(v == null ? '正在載入原圖…' : '正在下載原圖 ${(v * 100).round()}%'))
          : _problem == null
              ? null
              : GestureDetector(onTap: _load, child: Text('$_problem（點一下重試）')),
      child: original == null
          ? NoteImage(
              file: MediaFile(image.id, MediaKind.image, 'jpg'), media: widget.media, onTap: null, shown: widget.shown, dark: true)
          : Image(
              image: ResizeImage(FileImage(original),
                  width: landscape ? _longEdge : null, height: landscape ? null : _longEdge, allowUpscaling: false),
              gaplessPlayback: true,
              frameBuilder: (_, child, frame, _) => frame != null
                  ? child
                  : NoteImage(
                      file: MediaFile(image.id, MediaKind.image, 'jpg'),
                      media: widget.media,
                      onTap: null,
                      shown: widget.shown,
                      dark: true),
              errorBuilder: (_, _, _) => const Center(
                  child: Text('這支手機無法顯示這種格式的原圖', style: TextStyle(color: Colors.white70, fontSize: 12)))),
    );
  }
}

class _FullScreen extends StatelessWidget {
  const _FullScreen({required this.title, required this.child, this.bottom, this.savable = false, this.save});

  final String title;
  final Widget child;
  final Widget? bottom;

  /// Whether there is a 「存到手機相簿」; [save] is what it does (null: not yet).
  final bool savable;
  final Future<String> Function()? save;

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
            backgroundColor: Colors.black,
            foregroundColor: Colors.white,
            // The theme gives titles their own colour, which is dark in light mode.
            title: Text(title, style: const TextStyle(color: Colors.white)),
            actions: [if (savable) SaveToAlbumButton(save: save)]),
        body: Column(children: [
          Expanded(
            child: LayoutBuilder(
              builder: (context, box) => InteractiveViewer(
                maxScale: max(5, 4096 / (box.maxWidth * MediaQuery.devicePixelRatioOf(context)) * 2),
                // The child fills the page and fits itself into it.
                child: SizedBox(width: box.maxWidth, height: box.maxHeight, child: Center(child: child)),
              ),
            ),
          ),
          if (bottom != null)
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: DefaultTextStyle(style: const TextStyle(color: Colors.white70, fontSize: 13), child: bottom!),
              ),
            ),
        ]),
      );
}
