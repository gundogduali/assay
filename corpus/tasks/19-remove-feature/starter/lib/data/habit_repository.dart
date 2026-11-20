import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../models/badge.dart';
import '../models/day.dart';
import '../models/habit.dart';
import 'key_value_store.dart';

/// The habits and the settings, loaded from and saved to a [KeyValueStore].
class HabitRepository extends ChangeNotifier {
  HabitRepository({required KeyValueStore store}) : _store = store;

  static const storageKey = 'habit_log';
  static const formatVersion = 3;

  final KeyValueStore _store;
  final List<Habit> _habits = [];
  int _nextId = 1;

  /// The first day of the week: 1 for Monday to 7 for Sunday.
  int get firstWeekday => _firstWeekday;
  int _firstWeekday = DateTime.monday;

  /// Whether badges are shown at all.
  bool get showBadges => _showBadges;
  bool _showBadges = true;

  List<Habit> get habits => List.unmodifiable(_habits);

  /// Loads what is stored. Data that cannot be read is left alone and the
  /// app starts empty; [loadFailed] says so.
  Future<void> load() async {
    final text = await _store.read(storageKey);
    if (text == null) return;
    final Object? json;
    try {
      json = jsonDecode(text);
    } on FormatException {
      loadFailed = true;
      notifyListeners();
      return;
    }
    if (json is! Map<String, Object?>) {
      loadFailed = true;
      notifyListeners();
      return;
    }
    final habits = json['habits'];
    final settings = json['settings'];
    _habits
      ..clear()
      ..addAll([
        if (habits is List<Object?>)
          for (final entry in habits) ?Habit.fromJson(entry),
      ]);
    _nextId =
        _habits.fold(0, (highest, habit) {
          return habit.id > highest ? habit.id : highest;
        }) +
        1;
    if (settings is Map<String, Object?>) {
      final firstWeekday = settings['first_weekday'];
      final showBadges = settings['show_badges'];
      if (firstWeekday is int && firstWeekday >= 1 && firstWeekday <= 7) {
        _firstWeekday = firstWeekday;
      }
      if (showBadges is bool) _showBadges = showBadges;
    }
    notifyListeners();
  }

  /// Whether the stored data could not be read on [load].
  bool loadFailed = false;

  Future<void> _save() {
    return _store.write(
      storageKey,
      jsonEncode({
        'version': formatVersion,
        'habits': [for (final habit in _habits) habit.toJson()],
        'settings': {
          'first_weekday': _firstWeekday,
          'show_badges': _showBadges,
        },
      }),
    );
  }

  Future<Habit> add(String name) async {
    final habit = Habit(id: _nextId++, name: name.trim());
    _habits.add(habit);
    notifyListeners();
    await _save();
    return habit;
  }

  Future<void> remove(int id) async {
    _habits.removeWhere((habit) => habit.id == id);
    notifyListeners();
    await _save();
  }

  /// Marks the habit as done or not done on [day] and returns the badges it
  /// earned by that and has not shown yet. They count as seen from then on.
  Future<Set<BadgeKind>> setDone(
    int id,
    DateTime day, {
    required bool done,
  }) async {
    final index = _habits.indexWhere((habit) => habit.id == id);
    if (index < 0) return const {};
    final habit = _habits[index];
    final doneOn = {...habit.doneOn};
    if (done) {
      doneOn.add(dayKey(day));
    } else {
      doneOn.remove(dayKey(day));
    }
    final changed = habit.copyWith(doneOn: doneOn);
    final fresh = earnedBadges(changed, day).difference(habit.seenBadges);
    _habits[index] = changed.copyWith(
      seenBadges: {...habit.seenBadges, ...fresh},
    );
    notifyListeners();
    await _save();
    return _showBadges ? fresh : const {};
  }

  Future<void> setFirstWeekday(int weekday) async {
    _firstWeekday = weekday;
    notifyListeners();
    await _save();
  }

  Future<void> setShowBadges({required bool show}) async {
    _showBadges = show;
    notifyListeners();
    await _save();
  }
}
