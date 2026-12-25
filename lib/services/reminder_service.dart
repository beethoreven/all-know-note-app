import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import '../core/log.dart';
import '../core/time.dart';
import '../data/store.dart';
import '../domain/note.dart';
import '../domain/note_filter.dart';

/// One notification the phone has been asked to show at a time.
class Scheduled {
  const Scheduled({required this.id, required this.noteId, required this.at, required this.title});

  final int id;
  final String noteId;

  /// When, in milliseconds since the epoch.
  final int at;
  final String title;
}

/// What the phone does for reminders. Tests replace it.
abstract class ReminderPlatform {
  /// [onTap] is told the id of the note whose reminder was tapped while the app runs. Returns the one the
  /// app was started by, if any.
  Future<String?> init(void Function(String noteId) onTap);

  /// Whether the app may show notifications.
  Future<bool> allowed();

  /// Asks for that. Android asks the user at most twice; after that the answer is no without a question.
  Future<bool> ask();

  /// Opens the phone's notification settings of this app.
  Future<void> openSettings();

  Future<List<Scheduled>> scheduled();
  Future<void> schedule(Scheduled s);
  Future<void> cancel(int id);
}

class LocalReminderPlatform implements ReminderPlatform {
  final _plugin = FlutterLocalNotificationsPlugin();

  AndroidFlutterLocalNotificationsPlugin? get _android =>
      _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();

  static const _details = NotificationDetails(
    android: AndroidNotificationDetails('reminders', '提醒',
        channelDescription: '筆記上設定的提醒',
        importance: Importance.high,
        priority: Priority.high,
        category: AndroidNotificationCategory.reminder),
  );

  @override
  Future<String?> init(void Function(String noteId) onTap) async {
    await _plugin.initialize(
      settings: const InitializationSettings(android: AndroidInitializationSettings('ic_reminder')),
      onDidReceiveNotificationResponse: (r) {
        if (_parse(r.payload) case (final noteId, _)?) onTap(noteId);
      },
    );
    final launch = await _plugin.getNotificationAppLaunchDetails();
    if (launch == null || !launch.didNotificationLaunchApp) return null;
    return _parse(launch.notificationResponse?.payload)?.$1;
  }

  static (String, int)? _parse(String? payload) {
    final parts = payload?.split('|');
    if (parts == null || parts.length != 2 || !MediaFile.isId(parts[0])) return null;
    final at = int.tryParse(parts[1]);
    return at == null ? null : (parts[0], at);
  }

  @override
  Future<bool> allowed() async => await _android?.areNotificationsEnabled() ?? false;

  @override
  Future<bool> ask() async => await _android?.requestNotificationsPermission() ?? false;

  @override
  Future<void> openSettings() async => _plugin.openAppNotificationSettings();

  @override
  Future<List<Scheduled>> scheduled() async => [
        for (final p in await _plugin.pendingNotificationRequests())
          if (_parse(p.payload) case (final noteId, final at)?)
            Scheduled(id: p.id, noteId: noteId, at: at, title: p.title ?? ''),
      ];

  @override
  Future<void> schedule(Scheduled s) async => _plugin.zonedSchedule(
        id: s.id,
        title: s.title,
        body: '提醒時間到了，點一下打開筆記',
        payload: '${s.noteId}|${s.at}',
        // A moment, not a time on the clock: travelling doesn't move it, and no time zone table is needed.
        scheduledDate: tz.TZDateTime.fromMillisecondsSinceEpoch(tz.UTC, s.at),
        notificationDetails: _details,
        // ★ As an alarm clock, not merely "exact": some makers' Androids turn exact alarms of apps into ones
        //   that may be an hour late, to save power, and leave only alarm clocks alone. It costs an alarm
        //   icon in the status bar. Exact alarms can only be off on Android 12, where the user may have
        //   switched them off.
        androidScheduleMode: await _android?.canScheduleExactNotifications() ?? false
            ? AndroidScheduleMode.alarmClock
            : AndroidScheduleMode.inexactAllowWhileIdle,
      );

  @override
  Future<void> cancel(int id) => _plugin.cancel(id: id);
}

/// Keeps the notifications the phone will show in step with the notes' reminders.
///
/// It follows the notes themselves, so whatever changes them counts: setting one, the trash, a sync, an
/// import. Android starts them again after a restart of the phone (the receiver in the manifest). A
/// reminder set on another phone only comes with a sync.
class ReminderService {
  ReminderService(this.store, {ReminderPlatform? platform}) : _platform = platform ?? LocalReminderPlatform();

  final Store store;
  final ReminderPlatform _platform;

  /// Android stops an app that asks for more than 500 alarms. The ones after these are asked for once
  /// earlier ones are over.
  static const most = 200;

  /// The note whose reminder was tapped, until somebody opened it and set this back to null.
  final ValueNotifier<String?> toOpen = ValueNotifier(null);

  /// Whether the phone lets the app show notifications; true until it is known.
  final ValueNotifier<bool> allowed = ValueNotifier(true);

  final _subs = <StreamSubscription<Object?>>[];
  List<NoteSummary>? _notes;
  bool? _on;
  Future<void>? _running;
  bool _again = false;

  Future<void> start() async {
    try {
      toOpen.value = await _platform.init((id) => toOpen.value = id) ?? toOpen.value;
      await look();
    } catch (e) {
      AppLog.warn('reminder.init_failed', {'type': e.runtimeType.toString()});
      return;
    }
    _subs
      ..add(store.watchNotes(const NoteFilter(hasReminder: true)).listen((notes) {
        _notes = notes;
        unawaited(align());
      }))
      ..add(store.watchSettings().map((s) => s[Keys.reminders] != '0').distinct().listen((on) {
        _on = on;
        unawaited(align());
      }));
  }

  void dispose() {
    for (final s in _subs) {
      unawaited(s.cancel());
    }
  }

  /// Looks whether notifications are allowed: the user may have changed it in the phone's settings.
  Future<void> look() async => allowed.value = await _platform.allowed();

  /// Asks for the permission when it isn't there. Returns whether reminders will show.
  Future<bool> ensureAllowed() async {
    await look();
    if (!allowed.value) allowed.value = await _platform.ask();
    return allowed.value;
  }

  Future<void> openSettings() => _platform.openSettings();

  /// Makes what is scheduled equal to what the notes say. One run at a time, and another after it when
  /// something changed meanwhile.
  Future<void> align() async {
    _again = true;
    if (_running case final running?) return running;
    final run = _running = () async {
      while (_again) {
        _again = false;
        try {
          await _align();
        } catch (e) {
          AppLog.warn('reminder.align_failed', {'type': e.runtimeType.toString()});
        }
      }
    }();
    await run;
    _running = null;
  }

  Future<void> _align() async {
    final notes = _notes, on = _on;
    if (notes == null || on == null) return;
    final now = TimeRules.nowMs();
    final coming = on
        ? [for (final n in notes) if (n.remindAt! > now && TimeRules.onCalendar(n.remindAt!)) n]
        : <NoteSummary>[];
    coming.sort((a, b) => a.remindAt!.compareTo(b.remindAt!));
    final had = {for (final s in await _platform.scheduled()) s.id: s};
    final wanted = <int, Scheduled>{};
    for (final n in coming.take(most)) {
      var id = idOf(n.id);
      while (wanted.containsKey(id)) {
        id = (id + 1) & 0x7fffffff;
      }
      wanted[id] = Scheduled(id: id, noteId: n.id, at: n.remindAt!, title: n.heading);
    }
    // Due this very moment: still listed, and about to show. Taking it away now would swallow it.
    final due = {if (on) for (final n in notes) if (n.remindAt! <= now) (n.id, n.remindAt!)};
    var changed = 0;
    for (final s in had.values) {
      if (wanted.containsKey(s.id) || due.contains((s.noteId, s.at))) continue;
      await _platform.cancel(s.id);
      changed++;
    }
    for (final s in wanted.values) {
      final same = had[s.id];
      if (same != null && same.noteId == s.noteId && same.at == s.at && same.title == s.title) continue;
      await _platform.schedule(s);
      changed++;
    }
    if (changed > 0) AppLog.info('reminder.aligned', {'scheduled': wanted.length, 'changed': changed});
  }

  /// The number Android knows a note's reminder by, the same at every start (String.hashCode isn't).
  @visibleForTesting
  static int idOf(String noteId) {
    var h = 0x811c9dc5;
    for (final c in noteId.codeUnits) {
      h = ((h ^ c) * 0x01000193) & 0xffffffff;
    }
    return h & 0x7fffffff;
  }
}
