import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mock_exceptions/mock_exceptions.dart';

import 'package:meapp/auth_gate.dart';

import 'fake_reminders.dart';

void main() {
  late FakeFirebaseFirestore firestore;
  late FakeReminders reminders;

  setUp(() {
    firestore = FakeFirebaseFirestore();
    reminders = FakeReminders();
  });

  Future<void> pumpGate(WidgetTester tester, MockFirebaseAuth auth) async {
    await tester.pumpWidget(
      MaterialApp(
        home: AuthGate(auth: auth, firestore: firestore, reminders: reminders),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> openFocus(WidgetTester tester) async {
    await tester.tap(find.text('Focus'));
    await tester.pumpAndSettle();
  }

  Future<void> enterCredentials(WidgetTester tester) async {
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Email'),
      'alice@example.com',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Password'),
      'not-a-real-password',
    );
  }

  Future<void> addTask(String userId, String task) =>
      firestore.collection('users').doc(userId).collection('tasks').add({
        'task': task,
        'deadline': Timestamp.fromDate(DateTime(2027)),
        'completed': false,
        'timestamp': Timestamp.now(),
      });

  testWidgets('signing in shows only that user\'s tasks', (tester) async {
    await addTask('alice', 'Alice task');
    await addTask('bob', 'Bob task');
    await pumpGate(tester, MockFirebaseAuth(mockUser: MockUser(uid: 'alice')));
    expect(find.text('Alice task'), findsNothing);

    await enterCredentials(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
    await tester.pumpAndSettle();
    await openFocus(tester);

    expect(find.text('Alice task'), findsOneWidget);
    expect(find.text('Bob task'), findsNothing);
  });

  testWidgets('signing out returns to the sign-in page', (tester) async {
    await addTask('alice', 'Alice task');
    await pumpGate(
      tester,
      MockFirebaseAuth(signedIn: true, mockUser: MockUser(uid: 'alice')),
    );
    expect(find.text('0-day streak'), findsOneWidget);
    reminders.scheduled = [
      (when: DateTime(2027), title: 'Private', body: 'Alice only'),
    ];

    await tester.tap(find.byTooltip('Sign out'));
    await tester.pumpAndSettle();

    expect(reminders.scheduled, isEmpty);
    expect(find.text('0-day streak'), findsNothing);
    expect(find.widgetWithText(FilledButton, 'Sign in'), findsOneWidget);
  });

  testWidgets('creating an account opens an empty task list', (tester) async {
    final auth = MockFirebaseAuth();
    await pumpGate(tester, auth);

    await tester.tap(find.text('I need an account'));
    await tester.pumpAndSettle();
    await enterCredentials(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Create account'));
    await tester.pumpAndSettle();

    expect(auth.currentUser?.email, 'alice@example.com');
    await openFocus(tester);
    expect(find.text('No tasks yet!'), findsOneWidget);
  });

  testWidgets('a rejected sign-in explains why and can be retried', (
    tester,
  ) async {
    final auth = MockFirebaseAuth();
    whenCalling(Invocation.method(#signInWithEmailAndPassword, null))
        .on(auth)
        .thenThrow(FirebaseAuthException(code: 'invalid-credential'));
    await pumpGate(tester, auth);

    await enterCredentials(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
    await tester.pumpAndSettle();

    expect(find.text('Wrong email or password.'), findsOneWidget);
    final button = tester.widget<FilledButton>(find.byType(FilledButton));
    expect(button.onPressed, isNotNull);
  });

  testWidgets('empty fields are not submitted', (tester) async {
    final auth = MockFirebaseAuth(mockUser: MockUser(uid: 'alice'));
    await pumpGate(tester, auth);

    await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
    await tester.pumpAndSettle();

    expect(find.text('Enter your email'), findsOneWidget);
    expect(find.text('Enter your password'), findsOneWidget);
    expect(auth.currentUser, isNull);
  });

  testWidgets('password reset needs an email, then confirms', (tester) async {
    await pumpGate(tester, MockFirebaseAuth());

    await tester.tap(find.text('Forgot password?'));
    await tester.pumpAndSettle();
    expect(find.text('Enter your email first.'), findsOneWidget);

    await enterCredentials(tester);
    await tester.tap(find.text('Forgot password?'));
    await tester.pumpAndSettle();
    expect(find.textContaining('a reset link is on its way'), findsOneWidget);
  });
}
