import 'dart:io';

import 'package:all_know_note/core/log.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('one log message is cut at 300 characters; feedback attachments are kept whole', () {
    final long = List.filled(100, 'line of logcat text').join('\n');
    expect(AppLog.redact(long).length, 301, reason: '300 characters and the ellipsis');
    final whole = AppLog.redact(long, maxLength: null);
    expect(whole, long);
    expect(AppLog.redact('mail me at someone@example.com', maxLength: null), 'mail me at [email]',
        reason: 'keeping it whole still masks personal data');
  });

  test('names of files a person may have given are masked, whatever their kind', () {
    for (final ext in ['akn', 'jpg', 'png', 'webp', 'gif', 'heic', 'mp4']) {
      expect(AppLog.redact('cannot open 生日派對.$ext now'), 'cannot open [檔名].$ext now');
    }
  });

  test('an error in the log never carries what was being written or read', () async {
    final dir = Directory.systemTemp.createTempSync('akn_log_');
    addTearDown(() async {
      await AppLog.debugRestart(null);
      dir.deleteSync(recursive: true);
    });
    await AppLog.debugRestart(dir.path);
    AppLog.error('note.save_failed', _DatabaseFull('小明的祕密'));
    AppLog.error('import.unreadable', const FormatException('Unexpected character', '{"insert": 小明的祕密'));
    final lines = await AppLog.recent();
    expect([for (final l in lines) l['msg']], ['SqliteException(1), SqliteException(13)', 'Unexpected character']);
    expect('$lines', isNot(contains('小明')));
  });

  test('masking a long text without spaces takes time only by its length', () {
    final watch = Stopwatch()..start();
    AppLog.redact('字' * 200000);
    AppLog.redact('a' * 200000);
    expect(watch.elapsed, lessThan(const Duration(seconds: 5)));
    expect(AppLog.redact('（生日派對.jpg）和 someone@example.com，再見', maxLength: null), '[檔名].jpg）和 [email]，再見');
    expect(AppLog.redact('a@example.com1b@example.com', maxLength: null), '[email][email]', reason: 'one right after the other');
  });
}

/// What the database package says when a save fails for want of room: the statement and its values.
class _DatabaseFull implements Exception {
  _DatabaseFull(this.title);

  final String title;

  @override
  String toString() => 'CouldNotRollBackException: SqliteException(1): cannot rollback\n'
      'For context: SqliteException(13): database or disk is full\n'
      '  Causing statement: UPDATE "notes" SET "title" = ?, parameters: $title';
}
