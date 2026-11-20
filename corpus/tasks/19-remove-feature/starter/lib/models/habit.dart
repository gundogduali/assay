import 'package:flutter/foundation.dart';

import 'badge.dart';
import 'day.dart';

@immutable
class Habit {
  const Habit({
    required this.id,
    required this.name,
    this.doneOn = const {},
    this.seenBadges = const {},
  });

  /// Reads a habit from its stored form. Returns `null` when [json] is not
  /// a habit.
  static Habit? fromJson(Object? json) {
    if (json is! Map<String, Object?>) return null;
    final id = json['id'];
    final name = json['name'];
    final doneOn = json['done_on'];
    final seenBadges = json['seen_badges'];
    if (id is! int || name is! String) return null;
    return Habit(
      id: id,
      name: name,
      doneOn: {
        if (doneOn is List<Object?>)
          for (final day in doneOn)
            if (day is String && parseDayKey(day) != null) day,
      },
      seenBadges: {
        if (seenBadges is List<Object?>)
          for (final name in seenBadges)
            for (final badge in BadgeKind.values)
              if (badge.name == name) badge,
      },
    );
  }

  final int id;
  final String name;

  /// The days the habit was done on, as day keys.
  final Set<String> doneOn;

  /// The badges the user has already been told about.
  final Set<BadgeKind> seenBadges;

  bool isDoneOn(DateTime day) => doneOn.contains(dayKey(day));

  /// How many days in a row the habit was done, counting back from [today].
  /// A day that is not done yet today does not break yesterday's streak.
  int streakOn(DateTime today) {
    var day = DateTime(today.year, today.month, today.day);
    if (!isDoneOn(day)) day = DateTime(day.year, day.month, day.day - 1);
    var streak = 0;
    while (isDoneOn(day)) {
      streak++;
      day = DateTime(day.year, day.month, day.day - 1);
    }
    return streak;
  }

  Habit copyWith({
    String? name,
    Set<String>? doneOn,
    Set<BadgeKind>? seenBadges,
  }) {
    return Habit(
      id: id,
      name: name ?? this.name,
      doneOn: doneOn ?? this.doneOn,
      seenBadges: seenBadges ?? this.seenBadges,
    );
  }

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'done_on': doneOn.toList()..sort(),
    'seen_badges': [for (final badge in seenBadges) badge.name]..sort(),
  };
}
