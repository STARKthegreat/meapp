import 'package:clock/clock.dart';
import 'package:material_ui/material_ui.dart';

import 'reminders.dart';
import 'streak.dart';
import 'user_data.dart';

/// The streak, today's wins, and help on the days when discipline slips.
class TodayPage extends StatelessWidget {
  /// Null until the days have loaded.
  final Map<String, Set<Win>>? days;
  final List<Message> messages;
  final ReminderTime? reminder;
  final VoidCallback onWrite;
  final VoidCallback onOpenFocus;
  final VoidCallback onChooseReminder;
  final VoidCallback onReminderOff;
  final VoidCallback onOpenMessages;
  final VoidCallback onSignOut;

  const TodayPage({
    super.key,
    required this.days,
    required this.messages,
    required this.reminder,
    required this.onWrite,
    required this.onOpenFocus,
    required this.onChooseReminder,
    required this.onReminderOff,
    required this.onOpenMessages,
    required this.onSignOut,
  });

  @override
  Widget build(BuildContext context) {
    final days = this.days;
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Theme.of(context).colorScheme.inversePrimary,
        title: const Text('Today'),
        actions: [
          IconButton(
            onPressed: onSignOut,
            tooltip: 'Sign out',
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      body: days == null
          ? const Center(child: CircularProgressIndicator())
          : _content(context, days),
    );
  }

  Widget _content(BuildContext context, Map<String, Set<Win>> days) {
    final now = clock.now();
    final streak = Streak.on(now, days.keys);
    final wins = days[dayKey(now)] ?? const {};
    final reminder = this.reminder;
    return ListView(
      padding: const EdgeInsets.symmetric(vertical: 24),
      children: [
        _StreakHeader(streak: streak),
        const SizedBox(height: 24),
        _Week(now: now, streak: streak, winDays: days.keys.toSet()),
        const SizedBox(height: 24),
        _WinTile(
          done: wins.contains(Win.journal),
          title: 'Write in your journal',
          subtitle: 'One line counts',
          onTap: onWrite,
        ),
        _WinTile(
          done: wins.contains(Win.focus),
          title: 'Finish a focus session',
          subtitle: '25 minutes',
          onTap: onOpenFocus,
        ),
        _WinTile(
          done: wins.contains(Win.task),
          title: 'Complete a task',
          subtitle: 'Any one on your list',
          onTap: onOpenFocus,
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: OutlinedButton(
            onPressed: () => _showSlipping(context, streak),
            child: const Text('I\'m slipping'),
          ),
        ),
        const Divider(height: 32),
        ListTile(
          leading: const Icon(Icons.notifications_outlined),
          title: const Text('Daily reminder'),
          subtitle: Text(
            reminder == null
                ? 'Off'
                : TimeOfDay(
                    hour: reminder.hour,
                    minute: reminder.minute,
                  ).format(context),
          ),
          trailing: reminder == null
              ? null
              : TextButton(
                  onPressed: onReminderOff,
                  child: const Text('Turn off'),
                ),
          onTap: onChooseReminder,
        ),
        ListTile(
          leading: const Icon(Icons.mail_outline),
          title: const Text('Messages to myself'),
          subtitle: const Text('Used in your reminders and when you slip'),
          onTap: onOpenMessages,
        ),
      ],
    );
  }

  void _showSlipping(BuildContext context, Streak streak) {
    // A different message each day, so it does not wear out.
    final message = messages.isEmpty
        ? null
        : messages[clock.now().day % messages.length].text;
    final text = Theme.of(context).textTheme;
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheet) {
        void leaveFor(VoidCallback action) {
          Navigator.of(sheet).pop();
          action();
        }

        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (message != null) ...[
                  Text('You told yourself', style: text.labelLarge),
                  const SizedBox(height: 8),
                  Text(message, style: text.headlineSmall),
                  const SizedBox(height: 16),
                ],
                Text(
                  streak.totalDays == 0
                      ? 'You don\'t need to feel ready. Do one small thing.'
                      : 'You\'ve shown up ${_days(streak.totalDays)}, and '
                            '${_days(streak.longest)} in a row at your best. '
                            'Do one small thing now.',
                  style: text.bodyLarge,
                ),
                const SizedBox(height: 24),
                FilledButton(
                  onPressed: () => leaveFor(onWrite),
                  child: const Text('Write one line'),
                ),
                const SizedBox(height: 8),
                OutlinedButton(
                  onPressed: () => leaveFor(onOpenFocus),
                  child: const Text('Start a focus session'),
                ),
                if (message == null)
                  TextButton(
                    onPressed: () => leaveFor(onOpenMessages),
                    child: const Text('Write a message for next time'),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

String _days(int count) => count == 1 ? '1 day' : '$count days';

class _StreakHeader extends StatelessWidget {
  final Streak streak;

  const _StreakHeader({required this.streak});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final String status;
    if (streak.doneToday) {
      status = 'Today is done. See you tomorrow.';
    } else if (streak.current > 0) {
      status = 'One win today keeps it going.';
    } else if (streak.totalDays > 0) {
      status =
          'You\'ve shown up ${_days(streak.totalDays)}. That still counts. '
          'Start again today.';
    } else {
      status = 'One win today starts your streak.';
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        children: [
          Icon(
            Icons.local_fire_department,
            size: 72,
            color: streak.doneToday
                ? Colors.deepOrange
                : theme.colorScheme.outline,
          ),
          Text(
            '${streak.current}-day streak',
            style: theme.textTheme.headlineLarge,
          ),
          const SizedBox(height: 8),
          Text(status, textAlign: TextAlign.center),
          if (streak.freezes > 0) ...[
            const SizedBox(height: 8),
            Text(
              streak.freezes == 1
                  ? '1 freeze ready. It covers a missed day.'
                  : '${streak.freezes} freezes ready. Each covers a missed day.',
              textAlign: TextAlign.center,
            ),
          ],
        ],
      ),
    );
  }
}

/// The last seven days, ending today.
class _Week extends StatelessWidget {
  static const _names = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

  final DateTime now;
  final Streak streak;
  final Set<String> winDays;

  const _Week({required this.now, required this.streak, required this.winDays});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        for (var ago = 6; ago >= 0; ago--)
          _day(context, DateTime(now.year, now.month, now.day - ago), ago == 0),
      ],
    );
  }

  Widget _day(BuildContext context, DateTime date, bool isToday) {
    final key = dayKey(date);
    final colors = Theme.of(context).colorScheme;
    final IconData icon;
    final Color color;
    final String label;
    if (winDays.contains(key)) {
      (icon, color, label) = (Icons.check_circle, Colors.deepOrange, 'Done');
    } else if (streak.frozenDays.contains(key)) {
      (icon, color, label) = (Icons.ac_unit, Colors.blue, 'Freeze used');
    } else {
      icon = Icons.circle_outlined;
      color = isToday ? colors.primary : colors.outlineVariant;
      label = isToday ? 'Not done yet' : 'No win';
    }
    return Column(
      children: [
        Icon(icon, color: color, semanticLabel: label),
        const SizedBox(height: 4),
        Text(
          _names[date.weekday - 1],
          style: TextStyle(fontWeight: isToday ? FontWeight.bold : null),
        ),
      ],
    );
  }
}

class _WinTile extends StatelessWidget {
  final bool done;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _WinTile({
    required this.done,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Icon(
        done ? Icons.check_circle : Icons.circle_outlined,
        color: done ? Colors.deepOrange : null,
        semanticLabel: done ? 'Done' : 'Not done',
      ),
      title: Text(title),
      subtitle: Text(subtitle),
      onTap: onTap,
    );
  }
}
