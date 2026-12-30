import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import 'streak.dart';

typedef ReminderTime = ({int hour, int minute});
typedef Reminder = ({DateTime when, String title, String body});

/// How far ahead reminders are scheduled. They are planned again whenever the
/// app is used, so they only run out after this many days away.
const reminderDays = 14;

/// The last call of the day, sent only while there is a streak to lose.
const _lastCall = (hour: 21, minute: 30);

/// Plans the coming reminders as if the app is not used again, so each one
/// states the streak as it will really be on that day.
List<Reminder> planReminders({
  required DateTime now,
  required ReminderTime time,
  required Iterable<String> winDays,
  required List<String> messages,
}) {
  final reminders = <Reminder>[];
  for (var offset = 0; offset < reminderDays; offset++) {
    DateTime at(ReminderTime t) =>
        DateTime(now.year, now.month, now.day + offset, t.hour, t.minute);

    final streak = Streak.on(at(time), winDays);
    if (streak.doneToday) continue;

    reminders.add((
      when: at(time),
      title: streak.current > 0
          ? 'Keep your ${streak.current}-day streak'
          : 'One small win today',
      body: messages.isEmpty
          ? 'Write one line, focus once or finish one task.'
          : messages[offset % messages.length],
    ));

    final hoursLeftForLastCall =
        at(_lastCall).difference(at(time)) >= const Duration(hours: 1);
    if (streak.current > 0 && hoursLeftForLastCall) {
      reminders.add((
        when: at(_lastCall),
        title: streak.freezes > 0
            ? 'Do one thing now and save your freeze'
            : 'Your ${streak.current}-day streak ends at midnight',
        body: 'One line in your journal is enough.',
      ));
    }
  }
  return reminders.where((r) => r.when.isAfter(now)).toList();
}

/// Shows reminders as notifications on this phone.
class ReminderScheduler {
  final _plugin = FlutterLocalNotificationsPlugin();
  late final Future<void> _ready = _plugin.initialize(
    settings: const InitializationSettings(
      android: AndroidInitializationSettings('ic_notification'),
    ),
  );
  Future<void> _lastReplace = Future.value();

  /// Asks to show notifications. Returns whether they are allowed.
  Future<bool> requestPermission() async {
    await _ready;
    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    return await android?.requestNotificationsPermission() ?? false;
  }

  /// Replaces every scheduled reminder. Calls run one at a time, so an older
  /// plan can never mix with a newer one.
  Future<void> replaceAll(List<Reminder> reminders) {
    final previous = _lastReplace.catchError((_) {});
    return _lastReplace = previous.then((_) => _replaceAll(reminders));
  }

  Future<void> _replaceAll(List<Reminder> reminders) async {
    await _ready;
    await _plugin.cancelAll();
    for (final (id, reminder) in reminders.indexed) {
      await _plugin.zonedSchedule(
        id: id,
        title: reminder.title,
        body: reminder.body,
        // An exact instant, so the phone's time zone name is not needed.
        scheduledDate: tz.TZDateTime.from(reminder.when, tz.UTC),
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            'daily_reminder',
            'Daily reminder',
            channelDescription: 'Reminds you to keep your streak',
            importance: Importance.high,
            priority: Priority.high,
            styleInformation: BigTextStyleInformation(reminder.body),
          ),
        ),
        // Inexact needs no special alarm permission; it may be minutes late.
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      );
    }
  }
}
