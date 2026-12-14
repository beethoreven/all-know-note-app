import 'package:all_know_note/core/time.dart';
import 'package:all_know_note/data/store.dart';
import 'package:all_know_note/domain/note.dart';
import 'package:all_know_note/services/reminder_service.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:google_sign_in_platform_interface/google_sign_in_platform_interface.dart';

import 'fake_cloud.dart';
import 'fake_reminders.dart';
import 'phone.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late FakeCloud cloud;
  late Phone a;
  late FakeReminders phone;
  late ReminderService reminders;
  var now = DateTime.now();
  int at(Duration d) => now.add(d).millisecondsSinceEpoch;
  const hour = Duration(hours: 1);

  setUp(() async {
    GoogleSignInPlatform.instance = FakeGoogle();
    now = DateTime.now();
    TimeRules.now = () => now;
    cloud = FakeCloud();
    a = await Phone.create(cloud);
    phone = FakeReminders();
    reminders = ReminderService(a.store, platform: phone);
    await reminders.start();
  });

  tearDown(() async {
    TimeRules.now = DateTime.now;
    reminders.dispose();
    await a.dispose();
  });

  /// Lets the store's streams tell what changed.
  Future<void> told() async {
    for (var i = 0; i < 20; i++) {
      await Future<void>.delayed(Duration.zero);
    }
    await reminders.align();
  }

  Future<List<(String, int)>> set() async {
    await told();
    return [for (final s in phone.pending.values) (s.title, s.at)]..sort((x, y) => x.$2.compareTo(y.$2));
  }

  test('setting, moving and taking one away', () async {
    final n = await a.write('繳費');
    await a.store.setReminder(n.id, at(hour));
    expect(await set(), [('繳費', at(hour))]);
    await a.store.setReminder(n.id, at(hour * 2));
    expect(await set(), [('繳費', at(hour * 2))]);
    await a.store.setReminder(n.id, null);
    expect(await set(), isEmpty);
  });

  test('the trash takes it away, putting the note back brings it back, a new title shows', () async {
    final n = await a.write('繳費');
    await a.store.setReminder(n.id, at(hour));
    await a.store.trashNotes([n.id]);
    expect(await set(), isEmpty);
    await a.store.restoreNotes([n.id]);
    expect(await set(), [('繳費', at(hour))]);
    await a.write('繳水費', NoteBody.empty, (await a.store.byId(n.id))!);
    expect(await set(), [('繳水費', at(hour))]);
    await a.store.deleteForGood([n.id]);
    expect(await set(), isEmpty);
  });

  test('a reminder that is over is neither set again nor taken from under a notification about to show', () async {
    final n = await a.write('剛到');
    await a.store.setReminder(n.id, at(hour));
    await set();
    now = now.add(hour);
    expect(await set(), hasLength(1));
    phone.pending.clear(); // Shown.
    expect(await set(), isEmpty);
  });

  test('switched off on this phone: none; on again: all of them', () async {
    final n = await a.write('繳費');
    await a.store.setReminder(n.id, at(hour));
    await a.store.setSetting(Keys.reminders, '0');
    expect(await set(), isEmpty);
    await a.store.setSetting(Keys.reminders, null);
    expect(await set(), hasLength(1));
  });

  test('one set on another phone comes with the sync, and goes with it', () async {
    final b = await Phone.create(cloud);
    addTearDown(b.dispose);
    final n = await b.write('那支設的');
    await b.store.setReminder(n.id, at(hour));
    await b.sync.setNotesOn(true);
    await a.sync.setNotesOn(true);
    expect(await set(), [('那支設的', at(hour))]);
    await b.store.setReminder(n.id, null);
    await b.sync.syncNow();
    await a.sync.syncNow();
    expect(await set(), isEmpty);
  });

  test('at the next start nothing that is right is set again, and what nobody wants any more goes', () async {
    final n = await a.write('繳費');
    await a.store.setReminder(n.id, at(hour));
    await set();
    phone.pending[7] = Scheduled(id: 7, noteId: 'gone', at: at(hour), title: '舊的');
    final calls = phone.scheduledCalls;
    final again = ReminderService(a.store, platform: phone);
    addTearDown(again.dispose);
    await again.start();
    await told();
    await again.align();
    expect(phone.scheduledCalls, calls);
    expect(phone.pending, hasLength(1));
  });

  test('the nearest ones first, up to what Android takes; two notes never share a number', () async {
    final ids = <String>[];
    for (var i = 0; i < ReminderService.most + 5; i++) {
      ids.add((await a.write('第 $i')).id);
    }
    for (final (i, id) in ids.indexed) {
      await a.store.setReminder(id, at(hour * (ids.length - i)));
    }
    final all = await set();
    expect(all, hasLength(ReminderService.most));
    expect(all.first.$2, at(hour));
    expect(all.last.$2, at(hour * ReminderService.most));
  });

  test('the number of a note is the same at every start', () {
    expect(ReminderService.idOf('00000000-0000-4000-8000-000000000001'),
        ReminderService.idOf('00000000-0000-4000-8000-000000000001'));
    expect(ReminderService.idOf('a'), 0x640c292c);
    expect(ReminderService.idOf('x' * 64), inInclusiveRange(0, 0x7fffffff));
  });

  test('what was tapped is kept until it was opened, also when it started the app', () async {
    phone.tap('n1');
    expect(reminders.toOpen.value, 'n1');
    final started = ReminderService(a.store, platform: FakeReminders()..launchedBy = 'n2');
    addTearDown(started.dispose);
    await started.start();
    expect(started.toOpen.value, 'n2');
  });

  test('the permission is asked for once it is needed', () async {
    phone
      ..granted = false
      ..answer = false;
    expect(await reminders.ensureAllowed(), isFalse);
    expect((phone.asked, reminders.allowed.value), (1, false));
    phone.granted = true; // Switched on in the phone's settings.
    expect(await reminders.ensureAllowed(), isTrue);
    expect(phone.asked, 1);
  });
}
