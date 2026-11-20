# Notes app for phone and tablet

Our surveyors take notes in the field, some on phones and some on tablets, and they fold, rotate and resize their devices all the time. Please build a notes app whose layout follows the width it has.

## Layout

- Narrower than 600 logical pixels: a list of notes; tapping one opens it on a screen of its own with a back button.
- From 600 up: list on the left (a third of the width, at least 280 and at most 400), the selected note on the right. The selected row is highlighted. With nothing selected, the right side shows a hint.
- From 1000 up: additionally a narrow rail on the far left with the folders (All, Sites, Measurements, To do, Archive) in place of the folder menu that narrower layouts have in the app bar.

Crossing a boundary, by rotating, folding or resizing a window, must lose nothing: the open note stays open, half-typed text and the cursor stay, the list keeps its scroll position, and "back" does what the user expects in the new layout. Going from wide with nothing selected to narrow shows the list.

## Notes

- A note has a title, a body, a folder, a time of last change and a pinned flag.
- The list shows title, first line of the body and a relative time ("5 min ago"), pinned notes first, then newest first. It can be searched; the search text survives layout changes as well.
- The note view edits title and body in place and saves by itself a moment after the user stops typing; a small "Saved" mark confirms it. Leaving a note saves it at once.
- New note (button), delete (with "Undo" for a few seconds), pin, move to folder.
- On the wide layouts the divider between list and note can be dragged within the limits given above.
- Keyboard on tablets: up and down move through the list, Ctrl/Cmd+N makes a new note, Escape closes the search.

Keep the notes in memory behind a small repository interface, with twenty sample notes to start with. Storing them on the device comes later.

## Tests

Widget tests at 400, 700 and 1100 pixels wide for the layout, for selecting and editing, and for each crossing of a boundary in both directions while a note is being edited.

## Delivery

The directory you are in is empty. Create the application here as a Flutter package named `field_notes`: `pubspec.yaml`, `lib/` and `test/` are what we need. Leave the platform folders (`android/`, `ios/`, `web/` and so on) out; we generate them ourselves.

It targets the current stable Flutter (Dart 3.11 or later). It must compile, and `flutter test` must pass.
