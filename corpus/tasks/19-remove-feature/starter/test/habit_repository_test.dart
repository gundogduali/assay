import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:habit_log/data/habit_repository.dart';
import 'package:habit_log/data/key_value_store.dart';
import 'package:habit_log/models/badge.dart';

void main() {
  final today = DateTime(2026, 3, 10);

  test('saves habits and settings and loads them again', () async {
    final store = InMemoryKeyValueStore();
    final first = HabitRepository(store: store);
    final habit = await first.add(' Stretch ');
    await first.setDone(habit.id, today, done: true);
    await first.setFirstWeekday(DateTime.sunday);
    await first.setShowBadges(show: false);

    final second = HabitRepository(store: store);
    await second.load();

    expect(second.habits.single.name, 'Stretch');
    expect(second.habits.single.isDoneOn(today), isTrue);
    expect(second.firstWeekday, DateTime.sunday);
    expect(second.showBadges, isFalse);
  });

  test('gives new habits a number no stored habit has', () async {
    final store = InMemoryKeyValueStore({
      HabitRepository.storageKey: jsonEncode({
        'version': 3,
        'habits': [
          {'id': 7, 'name': 'Read', 'done_on': <String>[]},
        ],
      }),
    });
    final repository = HabitRepository(store: store);
    await repository.load();

    final added = await repository.add('Walk');

    expect(added.id, 8);
  });

  test('reports a new badge once', () async {
    final repository = HabitRepository(store: InMemoryKeyValueStore());
    final habit = await repository.add('Stretch');

    final first = await repository.setDone(habit.id, today, done: true);
    await repository.setDone(habit.id, today, done: false);
    final again = await repository.setDone(habit.id, today, done: true);

    expect(first, {BadgeKind.firstStep});
    expect(again, isEmpty);
  });

  test('reports no badge while badges are switched off', () async {
    final repository = HabitRepository(store: InMemoryKeyValueStore());
    await repository.setShowBadges(show: false);
    final habit = await repository.add('Stretch');

    expect(await repository.setDone(habit.id, today, done: true), isEmpty);
  });

  test('starts empty and says so when the stored text is damaged', () async {
    final store = InMemoryKeyValueStore({HabitRepository.storageKey: '{"hab'});
    final repository = HabitRepository(store: store);

    await repository.load();

    expect(repository.habits, isEmpty);
    expect(repository.loadFailed, isTrue);
  });
}
