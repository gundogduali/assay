<p align="center">
  <img src="https://assay-docs.vercel.app/assay-wordmark.svg" height="64" alt="assay">
</p>

<p align="center">
  <a href="https://assay-docs.vercel.app"><img src="https://img.shields.io/badge/docs-assay--docs.vercel.app-6d5cf0.svg" alt="Documentation"></a>
  <a href="https://assay-docs.vercel.app/presets/"><img src="https://img.shields.io/badge/style-assay%20strict-6d5cf0.svg" alt="Style: assay strict"></a>
  <a href="https://dart.dev"><img src="https://img.shields.io/badge/dart-3.11%2B-0175c2.svg?logo=dart" alt="Dart 3.11 or later"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-purple.svg" alt="License: MIT"></a>
</p>

---

Dart and Flutter code held to strict, measurable standards: rules, metrics and checks, and a gate for CI and for AI coding agents.

| Package | What it is |
|---|---|
| [assay_lints](packages/assay_lints) | The presets `core`, `recommended` and `strict`: the one package a project adds. |
| [assay](packages/assay) | The analyzer plugin: the rules and metrics, in the editor and in `dart analyze`. |
| [assay_cli](packages/assay_cli) | The command-line program `assay`: the gate, reports, metrics, fixes and trends. |
| [assay-agent](plugins/assay-agent) | The agent plugin for Claude Code and Codex: the gate at the end of each turn. |

## Overview

assay brings 147 rules, ten of them for security, seven metrics, five cross-file checks, three asset checks and five project-file checks. The same rules judge your code in the editor, in `dart analyze`, in CI and at the end of every turn of an AI coding agent. Setting it up takes one development dependency, one line in `analysis_options.yaml` and one program installed per machine.

- **[Rules](https://assay-docs.vercel.app/rules-and-checks/)**: each rule is blocking or advisory. A blocking violation fails the gate; an advisory one does not, unless the project sets `assay.gate.fail_on_advisory`.
- **[Fixes](https://assay-docs.vercel.app/fixes/)**: 47 rules have a fix. The editor offers it at the violation, and `assay fix` applies every available one across the project.
- **[Metrics](https://assay-docs.vercel.app/metrics/)**: cyclomatic complexity, cognitive complexity, function length, nesting depth, parameter count, methods per class and file length. Six have a limit rule, and `assay metrics` lists every value.
- **[Cross-file](https://assay-docs.vercel.app/cross-file-checks/), [asset](https://assay-docs.vercel.app/asset-checks/) and [project-file](https://assay-docs.vercel.app/project-file-checks/) checks**: advisory whole-project checks, among them unused code and files, [duplicated code](https://assay-docs.vercel.app/duplication/), unused or oversized assets, and secrets in the files an app ships.
- **[The gate](https://assay-docs.vercel.app/commands/gate/)**: `assay gate` judges the whole project, or the changed files of a change, with assay's rules, the SDK lints and the compiler: pass or fail.
- **[The baseline](https://assay-docs.vercel.app/baseline/)**: records the violations a project already has, so that the gate in CI fails only on new ones while you work off the old ones.
- **[CI output formats](https://assay-docs.vercel.app/ci/)**: GitHub annotations, SARIF for code scanning, a GitLab code quality report and a summary in Markdown.
- **[Snapshots and trends](https://assay-docs.vercel.app/history/)**: a run can write a snapshot of what it judged, and `assay trend` shows how the project moved, in the console or as an HTML page.
- **[AI coding agents](https://assay-docs.vercel.app/gate-and-agents/)**: the agent plugin runs the gate at the end of each turn of Claude Code or Codex. While the gate fails, the agent is told what fails, and works on.

## Quick start

```sh
dart pub add dev:assay_lints          # flutter pub add dev:assay_lints in a Flutter project
dart pub global activate assay_cli    # the program, once per machine
assay init                            # includes the preset recommended
assay check
```

> [!IMPORTANT]
> Until assay is published, do not run `assay init` in a real project, and do not include `package:assay_lints/<preset>.yaml`: both name the plugin by a version pub.dev does not hold yet, and the project gets no assay results at all. Adopt assay from a checkout of this repository instead, by absolute path:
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
>
> and install the program with `dart pub global activate --source path /absolute/path/to/assay/packages/assay_cli`.

[Getting started](https://assay-docs.vercel.app/getting-started/) walks through each step.

## Documentation

The documentation is at **[assay-docs.vercel.app](https://assay-docs.vercel.app)**.

- [Getting started](https://assay-docs.vercel.app/getting-started/) and [Adopting assay in an existing project](https://assay-docs.vercel.app/guides/existing-project/)
- [Presets](https://assay-docs.vercel.app/presets/) and [Configuration](https://assay-docs.vercel.app/configuration/)
- [Rules and checks](https://assay-docs.vercel.app/rules-and-checks/), with a page for every rule
- [CLI commands](https://assay-docs.vercel.app/commands/)
- [CI integrations](https://assay-docs.vercel.app/ci/): GitHub Actions, GitLab CI and other CI systems
- [The agent gate](https://assay-docs.vercel.app/gate-and-agents/): Claude Code and Codex
- [Suppressions](https://assay-docs.vercel.app/suppressions/)

## Repository

| Directory | What it holds |
|---|---|
| `packages/` | The three packages: `assay_lints`, `assay` and `assay_cli`. |
| `plugins/assay-agent/` | The agent plugin for Claude Code and Codex. |
| `development_variants/` | The presets with the plugin loaded from this checkout instead of by version. |
| `corpus/` | The labelled collection of AI-written Dart and Flutter code that every rule is measured against before it ships. |
| `tool/` | The leg, the release checks and the corpus harness. |

The repository is a pub workspace: `dart pub get` at the root resolves every package. `dart tool/leg.dart` runs what CI runs on one Dart SDK: the formatting, the analysis, assay's own source judged with its own strict preset, the tests of every package, the end-to-end tests, the validation of the corpus and the release checks.

## Versions

`assay_lints`, `assay` and `assay_cli` are released together under one version number, so the presets, the plugin and the program of one version always match. See [Managing versions](https://assay-docs.vercel.app/versions/).

## License

assay is released under the [MIT License](LICENSE).
