# assay_cli

The command-line program of assay. It judges a Dart or Flutter project with
assay's rules outside the editor, and holds a change to the gate: in CI, on
the files a change touched, or since a mark taken before it.

This readme is the setup of all of assay: the presets of `assay_lints`, the
rules of `assay` and this program.

## Getting started

Adopting assay takes one development dependency, one line in
`analysis_options.yaml`, and this program installed once on the machine.

**1. Add `assay_lints`**, which holds the three presets and nothing else:
no Dart code and no dependency of its own, so adding it can never make the
project's `pub get` fail over another package.

```sh
dart pub add dev:assay_lints
# in a project that uses Flutter
flutter pub add dev:assay_lints
```

**2. Include a preset** at the top of the project's `analysis_options.yaml`:

```yaml
include: package:assay_lints/recommended.yaml
```

That one line is all the project writes. The preset names the analyzer
plugin, the package `assay`, at exactly the version of `assay_lints`, and the
analysis server fetches the plugin by itself, apart from the project's
dependencies. From then on the violations show in the editor and in
`dart analyze`. The first start compiles the plugin, about 12 seconds once
per project directory. The presets are `core` (blocking rules only),
`recommended` and `strict`; moving to another is a change of one word.

**3. Install the program**, once per machine, by global activation:

```sh
dart pub global activate assay_cli
```

That installs the command `assay`. Run it from the package root, the
directory that holds `pubspec.yaml`, once the project's dependencies are
fetched: the program reads the preset from the project's own `assay_lints`.

```sh
dart pub get     # or flutter pub get
assay check
```

`dart pub global activate` puts the command in the pub cache's `bin`
directory: `~/.pub-cache/bin` on macOS and Linux,
`%LOCALAPPDATA%\Pub\Cache\bin` on Windows. Where that directory is not on
the PATH, `dart pub global run assay_cli:assay <command>` is the same
program. To put it on the PATH on macOS or Linux, add this line to
`~/.zshrc` or `~/.bashrc` and open a new terminal:

```sh
export PATH="$PATH:$HOME/.pub-cache/bin"
```

A project never adds `assay` or `assay_cli` to its pubspec, never writes a
`plugins:` entry for assay (the preset carries it), and tunes a rule under
the `assay:` key of its options file.

## `assay init`

`assay init` writes the `include:` line for you:

```sh
assay init                               # adopt recommended, or keep the preset adopted
assay init --preset strict               # adopt strict instead
```

Without `--preset`, `init` keeps a preset of assay that the options file
includes already, and adopts `recommended` where it includes none. It edits
an existing options file in place, keeps everything else
in it, and a second run changes nothing.

**Until the packages are published, do not run `assay init` in a real
project, and do not include `package:assay_lints/<preset>.yaml`.** Both name
the plugin by a version on the package repository, which holds none yet:
the analysis server then tries to fetch the plugin, fails, and the project
gets no assay results at all. Adopt assay from a checkout of its repository
instead, by absolute path, and write the include by hand:

```yaml
# pubspec.yaml
dev_dependencies:
  assay_lints:
    path: /absolute/path/to/assay/packages/assay_lints
```

```yaml
# analysis_options.yaml, first line
include: /absolute/path/to/assay/development_variants/recommended.yaml
```

A development variant is the preset with the plugin loaded from the
checkout instead of by version; the program reports it as
`recommended (development variant)`. Install the program from the same
checkout, by path: `dart pub global activate` with its `--source path`
option and the directory `packages/assay_cli` of the checkout.

## The commands

| Command | What it does |
|---|---|
| `check [paths…]` | Judges the project, or the given paths, with assay's rules. `--no-baseline` shows every violation. |
| `gate` | The gate, with assay's rules, the SDK lints and the compiler: the whole project against the baseline, for CI, or with `--scope changed` the changed files; the cross-file and the project-file checks beside them, advisory; `--coverage <lcov file>` judges the gate conditions on coverage, `--duplication` those on duplicated code; `--snapshot <file or directory>` records the judgement of the whole project as one line of JSON, and `--compare-with <file or directory>` adds to the Markdown summary how the project moved since the snapshot of the change's base there, or the latest. |
| `mark --out <file>` | Writes the state of the project now to a file, for a later `gate --since`; `--cross-file` keeps the results of the cross-file and project-file checks that stand. |
| `init` | Adopts a preset (`--preset`). |
| `baseline status`, `baseline update` | Show and maintain the record of the violations a project already had; `baseline update --add` records every violation that is not in it. |
| `config` | Prints the configuration in effect; `--verbose` says where each value came from. |
| `metrics [paths…]` | The metric report, with the code lines of each file and the duplicated code under `lib/`; `--coverage <lcov file>` adds the line coverage that a test run wrote; `--snapshot <file or directory>` records the aggregates of the whole project as one line of JSON. |
| `trend <file or directory…>` | How the snapshots that `--snapshot` wrote moved: one point for each commit, with the gate's verdict, the violations, the baseline, the shares and the values over each limit, and the events between the points, such as a preset that changed, a baseline that grew or a gate that failed where it passed. It needs no project and judges nothing. |
| `fix [paths…]` | Applies every available fix; `--dry-run` prints the edits. |
| `cross-file [checks…]` | The checks across files (`unused_code`, `unused_files`, `unused_l10n`, `unnecessary_nullable`, `duplicated_code`): advisory, it exits with 0 whatever it finds. |
| `assets [checks…]` | The checks of the declared assets: advisory, it exits with 0 whatever it finds. |
| `project-files [checks…]` | The checks of security in the files an app ships or is built with, which are no Dart source: the pubspec and the declared assets, the Android manifest and the `Info.plist` (`secret_in_shipped_file`, `cleartext_traffic_allowed`, `debuggable_app`, `app_backup_allowed`, `exported_component_without_permission`): advisory, it exits with 0 whatever it finds. |
| `version` | The version of the program; `--json` names it with the result schemas, the mark formats and the snapshot records it writes. |

`check`, `gate`, `metrics`, `cross-file`, `assets` and `project-files`
take `--reporter <name>[:<file>]`, repeatable: `console` by default, and
`json`, `sarif`, `gitlab`, `github`, `markdown`, or for `metrics` `json`
and `html`; `trend` takes `console` and `html`, a page that needs
nothing beside itself, with a chart of each series. `check` and `gate`
exit with 0 when they pass, 1 when they fail, 2 on a configuration or
usage error and 3 when assay could not run; `trend` exits with 0 when it
read a snapshot, 2 when it was given no path, a path that names nothing or
no snapshot to show, and 3 when a report file cannot be written. The
`--help` of each command lists every option it has.

## The gate of a change

`assay gate --scope changed` judges the changed files of a change, with
assay's rules, the SDK lints and the compiler. It fails on a blocking
violation in a changed file, on a changed file that does not compile, on
entries the change added to the baseline, and on a configuration error;
advisory violations, new suppressions, new coverage-ignore comments,
configuration changes and whole-project results, those of the cross-file
checks and of the project-file checks, which run at every judgement of a
change, are reported and fail nothing; with `--coverage` it
fails on a gate condition on coverage as well, and with `--duplication` on
one on duplicated code (see below). What the change is:

```sh
assay gate --scope changed                          # what differs from the commit checked out
assay gate --scope changed --base=main              # the change since a commit
assay mark --out .dart_tool/assay/mark.json         # before a piece of work
assay gate --scope changed --since=.dart_tool/assay/mark.json   # after it
```

A mark holds the commit that is checked out, the baseline and the options
files as they were, so that a gate `--since` it judges the baseline and the
configuration the change made, and a digest of each shipped file that git
ignores, so that a secret written into an ignored `.env` of a declared
asset directory is judged as a change; where `secret_in_shipped_file` is
off it keeps none. In a project with no git repository, `--since`
takes `--changes <file>` as well, the JSON list of the files changed since
the mark. `--full-report <path>` writes the full report there instead of
under `.dart_tool/assay/reports/`, and `--reporter json:<file>` the result
that a program reads.

## Judging an AI agent's changes

The agent plugin `assay-agent`, for Claude Code and Codex, holds an AI
coding agent to the gate at the end of each turn: while the gate fails, the
agent is told what fails and works on. It is installed apart, in the agent,
and runs this program; its readme, `plugins/assay-agent/README.md` in the
repository of assay, says how.

## In CI

`assay gate` judges the whole project with both engines against the
baseline: a violation the baseline knows does not fail it, a new blocking
violation and a file that does not compile do. Resolve the project's
dependencies first, and install the program at the version of the
project's `assay_lints`, since the three packages share one version number:

```sh
dart pub get     # or flutter pub get
ASSAY_VERSION=$(sed -n '/^  assay_lints:$/,/^  [a-z]/s/^    version: "\(.*\)"$/\1/p' pubspec.lock)
dart pub global activate assay_cli "$ASSAY_VERSION"
export PATH="$PATH:${PUB_CACHE:-$HOME/.pub-cache}/bin"
assay gate --reporter console --reporter github
```

`--reporter github` writes workflow annotations of GitHub Actions,
`--reporter sarif:<file>` a SARIF file for code scanning,
`--reporter gitlab:<file>` a code quality report of GitLab, and
`--reporter markdown:<file>` a summary in Markdown for the summary of a
step or a comment on a pull request: the verdict, the counts, the gate
conditions and the first 50 violations, in 60,000 characters at most. A
project that already has violations records them once, and commits
`assay_baseline.json`:

```sh
assay baseline update --add
```

A project can make the gate fail on its line coverage, by conditions under
`assay.gate.coverage`: `min_overall: 70` asks that 70% of all coverable lines
under `lib/` ran, `min_on_new_lines: 80` that 80% of the new coverable lines
of a change did, and a change of fewer new coverable lines than
`small_change` (20 unless written) is too small to be judged on them. No
preset writes one. The gate judges them only by a coverage report that the
project's tests wrote and that it is given; assay runs no test:

```sh
flutter test --coverage                     # writes coverage/lcov.info
assay gate --coverage=coverage/lcov.info    # the whole project: min_overall
```

A failed condition fails the gate. One that cannot be judged fails nothing
and says why: a report older than a file it counts, a small change, and for
the new lines the project judgement, which judges no change. Without
`--coverage` every condition is listed as not judged, so the gate at the end
of an agent's turn never fails on coverage. A file under `lib/` that no test
loaded counts as not run.

Conditions under `assay.gate.duplication` are ceilings on the duplicated code
that the cross-file check `duplicated_code` finds under `lib/`:
`max_overall: 5` asks that at most 5% of all its code lines are duplicated,
`max_on_new_lines: 3` that at most 3% of the new code lines of a change are,
and a change of fewer new code lines than `small_change` (20 unless written)
is too small to be judged on them. No preset writes one either. The gate
judges them only with `--duplication`, and runs the checks across files for
them on a change whatever the change holds; without it every one is listed
as not judged, so the gate at the end of an agent's turn never fails on
duplication either:

```sh
assay gate --duplication                    # the whole project: max_overall
```

### A pull request

A job for a pull request judges the change of its branch: the changed
files against the commit where the branch left its target, and the
conditions on the new lines. The commit of the target itself would count
every later commit of the target as part of the change. The checkout needs
the history of both branches (`fetch-depth: 0` on GitHub Actions):

```sh
flutter test --coverage
BASE=$(git merge-base HEAD "origin/$GITHUB_BASE_REF")   # on GitLab: $CI_MERGE_REQUEST_DIFF_BASE_SHA
assay gate --scope changed --base="$BASE" --coverage=coverage/lcov.info --duplication --compare-with=assay-snapshots/ --reporter=console --reporter=github --reporter=markdown:"$GITHUB_STEP_SUMMARY"
```

A report file is written whole, so `markdown:"$GITHUB_STEP_SUMMARY"` takes
the place of what the same step wrote to its summary before; the step that
runs the gate writes nothing else there.

`--compare-with` names the snapshots that the job of the target branch
wrote with `--snapshot`, a file or a directory of them, kept as below, and
the summary says how the project moved since the snapshot of the base,
or the latest where there is none of it: the baseline, the line coverage
and the duplicated code of the whole project then and now, and what
changed in between, such as the rules that are on or a gate condition that
went from passed to failed. What the snapshots hold never changes the
verdict: those of another package, as before a rename, of a newer version
or that cannot be read are passed by, and where no snapshot of the
package is there yet, the summary says so and the gate judges as it does
without the option.

### History

assay keeps no history of its own: `--snapshot` writes one record a run,
and `assay trend` reads them. The job of the target branch records the
gate and the metrics in a directory that the CI keeps from one run to the
next, and writes how they moved as a page:

```sh
assay gate --coverage=coverage/lcov.info --duplication --snapshot=assay-snapshots/ --reporter=console --reporter=github
assay metrics --coverage=coverage/lcov.info --snapshot=assay-snapshots/
assay trend assay-snapshots/ --reporter=console --reporter=html:build/assay-trend.html
```

Each record is a file of its own, named by the moment, the commit and the
command, so the directory only grows by new files. Run the steps after the
gate where it fails as well, so that a failed gate is recorded too. On
GitHub Actions the cache keeps the directory: a cache entry cannot change,
so each run on the target branch saves a new one, and a run restores the
newest entry whose key starts with `assay-snapshots-`, a pull request's run
that of its base branch. One run of a branch at a time restores and saves,
so that two runs do not restore one entry and save two, each without the
records of the other:

```yaml
gate:
  concurrency:
    group: assay-gate-${{ github.ref }}
  steps:
    # the checkout and the setup
    - uses: actions/cache/restore@v6
      with:
        path: assay-snapshots
        key: assay-snapshots-${{ github.run_id }}-${{ github.run_attempt }}
        restore-keys: assay-snapshots-
    # the tests, the gate, the metrics and the trend
    - if: ${{ !cancelled() && github.ref == 'refs/heads/main' }}
      uses: actions/cache/save@v6
      with:
        path: assay-snapshots
        key: assay-snapshots-${{ github.run_id }}-${{ github.run_attempt }}
```

GitHub removes a cache entry that no run has read for seven days, and the
snapshots with it. An artifact that each run downloads and uploads again
keeps them for the retention period after the last run, 90 days unless
set otherwise, and a branch that holds the records alone keeps them as long
as the branch, given the right to push; on GitLab a merge request's job
cannot read the cache of a protected branch, and takes the artifact of the
target branch's job through the jobs API. Add `/assay-snapshots/` to
`.gitignore`, so that the gate of a change does not count the records among
the files of the change.

## Suppressions

A suppression is the analyzer's own comment. It names a rule of assay as
`assay/<rule>` or by the rule's name alone, and it always needs its reason
in a plain `//` comment on the line directly above it:

```dart
// The protocol defines this timeout; it is not a tuning value.
// ignore: assay/no_magic_number
const timeoutSeconds = 37;

// This file mirrors an untyped JavaScript API, so its values are dynamic.
// ignore_for_file: avoid_dynamic
```

A suppression without that line is a violation of the blocking rule
`suppression_requires_justification`, which no suppression silences. The
gate lists every suppression the change added.

A coverage-ignore comment (`// coverage:ignore-line`, `-start`, `-end` or
`-file`) takes lines out of the line coverage, as the `coverage` package
honours it. The gate lists every one the change added, in any changed Dart
file, by the same comparison with the state before the change; they fail
nothing.
