import 'habit.dart';

/// A badge a habit can earn.
enum BadgeKind {
  firstStep('First step', 'Done for the first time'),
  weekStreak('One week', 'Seven days in a row'),
  monthStreak('One month', 'Thirty days in a row'),
  fiftyTimes('Fifty', 'Done fifty times in total');

  const BadgeKind(this.title, this.description);

  final String title;
  final String description;
}

/// The badges [habit] has earned up to [today].
///
/// A streak badge stays earned after the streak has ended: the longest
/// streak in the history counts.
Set<BadgeKind> earnedBadges(Habit habit, DateTime today) {
  final longest = _longestStreak(habit);
  return {
    if (habit.doneOn.isNotEmpty) BadgeKind.firstStep,
    if (longest >= 7) BadgeKind.weekStreak,
    if (longest >= 30) BadgeKind.monthStreak,
    if (habit.doneOn.length >= 50) BadgeKind.fiftyTimes,
  };
}

int _longestStreak(Habit habit) {
  final days = habit.doneOn.toList()..sort();
  var longest = 0;
  var run = 0;
  DateTime? previous;
  for (final key in days) {
    final parts = key.split('-').map(int.parse).toList();
    final day = DateTime(parts[0], parts[1], parts[2]);
    final follows =
        previous != null &&
        DateTime(previous.year, previous.month, previous.day + 1) == day;
    run = follows ? run + 1 : 1;
    if (run > longest) longest = run;
    previous = day;
  }
  return longest;
}
