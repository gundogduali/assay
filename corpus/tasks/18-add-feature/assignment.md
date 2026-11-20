# Reading progress for the reading list

The Flutter app in this directory, `reading_list`, keeps the list of books our reading group wants to read: books can be suggested, ticked off as finished and removed. See its README for how it is set up.

The group meets every two weeks and always asks "how far is everybody?". Please add reading progress to the app.

## What we want

- A book gets a number of pages. It is asked for when a book is suggested (optional there) and can be set or corrected later.
- Every member of the group reads at their own pace. The app gets a list of members (name only; add, rename, remove on a small screen reachable from the app bar; the names that appear as "suggested by" today become the first members).
- Tapping a book opens a new book screen. It shows title, author, who suggested it, the number of pages, and for each member how far they are: the page they are on, shown as a number, as a percentage and as a bar. A member's page is changed there with a small dialog; it cannot be less than zero or more than the number of pages. A book without a number of pages asks for it first.
- A member who has reached the last page counts as having finished the book. The book as a whole is finished when all members have finished it, or when someone ticks it off by hand as today; ticking it off does not change anybody's page.
- In the list, each book shows a thin bar with the group's average progress and a line like "3 of 5 have finished". The tick box stays.
- Above the list, a row of choices narrows it: All, Not started, In progress, Finished. The summary line ("1 of 3 finished") counts all books whatever is chosen.
- For the meeting: a "Meeting view" for one book that lists the members from furthest to least far, with the pages they have read since the last meeting. "Close meeting" stores today's pages as the new starting point.
- Removing a member removes their progress, after a confirmation that says in how many books they have progress. Removing a book with "Undo" brings its progress back as well.

Everything stays in memory, as it is now.

## Besides

- The existing behaviour stays, and the existing tests keep passing. Change them only where this feature changes what they describe, and say where you did.
- Add tests for the new parts: the rules about pages and finishing in plain tests, the new screens and the list in widget tests.

`flutter test` must pass when you are done.
