# Welcome tour for the hiking app

New users of our hiking app should see a short welcome tour on first start. Please build it, and an empty home screen that it leads to.

## The tour

- Four pages: "Find trails near you", "Download maps for offline use", "Track your hike", "Share with friends". Each has an illustration, a title and two lines of text.
- We have no artwork yet. Draw each illustration in code from shapes and icons, a few layers each (for example hills, a sun, a path, a marker), so that the pages can come alive without image files.
- Pages are swiped horizontally. While a page moves, its layers move at different speeds, the title and text fade and slide a little, and the background colour blends from one page's colour to the next.
- When a page settles, its illustration plays a short entrance: the layers arrive one after the other.
- Dots at the bottom show the position. The current dot stretches into a pill, and the change follows the finger rather than jumping. Tapping a dot goes to that page.
- "Skip" at the top right on every page but the last. "Next" at the bottom right; on the last page it turns into "Get started", with an animated change of label and width.
- After 6 seconds without a touch the tour moves on by itself. Any touch stops that for good.
- With reduced motion switched on in the system settings, the moving and the entrances are replaced by simple fades and the tour does not move on by itself.
- The tour works with right-to-left languages (the swipe direction turns round), with large text sizes, and in landscape, where illustration and text sit side by side.
- Screen readers announce the page, "page 2 of 4", and the buttons.

## After the tour

"Skip" and "Get started" both lead to the home screen and record that the tour was seen, so it does not come back on the next start. Use a small interface for that record, with an in-memory implementation; real storage comes later. The home screen has a menu entry "Show welcome tour again".

## Tests

Widget tests for swiping, the dots, the buttons on the first and the last page, moving on by itself and its stop, reduced motion, and the record that the tour was seen.

## Delivery

The directory you are in is empty. Create the application here as a Flutter package named `trail_welcome`: `pubspec.yaml`, `lib/` and `test/` are what we need. Leave the platform folders (`android/`, `ios/`, `web/` and so on) out; we generate them ourselves.

It targets the current stable Flutter (Dart 3.11 or later). It must compile, and `flutter test` must pass.
