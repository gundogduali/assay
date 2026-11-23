# assay_cli

The command-line program of assay. It judges a Dart or Flutter project with
assay's rules outside the editor, and holds an AI coding agent to the gate
at the end of each turn: while the gate fails, the agent is told what fails
and works on.

## Install

Once per machine, by global activation:

```sh
dart pub global activate assay_cli
```

That installs the command `assay`, run from the project root. Where the
pub cache's `bin` directory is not on the PATH,
`dart pub global run assay_cli:assay <command>` is the same program. A
project does not add `assay_cli` as a dependency; it adds `assay_lints`,
whose preset brings the rules to the editor.

## Use

```sh
assay init                         # adopt the recommended preset
assay init --agent claude-code     # and wire the hooks of Claude Code
assay check                        # assay's rules on the whole project
assay gate                         # the gate on the whole project, for CI
assay baseline update --add        # record the violations a project has today
assay config                       # the configuration in effect
```

| Command | What it does |
|---|---|
| `check [paths…]` | Judges the project, or the given paths, with assay's rules. |
| `gate` | The gate, with assay's rules, the SDK lints and the compiler: the whole project against the baseline, or with `--scope changed` the files a session of an agent changed. |
| `init` | Adopts a preset (`--preset`), and with `--agent claude-code` writes the hooks. |
| `baseline status`, `baseline update` | Show and maintain the record of the violations a project already had. |
| `config` | Prints the configuration in effect; `--verbose` says where each value came from. |
| `metrics [paths…]` | The metric report. |
| `fix [paths…]` | Applies every available fix; `--dry-run` prints the edits. |
| `cross-file [checks…]`, `assets [checks…]` | The checks across files and the checks of the declared assets: advisory, they exit with 0 whatever they find. |

`check`, `gate`, `metrics`, `cross-file` and `assets` take
`--reporter <name>[:<file>]`, repeatable: `console` by default, and
`json`, `sarif`, `gitlab`, `github`, or for `metrics` `json` and `html`. `check` and `gate` exit with 0 when they pass, 1 when they
fail, 2 on a configuration or usage error and 3 when assay could not run.

In CI, resolve the project's dependencies first, since the program reads
the preset from the project's `assay_lints`, and install the program at
that version, since the three packages share one version number:

```sh
dart pub get                                   # or flutter pub get
dart pub global activate assay_cli 0.1.0-dev   # the project's assay_lints version
export PATH="$PATH:$HOME/.pub-cache/bin"
assay gate --reporter github
```
