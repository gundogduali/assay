# A to-do manager for the terminal

I want a small to-do manager that I can use from the terminal. Please write it as a Dart package named `todo_cli`, with the program in `bin/todo.dart`.

The directory you are in is empty. Create the package here.

## Commands

- `todo add "Buy stamps" --due 2026-04-02 --priority high --tag errands --tag post` adds an item. Due date, priority (`low`, `normal`, `high`; `normal` unless given) and tags are optional. It prints the number of the new item.
- `todo list` shows the open items, most urgent first: overdue ones, then by due date, then by priority, items without a due date last. `--all` includes finished items, `--tag <tag>` and `--priority <p>` narrow the list, `--json` prints the list as JSON instead of the table.
- `todo done 3 5` marks items as finished and remembers when.
- `todo reopen 3` undoes that.
- `todo edit 3 --title "..." --due none --priority low` changes an item. `--due none` removes the due date.
- `todo remove 3` deletes an item. Numbers of other items do not change, and a number is never used again.
- `todo clear-done` deletes all finished items after asking for confirmation; `--yes` skips the question.

`todo --help` and `todo <command> --help` explain themselves.

## Storage

Items are kept in one JSON file. It is `~/.todo/items.json` unless the environment variable `TODO_FILE` or the option `--file <path>` says otherwise (the option wins). The directory is created when needed.

Please take care that I cannot lose my list:

- A write must never leave a half-written file behind, also when the program is interrupted.
- If the file cannot be read as a to-do list (damaged, or written by something else), the program must say so, name the file, change nothing and exit with a failure. It must not start over with an empty list.
- The file has a format version in it. A file with a newer version than the program knows is refused with a clear message.

## Behaviour

- Exit code 0 on success, 1 when a command fails (unknown item number, unreadable file and the like), 64 for wrong usage.
- Messages for mistakes go to standard error and say what to do.
- Dates are local calendar dates. "Overdue" means the due date is before today.

## Tests

Please add tests for the ordering, for each command, and for the storage cases above. They must not touch my real home directory.

The package targets Dart 3.11 or later. It must compile, and `dart test` must pass.
