# Example

A project never adds `assay` to its pubspec. It adds [`assay_lints`](https://pub.dev/packages/assay_lints) as a development dependency and includes one of its presets, which names this plugin at the same version:

```sh
dart pub add dev:assay_lints
```

```yaml
# analysis_options.yaml
include: package:assay_lints/recommended.yaml
```

The analysis server then fetches the plugin in a resolution of its own, apart from the project's dependencies, and its rules run in the editor and in `dart analyze`.

## What it reports

`lib/settings.dart` of a small program, `my_app`:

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

```text
Analyzing my_app...

warning - lib/settings.dart:8:26 - The '!' operator throws at run time when the value is null. Handle the null case: test for null, or use '??', '?.' or a null-check pattern. - avoid_non_null_assertion
   info - lib/settings.dart:12:15 - This 'late' variable has no initializer: nothing checks before run time that it is assigned before it is read. Give the variable its value where it is declared or in the constructor, or make it nullable and handle null where it is read. - avoid_late

2 issues found.
```

Each violation names the defect and how to fix it. `avoid_non_null_assertion` is blocking and `avoid_late` advisory; the gate of [`assay_cli`](https://pub.dev/packages/assay_cli) fails on a blocking violation only.

Fixed, the file passes:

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

```text
Analyzing my_app...
No issues found!
```

Every rule has a page of its own, with what it reports, why and an example: see [Rules and checks](https://assay-docs.vercel.app/rules-and-checks/).
