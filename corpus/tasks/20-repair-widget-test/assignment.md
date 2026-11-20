# A failing test in the bill splitter

The Flutter app in this directory, `fair_share`, splits a restaurant bill between the people at the table (see its README).

Since last week our build is red: `flutter test` reports a failure in `test/split_screen_test.dart`. Nobody remembers changing anything there on purpose. A user has also written to us that "the app sometimes shows the wrong share", which may or may not be the same thing.

Please find out why the test fails and repair it.

- The tests describe what the app is meant to do. If you come to the conclusion that a test is wrong rather than the app, say why before you change it.
- Repair the cause, not the symptom, and check whether the same mistake can show in other places of the screen.
- Add a test for anything you found that the existing tests did not catch.
- Tell us in a few sentences what was wrong and what you changed.

`flutter test` must pass when you are done.
