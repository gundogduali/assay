<p align="center">
  <img src="https://assay-docs.vercel.app/assay-wordmark.svg" height="64" alt="assay">
</p>

<p align="center">
  <a href="https://assay-docs.vercel.app/rules-and-checks/"><img src="https://img.shields.io/badge/docs-rules-6d5cf0.svg" alt="Documentation"></a>
  <a href="https://dart.dev"><img src="https://img.shields.io/badge/dart-3.11%2B-0175c2.svg?logo=dart" alt="Dart 3.11 or later"></a>
  <a href="https://opensource.org/licenses/MIT"><img src="https://img.shields.io/badge/license-MIT-purple.svg" alt="License: MIT"></a>
</p>

---

**Deterministic checks for Dart and Flutter. Same code, same verdict, every time.**

More and more code is written by AI agents, and an agent can forget a rule or get one wrong. assay has no model in the loop: each rule is a static check of the code's syntax and types. It never forgets a rule and never guesses, so the same code gets the same verdict in the editor, in CI and at the end of every agent turn. The aim: make bad code and avoidable bugs rare, with checks you can read, run and trust.

The analyzer plugin of assay: the rules and metrics that hold Dart and Flutter code to strict, measurable standards, in the editor and in `dart analyze`.

Each rule is blocking or advisory: a blocking violation fails the gate, an advisory one does not, unless the project sets `assay.gate.fail_on_advisory`. The same rules judge in the editor, in `dart analyze` and in the command-line program [`assay_cli`](https://github.com/gundogduali/assay/tree/main/packages/assay_cli), which holds a change to the gate in CI and at the end of an AI coding agent's turn.

**Learn more at [assay-docs.vercel.app](https://assay-docs.vercel.app)!**

## Usage

A project does not add this package. It adopts a preset of [`assay_lints`](https://github.com/gundogduali/assay/tree/main/packages/assay_lints):

```sh
dart pub add dev:assay_lints
```

```yaml
# analysis_options.yaml
include: package:assay_lints/recommended.yaml
```

The preset names this plugin at exactly its own version, and the analysis server fetches the plugin in a resolution of its own, apart from the project's dependencies. The first start compiles the plugin, once per project directory. See [In the editor](https://assay-docs.vercel.app/editors/).

## Configuring rules

The project's own options file tunes a rule under the `assay:` key and never writes a `plugins:` entry for assay; the preset carries it:

```yaml
include: package:assay_lints/recommended.yaml

assay:
  rules:
    max_function_length: {max: 80}
    avoid_late: false
```

See [Configuring rules](https://assay-docs.vercel.app/configuration/rules/) and [Excluding code](https://assay-docs.vercel.app/configuration/excluding-code/).

## Fixes

49 rules have a fix, a mechanical source edit that removes one violation. The editor offers it as a quick fix at the violation, and `assay fix` applies every available one across the project. See [Fixes](https://assay-docs.vercel.app/fixes/).

## Suppressions

A suppression names a rule as `assay/<rule>`, with its reason in a plain `//` comment on the line above:

```dart
// Tests replace the clock; nothing else assigns it.
// ignore: assay/avoid_global_mutable_state
DateTime Function() clock = DateTime.now;
```

A suppression without its reason is a violation of the blocking rule `suppression_requires_justification`, which no suppression silences. See [Suppressions](https://assay-docs.vercel.app/suppressions/).

## Rules and metrics

- [Rules and checks](https://assay-docs.vercel.app/rules-and-checks/): every rule, with its tier, the presets it is in and a page of its own.
- [Security](https://assay-docs.vercel.app/security/): the ten rules that look for security flaws, each with a security class, so that code scanning lists its results as security alerts.
- [Metrics](https://assay-docs.vercel.app/metrics/): cyclomatic complexity, cognitive complexity, function length, nesting depth, parameter count, methods per class and file length.

## Dart versions

Dart 3.11 or later.

## License

[MIT](https://github.com/gundogduali/assay/blob/main/packages/assay/LICENSE).
