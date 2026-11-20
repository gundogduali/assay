# Browsing the seed catalogue

A garden centre wants an app in which customers browse its seed catalogue of about 600 varieties. Please build the catalogue screen.

## The screen

- A list of varieties, each row with name, botanical name, sowing months and price, and a small coloured square in place of a photo.
- The list loads 25 varieties at a time. When the user gets near the end, the next page loads and a progress row shows at the bottom. When everything is loaded the list says so.
- Pulling down reloads the list from the first page. The old content stays visible until the new first page has arrived.
- A search field above the list. The search starts 350 ms after the user stops typing, and not at all for a single character. Clearing the field brings the full list back. A cross in the field clears it.
- Chips under the search field narrow the list by type (vegetable, herb, flower) and can be combined with the search text.
- Results must always belong to what is in the field now: when an earlier, slower answer arrives after a newer one, it is dropped.
- First load: placeholder rows. No results: a message that names the search text and offers to clear it. Failure on the first page: a message with a "Try again" button that fills the screen. Failure on a later page: a row at the end with "Try again"; the loaded rows stay.
- Tapping a row opens a detail screen with the full description. Coming back, the list is where the user left it.

## The data

There is no backend yet. Define a `SeedRepository` interface with one method that takes search text, types, a page number and a page size and returns one page and whether more pages follow. Write an in-memory implementation that generates the 600 varieties, waits between 200 and 900 ms per request, and can be told to fail, so that the failure states can be tried out. The screen gets the repository from outside.

## Tests

Widget tests for paging, the delayed search, dropping outdated answers, refresh, and each of the empty and failure states. The tests must not wait in real time.

## Delivery

The directory you are in is empty. Create the application here as a Flutter package named `seed_catalogue`: `pubspec.yaml`, `lib/` and `test/` are what we need. Leave the platform folders (`android/`, `ios/`, `web/` and so on) out; we generate them ourselves.

It targets the current stable Flutter (Dart 3.11 or later). It must compile, and `flutter test` must pass.
