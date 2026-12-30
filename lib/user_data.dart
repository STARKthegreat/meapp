import 'package:clock/clock.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import 'reminders.dart';
import 'streak.dart';

typedef Message = ({String id, String text});
typedef JournalEntry = ({String day, Map<String, String> text});

/// The parts of a journal entry. Keys must match firestore.rules.
const journalSections = [
  (key: 'about', label: 'About today', hint: 'What happened?'),
  (key: 'highlights', label: 'Highlights', hint: 'What went well?'),
  (key: 'quote', label: 'Quote of the day', hint: 'Words worth keeping'),
  (key: 'conviction', label: 'Conviction', hint: 'What do you believe today?'),
  (key: 'action', label: 'Point of action', hint: 'What will you do next?'),
  (key: 'achievements', label: 'Achievements', hint: 'What did you get done?'),
];

/// One user's habit data. Every path here is protected by firestore.rules.
///
/// Writes land in the local cache at once, but their futures only complete
/// when the server confirms, so never await one before updating the screen.
class UserData {
  final FirebaseFirestore _firestore;
  final DocumentReference<Map<String, dynamic>> _user;

  UserData(this._firestore, String userId)
    : _user = _firestore.collection('users').doc(userId);

  late final _days = _user.collection('days');
  late final _journal = _user.collection('journal');
  late final _messages = _user.collection('messages');
  late final _reminder = _user.collection('settings').doc('reminder');

  /// The wins of each day that had one, by [dayKey].
  Stream<Map<String, Set<Win>>> days() => _days.snapshots().map(
    (snapshot) => {
      for (final doc in snapshot.docs)
        doc.id: {
          for (final win in Win.values)
            if (doc.data()[win.name] == true) win,
        },
    },
  );

  Future<void> recordWin(Win win, DateTime at) =>
      _days.doc(dayKey(at)).set({win.name: true}, SetOptions(merge: true));

  /// The latest [limit] entries, newest first.
  Stream<List<JournalEntry>> entries(int limit) => _journal
      .orderBy('date', descending: true)
      .limit(limit)
      .snapshots()
      .map((s) => [for (final doc in s.docs) _entry(doc)]);

  Future<JournalEntry> entry(String day) async =>
      _entry(await _journal.doc(day).snapshots().first);

  JournalEntry _entry(DocumentSnapshot<Map<String, dynamic>> doc) => (
    day: doc.id,
    text: {
      for (final section in journalSections)
        section.key: doc.data()?[section.key] as String? ?? '',
    },
  );

  /// Saves only the [changed] sections, so an entry that could not be loaded
  /// is never blanked. Writing today counts as today's journal win; filling in
  /// an earlier day does not.
  Future<void> saveEntry(String day, Map<String, String> changed) {
    final batch = _firestore.batch()
      ..set(_journal.doc(day), {
        'date': day,
        ...changed,
      }, SetOptions(merge: true));
    final wrote = changed.values.any((text) => text.trim().isNotEmpty);
    if (wrote && day == dayKey(clock.now())) {
      batch.set(_days.doc(day), {
        Win.journal.name: true,
      }, SetOptions(merge: true));
    }
    return batch.commit();
  }

  /// Notes the user wrote to their future self, oldest first.
  Stream<List<Message>> messages() => _messages
      .orderBy('createdAt')
      .snapshots()
      .map((s) => [for (final d in s.docs) (id: d.id, text: d['text'])]);

  Future<void> addMessage(String text) async {
    await _messages.add({'text': text, 'createdAt': Timestamp.now()});
  }

  Future<void> deleteMessage(String id) => _messages.doc(id).delete();

  /// When to remind the user each day, or null when reminders are off.
  Stream<ReminderTime?> reminder() => _reminder.snapshots().map((doc) {
    final data = doc.data();
    return data == null ? null : (hour: data['hour'], minute: data['minute']);
  });

  Future<void> setReminder(ReminderTime? time) => time == null
      ? _reminder.delete()
      : _reminder.set({'hour': time.hour, 'minute': time.minute});
}
