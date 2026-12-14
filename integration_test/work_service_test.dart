import 'package:all_know_note/services/work_notice.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

/// On a phone or emulator: the service that keeps long work going starts, changes its text and stops, and
/// Android has no objection (a wrong manifest entry would close the app right here).
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('tw.com.tutorarthur.allknownote/work');

  testWidgets('starts, changes, stops, and starts again', (tester) async {
    for (var round = 0; round < 2; round++) {
      await channel.invokeMethod<void>('show', '正在匯出');
      await Future<void>.delayed(const Duration(seconds: 2));
      await channel.invokeMethod<void>('update', '正在加密（50%）');
      // Long enough to look at: adb shell dumpsys activity services
      await Future<void>.delayed(const Duration(seconds: 6));
      await channel.invokeMethod<void>('stop');
      await Future<void>.delayed(const Duration(seconds: 1));
    }
    // Started and over at once: the stop must not come before the service said that it is in front.
    final notice = WorkNotice()
      ..say('a', '很短')
      ..say('a', null);
    await Future<void>.delayed(const Duration(seconds: 12));
    expect(notice, isNotNull, reason: 'still here: Android closes an app that breaks its promise after 10 seconds');
  });
}
