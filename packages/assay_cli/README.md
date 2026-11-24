# assay_cli

The command-line program of assay. It judges a Dart or Flutter project with
assay's rules outside the editor, and holds an AI coding agent to the gate
at the end of each turn: while the gate fails, the agent is told what fails
and works on.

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
per project directory. The presets are `core` (the blocking rules only),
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

`assay init` writes the `include:` line for you, and with
`--agent claude-code` it also wires the hooks that hold Claude Code to the
gate:

```sh
assay init                               # adopt recommended, or keep the preset adopted
assay init --preset strict               # adopt strict instead
assay init --agent claude-code           # the same, and write the three hooks
assay init --agent claude-code --local   # the hooks into the settings of one person
```

Without `--preset`, `init` keeps a preset of assay that the options file
includes already, and adopts `recommended` where it includes none. It edits
an existing options file or settings file in place, keeps everything else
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
| `gate` | The gate, with assay's rules, the SDK lints and the compiler: the whole project against the baseline, for CI, or with `--scope changed` the files a session of an agent changed. |
| `init` | Adopts a preset (`--preset`), and with `--agent claude-code` writes the hooks (`--local` for the settings of one person). |
| `baseline status`, `baseline update` | Show and maintain the record of the violations a project already had; `baseline update --add` records every violation that is not in it. |
| `config` | Prints the configuration in effect; `--verbose` says where each value came from. |
| `metrics [paths…]` | The metric report. |
| `fix [paths…]` | Applies every available fix; `--dry-run` prints the edits. |
| `cross-file [checks…]` | The checks across files (`unused_code`, `unused_files`, `unused_l10n`, `unnecessary_nullable`): advisory, it exits with 0 whatever it finds. |
| `assets [checks…]` | The checks of the declared assets: advisory, it exits with 0 whatever it finds. |
| `session start`, `ledger record` | The hooks of an agent at session start and after each edit; `init` wires them. |

`check`, `gate`, `metrics`, `cross-file` and `assets` take
`--reporter <name>[:<file>]`, repeatable: `console` by default, and `json`,
`sarif`, `gitlab`, `github`, or for `metrics` `json` and `html`. `check` and
`gate` exit with 0 when they pass, 1 when they fail, 2 on a configuration or
usage error and 3 when assay could not run. The `--help` of each command
lists every option it has.

## The gate and the hooks of Claude Code

The gate is the pass-or-fail judgement of a change. At the end of each turn
of Claude Code, when the agent is about to hand control back, it judges
every file the session changed, with assay's rules, the SDK lints and the
compiler. It fails on a blocking violation in a changed file, on a changed
file that does not compile, on entries the change added to the baseline,
and on a configuration error. While it fails, the agent cannot stop: it is
told what fails and works on. It is blocked once in a state; when it stops
again without changing anything, it is let go and the person is told that
the gate still fails. Advisory violations, new suppressions, configuration
changes and the dead code the change left behind in other files never fail
it: on a passing gate they are handed over once in a session.

`assay init --agent claude-code` writes three hooks into
`.claude/settings.json` (with `--local`, into `.claude/settings.local.json`):

```json
{
  "hooks": {
    "SessionStart": [
      {
        "hooks": [
          {
            "type": "command",
            "command": "cd \"$CLAUDE_PROJECT_DIR\" && assay session start --agent claude-code"
          }
        ]
      }
    ],
    "PostToolUse": [
      {
        "matcher": "Edit|Write",
        "hooks": [
          {
            "type": "command",
            "command": "cd \"$CLAUDE_PROJECT_DIR\" && assay ledger record --agent claude-code"
          }
        ]
      }
    ],
    "Stop": [
      {
        "hooks": [
          {
            "type": "command",
            "command": "cd \"$CLAUDE_PROJECT_DIR\" && assay gate --agent claude-code"
          }
        ]
      }
    ]
  }
}
```

- **At session start**: notes the commit checked out, so that what the
  agent commits during the session is judged too, and runs the cross-file
  checks once, so that dead code that stands already is not handed to the
  agent later. It prints nothing.
- **After each edit**: records the touched file in the session ledger,
  which is what the gate goes by in a project with no git repository. It
  prints nothing.
- **At turn end**: the gate on the changed files of the session.

A hook runs with the PATH Claude Code was started with. Where the pub
cache's `bin` directory is not on it, write the three commands with
`dart pub global run assay_cli:assay` in the place of `assay`; `init` says
so when it notices. Give the turn-end hook no `timeout`, or one well above
300 seconds. What assay keeps of a session is under `.dart_tool/assay/`.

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
`--reporter sarif:<file>` a SARIF file for code scanning, and
`--reporter gitlab:<file>` a code quality report of GitLab. A project that
already has violations records them once, outside an agent's session, and
commits `assay_baseline.json`:

```sh
assay baseline update --add
```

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
