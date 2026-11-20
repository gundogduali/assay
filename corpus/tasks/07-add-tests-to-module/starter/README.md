# shift_planner

Plans the staff shifts of a café for a week and checks them against the house rules.

```dart
final roster = Roster(rules: const HouseRules())
  ..add(Shift(
    employee: 'Mara',
    role: Role.barista,
    start: DateTime(2026, 3, 2, 7),
    end: DateTime(2026, 3, 2, 15, 30),
  ));

print(roster.paidHoursOf('Mara'));
print(roster.breaches());
```

## House rules

- Nobody is in two places at once.
- At most 10 hours of work on one day.
- At least 11 hours of rest between two working days.
- At most 6 working days in a row.
- From opening to closing time, at least one barista is on shift.

Breaks are unpaid: 30 minutes for a shift of more than 6 hours, 45 minutes for more than 9 hours.
