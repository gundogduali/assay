import 'package:flutter/material.dart';

import 'app.dart';
import 'data/habit_repository.dart';
import 'data/key_value_store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final repository = HabitRepository(store: InMemoryKeyValueStore());
  await repository.load();
  runApp(HabitLogApp(repository: repository));
}
