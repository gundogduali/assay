# assay-agent

The agent plugin of assay for Claude Code. At the end of each turn it runs
the gate of assay on the Dart files the session changed and hands what it
finds back to the agent: while the gate fails, the agent is told what fails
and works on.

The plugin does not hold assay itself. It runs the program `assay` of the
package `assay_cli`, installed on the machine, and reads its JSON result;
the readme of `assay_cli` is the setup of assay in a project.

## What it does

The plugin has three hooks:

- **At session start** it takes a mark of the project with `assay mark`:
  the commit that is checked out, or that the project is in no git
  repository, the baseline and the options files, and the whole-project
  results that stand already: those of the cross-file checks and of the
  project-file checks. It prints nothing.
- **After each edit** (the tools Edit and Write) it records the touched file
  in the session's ledger, with what a Dart file held before the first
  touch. That ledger is what says what changed in a project with no git
  repository. It prints nothing.
- **At turn end** it runs `assay gate --scope changed --since <the mark>`
  and decides from the result:
  - The gate fails (a blocking violation in a changed file, a changed file
    that does not compile, entries the change added to the baseline, a
    configuration error): the turn is blocked, and the agent gets the
    message of what fails and how to fix it.
  - The change adds a suppression, justified or not: the turn is blocked as
    well, and the agent is told to fix what the suppression hides and to
    delete it, or to tell the person where the person asked for it.
  - The change adds a coverage-ignore comment (`// coverage:ignore-line`,
    `-start`, `-end` or `-file`): the turn is blocked as well, although the
    gate judges no coverage at turn end, and the agent is told to cover
    what the comment hides with a test and to delete it, or to tell the
    person where the person asked for it.
  - The gate passes with something new (advisory violations, configuration
    changes, dead code the change left behind in other files, code the
    change copied, with the places of the other copies, and a secret or a
    weak setting of the platform the change wrote into a file the app ships
    or is built with): it is handed to the agent once in the session, and
    the turn ends.
  - The agent stops again without changing anything since it was blocked:
    it is let go, and the person is told that the gate still fails. This
    holds for a block on a suppression or a coverage-ignore comment too, so
    one that the person wants stays at the cost of one round.

The gate itself never fails on a suppression or a coverage-ignore comment:
a run of `assay gate` in CI or by hand is not held by them.

A result of the cross-file checks that stood when the session began is
never handed over. A region of duplicated code is handed over only where it
holds a line of code the session wrote: the region of a copy the session
made, and of a copy it wrote into, but never that of the copy it repeats,
nor a region of a file the session did not touch, also where the session
split a copy or copied a whole file and the region of the copy that stood
moved. The gate never fails on what the cross-file checks find.

The project-file checks judge the files of the app that are no Dart source:
the pubspec and the assets it declares, the Android manifest with its
network security configuration, and the `Info.plist` of iOS and macOS. The
gate runs them at every turn end, also where the session changed none of
those files, so a session that only edits the manifest is judged. A result
of theirs is handed over only where the session made it: in a file the
session wrote that held no such result when the session began, and for a
file that is a result as a whole, a key store shipped as an asset, only
where the session created the file. A result is told apart by what it is,
its element or its key and its own text, not by its line, so a session
that edits other text beside a standing one is handed nothing of it.
Where the session changed the pubspec, a secret in any shipped file that
the mark of the session does not hold is handed over, since a newly
declared directory ships the files it holds; where it changed the Android
manifest, so is a result in the network security configuration the
manifest names, which the session may have named anew; and a shipped file
that git ignores, such as the `.env` a package of environment values
reads, counts as written where what it holds differs from the mark. It is
listed under "Whole project", once, and never blocks.

## Install

Add the marketplace of the repository and install the plugin from it, in
Claude Code:

```text
/plugin marketplace add gundogduali/assay
/plugin install assay-agent@assay
```

A checkout of the repository works as a marketplace too:
`/plugin marketplace add /absolute/path/to/assay`.

The plugin judges a project that has adopted assay: a preset included in
`analysis_options.yaml` and the program `assay` installed, as the readme of
`assay_cli` describes.

## Requirements

- **The Dart SDK on PATH** of Claude Code. The first hook builds the
  plugin's own program with `dart compile exe` into the plugin's data
  directory, once per version and offline; that takes some seconds, and
  every later hook starts the built program at once. Where `dart` is not on
  PATH, the person is told once in the session and nothing is judged.
- **The program `assay`**, found in this order:
  1. the setting `assay_command`, where it is set;
  2. `assay` on PATH;
  3. `assay` in the `bin` directory of the pub cache: `$PUB_CACHE/bin`, or
     `~/.pub-cache/bin`, or on Windows `%LOCALAPPDATA%\Pub\Cache\bin`, where
     `dart pub global activate assay_cli` puts it.

  The plugin asks `assay version --json` once in a session. Where no
  `assay` is found, or one that does not write the result the plugin reads,
  the person is told once in the session. The agent is never held for it.
  This version of the plugin reads the result schema `assay.result/3`, and
  an `assay_cli` that writes an earlier one is such a program: update the
  program and the plugin together.

## The setting `assay_command`

The whole command line that runs assay, split into words without a shell,
for an `assay` that is neither on PATH nor in the pub cache. For example:

```text
dart pub global run assay_cli:assay
```

Claude Code asks for it when the plugin is enabled; leave it empty to have
the plugin look for `assay` itself.

## State

What the plugin keeps of a session is in the project, under
`.dart_tool/assay_agent/`:

- `sessions/`: the state of each session and its ledger;
- `marks/`: the mark taken at the start of each session;
- `reports/`: the full report of the last gate of each session, which the
  message names;
- `hooks.log`: the failures of the hooks.

Housekeeping removes what a session left once nothing was written for it in
14 days. `.dart_tool/` is ignored by git in a Dart project already.

## Windows

The hooks run the POSIX launcher `scripts/run.sh` where Claude Code runs
them with Git Bash, and the PowerShell launcher `scripts/run.ps1`, written
for Windows PowerShell 5.1, where it runs them with PowerShell. Both build
the same program and pass the hook's input to it as it came. The program
`assay` is `assay.exe`, `assay.bat` or `assay.cmd`, as pub installs it.

## Troubleshooting

- **Nothing is judged.** Look in `.dart_tool/assay_agent/hooks.log` of the
  project: a hook that failed writes why there. A failure of a launcher, as
  a build that failed, is told to the person in Claude Code once in a
  session; a build that failed is tried again after ten minutes, and its
  output is in `build.log` of the plugin's data directory.
- **The message is cut.** The message to the agent is held to its budget;
  the full report under `.dart_tool/assay_agent/reports/` has everything,
  and the message names its path.
- **The gate could not run.** The person is told why, and the turn ends. Run
  the gate the plugin runs by hand in the project to see it:
  `assay gate --scope changed --since <mark>`, where `<mark>` is the mark
  file of the session, under `.dart_tool/assay_agent/marks/`. Without
  `--since` the gate judges the change since the commit that is checked
  out, which is not the session's change where the session committed.
- **An update does not arrive.** Claude Code keeps an installed plugin by its
  version: update the marketplace and the plugin with `/plugin`.
