import 'package:all_know_note/core/time.dart';
import 'package:all_know_note/domain/note.dart';
import 'package:all_know_note/domain/note_filter.dart';
import 'package:all_know_note/ui/editor/note_page.dart';
import 'package:all_know_note/ui/editor/toolbar.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

void main() {
  setUpUi();

  Future<void> typeToDelete(WidgetTester tester, String phrase) async {
    await tap(tester, find.widgetWithText(FilledButton, '刪除'));
    final confirm = find.widgetWithText(FilledButton, '刪除');
    expect(tester.widget<FilledButton>(confirm).onPressed, isNull);
    await tester.enterText(find.byType(TextField).last, phrase);
    await tester.pump();
    await tap(tester, confirm);
  }

  appTest('＋ → write → save → view → back on the list', (tester) async {
    final store = await pumpApp(tester);
    expect(find.textContaining('還沒有筆記'), findsOneWidget);
    await tap(tester, find.byTooltip('新增筆記'));
    expect(find.byType(NoteToolbar), findsOneWidget);

    // Nothing written: refused.
    await tap(tester, '儲存');
    expect(await notesIn(tester, store), isEmpty);
    expect(find.text('儲存'), findsOneWidget);

    await tester.enterText(titleField(), '下雨天');
    await tap(tester, '儲存');
    expect(find.text('編輯'), findsOneWidget);
    expect(find.byType(NoteToolbar), findsNothing);
    expect(find.textContaining('建立 2026/11/11 12:00'), findsOneWidget);

    await tap(tester, '返回');
    expect(find.text('1 則筆記'), findsOneWidget);
    expect(find.text('下雨天'), findsOneWidget);
    expect((await onlyNote(tester, store)).title, '下雨天');
  });

  appTest('a note without a title goes by its first line', (tester) async {
    await pumpApp(tester, before: (s) => addNote(s, '', body: textBody('第一行\n第二行')));
    expect(find.text('第一行'), findsOneWidget);
    expect(find.text('第二行'), findsOneWidget);
  });

  appTest('cancel with something written asks first', (tester) async {
    final store = await pumpApp(tester);
    await tap(tester, find.byTooltip('新增筆記'));
    await tester.enterText(titleField(), 'x');
    await tap(tester, '取消');
    expect(find.text('要放棄這則還沒儲存的筆記嗎？'), findsOneWidget);
    await tap(tester, '繼續寫');
    await tap(tester, '取消');
    await tap(tester, '放棄');
    expect(find.text('小明的筆記'), findsOneWidget);
    expect(await tester.runAsync(store.drafts), isEmpty);
  });

  appTest('what is being written is kept as a draft every 3 seconds, but no timer runs while the app is away',
      (tester) async {
    final store = await pumpApp(tester);
    await tap(tester, find.byTooltip('新增筆記'));
    await tester.enterText(titleField(), '第一句');
    await tester.pump(const Duration(seconds: 3));
    await settle(tester);
    Future<String> drafted() async => (await tester.runAsync(store.drafts))!.single.title;
    expect(await drafted(), '第一句');

    void lifecycle(List<AppLifecycleState> states) {
      for (final state in states) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
    }

    lifecycle([AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused]);
    await settle(tester);
    // Something that changes the text while away (here typed by the test) waits for the return.
    await tester.enterText(titleField(), '第二句');
    await tester.pump(const Duration(seconds: 10));
    await settle(tester);
    expect(await drafted(), '第一句', reason: 'the draft timer is stopped while the app is in the background');

    lifecycle([AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]);
    await tester.pump(const Duration(seconds: 3));
    await settle(tester);
    expect(await drafted(), '第二句', reason: 'back in the app, within the 3 seconds again');
  });

  appTest('an open note nobody types in is not read again and again for the draft', (tester) async {
    final store = await pumpApp(tester);
    await tap(tester, find.byTooltip('新增筆記'));
    await tester.enterText(titleField(), '寫好了');
    await tester.pump(const Duration(seconds: 3));
    await settle(tester);
    expect((await tester.runAsync(store.drafts))!.single.title, '寫好了');
    final reads = NotePage.draftReads;
    await tester.pump(const Duration(seconds: 30));
    await settle(tester);
    expect(NotePage.draftReads, reads, reason: 'nothing changed: the whole note is not serialized every 3 seconds');
    await tester.enterText(titleField(), '寫好了。');
    await tester.pump(const Duration(seconds: 3));
    await settle(tester);
    expect(NotePage.draftReads, reads + 1);
    expect((await tester.runAsync(store.drafts))!.single.title, '寫好了。');
  });

  appTest('a note the app was closed over is offered again, and goes on where it was', (tester) async {
    final store = await pumpApp(tester, before: (s) async {
      await s.saveDraft(
          key: 'new:1', noteId: null, notebookId: await s.defaultNotebook(), title: '寫到一半', body: textBody('還沒'), baseRev: null);
    });
    expect(find.textContaining('「寫到一半」沒有儲存'), findsOneWidget);
    await tap(tester, '接著寫');
    await tap(tester, '儲存');
    final n = await onlyNote(tester, store);
    expect((n.title, NoteBody.plainText(n.body)), ('寫到一半', '還沒'));
    expect(await tester.runAsync(store.drafts), isEmpty);
  });

  appTest('delete: a question, then typing 刪除筆記; the trash can put it back or delete it for good', (tester) async {
    final store = await pumpApp(tester, before: (s) => addNote(s, '要刪的'));
    await tap(tester, '要刪的');
    await tap(tester, '刪除');
    await typeToDelete(tester, '刪除筆記');
    expect(find.text('要刪的'), findsNothing);
    expect(await notesIn(tester, store), isEmpty);

    await openMenu(tester, '垃圾桶');
    expect(find.text('還有 30 天自動刪除'), findsOneWidget);
    await tap(tester, find.byTooltip('還原'));
    expect(find.text('垃圾桶是空的'), findsOneWidget);
    expect(await notesIn(tester, store), hasLength(1));

    await tester.runAsync(() async => store.trashNotes([(await store.watchNotes(const NoteFilter()).first).single.id]));
    await settle(tester);
    await tap(tester, '清空');
    await tap(tester, '永久刪除');
    expect(await notesIn(tester, store, const NoteFilter(trashed: true)), isEmpty);
  });

  appTest('several at once: one long press, one typing', (tester) async {
    final store = await pumpApp(tester, before: (s) async {
      for (final t in ['一', '二', '三']) {
        await addNote(s, t);
      }
    });
    await tester.longPress(find.text('一'));
    await settle(tester);
    await tap(tester, '二');
    expect(find.text('已選 2 則'), findsOneWidget);
    await tap(tester, find.byTooltip('刪除'));
    expect(find.textContaining('這 2 則筆記'), findsOneWidget);
    await typeToDelete(tester, '刪除筆記');
    expect([for (final n in await notesIn(tester, store)) n.title], ['三']);
  });

  appTest('star and tags count at once and leave the time of the last change alone', (tester) async {
    final store = await pumpApp(tester,
        before: (s) => addNote(s, '蛋糕', at: fixedNow.subtract(const Duration(days: 3))));
    final before = (await onlyNote(tester, store)).updatedAt;
    await tap(tester, '蛋糕');
    await tap(tester, find.byTooltip('加星號'));
    await tap(tester, find.byTooltip('標籤'));
    await tester.enterText(find.widgetWithText(TextField, '新標籤'), '甜點');
    await tap(tester, '確定');
    expect(find.text('#甜點'), findsOneWidget);
    final n = await onlyNote(tester, store);
    expect((n.starred, n.tags.single, n.updatedAt), (true, '甜點', before));
    await tap(tester, '返回');
    await tap(tester, '星號');
    expect(find.text('蛋糕'), findsOneWidget);
  });

  appTest('a note another phone changed while it was being edited here: both texts stay', (tester) async {
    final store = await pumpApp(tester, before: (s) => addNote(s, '共用', body: textBody('原本')));
    await tap(tester, '共用');
    await tap(tester, '編輯');
    await meanwhile(tester, () async {
      final n = (await store.byId((await store.watchNotes(const NoteFilter()).first).single.id))!;
      await store.save(NoteInput(id: n.id, notebookId: n.notebookId, title: '共用', body: textBody('那支改的'), baseRev: n.contentRev));
    });
    await tester.enterText(titleField(), '共用 2');
    await tap(tester, '儲存');
    expect({for (final n in await notesIn(tester, store)) n.title}, {'共用 2', '共用（衝突副本）'});
  });

  appTest('something a newer app put in a note shows as a notice and survives editing', (tester) async {
    final store = await pumpApp(tester,
        before: (s) => addNote(s, '未來', body: bodyOf(['前面\n', {'note_hologram': '{"id":"h1"}'}])));
    await tap(tester, '未來');
    expect(find.text('這裡的內容要更新 App 才能顯示'), findsOneWidget);
    await tap(tester, '編輯');
    await tester.enterText(titleField(), '未來改過');
    await tap(tester, '儲存');
    final saved = await onlyNote(tester, store);
    expect(saved.title, '未來改過');
    expect(saved.body, contains('note_hologram'));
  });

  appTest('opening and leaving an old note without a change saves nothing', (tester) async {
    final at = fixedNow.subtract(const Duration(days: 9));
    final store = await pumpApp(tester, before: (s) => addNote(s, '舊的', body: textBody('內容'), at: at));
    await tap(tester, '舊的');
    await tap(tester, '編輯');
    await tap(tester, '取消');
    expect(find.text('編輯'), findsOneWidget, reason: 'nothing to ask about');
    expect((await onlyNote(tester, store)).updatedAt, at.millisecondsSinceEpoch);
  });

  appTest('a note with a time that no calendar has leaves the list as it is, and can be deleted', (tester) async {
    await pumpApp(tester, before: (s) async {
      for (final title in ['一', '二', '怪時間']) {
        await addNote(s, title);
      }
      // As an import by an earlier version could leave it.
      await s.db.customUpdate("UPDATE notes SET updated_at = 9000000000000000 WHERE title = '怪時間'", updates: {s.db.notes});
    });
    for (final title in ['一', '二', '怪時間']) {
      expect(find.text(title).hitTestable(), findsOneWidget);
    }
    expect(find.textContaining('時間不明'), findsOneWidget);
    await tester.longPress(find.text('怪時間'));
    await settle(tester);
    await tap(tester, find.byTooltip('刪除'));
    await typeToDelete(tester, '刪除筆記');
    expect(find.text('怪時間'), findsNothing);
    expect(find.text('一'), findsOneWidget);
  });

  group('reminders', () {
    appTest('set on a note: the phone is asked to show it, the list marks it, and it can be taken away', (tester) async {
      notifications.granted = false;
      final store = await pumpApp(tester, before: (s) => addNote(s, '繳費'));
      await tap(tester, '繳費');
      expect(notifications.asked, 0, reason: 'nothing to remind of yet');
      await tap(tester, find.byTooltip('設定提醒'));
      expect(find.text('拿掉提醒'), findsNothing);
      await tap(tester, '明天早上 9:00');
      expect(notifications.asked, 1);
      final at = (await onlyNote(tester, store)).remindAt!;
      expect(notifications.pending.values.single.at, at);
      expect(find.text(momentText(at)), findsOneWidget);
      expect(find.textContaining('沒有允許'), findsNothing);
      await tap(tester, '返回');
      expect(find.byWidgetPredicate((w) => w is Icon && w.semanticLabel == '有提醒'), findsOneWidget);
      await tap(tester, '繳費');
      await tap(tester, find.byTooltip('修改提醒'));
      await tap(tester, '拿掉提醒');
      expect((await onlyNote(tester, store)).remindAt, isNull);
      expect(notifications.pending, isEmpty);
    });

    appTest('without the permission the note says that it won\'t show, with the way there', (tester) async {
      notifications
        ..granted = false
        ..answer = false;
      final store = await pumpApp(tester, before: (s) => addNote(s, '繳費'));
      await tap(tester, '繳費');
      await tap(tester, find.byTooltip('設定提醒'));
      await tap(tester, '明天早上 9:00');
      expect((await onlyNote(tester, store)).remindAt, isNotNull, reason: 'set all the same');
      await tap(tester, find.textContaining('時間到不會提醒。點這裡打開'));
      expect(notifications.settingsOpened, 1);
    });

    appTest('a tap on the notification opens the note, also when it starts the app', (tester) async {
      late String id;
      await pumpApp(tester, before: (s) async {
        notifications.launchedBy = id = (await addNote(s, '繳費', body: textBody('水電'))).id;
      });
      expect(find.text('編輯'), findsOneWidget);
      await tap(tester, '返回');
      notifications.tap(id);
      await settle(tester);
      expect(find.text('編輯'), findsOneWidget);
    });
  });

  group('notebooks', () {
    appTest('a new one; ＋ inside it writes into it; deleting it moves its notes', (tester) async {
      final store = await pumpApp(tester);
      await tap(tester, '記事本');
      await tap(tester, '新增記事本');
      await tester.enterText(find.byType(TextField), '食譜');
      await tap(tester, '新增');
      await tap(tester, '食譜');
      expect(find.textContaining('這本記事本還沒有筆記'), findsOneWidget);
      await tap(tester, find.byTooltip('新增筆記'));
      expect(find.text('食譜'), findsOneWidget);
      await tester.enterText(titleField(), '蛋糕');
      await tap(tester, '儲存');
      await tap(tester, '返回');
      await tap(tester, find.byTooltip('返回'));
      expect(find.text('1 則'), findsOneWidget);

      await tap(tester, find.descendant(of: find.widgetWithText(ListTile, '食譜'), matching: find.byTooltip('更多')));
      await tap(tester, find.text('刪除').last);
      expect(find.textContaining('裡面的 1 則筆記不會刪掉，會移到「我的記事本」'), findsOneWidget);
      await typeToDelete(tester, '刪除記事本');
      expect(find.text('食譜'), findsNothing);
      expect((await onlyNote(tester, store)).notebookId, await tester.runAsync(store.defaultNotebook));
    });

    appTest('two with the same name are refused in the dialog', (tester) async {
      await pumpApp(tester, before: (s) => s.createNotebook('食譜'));
      await tap(tester, '記事本');
      await tap(tester, '新增記事本');
      await tester.enterText(find.byType(TextField), '食譜');
      await tap(tester, '新增');
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(tester.widget<TextField>(find.byType(TextField)).decoration!.errorText, isNotNull);
    });

    appTest('the default one offers no deletion', (tester) async {
      await pumpApp(tester);
      await tap(tester, '記事本');
      await tap(tester, find.descendant(of: find.byType(ListTile), matching: find.byTooltip('更多')));
      expect(find.text('改名'), findsOneWidget);
      expect(find.text('刪除'), findsNothing);
    });
  });

  group('search', () {
    appTest('needs a text or a filter; finds by text; nothing → 沒有結果', (tester) async {
      await pumpApp(tester, before: (s) async {
        await addNote(s, 'An Apple');
        await addNote(s, '別的', body: textBody('apple pie'));
        await addNote(s, '香蕉');
      });
      await tap(tester, '搜尋');
      await tap(tester, find.byTooltip('搜尋'));
      expect(find.textContaining('請輸入要搜尋的文字'), findsOneWidget);
      await tester.enterText(find.widgetWithText(TextField, '搜尋文字'), ' APPLE ');
      await tap(tester, find.byTooltip('搜尋'));
      expect(find.text('2 則筆記'), findsOneWidget);
      await tester.enterText(find.widgetWithText(TextField, '搜尋文字'), 'durian');
      await tap(tester, find.byTooltip('搜尋'));
      expect(find.text('沒有結果'), findsOneWidget);
    });

    appTest('filters alone are enough, and combine', (tester) async {
      await pumpApp(tester, before: (s) async {
        final book = await s.createNotebook('食譜');
        final old = fixedNow.subtract(const Duration(days: 60));
        await s.starNote((await addNote(s, '舊食譜', notebook: book, at: old)).id, true);
        await addNote(s, '新食譜', notebook: book);
        await s.starNote((await addNote(s, '別本的')).id, true);
      });
      /// The row of filters scrolls sideways.
      Future<void> chip(Finder f) async {
        final row = find.byWidgetPredicate((w) => w is ListView && w.scrollDirection == Axis.horizontal);
        await tester.drag(row, const Offset(2000, 0));
        await tester.pump();
        await tester.scrollUntilVisible(f, 60, scrollable: find.descendant(of: row, matching: find.byType(Scrollable)));
        await tester.ensureVisible(f);
        await tester.pump();
        await tap(tester, f);
      }

      await tap(tester, '搜尋');
      await chip(find.widgetWithText(ActionChip, '記事本'));
      await tap(tester, find.text('食譜').last);
      expect(find.text('2 則筆記'), findsOneWidget);
      await chip(find.widgetWithText(ActionChip, '建立日期'));
      await tap(tester, '最近 7 天');
      expect(find.text('新食譜'), findsOneWidget);
      expect(find.text('舊食譜'), findsNothing);
      await chip(find.widgetWithText(ActionChip, '清除'));
      expect(find.text('新食譜'), findsNothing);
      await chip(find.widgetWithText(FilterChip, '星號'));
      expect(find.text('2 則筆記'), findsOneWidget);
    });
  });

  appTest('the smallest screen at a large text size: nothing runs over', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    const long = '一二三四五六七八九十一二三四五六七八九十一二三四五六七八九十';
    await pumpApp(tester, size: const Size(960, 1920), before: (s) async {
      final n = await addNote(s, long, body: textBody(long), notebook: await s.createNotebook(long.substring(0, 20)));
      await s.starNote(n.id, true);
      await s.setTags(n.id, ['很長的標籤一', '很長的標籤二', '很長的標籤三', '很長的標籤四']);
    });
    expect(tester.takeException(), isNull);
    for (final tab in ['記事本', '星號', '搜尋', '筆記']) {
      await tap(tester, find.text(tab).last);
      expect(tester.takeException(), isNull, reason: tab);
    }
    await tap(tester, find.text(long).first);
    expect(tester.takeException(), isNull);
    await tap(tester, '編輯');
    expect(tester.takeException(), isNull);
  });

  appTest('two thousand notes: the list opens, scrolls and searches', (tester) async {
    final store = await pumpApp(tester, before: (s) => s.db.transaction(() async {
          for (var i = 0; i < 2000; i++) {
            await addNote(s, '筆記 $i', body: textBody('內容 $i'), at: fixedNow.subtract(Duration(minutes: i)));
          }
        }));
    expect(find.text('2000 則筆記'), findsOneWidget);
    await tester.fling(find.text('筆記 3'), const Offset(0, -3000), 4000);
    await settle(tester);
    expect(tester.takeException(), isNull);
    final watch = Stopwatch()..start();
    expect(await notesIn(tester, store, const NoteFilter(text: '內容 1999')), hasLength(1));
    expect(watch.elapsedMilliseconds, lessThan(1000));
    expect(TimeRules.today(), isNotNull);
  });
}
