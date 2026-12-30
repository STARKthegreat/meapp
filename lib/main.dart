import 'dart:async';

import 'package:clock/clock.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:material_ui/material_ui.dart';

import 'auth_gate.dart';
import 'firebase_options.dart'; // Make sure this file exists and is correctly configured
import 'reminders.dart';
import 'streak.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  runApp(const MyApp());
}

final _reminders = ReminderScheduler();

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  // This widget is the root of your application.
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'MeApp',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.deepPurple),
      ),
      home: AuthGate(
        auth: FirebaseAuth.instance,
        firestore: FirebaseFirestore.instance,
        reminders: _reminders,
      ),
    );
  }
}

class MyHomePage extends StatefulWidget {
  // This widget is the home page of your application. It is stateful, meaning
  // that it has a State object (defined below) that contains fields that affect
  // how it looks.

  // This class is the configuration for the state. It holds the values (in this
  // case the title) provided by the parent (in this case the App widget) and
  // used by the build method of the State. Fields in a Widget subclass are
  // always marked "final".

  final String title;

  final FirebaseFirestore firestore;

  /// The signed-in user whose tasks are shown.
  final String userId;

  /// Called when a focus session ends or a task is completed, with the time.
  final void Function(Win win, DateTime at) onWin;

  const MyHomePage({
    super.key,
    this.title = 'Focus',
    required this.firestore,
    required this.userId,
    required this.onWin,
  });

  @override
  State<MyHomePage> createState() => _MyHomePageState();
}

class _MyHomePageState extends State<MyHomePage> {
  final TextEditingController _taskController = TextEditingController();
  final TextEditingController _dateController = TextEditingController();
  DateTime? _selectedDate;

  // Must match the path protected by firestore.rules.
  late final CollectionReference<Map<String, dynamic>> _tasks = widget.firestore
      .collection('users')
      .doc(widget.userId)
      .collection('tasks');

  // Created once: the timer rebuilds this widget every second, and a new
  // stream each time would resubscribe to Firestore.
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _taskStream = _tasks
      .orderBy('timestamp', descending: true)
      .snapshots();

  // Pomodoro Timer
  static const int _pomodoroDuration = 25 * 60; // 25 minutes
  static const int _shortBreakDuration = 5 * 60; // 5 minutes
  static const int _longBreakDuration = 15 * 60; // 15 minutes
  static const int _pomodorosPerLongBreak = 4;
  int _currentTime = _pomodoroDuration;
  int _completedPomodoros = 0;
  bool _isRunning = false;
  bool _isBreak = false;

  /// When the running countdown reaches zero. Counting from the clock keeps it
  /// right while Android has the app paused in the background.
  late DateTime _endsAt;
  Timer? _timer;

  @override
  void dispose() {
    _taskController.dispose();
    _dateController.dispose();
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _addTask(BuildContext dialogContext) async {
    if (_taskController.text.isEmpty || _selectedDate == null) return;
    // Capture the navigator before the async gap so we never touch a
    // BuildContext after awaiting.
    final navigator = Navigator.of(dialogContext);
    await _tasks.add({
      'task': _taskController.text,
      'deadline': Timestamp.fromDate(_selectedDate!),
      'completed': false,
      'timestamp': Timestamp.now(),
    });
    _taskController.clear();
    _dateController.clear();
    _selectedDate = null;
    navigator.pop();
  }

  Future<void> _selectDate(BuildContext context) async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate ?? DateTime.now(),
      firstDate: DateTime.now(),
      lastDate: DateTime(2101),
    );
    if (picked != null && picked != _selectedDate) {
      setState(() {
        _selectedDate = picked;
        _dateController.text = "${picked.day}/${picked.month}/${picked.year}";
      });
    }
  }

  void _toggleTaskCompletion(DocumentSnapshot task) {
    final completed = !task['completed'];
    task.reference.update({'completed': completed});
    if (completed) widget.onWin(Win.task, clock.now());
  }

  void _deleteTask(DocumentSnapshot task) {
    task.reference.delete();
  }

  void _startTimer() {
    if (_isRunning) return;
    _endsAt = clock.now().add(Duration(seconds: _currentTime));
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
    setState(() {
      _isRunning = true;
    });
  }

  void _tick() {
    final left = _endsAt.difference(clock.now());
    if (left > Duration.zero) {
      setState(() {
        _currentTime = (left.inMilliseconds / 1000).ceil();
      });
      return;
    }
    _timer?.cancel();
    final finishedFocus = !_isBreak;
    setState(() {
      _isRunning = false;
      if (_isBreak) {
        _isBreak = false;
        _currentTime = _pomodoroDuration;
      } else {
        _isBreak = true;
        _completedPomodoros++;
        final isLongBreak = _completedPomodoros % _pomodorosPerLongBreak == 0;
        _currentTime = isLongBreak ? _longBreakDuration : _shortBreakDuration;
      }
    });
    // The day it ended, which may be before the app was opened again.
    if (finishedFocus) widget.onWin(Win.focus, _endsAt);
  }

  void _pauseTimer() {
    _timer?.cancel();
    setState(() {
      _isRunning = false;
    });
  }

  void _resetTimer() {
    _timer?.cancel();
    setState(() {
      _isRunning = false;
      _isBreak = false;
      _completedPomodoros = 0;
      _currentTime = _pomodoroDuration;
    });
  }

  String _formatTime(int seconds) {
    final minutes = (seconds ~/ 60).toString().padLeft(2, '0');
    final remainingSeconds = (seconds % 60).toString().padLeft(2, '0');
    return '$minutes:$remainingSeconds';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Theme.of(context).colorScheme.inversePrimary,
        title: Text(widget.title),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              children: [
                Text(
                  _formatTime(_currentTime),
                  style: Theme.of(context).textTheme.displayLarge,
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    ElevatedButton(
                      onPressed: _isRunning ? _pauseTimer : _startTimer,
                      child: Text(_isRunning ? 'Pause' : 'Start'),
                    ),
                    const SizedBox(width: 10),
                    ElevatedButton(
                      onPressed: _resetTimer,
                      child: const Text('Reset'),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                Text(
                  'Tasks',
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
              ],
            ),
          ),
          Expanded(
            child: StreamBuilder<QuerySnapshot>(
              stream: _taskStream,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Center(child: Text('Error: ${snapshot.error}'));
                }

                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }

                final tasks = snapshot.data!.docs;

                if (tasks.isEmpty) {
                  return const Center(child: Text('No tasks yet!'));
                }

                return ListView.builder(
                  itemCount: tasks.length,
                  itemBuilder: (context, index) {
                    final task = tasks[index];
                    return Dismissible(
                      key: Key(task.id),
                      direction: DismissDirection.endToStart,
                      onDismissed: (direction) {
                        _deleteTask(task);
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Task deleted')),
                        );
                      },
                      background: Container(
                        color: Colors.red,
                        alignment: Alignment.centerRight,
                        padding: const EdgeInsets.symmetric(horizontal: 20.0),
                        child: const Icon(Icons.delete, color: Colors.white),
                      ),
                      child: ListTile(
                        onTap: () {
                          _toggleTaskCompletion(task);
                        },
                        title: Text(
                          task['task'],
                          style: TextStyle(
                            decoration: task['completed']
                                ? TextDecoration.lineThrough
                                : null,
                          ),
                        ),
                        subtitle: Text(
                          'Deadline: ${_formatDate(task['deadline'].toDate())}',
                        ),
                        trailing: Checkbox(
                          value: task['completed'],
                          onChanged: (value) {
                            _toggleTaskCompletion(task);
                          },
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: _showAddTaskDialog,
        tooltip: 'Add Task',
        child: const Icon(Icons.add),
      ),
    );
  }

  String _formatDate(DateTime date) {
    return "${date.day}/${date.month}/${date.year}";
  }

  void _showAddTaskDialog() {
    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Add New Task'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: _taskController,
                decoration: const InputDecoration(labelText: 'Task'),
              ),
              TextField(
                controller: _dateController,
                decoration: const InputDecoration(labelText: 'Deadline'),
                readOnly: true,
                onTap: () => _selectDate(context),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(context).pop();
                _taskController.clear();
                _dateController.clear();
                _selectedDate = null;
              },
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () => _addTask(context),
              child: const Text('Add'),
            ),
          ],
        );
      },
    );
  }
}
