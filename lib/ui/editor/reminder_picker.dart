// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/time.dart';
import '../../data/store.dart';
import '../../state/providers.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// Lets the user choose when to be reminded. null when they back out; `at` null takes the reminder away.
Future<({int? at})?> pickReminder(BuildContext context, int? now) async {
  final clock = TimeRules.now().toLocal();
  DateTime on(int days, int hour) => DateTime(clock.year, clock.month, clock.day + days, hour);
  final quick = <(String, DateTime?)>[
    if (clock.hour < 19) ('今天晚上 8:00', on(0, 20)),
    ('明天早上 9:00', on(1, 9)),
    ('下星期的今天早上 9:00', on(7, 9)),
    ('自己選日期和時間…', null),
    if (now != null) ('拿掉提醒', null),
  ];
  final remove = now == null ? -1 : quick.length - 1;
  final i = await showChoices<int>(context,
      title: now == null ? '什麼時候提醒？' : '提醒：${momentText(now)}',
      items: [for (var i = 0; i < quick.length; i++) i],
      selected: null,
      label: (i) => quick[i].$1);
  if (i == null || !context.mounted) return null;
  if (i == remove) return (at: null);
  if (quick[i].$2 case final at?) return (at: at.millisecondsSinceEpoch);

  final last = DateTime(clock.year + 10, 12, 31);
  // One set elsewhere may lie outside what can be picked here.
  final start = now == null || now < clock.millisecondsSinceEpoch || now > last.millisecondsSinceEpoch
      ? clock.add(const Duration(hours: 1))
      : DateTime.fromMillisecondsSinceEpoch(now);
  final day = await showDatePicker(
      context: context,
      initialDate: start,
      firstDate: DateTime(clock.year, clock.month, clock.day),
      lastDate: last);
  if (day == null || !context.mounted) return null;
  final time = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(start));
  if (time == null || !context.mounted) return null;
  final at = DateTime(day.year, day.month, day.day, time.hour, time.minute);
  if (!at.isAfter(TimeRules.now().toLocal())) {
    toast(context, '這個時間已經過了，請選晚一點的時間');
    return null;
  }
  return (at: at.millisecondsSinceEpoch);
}

/// A note's reminder under its title, and why it won't show when it won't.
class ReminderLine extends ConsumerWidget {
  const ReminderLine({super.key, required this.at});

  final int at;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final past = at <= TimeRules.nowMs();
    final off = settingsOf(ref).raw[Keys.reminders] == '0';
    return Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 4, children: [
      Row(spacing: 4, children: [
        Icon(Icons.alarm_rounded, size: 16, color: past ? c.muted : c.accent),
        Flexible(
            child: Text('${momentText(at)}${past ? '（時間已過）' : ''}',
                style: t.bodySmall!.copyWith(color: past ? c.muted : c.accent))),
      ]),
      if (!past && off) Text('這支手機關掉了提醒，時間到不會響（在「App 設定」打開）', style: t.bodySmall!.copyWith(color: c.danger)),
      if (!past && !off) const ReminderBlocked(),
    ]);
  }
}

/// Says that the phone doesn't let the app show notifications, with the way to change it. Nothing when it
/// does.
class ReminderBlocked extends ConsumerWidget {
  const ReminderBlocked({super.key, this.padding = EdgeInsets.zero});

  final EdgeInsets padding;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reminders = ref.watch(reminderServiceProvider);
    final c = context.colors;
    return ValueListenableBuilder<bool>(
      valueListenable: reminders.allowed,
      builder: (context, allowed, _) => allowed
          ? const SizedBox.shrink()
          : Padding(
              padding: padding,
              child: InkWell(
                onTap: () async {
                  if (!await reminders.ensureAllowed()) await reminders.openSettings();
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Text('手機沒有允許全知筆記的通知，時間到不會提醒。點這裡打開',
                      style: Theme.of(context).textTheme.bodySmall!
                          .copyWith(color: c.danger, decoration: TextDecoration.underline, decorationColor: c.danger)),
                ),
              ),
            ),
    );
  }
}
