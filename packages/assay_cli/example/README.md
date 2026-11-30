# Example

The program `assay` judges a small Dart program, `my_app`, whose entry point is `bin/my_app.dart`:

```dart
import 'dart:io';

import 'package:my_app/my_app.dart';

void main() {
  final settings = Settings.parse('{"theme": "dark"}');
  stdout.writeln('Theme: ${settings.theme}');
}
```

## 1. Install the program and adopt a preset

```sh
dart pub global activate assay_cli   # once per machine
dart pub add dev:assay_lints         # flutter pub add dev:assay_lints in a Flutter project
assay init
```

```text
+--------------------------------------------------------------------------------------------------+
| assay init                                                                                       |
+--------------------------------------------------------------------------------------------------+

+- Files --------------------------------------------------------------------------------- 1 file -+
| analysis_options.yaml  created                                                                   |
| +  Its `include:` names `package:assay_lints/recommended.yaml`: the project adopts the preset    |
|    recommended.                                                                                  |
+--------------------------------------------------------------------------------------------------+

+--------------------------------------------------------------------------------------------------+
| ok 1 file changed.                                                                               |
+--------------------------------------------------------------------------------------------------+
To judge an AI agent's changes at the end of each turn, install the agent plugin of assay: it is
separate from this program.
```

## 2. Judge the project

With `lib/settings.dart`:

```dart
import 'dart:convert';

/// The settings a user chose, read from JSON.
class Settings {
  /// Reads the settings from [source].
  Settings.parse(String source) {
    final json = jsonDecode(source) as Map<String, Object?>;
    theme = json['theme']! as String;
  }

  /// The name of the theme.
  late String theme;
}
```

`assay check`, which exits with 1:

```text
+- assay check ------------------------------------------------------------------------------------+
| Preset  recommended                                                                              |
| Rules   108                                                                                      |
| Files   3                                                                                        |
+--------------------------------------------------------------------------------------------------+

+- Violations ----------------------------------------------------------------------- 2 in 1 file -+
|    Line   Rule                      Tier                                                         |
|    -----------------------------------------                                                     |
| lib/settings.dart  2 violations                                                                  |
| x  8:26   avoid_non_null_assertion  blocking                                                     |
| !  12:15  avoid_late                advisory                                                     |
+--------------------------------------------------------------------------------------------------+

+- Rules ------------------------------------------------------------------------------------------+
| Rule                      Tier      Count                                                        |
| -----------------------------------------                                                        |
| avoid_non_null_assertion  blocking      1                                                        |
|   The '!' operator throws at run time when the value is null.                                    |
|   -> Handle the null case: test for null, or use '??', '?.' or a null-check pattern.             |
|                                                                                                  |
| avoid_late                advisory      1                                                        |
|   This 'late' variable has no initializer: nothing checks before run time that it is assigned    |
|   before it is read.                                                                             |
|   -> Give the variable its value where it is declared or in the constructor, or make it nullable |
|      and handle null where it is read.                                                           |
+--------------------------------------------------------------------------------------------------+

+- x FAIL -----------------------------------------------------------------------------------------+
| 1 blocking * 1 advisory * 1 of 3 files                                                           |
| -> Next: fix the blocking violations, then run `assay check` again.                              |
+--------------------------------------------------------------------------------------------------+
```

## 3. The gate in CI

`assay gate` judges the whole project, here with the GitHub reporter, which writes each violation as an annotation of the pull request:

```sh
assay gate --reporter github
```

```text
::error file=lib/settings.dart,line=8,col=26,title=avoid_non_null_assertion::The '!' operator throws at run time when the value is null.%0AHandle the null case: test for null, or use '??', '?.' or a null-check pattern.
::notice file=lib/settings.dart,line=12,col=15,title=avoid_late::This 'late' variable has no initializer: nothing checks before run time that it is assigned before it is read.%0AGive the variable its value where it is declared or in the constructor, or make it nullable and handle null where it is read.
x FAIL  1 blocking * 1 advisory * 1 of 3 files
```

It exits with 1, which fails the job. See [GitHub Actions](https://assay-docs.vercel.app/ci/github-actions/) for a whole workflow.

## 4. Fixed

```dart
import 'dart:convert';

/// The settings a user chose, read from JSON.
class Settings {
  /// Reads the settings from [source]; a theme it does not name is light.
  Settings.parse(String source)
    : theme = switch (jsonDecode(source)) {
        {'theme': final String theme} => theme,
        _ => 'light',
      };

  /// The name of the theme.
  final String theme;
}
```

`assay gate`, which exits with 0:

```text
+- assay gate -------------------------------------------------------------------------------------+
| Preset  recommended                                                                              |
| Rules   108                                                                                      |
| Files   3 in the whole project                                                                   |
+--------------------------------------------------------------------------------------------------+

+- ok PASS ----------------------------------------------------------------------------------------+
| 0 blocking * 0 advisory * 0 of 3 files                                                           |
| Files that no change touched are judged only here, in the project judgement: the gate on a       |
| change judges the changed files.                                                                 |
+--------------------------------------------------------------------------------------------------+

Full report: .dart_tool/assay/reports/gate-project.txt
```

See [CLI commands](https://assay-docs.vercel.app/commands/) for every command.
