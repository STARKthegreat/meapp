import 'package:meapp/reminders.dart';

/// Records the plan instead of showing notifications.
class FakeReminders implements ReminderScheduler {
  List<Reminder> scheduled = [];
  bool allowed = true;

  @override
  Future<bool> requestPermission() async => allowed;

  @override
  Future<void> replaceAll(List<Reminder> reminders) async {
    scheduled = reminders;
  }
}
