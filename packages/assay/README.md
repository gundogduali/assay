# assay

The rules of assay and its analyzer plugin: rules and metrics that hold
Dart and Flutter code to strict, measurable standards. Each rule is
blocking or advisory, and the same rule judges in the editor, in
`dart analyze` and in the command-line program.

A project does not add this package. It adopts a preset of the package
`assay_lints`, and the preset names this plugin at exactly its own
version; the analysis server fetches the plugin in a resolution of its
own, apart from the project's dependencies.

## Use

```sh
dart pub add dev:assay_lints
```

```yaml
# analysis_options.yaml
include: package:assay_lints/recommended.yaml
```

The project's own options file tunes a rule under the `assay:` key and
never writes a `plugins:` entry for assay; the preset carries it:

```yaml
include: package:assay_lints/recommended.yaml

assay:
  rules:
    max_function_length: {max: 80}
    no_magic_number: false
```

A suppression names a rule as `assay/<rule>`, with its reason on the line
above:

```dart
// The wire format fixes this value.
// ignore: assay/no_magic_number
const timeoutSeconds = 37;
```

The command-line program, `assay_cli`, carries this package and judges
with the same rules outside the editor: `dart pub global activate
assay_cli`. Its readme is the setup of all of assay: getting started,
`assay init`, the commands, the gate and the hooks of an agent, CI and
suppressions.
