import 'dart:convert';

import 'package:all_know_note/core/text.dart';
import 'package:all_know_note/core/time.dart';
import 'package:all_know_note/domain/note.dart';
import 'package:all_know_note/domain/note_filter.dart';
import 'package:all_know_note/domain/trim.dart';
import 'package:flutter_test/flutter_test.dart';

String body(List<Object> inserts) => jsonEncode([for (final i in inserts) {'insert': i}]);

void main() {
  const image = ImageRef('i1', 600, 800);
  const full = ImageRef('i2', 600, 800, original: OriginalRef(id: 'o2', ext: 'png', bytes: 5));
  const gif = AnimationRef(id: 'a1', ext: 'gif', coverId: 'c1', width: 5, height: 6, bytes: 7);
  const video = VideoRef(id: 'v1', coverId: 'c2', width: 5, height: 6, durationMs: 9, bytes: 8);

  test('a body names every file it uses, with its own extension', () {
    final b = body([
      '文字',
      {NoteBody.imageType: image.encode()},
      {NoteBody.imageType: full.encode()},
      {NoteBody.animationType: gif.encode()},
      {NoteBody.videoType: video.encode()},
      {NoteBody.dividerType: ''},
      '\n',
    ]);
    final files = NoteBody.media(b);
    expect([for (final f in files) f.name], ['i1.jpg', 'i2.jpg', 'o2.png', 'a1.gif', 'c1.jpg', 'v1.mp4', 'c2.jpg']);
    expect([for (final f in files) if (f.cover) f.id], ['c1', 'c2']);
    expect(MediaFile.decode(MediaFile.encode(files)), files);
    expect(NoteBody.hasUnknown(b), isFalse);
    expect(NoteBody.plainText(b), '文字');
  });

  test('something a newer version put in is told apart, and never becomes a path', () {
    expect(NoteBody.hasUnknown(body([{'note_table': 'x'}, '\n'])), isTrue);
    const tiff = '{"id":"i","w":1,"h":1,"original":{"id":"o","ext":"tiff","bytes":1}}';
    expect(NoteBody.hasUnknown(body([{NoteBody.imageType: tiff}, '\n'])), isTrue);
    const evil = '{"id":"../x","w":1,"h":1}';
    expect(NoteBody.media(body([{NoteBody.imageType: evil}, '\n'])), isEmpty);
    expect(MediaFile.tryParse({'id': 'a', 'k': 'image', 'x': 'exe'}), isNull);
    expect(NoteBody.media('not json'), isEmpty);
  });

  test('a list shows the title, or the first line, or what the note holds', () {
    NoteSummary s(String title, String snippet, {bool image = false, bool gif = false}) => NoteSummary(
        id: 'n', notebookId: 'b', title: title, snippet: snippet, createdAt: 0, updatedAt: 0, starred: false,
        hasImage: image, hasAnimation: gif, hasVideo: false);
    expect((s('標題', '一\n二').heading, s('標題', '一\n二').preview), ('標題', '一 二'));
    expect((s('', '\n 一 \n二\n三').heading, s('', '\n 一 \n二\n三').preview), ('一', '二 三'));
    expect(s('', ' \n', image: true).heading, '（圖片）');
    expect(s('', '', gif: true).heading, '（GIF）');
  });

  test('a day range covers whole Taiwan days', () {
    const r = DayRange(Day(2026, 12, 14), Day(2026, 12, 14));
    expect(r.startMs, DateTime.utc(2026, 12, 13, 16).millisecondsSinceEpoch);
    expect(r.endMs! - r.startMs!, const Duration(days: 1).inMilliseconds);
    expect(r.label, '2026/12/14');
    expect(const DayRange(Day(2026, 1, 1), null).label, '2026/01/01～');
  });

  test('text is counted as people count it', () {
    expect(TextRules.length('👨‍👩‍👧記'), 2);
    expect(TextRules.take('👨‍👩‍👧記事', 2), '👨‍👩‍👧記');
    expect(TextRules.clean('  An\u0007 Apple \n'), 'An Apple');
  });

  test('a length reads as minutes and seconds', () => expect(clockText(65000), '1:05'));

  test('a number that is no moment reads as an unknown time instead of throwing', () {
    for (final ms in [9000000000000000, 0x7fffffffffffffff, 253402300800000, -1]) {
      expect(momentText(ms), '時間不明');
    }
    expect(momentText(0), isNot('時間不明'));
  });

  group('trim window', () {
    const minute = 60000;

    test('starts as the first two minutes', () {
      final w = TrimWindow.initial(10 * minute);
      expect((w.startMs, w.endMs), (0, 2 * minute));
    });

    test('moving the start later shortens the part; earlier than two minutes before the end drags the end along', () {
      var w = TrimWindow.initial(10 * minute).withEnd(6 * minute);
      expect((w.startMs, w.endMs), (4 * minute, 6 * minute));
      w = w.withStart(5 * minute);
      expect((w.startMs, w.endMs), (5 * minute, 6 * minute));
      w = w.withStart(1 * minute);
      expect((w.startMs, w.endMs), (1 * minute, 3 * minute));
    });

    test('moving the end past two minutes drags the start along', () {
      final w = TrimWindow.initial(10 * minute).withEnd(9 * minute);
      expect((w.startMs, w.endMs), (7 * minute, 9 * minute));
    });

    test('never shorter than a second, never outside the video', () {
      var w = TrimWindow.initial(10 * minute).withStart(2 * minute);
      expect(w.lengthMs, 1000);
      expect((w.startMs, w.endMs), (2 * minute - 1000 + 1000, 2 * minute + 1000));
      w = TrimWindow.initial(10 * minute).withStart(20 * minute);
      expect((w.startMs, w.endMs), (10 * minute - 1000, 10 * minute));
      w = TrimWindow.initial(10 * minute).withEnd(-5);
      expect((w.startMs, w.endMs), (0, 1000));
      w = TrimWindow.initial(10 * minute).withEnd(99 * minute);
      expect((w.startMs, w.endMs), (8 * minute, 10 * minute));
    });
  });
}
