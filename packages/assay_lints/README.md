# assay_lints

The presets of assay: the options files a Dart or Flutter project includes
to adopt assay's rules. The package holds three options files and nothing
else. It has no Dart code and depends on no package, so adding it cannot
make a project's dependency resolution fail over another package.

| Preset | What it switches on |
|---|---|
| `core` | The blocking rules of assay only, but those whose false positives are not yet measured. |
| `recommended` | Every rule of assay but the thirteen that wait in strict, with moderate limits, and a chosen set of SDK lints. |
| `strict` | Every rule of assay with tight limits, more SDK lints and the strict language modes. |

## Install

Add the package as a development dependency:

```sh
dart pub add dev:assay_lints
# in a project that uses Flutter
flutter pub add dev:assay_lints
```

Then include one preset at the top of the project's `analysis_options.yaml`:

```yaml
include: package:assay_lints/recommended.yaml
```

That one line is all the project writes. The preset names assay's analyzer
plugin, `assay`, at exactly the version of this package, and the analysis
server fetches the plugin by itself: the project does not depend on it, and
its violations show in the editor and in `dart analyze`. Moving to another
preset is a change of one word.

The command-line program, with the gate of a change, is the package
`assay_cli`, installed once per machine with
`dart pub global activate assay_cli`. `assay init` from the project root
writes the `include:` line for you.

The setup of all of assay, with the program, the gate, CI and
suppressions, is in the readme of `assay_cli`. Until the
packages are published, a project adopts a preset from a checkout of the
repository instead, as that readme describes.

The three packages `assay_lints`, `assay` and `assay_cli` are released
together under one version number.
