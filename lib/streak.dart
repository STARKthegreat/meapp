/// The small daily actions that keep a streak alive. The names are also the
/// field names in Firestore and in firestore.rules.
enum Win { journal, focus, task }

/// The calendar day of [date] as `yyyy-MM-dd`, which sorts chronologically.
String dayKey(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-'
    '${date.month.toString().padLeft(2, '0')}-'
    '${date.day.toString().padLeft(2, '0')}';

/// A streak worked out from the days that had at least one win.
///
/// Nothing here is stored: replaying the days always gives the same answer, so
/// the streak cannot drift from what actually happened.
class Streak {
  /// Every this many days in a row earns a freeze.
  static const daysPerFreeze = 7;
  static const maxFreezes = 2;

  final int current;
  final int longest;

  /// Days with a win, ever. Unlike [current], this never resets.
  final int totalDays;

  /// Freezes in hand. One is used automatically for each missed day.
  final int freezes;
  final bool doneToday;

  /// Missed days that a freeze covered.
  final Set<String> frozenDays;

  const Streak._({
    required this.current,
    required this.longest,
    required this.totalDays,
    required this.freezes,
    required this.doneToday,
    required this.frozenDays,
  });

  /// The streak as it stands on [today]. A win still missing today does not
  /// break it, because the day is not over.
  factory Streak.on(DateTime today, Iterable<String> winDays) {
    final todayKey = dayKey(today);
    final days = winDays.where((day) => day.compareTo(todayKey) <= 0).toSet();
    var current = 0;
    var longest = 0;
    var freezes = 0;
    final frozenDays = <String>{};

    if (days.isNotEmpty) {
      final first = days.reduce((a, b) => a.compareTo(b) < 0 ? a : b);
      // UTC days are always 24 hours, so daylight saving cannot skip one.
      var day = DateTime.parse('${first}T00:00:00Z');
      for (
        var key = first;
        key.compareTo(todayKey) <= 0;
        day = day.add(const Duration(days: 1)), key = dayKey(day)
      ) {
        if (days.contains(key)) {
          current++;
          if (current > longest) longest = current;
          if (current % daysPerFreeze == 0 && freezes < maxFreezes) freezes++;
        } else if (key != todayKey && current > 0) {
          if (freezes > 0) {
            freezes--;
            frozenDays.add(key);
          } else {
            current = 0;
          }
        }
      }
    }

    return Streak._(
      current: current,
      longest: longest,
      totalDays: days.length,
      freezes: freezes,
      doneToday: days.contains(todayKey),
      frozenDays: frozenDays,
    );
  }
}
