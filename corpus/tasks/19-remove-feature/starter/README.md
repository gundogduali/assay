# habit_log

Tick off your daily habits and see how you are doing.

- Habits with a history of the days they were done on.
- Badges for streaks and totals, with a badge screen and a message when a new one is earned.
- Settings: first day of the week, and whether badges are shown.

Everything is stored as one JSON text through `KeyValueStore`. On a device that is the platform's preferences; in tests and for now also in the app it is the in-memory store.

The platform folders are not checked in. `flutter create .` adds them when the app is to run on a device; `flutter test` needs none of them.
