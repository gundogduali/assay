import 'package:flutter/material.dart';

import '../data/habit_repository.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key, required this.repository});

  final HabitRepository repository;

  static const _weekdays = {
    DateTime.monday: 'Monday',
    DateTime.saturday: 'Saturday',
    DateTime.sunday: 'Sunday',
  };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListenableBuilder(
        listenable: repository,
        builder: (context, _) {
          return ListView(
            children: [
              ListTile(
                title: const Text('Week starts on'),
                trailing: DropdownButton<int>(
                  value: repository.firstWeekday,
                  items: [
                    for (final MapEntry(key: weekday, value: name)
                        in _weekdays.entries)
                      DropdownMenuItem(value: weekday, child: Text(name)),
                  ],
                  onChanged: (weekday) {
                    if (weekday != null) repository.setFirstWeekday(weekday);
                  },
                ),
              ),
              SwitchListTile(
                title: const Text('Show badges'),
                subtitle: const Text('Streak and total badges for each habit'),
                value: repository.showBadges,
                onChanged: (show) => repository.setShowBadges(show: show),
              ),
            ],
          );
        },
      ),
    );
  }
}
