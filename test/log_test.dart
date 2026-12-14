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
}
