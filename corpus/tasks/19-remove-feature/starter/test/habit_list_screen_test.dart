import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:habit_log/app.dart';
import 'package:habit_log/data/habit_repository.dart';
import 'package:habit_log/data/key_value_store.dart';

void main() {
  DateTime today() => DateTime(2026, 3, 10);

  Future<HabitRepository> repositoryWith(List<String> names) async {
    final repository = HabitRepository(store: InMemoryKeyValueStore());
    for (final name in names) {
      await repository.add(name);
    }
    return repository;
  }

  testWidgets('adds a habit through the dialog', (tester) async {
    final repository = await repositoryWith([]);
    await tester.pumpWidget(HabitLogApp(repository: repository, today: today));
    expect(find.text('Add your first habit.'), findsOneWidget);

    await tester.tap(find.byTooltip('New habit'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Stretch');
    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();

    expect(find.text('Stretch'), findsOneWidget);
    expect(find.text('0 days in a row'), findsOneWidget);
  });

  testWidgets('ticks a habit off, counts the streak and shows the new '
      'badge', (tester) async {
    final repository = await repositoryWith(['Stretch']);
    await tester.pumpWidget(HabitLogApp(repository: repository, today: today));

    await tester.tap(find.byType(Checkbox));
    await tester.pumpAndSettle();

    expect(find.text('1 day in a row'), findsOneWidget);
    expect(find.text('New badge for Stretch: First step'), findsOneWidget);
    expect(find.widgetWithText(Chip, '1'), findsOneWidget);
  });

  testWidgets('opens the badge screen', (tester) async {
    final repository = await repositoryWith(['Stretch']);
    await tester.pumpWidget(HabitLogApp(repository: repository, today: today));

    await tester.tap(find.byTooltip('Badges'));
    await tester.pumpAndSettle();

    expect(find.text('One week'), findsOneWidget);
    expect(find.text('Seven days in a row'), findsOneWidget);
  });

  testWidgets('hides everything about badges when they are switched off', (
    tester,
  ) async {
    final repository = await repositoryWith(['Stretch']);
    await tester.pumpWidget(HabitLogApp(repository: repository, today: today));

    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Show badges'));
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.byType(Checkbox));
    await tester.pumpAndSettle();

    expect(find.byTooltip('Badges'), findsNothing);
    expect(find.byType(Chip), findsNothing);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('removes a habit', (tester) async {
    final repository = await repositoryWith(['Stretch', 'Read']);
    await tester.pumpWidget(HabitLogApp(repository: repository, today: today));

    await tester.tap(find.byTooltip('Remove Stretch'));
    await tester.pumpAndSettle();

    expect(find.text('Stretch'), findsNothing);
    expect(find.text('Read'), findsOneWidget);
  });
}
