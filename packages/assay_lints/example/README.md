# Example

A small Dart program, `my_app`, adopts the preset `recommended` of assay.

## 1. Add the package

```sh
dart pub add dev:assay_lints
# in a project that uses Flutter
flutter pub add dev:assay_lints
```

## 2. Include a preset

The whole of `analysis_options.yaml`:

```yaml
include: package:assay_lints/recommended.yaml
```

The preset names assay's analyzer plugin, which the analysis server fetches by itself. `assay init`, of the program [`assay_cli`](https://pub.dev/packages/assay_cli), writes this line for you.

## 3. See the violations

`lib/settings.dart`:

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

The editor shows two of assay's rules at once, and so does `dart analyze`:

```text
Analyzing my_app...

warning - lib/settings.dart:8:26 - The '!' operator throws at run time when the value is null. Handle the null case: test for null, or use '??', '?.' or a null-check pattern. - avoid_non_null_assertion
   info - lib/settings.dart:12:15 - This 'late' variable has no initializer: nothing checks before run time that it is assigned before it is read. Give the variable its value where it is declared or in the constructor, or make it nullable and handle null where it is read. - avoid_late

2 issues found.
```

`avoid_non_null_assertion` is a blocking rule: the gate of `assay_cli` fails on it. `avoid_late` is advisory.

## 4. Fix them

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

## 5. Tune a rule

Under the `assay:` key of the same file:

```yaml
include: package:assay_lints/recommended.yaml

assay:
  rules:
    max_function_length: {max: 80}
    avoid_late: false
```

See [Configuration](https://assay-docs.vercel.app/configuration/) and [Presets](https://assay-docs.vercel.app/presets/).
