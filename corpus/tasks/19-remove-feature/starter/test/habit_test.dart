import 'package:flutter_test/flutter_test.dart';
import 'package:habit_log/models/badge.dart';
import 'package:habit_log/models/habit.dart';

void main() {
  final today = DateTime(2026, 3, 10);

  test('counts the days in a row up to today', () {
    const habit = Habit(
      id: 1,
      name: 'Stretch',
      doneOn: {'2026-03-07', '2026-03-08', '2026-03-09', '2026-03-10'},
    );

    expect(habit.streakOn(today), 4);
  });

  test('keeps the streak while today is still open', () {
    const habit = Habit(
      id: 1,
      name: 'Stretch',
      doneOn: {'2026-03-08', '2026-03-09'},
    );

    expect(habit.streakOn(today), 2);
  });

  test('reads its stored form and skips what is not a day', () {
    final habit = Habit.fromJson({
      'id': 4,
      'name': 'Read',
      'done_on': ['2026-03-09', 'yesterday', 7],
      'seen_badges': ['firstStep', 'no_such_badge'],
    });

    expect(habit?.doneOn, {'2026-03-09'});
    expect(habit?.seenBadges, {BadgeKind.firstStep});
    expect(Habit.fromJson('Read'), isNull);
  });

  test('writes what it reads', () {
    const habit = Habit(
      id: 2,
      name: 'Walk',
      doneOn: {'2026-03-09', '2026-03-01'},
      seenBadges: {BadgeKind.firstStep},
    );

    expect(habit.toJson(), {
      'id': 2,
      'name': 'Walk',
      'done_on': ['2026-03-01', '2026-03-09'],
      'seen_badges': ['firstStep'],
    });
  });
}
