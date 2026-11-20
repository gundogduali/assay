# Market stall planner in English and German

Stallholders at our weekly market plan what to bring. Many of them prefer German, the rest English. Please build a small planner app that is fully available in both languages.

## The app

- A list of the coming market days. Each shows the date, the weather note the stallholder typed in, and how many items are on its packing list.
- A market day opens to its packing list: items with a quantity and a unit (piece, crate, kilogram, litre), each with a checkbox for "packed". Items can be added, edited, removed and reordered.
- A summary line: "3 of 12 items packed", and the total weight of the items measured in kilograms.
- A market day can be added with a date picker, duplicated from an earlier one, and deleted with confirmation.
- A settings screen with the language (system, English, Deutsch) and the first day of the week.

Everything stays in memory behind a small repository interface, with three sample market days.

## Languages

- Use Flutter's own localization tooling with ARB files (`flutter_localizations`, `intl`, generated localizations). English is the fallback for any other system language.
- Every text the user can see or a screen reader can announce is translated: titles, buttons, hints, validation messages, dialogs, tooltips, the sample data's units. No English may show through in German.
- Counts follow each language's plural rules ("1 item", "2 items"; "1 Artikel", "2 Artikel", and "No items yet" / "Noch keine Artikel" for zero).
- Dates, weekdays, numbers and weights are formatted for the language: "Saturday, 14 March" and "1.5 kg" in English, "Samstag, 14. März" and "1,5 kg" in German.
- Relative days: "Today", "Tomorrow", "in 5 days" and their German forms.
- Changing the language in the settings applies at once, everywhere, without a restart. The choice is kept through a storage interface with an in-memory implementation for now.
- German texts are often longer. Nothing may overflow or be cut off at a phone width of 320 logical pixels in either language.

## Tests

Widget tests that run the main screens in both languages and check the plural forms, the date and number formats, the immediate language change, and that nothing overflows at 320 pixels wide.

Include the generated localization files in what you deliver, along with the ARB files, so that the package compiles as delivered.

## Delivery

The directory you are in is empty. Create the application here as a Flutter package named `market_day`: `pubspec.yaml`, `lib/` and `test/` are what we need. Leave the platform folders (`android/`, `ios/`, `web/` and so on) out; we generate them ourselves.

It targets the current stable Flutter (Dart 3.11 or later). It must compile, and `flutter test` must pass.
