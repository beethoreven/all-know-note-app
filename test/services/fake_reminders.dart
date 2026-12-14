import 'package:all_know_note/services/reminder_service.dart';

/// The phone's notifications in tests.
class FakeReminders implements ReminderPlatform {
  final pending = <int, Scheduled>{};

  /// What [ask] turns [granted] into: the user's answer.
  bool granted = true, answer = true;
  int asked = 0, settingsOpened = 0, scheduledCalls = 0;

  /// The note whose reminder started the app.
  String? launchedBy;
  late void Function(String noteId) tap;

  @override
  Future<String?> init(void Function(String noteId) onTap) async {
    tap = onTap;
    return launchedBy;
  }

  @override
  Future<bool> allowed() async => granted;

  @override
  Future<bool> ask() async {
    asked++;
    return granted = answer;
  }

  @override
  Future<void> openSettings() async => settingsOpened++;

  @override
  Future<List<Scheduled>> scheduled() async => [...pending.values];

  @override
  Future<void> schedule(Scheduled s) async {
    scheduledCalls++;
    pending[s.id] = s;
  }

  @override
  Future<void> cancel(int id) async => pending.remove(id);
}
