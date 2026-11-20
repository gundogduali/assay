# Settings for the reading app

We have a reading app for long articles and need its settings screen. Please build the settings screen, and a simple article screen with some sample text so the effect of the settings can be seen.

## Settings

- Appearance: theme (follow the system, light, dark, sepia), text size (a slider from 80% to 160% in steps of 10%), typeface (serif or sans-serif), line spacing (compact, normal, wide).
- Reading: keep the screen on while reading (switch), show the estimated reading time (switch), words per minute for that estimate (a number from 100 to 500, used only when the switch is on and greyed out otherwise).
- Reminders: daily reminder (switch) and its time of day (time picker, shown only when the switch is on). Scheduling real notifications is not part of this work; storing the choice is.
- Data: "Clear reading history" with a confirmation dialog, and "Reset all settings", also with confirmation.
- About: version number and a licences entry.

Every change applies at once to the whole app, the article screen included, without a restart and without a "Save" button. A preview paragraph at the top of the appearance section shows the current choice.

## Storing

The settings are stored on the device with the `shared_preferences` package and are there again after a restart. The app must not flash the default theme on start before the stored one is applied. Stored values that the app cannot make sense of, for example from an older version, fall back to the default of that one setting only.

Keep the screen independent of where the settings are stored, so that we can move to another storage later and tests need no device.

## Tests

Tests for loading, changing and resetting each kind of setting, for the fallback on unusable stored values, and widget tests that show the article screen following a change.

## Delivery

The directory you are in is empty. Create the application here as a Flutter package named `quiet_reader`: `pubspec.yaml`, `lib/` and `test/` are what we need. Leave the platform folders (`android/`, `ios/`, `web/` and so on) out; we generate them ourselves.

It targets the current stable Flutter (Dart 3.11 or later). It must compile, and `flutter test` must pass.
