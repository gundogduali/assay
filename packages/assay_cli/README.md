<p align="center">
  <img src="https://assay-docs.vercel.app/assay-wordmark.svg" height="64" alt="assay">
</p>

<p align="center">
  <a href="https://assay-docs.vercel.app/commands/"><img src="https://img.shields.io/badge/docs-commands-6d5cf0.svg" alt="Documentation"></a>
  <a href="https://dart.dev"><img src="https://img.shields.io/badge/dart-3.11%2B-0175c2.svg?logo=dart" alt="Dart 3.11 or later"></a>
  <a href="https://opensource.org/licenses/MIT"><img src="https://img.shields.io/badge/license-MIT-purple.svg" alt="License: MIT"></a>
</p>

---

The command-line program of assay. It judges a Dart or Flutter project with assay's rules outside the editor, and holds a change to the gate: in CI, on the files a change touched, or at the end of an AI coding agent's turn.

**Learn more at [assay-docs.vercel.app](https://assay-docs.vercel.app)!**

## Getting started

Setting assay up takes one development dependency, one line in `analysis_options.yaml` and this program installed once per machine.

**1. Add [`assay_lints`](https://github.com/gundogduali/assay/tree/main/packages/assay_lints)**, which holds the three presets and nothing else:

```sh
dart pub add dev:assay_lints
# in a project that uses Flutter
flutter pub add dev:assay_lints
```

**2. Install the program**, once per machine:

```sh
dart pub global activate assay_cli
```

That installs the command `assay` in the pub cache's `bin` directory: `~/.pub-cache/bin` on macOS and Linux, `%LOCALAPPDATA%\Pub\Cache\bin` on Windows. Where that directory is not on the PATH, `dart pub global run assay_cli:assay <command>` is the same program.

**3. Include a preset**, from the package root, the directory that holds `pubspec.yaml`:

```sh
assay init                       # adopt recommended, or keep the preset adopted
assay init --preset strict       # adopt strict instead
```

`init` writes the one line the project needs at the top of `analysis_options.yaml`, `include: package:assay_lints/recommended.yaml`, and keeps everything else in the file. From then on the violations show in the editor and in `dart analyze`.

**4. Judge the project:**

```sh
dart pub get     # or flutter pub get
assay check
```

The program reads the preset from the project's own `assay_lints`, so fetch the dependencies first. A project never adds `assay` or `assay_cli` to its pubspec, and never writes a `plugins:` entry for assay: the preset carries it.

> [!IMPORTANT]
> Until assay is published, do not run `assay init` in a real project, and do not include `package:assay_lints/<preset>.yaml`: both name the plugin by a version pub.dev does not hold yet, and the project gets no assay results at all. Adopt assay from a checkout of the [repository](https://github.com/gundogduali/assay) instead, by absolute path:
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
> and install the program from the same checkout: `dart pub global activate` with its `--source path` option and the directory `packages/assay_cli` of the checkout. The program reports such a preset as `recommended (development variant)`.

[Getting started](https://assay-docs.vercel.app/getting-started/) covers each step, and [Adopting assay in an existing project](https://assay-docs.vercel.app/guides/existing-project/) a project that already has violations.

## Commands

| Command | What it does |
|---|---|
| [`check`](https://assay-docs.vercel.app/commands/check/) | Judges the project, or the given paths, with assay's rules. |
| [`gate`](https://assay-docs.vercel.app/commands/gate/) | The gate: the whole project against the baseline, for CI, or with `--scope changed` the changed files of a change, with assay's rules, the SDK lints and the compiler. |
| [`mark`](https://assay-docs.vercel.app/commands/mark/) | Writes the state of the project before a piece of work, for a later `gate --since`. |
| [`init`](https://assay-docs.vercel.app/commands/init/) | Adopts a preset. |
| [`config`](https://assay-docs.vercel.app/commands/config/) | Prints the configuration in effect, and with `--verbose` where each value came from. |
| [`baseline`](https://assay-docs.vercel.app/commands/baseline/) | Shows and maintains the record of the violations a project already had. |
| [`fix`](https://assay-docs.vercel.app/commands/fix/) | Applies every available fix; `--dry-run` prints the edits. |
| [`metrics`](https://assay-docs.vercel.app/commands/metrics/) | The metric report, with the code lines of each file, the duplicated code and, given a coverage report, the line coverage. |
| [`trend`](https://assay-docs.vercel.app/commands/trend/) | How the snapshots that `--snapshot` wrote moved, in the console or as an HTML page. |
| [`cross-file`](https://assay-docs.vercel.app/commands/cross-file/) | The checks across files: unused code, unused files, unused localization entries, unnecessary nullable parameters and duplicated code. |
| [`assets`](https://assay-docs.vercel.app/commands/assets/) | The checks of the declared assets: unused, oversized, and missing resolution variants. |
| [`project-files`](https://assay-docs.vercel.app/commands/project-files/) | The checks of security in the files an app ships or is built with: the pubspec and the declared assets, the Android manifest and the `Info.plist`. |
| [`version`](https://assay-docs.vercel.app/commands/version/) | The version of the program. |

The `--help` of each command lists every option it has.

## The gate of a change

```sh
assay gate --scope changed                          # what differs from the commit checked out
assay gate --scope changed --base=main              # the change since a commit
assay mark --out .dart_tool/assay/mark.json         # before a piece of work
assay gate --scope changed --since=.dart_tool/assay/mark.json   # after it
```

It fails on a blocking violation in a changed file, on a changed file that does not compile, on entries the change added to the baseline, and on a configuration error. Advisory violations, new suppressions and configuration changes are reported and fail nothing; a project that sets `assay.gate.fail_on_advisory: true` makes an advisory violation fail the gate where a blocking one would. See [The two judgements](https://assay-docs.vercel.app/two-judgements/).

## In CI

`assay gate` judges the whole project against the baseline: a violation the baseline knows does not fail it, a new blocking violation and a file that does not compile do. Resolve the project's dependencies first, and install the program at the version of the project's `assay_lints`:

```sh
dart pub get     # or flutter pub get
ASSAY_VERSION=$(sed -n '/^  assay_lints:$/,/^  [a-z]/s/^    version: "\(.*\)"$/\1/p' pubspec.lock)
dart pub global activate assay_cli "$ASSAY_VERSION"
export PATH="$PATH:${PUB_CACHE:-$HOME/.pub-cache}/bin"
assay gate --reporter console --reporter github
```

`--reporter github` writes workflow annotations of GitHub Actions, `--reporter sarif:<file>` a SARIF file for code scanning, `--reporter gitlab:<file>` a code quality report of GitLab, and `--reporter markdown:<file>` a summary for a step or a pull request comment.

A project that already has violations records them once, and commits `assay_baseline.json`:

```sh
assay baseline update --add
```

The gate can also fail on line coverage and on duplicated code, and record a snapshot of each run for `assay trend`. [CI integrations](https://assay-docs.vercel.app/ci/) has a pipeline for [GitHub Actions](https://assay-docs.vercel.app/ci/github-actions/), [GitLab CI](https://assay-docs.vercel.app/ci/gitlab-ci/) and [other CI systems](https://assay-docs.vercel.app/ci/other/).

## Output formats and exit codes

`check`, `gate`, `metrics`, `cross-file`, `assets` and `project-files` take `--reporter <name>[:<file>]`, repeatable: `console` by default, and `json`, `sarif`, `gitlab`, `github` and `markdown`, or for `metrics` `json` and `html`. `trend` takes `console` and `html`.

`check` and `gate` exit with 0 when they pass, 1 when they fail, 2 on a configuration or usage error and 3 when assay could not run. `cross-file`, `assets` and `project-files` are advisory and exit with 0 whatever they find.

## AI coding agents

The agent plugin [`assay-agent`](https://github.com/gundogduali/assay/tree/main/plugins/assay-agent), for Claude Code and Codex, holds an AI coding agent to the gate at the end of each turn: while the gate fails, the agent is told what fails and works on. It is installed in the agent, and runs this program. See [The agent gate](https://assay-docs.vercel.app/gate-and-agents/).

## Dart versions

Dart 3.11 or later.

## Versions

`assay_lints`, `assay` and `assay_cli` are released together under one version number. See [Managing versions](https://assay-docs.vercel.app/versions/).

## License

[MIT](https://github.com/gundogduali/assay/blob/main/packages/assay_cli/LICENSE).
