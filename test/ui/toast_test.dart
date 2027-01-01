import 'dart:io';

import 'package:all_know_note/ui/widgets/common.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

void main() {
  setUpUi();

  /// Really to be seen: what a touch there reaches is the message, nothing over it.
  void expectOnTop(String text) => expect(find.text(text).hitTestable(), findsOneWidget);

  appTest('a message shows above a dialog, a bottom sheet and the keyboard, whichever came first', (tester) async {
    await pumpApp(tester);
    final page = tester.element(find.byTooltip('新增筆記'));
    toast(page, '先出現的提示', duration: const Duration(minutes: 1));
    showModalBottomSheet<void>(context: page, isScrollControlled: true, builder: (_) => const SizedBox(height: 700)).ignore();
    await settle(tester);
    expectOnTop('先出現的提示');
    confirmDialog(page, message: '要刪除嗎？').ignore();
    await settle(tester);
    expectOnTop('先出現的提示');
    expect(find.text('確定').hitTestable(), findsOneWidget, reason: 'the buttons can still be pressed');

    toast(tester.element(find.text('要刪除嗎？')), '對話框裡的提示');
    await tester.pump();
    expectOnTop('對話框裡的提示');
    expect(find.text('先出現的提示'), findsNothing);
    tester.view.viewInsets = const FakeViewPadding(bottom: 900);
    await tester.pump();
    expectOnTop('對話框裡的提示');
    expect(tester.getRect(find.text('對話框裡的提示')).bottom, lessThan(500));
    await tester.pump(const Duration(seconds: 4));
    expect(find.text('對話框裡的提示'), findsNothing);
  });

  test('messages only go through toast(): a SnackBar is covered by dialogs', () {
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'))) {
      final code = f.readAsLinesSync().where((l) => !l.trimLeft().startsWith('//')).join('\n');
      expect(code, isNot(matches(RegExp('SnackBar|ScaffoldMessenger|MaterialBanner'))), reason: f.path);
    }
  });
}
