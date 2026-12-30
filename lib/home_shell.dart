import 'dart:async';

import 'package:clock/clock.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';

import 'journal_page.dart';
import 'main.dart';
import 'messages_page.dart';
import 'reminders.dart';
import 'streak.dart';
import 'today_page.dart';
import 'user_data.dart';

/// The signed-in app: its tabs, and the streak and reminders they share.
class HomeShell extends StatefulWidget {
  final FirebaseFirestore firestore;
  final String userId;
  final ReminderScheduler reminders;
  final VoidCallback onSignOut;

  const HomeShell({
    super.key,
    required this.firestore,
    required this.userId,
    required this.reminders,
    required this.onSignOut,
  });

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  late final _data = UserData(widget.firestore, widget.userId);
  late final List<StreamSubscription<void>> _subscriptions;
  late final AppLifecycleListener _lifecycle;

  int _tab = 0;
  Map<String, Set<Win>>? _days;
  List<Message>? _messages;
  ReminderTime? _reminder;
  bool _reminderLoaded = false;

  @override
  void initState() {
    super.initState();
    _subscriptions = [
      _data.days().listen(_onDays, onError: _showError),
      _data.messages().listen((messages) {
        setState(() => _messages = messages);
        _planReminders();
      }, onError: _showError),
      _data.reminder().listen((reminder) {
        setState(() {
          _reminder = reminder;
          _reminderLoaded = true;
        });
        _planReminders();
      }, onError: _showError),
    ];
    // The day may have changed while the app was in the background.
    _lifecycle = AppLifecycleListener(
      onResume: () {
        setState(() {});
        _planReminders();
      },
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    for (final subscription in _subscriptions) {
      subscription.cancel();
    }
    super.dispose();
  }

  void _onDays(Map<String, Set<Win>> days) {
    final before = _days;
    setState(() => _days = days);
    _planReminders();

    if (before == null) return;
    final now = clock.now();
    final streak = Streak.on(now, days.keys);
    if (streak.doneToday && !before.containsKey(dayKey(now))) {
      final earnedFreeze = streak.current % Streak.daysPerFreeze == 0;
      _showMessage(
        '${streak.current}-day streak!'
        '${earnedFreeze ? ' Another full week.' : ' See you tomorrow.'}',
      );
    }
  }

  void _planReminders() {
    final days = _days;
    final messages = _messages;
    if (days == null || messages == null || !_reminderLoaded) return;
    final time = _reminder;
    final plan = time == null
        ? <Reminder>[]
        : planReminders(
            now: clock.now(),
            time: time,
            winDays: days.keys,
            messages: [for (final message in messages) message.text],
          );
    widget.reminders.replaceAll(plan).catchError(_showError);
  }

  Future<void> _chooseReminder() async {
    final current = _reminder ?? (hour: 19, minute: 0);
    final picked = await showTimePicker(
      context: context,
      helpText: 'Remind me every day at',
      initialTime: TimeOfDay(hour: current.hour, minute: current.minute),
    );
    if (picked == null) return;
    try {
      if (!await widget.reminders.requestPermission()) {
        _showMessage(
          'Allow notifications for this app in your phone settings.',
        );
        return;
      }
    } catch (error) {
      _showError(error);
      return;
    }
    _save(_data.setReminder((hour: picked.hour, minute: picked.minute)));
  }

  /// Signs out only after clearing reminders, which hold this user's words.
  Future<void> _signOut() async {
    for (final subscription in _subscriptions) {
      subscription.cancel();
    }
    try {
      await widget.reminders.replaceAll([]);
    } catch (error) {
      _showError(error);
    }
    widget.onSignOut();
  }

  void _save(Future<void> write) => write.catchError(_showError);

  void _showError(Object error) => _showMessage('Something went wrong: $error');

  void _showMessage(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  void _openTab(int tab) => setState(() => _tab = tab);

  void _writeToday() => openJournalEntry(context, _data, dayKey(clock.now()));

  @override
  Widget build(BuildContext context) {
    final days = _days;
    return Scaffold(
      body: IndexedStack(
        index: _tab,
        children: [
          TodayPage(
            days: days,
            messages: _messages ?? const [],
            reminder: _reminder,
            onWrite: _writeToday,
            onOpenFocus: () => _openTab(1),
            onChooseReminder: _chooseReminder,
            onReminderOff: () => _save(_data.setReminder(null)),
            onOpenMessages: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => MessagesPage(data: _data),
              ),
            ),
            onSignOut: _signOut,
          ),
          MyHomePage(
            firestore: widget.firestore,
            userId: widget.userId,
            onWin: (win, at) => _save(_data.recordWin(win, at)),
          ),
          JournalPage(data: _data, onWrite: _writeToday),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: _openTab,
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.local_fire_department_outlined),
            selectedIcon: Icon(Icons.local_fire_department),
            label: 'Today',
          ),
          NavigationDestination(
            icon: Icon(Icons.timer_outlined),
            selectedIcon: Icon(Icons.timer),
            label: 'Focus',
          ),
          NavigationDestination(
            icon: Icon(Icons.book_outlined),
            selectedIcon: Icon(Icons.book),
            label: 'Journal',
          ),
        ],
      ),
    );
  }
}
