import 'package:flutter_test/flutter_test.dart';
import 'package:habit_log/models/badge.dart';
import 'package:habit_log/models/day.dart';
import 'package:habit_log/models/habit.dart';

void main() {
  final today = DateTime(2026, 3, 31);

  Habit doneFor(int days, {int endingDaysAgo = 0}) => Habit(
    id: 1,
    name: 'Stretch',
    doneOn: {
      for (var i = 0; i < days; i++)
        dayKey(DateTime(2026, 3, 31 - endingDaysAgo - i)),
    },
  );

  test('gives the first badge for the first day', () {
    expect(earnedBadges(doneFor(0), today), isEmpty);
    expect(earnedBadges(doneFor(1), today), {BadgeKind.firstStep});
  });

  test('gives the week badge for seven days in a row', () {
    expect(earnedBadges(doneFor(6), today), {BadgeKind.firstStep});
    expect(earnedBadges(doneFor(7), today), {
      BadgeKind.firstStep,
      BadgeKind.weekStreak,
    });
  });

  test('keeps a streak badge after the streak has ended', () {
    expect(
      earnedBadges(doneFor(7, endingDaysAgo: 10), today),
      contains(BadgeKind.weekStreak),
    );
  });

  test('gives the month and the fifty badge', () {
    expect(earnedBadges(doneFor(30), today), contains(BadgeKind.monthStreak));
    expect(earnedBadges(doneFor(50), today), contains(BadgeKind.fiftyTimes));
  });
}
