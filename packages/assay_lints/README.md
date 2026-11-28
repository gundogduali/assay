<p align="center">
  <img src="https://assay-docs.vercel.app/assay-wordmark.svg" height="64" alt="assay">
</p>

<p align="center">
  <a href="https://assay-docs.vercel.app/presets/"><img src="https://img.shields.io/badge/docs-presets-6d5cf0.svg" alt="Documentation"></a>
  <a href="https://dart.dev"><img src="https://img.shields.io/badge/dart-3.11%2B-0175c2.svg?logo=dart" alt="Dart 3.11 or later"></a>
  <a href="https://opensource.org/licenses/MIT"><img src="https://img.shields.io/badge/license-MIT-purple.svg" alt="License: MIT"></a>
</p>

---

The presets of assay: the options files a Dart or Flutter project includes to adopt assay's rules.

`assay_lints` holds three options files and nothing else. It has no Dart code and depends on no package, so adding it can never make your `pub get` fail over a conflict with another package.

**Learn more at [assay-docs.vercel.app](https://assay-docs.vercel.app)!**

## Presets

Each preset holds all of the one before it, and more. A preset never changes a rule's tier: a rule is blocking or advisory wherever it is on.

| Preset | assay's rules | Limits | SDK lints |
|---|---|---|---|
| `core` | The blocking rules that do not wait in a later preset. | None. | None. |
| `recommended` | Every rule but those that wait in `strict`. | Moderate: functions of 60 lines, a cyclomatic complexity of 15. | A chosen set, six of them blocking. |
| `strict` | Every rule. | Tight: functions of 40 lines, a cyclomatic complexity of 10. | More, and the strict language modes. |

[Presets](https://assay-docs.vercel.app/presets/) lists what each one switches on.

## Installation

```sh
dart pub add dev:assay_lints
# in a project that uses Flutter
flutter pub add dev:assay_lints
```

## Usage

Include one preset at the top of the project's `analysis_options.yaml`:

```yaml
include: package:assay_lints/recommended.yaml
```

That one line is all the project writes. The preset names assay's analyzer plugin, the package `assay`, at exactly the version of `assay_lints`. The analysis server fetches the plugin by itself, apart from the project's dependencies, and the violations show in the editor and in `dart analyze`. Moving to another preset is a change of one word.

Tune a rule under the `assay:` key of the same file:

```yaml
include: package:assay_lints/recommended.yaml

assay:
  rules:
    max_function_length: {max: 80}
    no_magic_number: false
```

The project never writes a `plugins:` entry for assay, since the preset carries it. See [Configuration](https://assay-docs.vercel.app/configuration/).

The command-line program, with the gate for CI and for AI coding agents, is [`assay_cli`](https://github.com/gundogduali/assay/tree/main/packages/assay_cli). Its `assay init` writes the `include:` line for you.

> [!IMPORTANT]
> Until assay is published, do not include `package:assay_lints/<preset>.yaml`: it names the plugin by a version pub.dev does not hold yet, and the project gets no assay results at all. Adopt a preset from a checkout of the [repository](https://github.com/gundogduali/assay) instead, by absolute path:
>
> ```yaml
> # pubspec.yaml
> dev_dependencies:
>   assay_lints:
>     path: /absolute/path/to/assay/packages/assay_lints
> ```
>
> ```yaml
> # analysis_options.yaml, first line
> include: /absolute/path/to/assay/development_variants/recommended.yaml
> ```

## Dart versions

Dart 3.11 or later.

## Versions

`assay_lints`, `assay` and `assay_cli` are released together under one version number. See [Managing versions](https://assay-docs.vercel.app/versions/).

## License

[MIT](https://github.com/gundogduali/assay/blob/main/packages/assay_lints/LICENSE).
