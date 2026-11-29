# assay-agent

The agent plugin of assay for Claude Code and Codex. At the end of each
turn it runs the gate of assay on the Dart files the session changed and
hands what it finds back to the agent: while the gate fails, the agent is
told what fails and works on.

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
- **After each edit** (the tools `Edit` and `Write` of Claude Code, and
  `apply_patch` of Codex, one patch of which can add, update, move and
  delete several files) it records each touched file in the session's
  ledger, with what a Dart file held before the first touch. That ledger
  is what says what changed in a project with no git repository. It prints
  nothing.
- **At turn end** it runs `assay gate --scope changed --since <the mark>`
  and decides from the result:
  - The gate fails (a blocking violation in a changed file, an advisory one
    where the project sets `assay.gate.fail_on_advisory`, a changed file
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
    the turn ends. Under Codex it is shown to the person instead (see
    "Under Codex").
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

In Codex, from a terminal:

```text
codex plugin marketplace add gundogduali/assay
codex plugin add assay-agent@assay
```

A checkout of the repository works as a marketplace of Codex too:
`codex plugin marketplace add /absolute/path/to/assay`. Codex runs the
hooks of a plugin only once the person has trusted them: at the review it
offers when it starts, or with `/hooks` in a session. It asks again after
every update of the plugin. Until they are trusted, nothing of the plugin
runs, and the plugin cannot say so. The plugin follows Codex 0.172.0.

The plugin judges a project that has adopted assay: a preset included in
`analysis_options.yaml` and the program `assay` installed, as the readme of
`assay_cli` describes.

## Requirements

- **The Dart SDK on PATH** of the agent's hooks. The first hook builds the
  plugin's own program with `dart compile exe` into the plugin's data
  directory, once per version and offline; that takes some seconds, and
  every later hook starts the built program at once. Where `dart` is not on
  PATH, the person is told once in the session and nothing is judged.
- **The program `assay`**, found in this order:
  1. the command the person set, where it is set: the setting
     `assay_command` under Claude Code, the environment variable
     `ASSAY_COMMAND` under Codex;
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

## The command of assay

The whole command line that runs assay, split into words without a shell,
for an `assay` that is neither on PATH nor in the pub cache. For example:

```text
dart pub global run assay_cli:assay
```

- **Claude Code** asks for it as the setting `assay_command` when the
  plugin is enabled; leave it empty to have the plugin look for `assay`
  itself.
- **Codex** has no settings for a plugin: set the environment variable
  `ASSAY_COMMAND` where Codex is started, as with
  `export ASSAY_COMMAND='dart pub global run assay_cli:assay'` before
  `codex`, or in the login profile of the shell; Codex hands its
  environment to the hooks.

The plugin reads the one of the agent it runs for: `ASSAY_COMMAND` under
Codex, the setting under Claude Code.

## State

What the plugin keeps of a session is in the project, under
`.dart_tool/assay_agent/`:

- `sessions/`: the state of each session and its ledger;
- `marks/`: the mark taken at the start of each session;
- `reports/`: the full report of the last gate of each session, which the
  message names;
- `hooks.log`: the failures of the hooks, each with its session where the
  hook knew it.

Housekeeping removes what a session left once nothing was written for it in
14 days. `.dart_tool/` is ignored by git in a Dart project already.

## Under Codex

The plugin judges a Codex session as it judges one of Claude Code, with
the same message. What differs:

- **The project** is the directory the session works in, where Codex was
  started or the one `--cd` names: start Codex in the root of the package,
  which holds `pubspec.yaml`.
- **The news of a gate that passes goes to the person alone.** Codex's
  hook at turn end hands the agent a text only as the reason of a block,
  which makes the agent work on. So the message of a gate that passes with
  something new is shown to the person, as a warning, whole where it is
  within 1,500 characters and else cut at the end of a line, with the path
  of the full report; the agent is handed nothing and stops. What the
  message covered counts as handed over, so the next turn end in the same
  state passes in silence. A gate that fails later hands the agent the
  whole message, as under Claude Code.
- **The bound of eight, per turn.** Codex continues a turn on every
  block, with no limit of its own. Where the gate cannot say what the
  change holds, as where a changed file cannot be read, the plugin cannot
  tell whether the agent changed anything and blocks at every turn end;
  under Codex it holds the agent at eight such turn ends in a row of one
  turn, lets it go at the next and tells the person that the gate still
  fails, and so at every such turn end after it in that turn, until the
  gate passes or blocks in a state it can compare. The person's next
  prompt starts a turn, and the count starts again: Codex says in its hook
  input (`stop_hook_active`) whether a block already continued the turn.
  It counts turn ends whatever the agent did between them, where Claude
  Code's own limit of eight starts again whenever the agent calls a tool.
- **A block no turn end followed.** In the state the agent was last
  blocked in, the next turn end lets it go, as under Claude Code. Where no
  turn end of its turn followed the block, as where another hook ended
  the turn with `continue: false` or the turn was interrupted, the agent
  may not have been handed the message: the first turn end of a later turn
  in that state holds it once more, and the one after lets it go.
- **The login shell.** Codex runs each hook with the person's shell as a
  login shell, so the login profile runs before every hook. A line it
  prints on standard output comes before the answer and spoils it: a
  failing gate then does not block. What the profile takes adds to every
  hook.
- **Hooks run outside Codex's sandbox** once they are trusted: the plugin
  and `assay` write `.dart_tool/` of the project, the baseline file where
  the gate removes entries from it, and the plugin's data directory,
  whatever the sandbox of the session allows.
- **In a project with no git repository** the ledger holds the files of
  each patch of the tool `apply_patch` that applied. A file a patch moves
  holds at its new path what it held at the old one, so its older
  suppressions are not new there. Four things the ledger cannot tell:
  - A patch the agent runs through the shell, as `apply_patch <<'EOF'`
    sent as a command: Codex applies it itself and runs no hook after it
    at all, so its files are never recorded, as a file a shell command
    writes is not.
  - A patch that failed after it had changed some files: Codex runs no
    hook after a tool that failed, so those files are judged only once a
    later patch names them. The ledger then holds such a file as the
    failed patch left it, so a suppression that patch added to a file that
    was there counts as one that stood: it is not new.
  - A patch that names an environment of its own (`*** Environment ID:`)
    records nothing, also where that is the session's own: the hook cannot
    tell the session's environment from another's, and recording the paths
    of another machine here could block wrongly.
  - A file a patch adds where the person had one is taken for a new file,
    since Codex does not say that it wrote over one: its older
    suppressions count as new and block the turn end as new ones do, as
    those of a file that Claude Code's `Write` writes over do.

  In a repository the gate asks git, which sees what changed in the
  project whatever wrote it.
- **A move in a git repository.** There the gate takes the change from
  git, which sees a move only where it tracks the new path: a file a patch
  moves is a file removed and a new file git does not track yet, so its
  older suppressions and coverage-ignore comments count as new and block
  the turn end once, and the same state then lets the agent go, as after
  any block. Where the new path is tracked first, with `git add` or
  `git add -N`, git sees the move and the file holds nothing new. A file
  moved with `mv` in a shell is the same under Claude Code.
- **Plugin hooks in the command-line program.** Codex's documentation names
  lifecycle hooks of plugins for its desktop app; that the command-line
  program runs them is known from its source.

## Windows

Under Claude Code, the hooks run the POSIX launcher `scripts/run.sh` where
Claude Code runs them with Git Bash, and the PowerShell launcher
`scripts/run.ps1`, written for Windows PowerShell 5.1, where it runs them
with PowerShell. Under Codex, `cmd.exe` runs the Windows command of the
hooks file, which runs the PowerShell launcher. Both launchers build the
same program and pass the hook's input to it as it came. The program
`assay` is `assay.exe`, `assay.bat` or `assay.cmd`, as pub installs it.
Under Codex neither the PowerShell launcher nor its command was tried on
Windows.

## Troubleshooting

- **Nothing is judged.** Look in `.dart_tool/assay_agent/hooks.log` of the
  project: a hook that failed writes why there. Where the hook after an edit
  failed before the session was first seen, the turn end says so in its
  notice that the session was first seen late. A failure of a launcher, as
  a build that failed, is told to the person once in a session; a build
  that failed is tried again after ten minutes, and its output is in
  `build.log` of the plugin's data directory.
- **Nothing runs under Codex.** Codex runs no hook the person has not
  trusted: trust them at the review Codex offers when it starts, or with
  `/hooks`, and again after every update of the plugin. Under a policy that
  admits managed hooks only, the plugin's hooks never run. `codex exec`
  offers no review, so hooks not trusted before do not run there. Where no
  hook runs, the plugin can tell nobody, and `.dart_tool/assay_agent/`
  holds nothing of the session.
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
  version: update the marketplace and the plugin with `/plugin`. Codex runs
  a copy of the plugin in its cache, kept by its version: refresh the
  marketplace with `codex plugin marketplace upgrade assay`, or update the
  checkout that is the marketplace, and Codex copies the plugin again when
  it finds another version there. Then trust its hooks again.
