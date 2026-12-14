import 'package:flutter_quill/quill_delta.dart';

import '../../domain/note.dart';

/// What may come in by pasting, from a web page or another app: text with the formats the toolbar has.
abstract final class Pasting {
  static const _inline = {'bold', 'italic', 'underline', 'strike', 'link'};
  static const _block = {'header', 'list', 'blockquote', 'align', 'indent'};
  static const _own = {NoteBody.imageType, NoteBody.animationType, NoteBody.videoType, NoteBody.dividerType};

  /// [delta] without anything else, and whether pictures were left out. Pictures of a page are addresses
  /// on the web or bytes in the clipboard: they have to come in through 「加上圖片或 GIF」, which stores them.
  /// Fonts, sizes and colours of a page stay out too: they suit that page, not a note in a dark theme.
  /// What was copied from a note keeps its files.
  static (Delta, bool) clean(Delta delta) {
    final out = Delta();
    var dropped = false;
    for (final op in delta.toList()) {
      final data = op.data;
      if (!op.isInsert || data == null) continue;
      if (data is Map) {
        if (data.keys.every(_own.contains)) {
          out.insert(data);
        } else if (data.containsKey('divider') || data.containsKey('hr')) {
          out.insert({NoteBody.dividerType: ''});
        } else {
          dropped = true;
        }
        continue;
      }
      final attributes = {
        for (final MapEntry(:key, :value) in (op.attributes ?? const <String, dynamic>{}).entries)
          if (_inline.contains(key) && _fits(key, value) || _block.contains(key) && _fits(key, value)) key: value,
      };
      out.insert(data, attributes.isEmpty ? null : attributes);
    }
    return (out, dropped);
  }

  static bool _fits(String key, Object? value) => switch (key) {
        'header' => value is int && value >= 1 && value <= 3,
        'list' => value == 'ordered' || value == 'bullet',
        'align' => value == 'center' || value == 'right' || value == 'justify',
        'indent' => value is int && value >= 1 && value <= 8,
        'link' => value is String && value.isNotEmpty,
        _ => value == true,
      };
}
