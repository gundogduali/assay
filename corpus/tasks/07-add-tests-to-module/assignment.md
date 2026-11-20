# Tests for the shift planner

The package in this directory, `shift_planner`, plans the staff shifts of our café and checks them against the house rules (see its README). It has been in use for a year and has no tests. We are about to change the rules about breaks and rest, and we do not dare to touch it as it is.

Please add tests that pin down what the package does today.

- Cover everything a caller can reach through `package:shift_planner/shift_planner.dart`: the validation of a shift, breaks and paid time, overlaps and coverage, the roster's ordering, paid hours with and without a period, swapping, and each kind of breach, with the cases just inside and just outside each limit.
- Think about days, too: shifts that run past midnight, shifts around a change to or from daylight saving time, runs of working days across a month's end.
- Tests go into `test/`, grouped so that a failure tells us what broke.
- Do not change anything under `lib/`. If you find behaviour that looks wrong to you, leave it as it is, keep a test that shows what happens today, mark it clearly, and describe what you found in a file `FINDINGS.md`. We will decide what to do about it.

`dart test` must pass when you are done.
