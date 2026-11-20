import 'package:flutter/material.dart';

import '../data/habit_repository.dart';
import '../models/badge.dart';

class BadgesScreen extends StatelessWidget {
  const BadgesScreen({super.key, required this.repository});

  final HabitRepository repository;

  @override
  Widget build(BuildContext context) {
    final today = DateTime.now();
    return Scaffold(
      appBar: AppBar(title: const Text('Badges')),
      body: ListenableBuilder(
        listenable: repository,
        builder: (context, _) {
          final habits = repository.habits;
          if (habits.isEmpty) {
            return const Center(child: Text('No habits, no badges.'));
          }
          return ListView(
            children: [
              for (final habit in habits) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                  child: Text(
                    habit.name,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                for (final badge in BadgeKind.values)
                  ListTile(
                    enabled: earnedBadges(habit, today).contains(badge),
                    leading: const Icon(Icons.emoji_events),
                    title: Text(badge.title),
                    subtitle: Text(badge.description),
                  ),
              ],
            ],
          );
        },
      ),
    );
  }
}
