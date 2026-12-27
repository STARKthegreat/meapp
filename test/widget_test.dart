import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:meapp/main.dart';

Widget _buildApp(FirebaseFirestore firestore) {
  return MaterialApp(
    home: MyHomePage(firestore: firestore, userId: 'alice', onSignOut: () {}),
  );
}

CollectionReference<Map<String, dynamic>> _tasksOf(
  FirebaseFirestore firestore,
  String userId,
) => firestore.collection('users').doc(userId).collection('tasks');

void main() {
  late FakeFirebaseFirestore firestore;

  setUp(() {
    firestore = FakeFirebaseFirestore();
  });

  testWidgets('shows the pomodoro timer and an empty task list', (
    tester,
  ) async {
    await tester.pumpWidget(_buildApp(firestore));
    await tester.pumpAndSettle();

    expect(find.text('Todo & Pomodoro App'), findsOneWidget);
    expect(find.text('25:00'), findsOneWidget);
    expect(find.text('Start'), findsOneWidget);
    expect(find.text('Reset'), findsOneWidget);
    expect(find.text('No tasks yet!'), findsOneWidget);
  });

  testWidgets('lists tasks stored in Firestore', (tester) async {
    await _tasksOf(firestore, 'alice').add({
      'task': 'Write the review',
      'deadline': Timestamp.fromDate(DateTime(2026, 9, 30)),
      'completed': false,
      'timestamp': Timestamp.now(),
    });

    await tester.pumpWidget(_buildApp(firestore));
    await tester.pumpAndSettle();

    expect(find.text('Write the review'), findsOneWidget);
    expect(find.text('Deadline: 30/9/2026'), findsOneWidget);
    expect(find.text('No tasks yet!'), findsNothing);
  });

  testWidgets('tapping a task toggles its completed flag', (tester) async {
    final doc = await _tasksOf(firestore, 'alice').add({
      'task': 'Buy milk',
      'deadline': Timestamp.fromDate(DateTime(2026, 9, 30)),
      'completed': false,
      'timestamp': Timestamp.now(),
    });

    await tester.pumpWidget(_buildApp(firestore));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Buy milk'));
    await tester.pumpAndSettle();

    final snapshot = await doc.get();
    expect(snapshot['completed'], isTrue);
  });

  testWidgets('adding a task through the dialog writes to Firestore', (
    tester,
  ) async {
    await tester.pumpWidget(_buildApp(firestore));
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.add));
    await tester.pumpAndSettle();
    expect(find.text('Add New Task'), findsOneWidget);

    await tester.enterText(find.widgetWithText(TextField, 'Task'), 'Call mum');

    // Pick a deadline via the date picker: open it and accept today's date.
    await tester.tap(find.widgetWithText(TextField, 'Deadline'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();

    expect(find.text('Add New Task'), findsNothing);
    final tasks = await _tasksOf(firestore, 'alice').get();
    expect(tasks.docs, hasLength(1));
    expect(tasks.docs.single['task'], 'Call mum');
    expect(tasks.docs.single['completed'], isFalse);
    expect(find.text('Call mum'), findsOneWidget);
  });

  testWidgets('timer counts down once started and pauses', (tester) async {
    await tester.pumpWidget(_buildApp(firestore));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Start'));
    await tester.pump();
    expect(find.text('Pause'), findsOneWidget);

    await tester.pump(const Duration(seconds: 1));
    expect(find.text('24:59'), findsOneWidget);

    await tester.pump(const Duration(seconds: 59));
    expect(find.text('24:00'), findsOneWidget);

    await tester.tap(find.text('Pause'));
    await tester.pump();
    expect(find.text('Start'), findsOneWidget);

    // Nothing should change while paused.
    await tester.pump(const Duration(seconds: 5));
    expect(find.text('24:00'), findsOneWidget);
  });

  testWidgets('reset returns the timer to 25:00', (tester) async {
    await tester.pumpWidget(_buildApp(firestore));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Start'));
    await tester.pump(const Duration(seconds: 10));
    expect(find.text('24:50'), findsOneWidget);

    await tester.tap(find.text('Reset'));
    await tester.pump();
    expect(find.text('25:00'), findsOneWidget);
    expect(find.text('Start'), findsOneWidget);
  });
}
