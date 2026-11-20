# Take the badges out of the habit log

The Flutter app in this directory, `habit_log`, lets people tick off daily habits. Two years ago we added badges: awards for streaks and totals, a badge screen, a message when a badge is earned, a count next to each habit, and a setting to switch all of that off. See its README.

Hardly anyone looks at them, most people who find the setting switch them off, and they are in the way of the redesign. We have decided to drop badges. Please remove the feature from the app.

- Remove it completely: the badge screen and the way to it, the message, the count in the list, the "Show badges" setting, the badge model and its rules, and whatever exists only because of badges. Nothing about badges should remain in the code, the tests or the README.
- Everything else stays exactly as it is: habits, ticking off, streaks, removing, the first day of the week, the banner for unreadable data.
- People update the app and keep their data. What an older version stored still contains badge information, per habit and in the settings. It must load without complaint, with all habits and their history intact, and the next save should no longer write the badge information.
- The stored format has a version number. Decide what to do with it and say why in a short note in the README.
- Tests that are only about badges go. Tests that are about something else and mention badges on the way are adjusted, not deleted. Add a test for loading data stored by the current version.

`flutter test` must pass when you are done.
