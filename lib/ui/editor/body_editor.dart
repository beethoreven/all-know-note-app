import 'dart:convert';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart';

import '../../core/constants.dart';
import '../../core/time.dart';
import '../../domain/note.dart';
import '../links.dart';
import '../theme.dart';
import 'media_source.dart';
import 'note_media.dart';
import 'pasting.dart';
import 'video_player_page.dart';

/// Opens a stored body in a Quill controller. A broken body opens empty rather than crashing.
/// [onPictureDropped]: called when something pasted had pictures, which are left out.
QuillController controllerFor(String body, {required bool readOnly, VoidCallback? onPictureDropped}) {
  Document doc;
  try {
    doc = Document.fromJson(jsonDecode(body) as List<dynamic>);
  } catch (_) {
    doc = Document();
  }
  return QuillController(
    document: doc,
    selection: const TextSelection.collapsed(offset: 0),
    readOnly: readOnly,
    // The package marks these as experimental; its version is pinned in pubspec.yaml.
    // ignore_for_file: experimental_member_use
    config: QuillControllerConfig(
      clipboardConfig: QuillClipboardConfig(
        onRichTextPaste: (delta, isExternal) async {
          final (clean, dropped) = Pasting.clean(delta);
          if (dropped) onPictureDropped?.call();
          return clean;
        },
        onImagePaste: (_) async {
          onPictureDropped?.call();
          return null;
        },
        onGifPaste: (_) async {
          onPictureDropped?.call();
          return null;
        },
      ),
    ),
  );
}

String bodyOf(QuillController c) => jsonEncode(c.document.toDelta().toJson());

/// The note body on its paper. Sizes are stored in points and drawn at 4/3 px per point by scaling text
/// inside the body only.
class BodyEditor extends StatelessWidget {
  const BodyEditor(
      {super.key, required this.controller, required this.media, required this.focusNode, required this.scroll});

  final QuillController controller;
  final MediaSource media;
  final FocusNode focusNode;
  final ScrollController scroll;

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final paper = Paper.of(context);
    final colors = context.colors;
    final base = TextStyle(
      fontFamily: EditorSpec.defaultFontFamily,
      // Characters a downloaded font lacks, and fonts not installed on this phone, show in the
      // built-in font.
      fontFamilyFallback: const [EditorSpec.defaultFontFamily],
      fontSize: EditorSpec.defaultFontSize.toDouble(),
      color: paper.text,
      height: 1.5,
    );
    const none = HorizontalSpacing(0, 0), tight = VerticalSpacing(0, 0);
    DefaultTextBlockStyle heading(double size) => DefaultTextBlockStyle(
        weight(base.copyWith(fontSize: size, height: 1.35), 700), none, const VerticalSpacing(6, 2), tight, null);
    final lists = DefaultStyles.getInstance(context).lists!;
    final styles = DefaultStyles.getInstance(context).merge(DefaultStyles(
      paragraph: DefaultTextBlockStyle(base, none, tight, tight, null),
      h1: heading(20),
      h2: heading(17),
      h3: heading(14),
      placeHolder: DefaultTextBlockStyle(base.copyWith(color: paper.hint), none, tight, tight, null),
      lists: DefaultListBlockStyle(base, none, tight, tight, null, lists.checkboxUIBuilder),
      leading: DefaultTextBlockStyle(base, none, tight, tight, null),
      align: DefaultTextBlockStyle(base, none, tight, tight, null),
      indent: DefaultTextBlockStyle(base, none, tight, tight, null),
      link: TextStyle(color: colors.accent, decoration: TextDecoration.underline),
      quote: DefaultTextBlockStyle(
          base.copyWith(color: paper.hint), none, const VerticalSpacing(4, 4), tight,
          BoxDecoration(border: Border(left: BorderSide(width: 3, color: colors.accentFill)))),
    ));
    return ColoredBox(
      color: paper.color,
      child: MediaQuery(
        data: mq.copyWith(textScaler: _PointScaler(mq.textScaler)),
        child: QuillEditor.basic(
          controller: controller,
          focusNode: focusNode,
          scrollController: scroll,
          config: QuillEditorConfig(
            placeholder: controller.readOnly ? null : '內文',
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 88),
            expands: true,
            customStyles: styles,
            showCursor: !controller.readOnly,
            onLaunchUrl: (url) => openAddress(context, url),
            embedBuilders: [
              _ImageEmbedBuilder(media),
              _AnimationEmbedBuilder(media, scroll),
              _VideoEmbedBuilder(media),
              const _DividerEmbedBuilder(),
            ],
            unknownEmbedBuilder: const _UnknownEmbedBuilder(),
          ),
        ),
      ),
    );
  }
}

/// The system text scale times 4/3 (points → logical pixels).
class _PointScaler extends TextScaler {
  const _PointScaler(this.system);

  final TextScaler system;

  @override
  double scale(double fontSize) => system.scale(fontSize) * EditorSpec.pointToPixel;

  @override
  // ignore: deprecated_member_use
  double get textScaleFactor => system.scale(1) * EditorSpec.pointToPixel;

  @override
  bool operator ==(Object other) => other is _PointScaler && other.system == system;

  @override
  int get hashCode => system.hashCode;
}

abstract class _NoteEmbedBuilder extends EmbedBuilder {
  const _NoteEmbedBuilder();

  @override
  bool get expanded => false;

  @override
  String toPlainText(Embed node) => '';

  /// [child] at its stored size (made for a third of a screen's height), never wider than the paper.
  static Widget sized(BuildContext context, int width, int height, Widget child) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: width / MediaQuery.devicePixelRatioOf(context)),
          child: AspectRatio(aspectRatio: width / height, child: child),
        ),
      );
}

/// A picture. Tapping opens it full screen, the original where there is one.
class _ImageEmbedBuilder extends _NoteEmbedBuilder {
  const _ImageEmbedBuilder(this.media);

  final MediaSource media;

  @override
  String get key => NoteBody.imageType;

  @override
  Widget build(BuildContext context, EmbedContext embedContext) {
    final ref = ImageRef.tryParse(embedContext.node.value.data as String);
    if (ref == null) return const _Unknown();
    return _NoteEmbedBuilder.sized(
      context,
      ref.width,
      ref.height,
      NoteImage(
        key: ValueKey(ref.id),
        file: MediaFile(ref.id, MediaKind.image, 'jpg'),
        media: media,
        // One that can't be shown now is looked up again by the tap; the original may be there though.
        onTap: (shown) => shown == null && ref.original == null
            ? null
            : Navigator.of(context, rootNavigator: true).push(MaterialPageRoute<void>(
                fullscreenDialog: true,
                builder: (_) => PicturePage(image: ref, media: media, shown: shown, savable: embedContext.readOnly))),
      ),
    );
  }
}

class _AnimationEmbedBuilder extends _NoteEmbedBuilder {
  const _AnimationEmbedBuilder(this.media, this.scroll);

  final MediaSource media;
  final ScrollController scroll;

  @override
  String get key => NoteBody.animationType;

  @override
  Widget build(BuildContext context, EmbedContext embedContext) {
    final ref = AnimationRef.tryParse(embedContext.node.value.data as String);
    if (ref == null) return const _Unknown();
    return _NoteEmbedBuilder.sized(context, ref.width, ref.height,
        NoteAnimation(key: ValueKey(ref.id), ref: ref, media: media, scroll: scroll, savable: embedContext.readOnly));
  }
}

/// A video as its cover, with a play mark and its length. Tapping plays it over the whole screen.
class _VideoEmbedBuilder extends _NoteEmbedBuilder {
  const _VideoEmbedBuilder(this.media);

  final MediaSource media;

  @override
  String get key => NoteBody.videoType;

  @override
  Widget build(BuildContext context, EmbedContext embedContext) {
    final ref = VideoRef.tryParse(embedContext.node.value.data as String);
    if (ref == null) return const _Unknown();
    return _NoteEmbedBuilder.sized(
      context,
      ref.width,
      ref.height,
      Semantics(
        button: true,
        label: '播放影片，長度 ${clockText(ref.durationMs)}',
        child: Stack(fit: StackFit.expand, children: [
          NoteImage(
            key: ValueKey(ref.coverId),
            file: MediaFile(ref.coverId, MediaKind.image, 'jpg', cover: true),
            media: media,
            // Whatever the cover shows (the picture, or that it needs the network), a tap plays.
            onTap: (_) => Navigator.of(context, rootNavigator: true).push(MaterialPageRoute<void>(
                fullscreenDialog: true,
                builder: (_) => VideoPlayerPage(file: ref.file, media: media, savable: embedContext.readOnly))),
          ),
          playMark(),
          cornerMark(clockText(ref.durationMs)),
        ]),
      ),
    );
  }
}

class _DividerEmbedBuilder extends _NoteEmbedBuilder {
  const _DividerEmbedBuilder();

  @override
  String get key => NoteBody.dividerType;

  @override
  bool get expanded => true;

  @override
  Widget build(BuildContext context, EmbedContext embedContext) =>
      Divider(height: 24, thickness: 1, color: Paper.of(context).hint.withValues(alpha: 0.5));
}

class _UnknownEmbedBuilder extends _NoteEmbedBuilder {
  const _UnknownEmbedBuilder();

  @override
  String get key => 'unknown';

  @override
  Widget build(BuildContext context, EmbedContext embedContext) => const _Unknown();
}

/// Something a newer version of the app put in the note. It is kept as it is (saving doesn't drop it);
/// this version only can't show it.
class _Unknown extends StatelessWidget {
  const _Unknown();

  @override
  Widget build(BuildContext context) {
    final paper = Paper.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: ColoredBox(
        color: paper.placeholderBox,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Text('這裡的內容要更新 App 才能顯示',
              textScaler: TextScaler.noScaling, style: TextStyle(color: paper.hint, fontSize: 12)),
        ),
      ),
    );
  }
}
