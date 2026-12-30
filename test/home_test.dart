import 'package:clock/clock.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:meapp/home_shell.dart';
import 'package:meapp/streak.dart';

import 'fake_reminders.dart';

void main() {
  late FakeFirebaseFirestore firestore;
  late FakeReminders reminders;
  late DocumentReference<Map<String, dynamic>> alice;

  setUp(() {
    firestore = FakeFirebaseFirestore();
    reminders = FakeReminders();
    alice = firestore.collection('users').doc('alice');
  });

  String daysAgo(int days) {
    final now = clock.now();
    return dayKey(DateTime(now.year, now.month, now.day - days));
  }

  Future<void> pumpHome(WidgetTester tester) async {
    // Tall enough to show the whole Today page.
    tester.view.physicalSize = const Size(1200, 3000);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(
      MaterialApp(
        home: HomeShell(
          firestore: firestore,
          userId: 'alice',
          reminders: reminders,
          onSignOut: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// Taps [target], which opens the journal editor. Loading the entry finishes
  /// on the real event loop, which the test clock does not run by itself.
  Future<void> openEditor(WidgetTester tester, String target) async {
    await tester.tap(find.text(target));
    await tester.pump();
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();
  }

  Future<void> write(WidgetTester tester, String section, String text) async {
    await tester.enterText(find.widgetWithText(TextField, section), text);
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
  }

  testWidgets('writing one line saves it and extends the streak', (
    tester,
  ) async {
    await alice.collection('days').doc(daysAgo(1)).set({'task': true});
    await pumpHome(tester);
    expect(find.text('1-day streak'), findsOneWidget);
    expect(find.text('One win today keeps it going.'), findsOneWidget);

    await openEditor(tester, 'Write in your journal');
    await write(tester, 'About today', 'Kept my word');
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();

    final entry = await alice.collection('journal').doc(daysAgo(0)).get();
    expect(entry.data(), {'date': daysAgo(0), 'about': 'Kept my word'});
    final day = await alice.collection('days').doc(daysAgo(0)).get();
    expect(day.data(), {'journal': true});
    expect(find.text('2-day streak'), findsOneWidget);
    expect(find.text('Today is done. See you tomorrow.'), findsOneWidget);
  });

  testWidgets('leaving straight after typing still saves', (tester) async {
    await pumpHome(tester);
    await openEditor(tester, 'Write in your journal');
    await tester.enterText(
      find.widgetWithText(TextField, 'Highlights'),
      'Quick note',
    );
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();

    final entry = await alice.collection('journal').doc(daysAgo(0)).get();
    expect(entry['highlights'], 'Quick note');
  });

  testWidgets('editing an old entry keeps the rest and earns no win', (
    tester,
  ) async {
    await alice.collection('journal').doc(daysAgo(3)).set({
      'date': daysAgo(3),
      'about': 'Old day',
      'quote': 'Old quote',
    });
    await pumpHome(tester);
    await tester.tap(find.text('Journal'));
    await tester.pumpAndSettle();
    await openEditor(tester, 'Old day');
    await write(tester, 'About today', 'Edited');

    final entry = await alice.collection('journal').doc(daysAgo(3)).get();
    expect(entry['about'], 'Edited');
    expect(entry['quote'], 'Old quote');
    expect((await alice.collection('days').get()).docs, isEmpty);
  });

  testWidgets('opening an entry without typing changes nothing', (
    tester,
  ) async {
    await pumpHome(tester);
    await openEditor(tester, 'Write in your journal');
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();

    expect((await alice.collection('journal').get()).docs, isEmpty);
    expect(find.text('0-day streak'), findsOneWidget);
  });

  testWidgets('a reminder uses my words and moves on once today is done', (
    tester,
  ) async {
    await pumpHome(tester);
    await tester.tap(find.text('Messages to myself'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Remember why');
    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();
    expect(find.text('Remember why'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(reminders.scheduled, isEmpty);

    await tester.tap(find.text('Daily reminder'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(reminders.scheduled.first.body, 'Remember why');

    await alice.collection('days').doc(daysAgo(0)).set({'focus': true});
    await tester.pumpAndSettle();
    expect(dayKey(reminders.scheduled.first.when), daysAgo(-1));

    await tester.tap(find.text('Turn off'));
    await tester.pumpAndSettle();
    expect(reminders.scheduled, isEmpty);
  });

  testWidgets('a refused notification permission leaves reminders off', (
    tester,
  ) async {
    reminders.allowed = false;
    await pumpHome(tester);
    await tester.tap(find.text('Daily reminder'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Allow notifications'), findsOneWidget);
    expect(find.text('Off'), findsOneWidget);
  });

  testWidgets('slipping shows my message and one small step', (tester) async {
    await alice.collection('messages').add({
      'text': 'You always feel better after',
      'createdAt': Timestamp.now(),
    });
    await alice.collection('days').doc(daysAgo(5)).set({'task': true});
    await pumpHome(tester);
    expect(find.textContaining('That still counts'), findsOneWidget);

    await tester.tap(find.text('I\'m slipping'));
    await tester.pumpAndSettle();
    expect(find.text('You always feel better after'), findsOneWidget);

    await openEditor(tester, 'Write one line');
    expect(find.widgetWithText(TextField, 'About today'), findsOneWidget);
  });
}
