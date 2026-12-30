import 'package:flutter_test/flutter_test.dart';

import 'package:meapp/reminders.dart';
import 'package:meapp/streak.dart';

/// Keys for [count] days in a row, the last one [endingAgo] days before today.
List<String> _run(DateTime today, int count, {int endingAgo = 0}) => [
  for (var i = 0; i < count; i++)
    dayKey(DateTime(today.year, today.month, today.day - endingAgo - i)),
];

void main() {
  final today = DateTime(2026, 12, 30, 12);

  group('streak', () {
    test('is empty before the first win', () {
      final streak = Streak.on(today, []);
      expect(streak.current, 0);
      expect(streak.totalDays, 0);
      expect(streak.doneToday, isFalse);
    });

    test('counts days in a row', () {
      final streak = Streak.on(today, _run(today, 3));
      expect(streak.current, 3);
      expect(streak.doneToday, isTrue);
    });

    test('survives while today is still open', () {
      final streak = Streak.on(today, _run(today, 3, endingAgo: 1));
      expect(streak.current, 3);
      expect(streak.doneToday, isFalse);
    });

    test('breaks after a missed day without a freeze', () {
      final streak = Streak.on(today, _run(today, 3, endingAgo: 2));
      expect(streak.current, 0);
      expect(streak.longest, 3);
      expect(streak.totalDays, 3);
    });

    test('a week earns a freeze that covers one missed day', () {
      final days = _run(today, 7, endingAgo: 2);
      expect(Streak.on(DateTime(2026, 12, 28), days).freezes, 1);

      final afterMiss = Streak.on(today, days);
      expect(afterMiss.current, 7);
      expect(afterMiss.freezes, 0);
      expect(afterMiss.frozenDays, {'2026-12-29'});

      expect(Streak.on(DateTime(2026, 12, 31), days).current, 0);
    });

    test('holds at most two freezes', () {
      expect(Streak.on(today, _run(today, 40)).freezes, 2);
    });

    test('crosses year ends, leap days and daylight saving changes', () {
      expect(
        Streak.on(DateTime(2027, 1, 2), _run(DateTime(2027, 1, 2), 5)).current,
        5,
      );
      expect(
        Streak.on(DateTime(2028, 3, 1), [
          '2028-02-28',
          '2028-02-29',
          '2028-03-01',
        ]).current,
        3,
      );
      expect(
        Streak.on(
          DateTime(2026, 12, 1),
          _run(DateTime(2026, 12, 1), 330),
        ).current,
        330,
      );
    });

    test('ignores days after today', () {
      final streak = Streak.on(today, ['2026-12-30', '2027-01-05']);
      expect(streak.current, 1);
      expect(streak.totalDays, 1);
    });
  });

  group('reminders', () {
    List<Reminder> plan(
      List<String> days, {
      DateTime? now,
      ReminderTime time = (hour: 19, minute: 0),
      List<String> messages = const [],
    }) => planReminders(
      now: now ?? today,
      time: time,
      winDays: days,
      messages: messages,
    );

    test('skip today once it is done', () {
      expect(plan(_run(today, 2)).first.when, DateTime(2026, 12, 31, 19));
      expect(plan([]).first.when, DateTime(2026, 12, 30, 19));
    });

    test('never fall in the past', () {
      final late = DateTime(2026, 12, 30, 20);
      expect(plan([], now: late).first.when, DateTime(2026, 12, 31, 19));
    });

    test('warn before a streak ends, and stop once it has', () {
      final reminders = plan(_run(today, 3, endingAgo: 1));
      expect(reminders[0].title, 'Keep your 3-day streak');
      expect(reminders[1].title, 'Your 3-day streak ends at midnight');
      expect(reminders[1].when, DateTime(2026, 12, 30, 21, 30));
      expect(reminders.skip(2).map((r) => r.title).toSet(), {
        'One small win today',
      });
      expect(reminders, hasLength(reminderDays + 1));
    });

    test('do not say a streak ends while a freeze would save it', () {
      final titles = plan(_run(today, 7, endingAgo: 1)).map((r) => r.title);
      expect(titles.elementAt(1), 'Do one thing now and save your freeze');
      expect(titles.elementAt(3), 'Your 7-day streak ends at midnight');
    });

    test('have no last call right after a late reminder', () {
      final reminders = plan(
        _run(today, 3, endingAgo: 1),
        time: (hour: 21, minute: 0),
      );
      expect(reminders, hasLength(reminderDays));
    });

    test('take turns through your own messages', () {
      final bodies = plan([], messages: ['A', 'B']).map((r) => r.body);
      expect(bodies.take(3), ['A', 'B', 'A']);
    });
  });
}
