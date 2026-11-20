import 'package:flutter/material.dart';

import 'data/habit_repository.dart';
import 'screens/badges_screen.dart';
import 'screens/habit_list_screen.dart';
import 'screens/settings_screen.dart';

class HabitLogApp extends StatelessWidget {
  const HabitLogApp({super.key, required this.repository, this.today});

  final HabitRepository repository;

  /// The current day, for tests. The clock is asked when it is not given.
  final DateTime Function()? today;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Habit log',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.indigo),
      ),
      routes: {
        '/': (context) => HabitListScreen(
          repository: repository,
          today: today ?? DateTime.now,
        ),
        '/badges': (context) => BadgesScreen(repository: repository),
        '/settings': (context) => SettingsScreen(repository: repository),
      },
    );
  }
}
