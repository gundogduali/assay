import 'package:flutter/material.dart';

import '../data/habit_repository.dart';
import '../models/badge.dart';
import '../models/habit.dart';

class HabitListScreen extends StatelessWidget {
  const HabitListScreen({
    super.key,
    required this.repository,
    required this.today,
  });

  final HabitRepository repository;
  final DateTime Function() today;

  Future<void> _addHabit(BuildContext context) async {
    final name = await showDialog<String>(
      context: context,
      builder: (context) => const _NewHabitDialog(),
    );
    if (name == null || name.trim().isEmpty) return;
    await repository.add(name);
  }

  Future<void> _toggle(BuildContext context, Habit habit, bool done) async {
    final messenger = ScaffoldMessenger.of(context);
    final fresh = await repository.setDone(habit.id, today(), done: done);
    for (final badge in fresh) {
      messenger.showSnackBar(
        SnackBar(content: Text('New badge for ${habit.name}: ${badge.title}')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: repository,
      builder: (context, _) {
        final habits = repository.habits;
        return Scaffold(
          appBar: AppBar(
            title: const Text('Habit log'),
            actions: [
              if (repository.showBadges)
                IconButton(
                  tooltip: 'Badges',
                  icon: const Icon(Icons.emoji_events_outlined),
                  onPressed: () => Navigator.of(context).pushNamed('/badges'),
                ),
              IconButton(
                tooltip: 'Settings',
                icon: const Icon(Icons.settings_outlined),
                onPressed: () => Navigator.of(context).pushNamed('/settings'),
              ),
            ],
          ),
          body: Column(
            children: [
              if (repository.loadFailed)
                const MaterialBanner(
                  content: Text('Your saved habits could not be read.'),
                  actions: [SizedBox.shrink()],
                ),
              Expanded(
                child: habits.isEmpty
                    ? const Center(child: Text('Add your first habit.'))
                    : ListView(
                        children: [
                          for (final habit in habits)
                            _HabitTile(
                              habit: habit,
                              today: today(),
                              showBadges: repository.showBadges,
                              onChanged: (done) =>
                                  _toggle(context, habit, done),
                              onRemove: () => repository.remove(habit.id),
                            ),
                        ],
                      ),
              ),
            ],
          ),
          floatingActionButton: FloatingActionButton(
            tooltip: 'New habit',
            onPressed: () => _addHabit(context),
            child: const Icon(Icons.add),
          ),
        );
      },
    );
  }
}

class _HabitTile extends StatelessWidget {
  const _HabitTile({
    required this.habit,
    required this.today,
    required this.showBadges,
    required this.onChanged,
    required this.onRemove,
  });

  final Habit habit;
  final DateTime today;
  final bool showBadges;
  final ValueChanged<bool> onChanged;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final streak = habit.streakOn(today);
    final badges = earnedBadges(habit, today).length;
    return ListTile(
      leading: Checkbox(
        value: habit.isDoneOn(today),
        onChanged: (value) => onChanged(value ?? false),
      ),
      title: Text(habit.name),
      subtitle: Text(streak == 1 ? '1 day in a row' : '$streak days in a row'),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showBadges && badges > 0)
            Chip(
              avatar: const Icon(Icons.emoji_events, size: 18),
              label: Text('$badges'),
            ),
          IconButton(
            tooltip: 'Remove ${habit.name}',
            icon: const Icon(Icons.delete_outline),
            onPressed: onRemove,
          ),
        ],
      ),
    );
  }
}

class _NewHabitDialog extends StatefulWidget {
  const _NewHabitDialog();

  @override
  State<_NewHabitDialog> createState() => _NewHabitDialogState();
}

class _NewHabitDialogState extends State<_NewHabitDialog> {
  final _name = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('New habit'),
      content: TextField(
        controller: _name,
        autofocus: true,
        decoration: const InputDecoration(hintText: 'Name'),
        onSubmitted: (value) => Navigator.of(context).pop(value),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_name.text),
          child: const Text('Add'),
        ),
      ],
    );
  }
}
