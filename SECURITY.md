# Security policy

## Supported versions

`assay`, `assay_cli` and `assay_lints` are released together under one version number. Security fixes are made for the latest release of the 0.1 series, and for the agent plugin at the version on the `main` branch, which is the one its marketplace installs in Claude Code and Codex.

| Version | Supported |
|---|---|
| 0.1.x | Yes |
| Development versions before 0.1.0 | No |

## Reporting a vulnerability

Please do not report a vulnerability in a public issue, a pull request or a comment.

Report it privately through GitHub: open the [Security tab](https://github.com/gundogduali/assay/security) of the repository, choose **Report a vulnerability**, and fill in the form. Only the maintainers see the report, and the fix can be prepared with you in a private advisory before anything is made public.

A vulnerability is, for example:

- the program `assay`, the analyzer plugin or the agent plugin running code, writing files or reaching the network where it should not, such as outside the project it judges;
- a report, a snapshot or an output format that leaks a secret it found, beyond what it needs to point at it;
- a way for a project's files, its configuration or a pull request to make assay run commands of an attacker's choosing, in CI or in a hook of the agent plugin.

A rule of security that misses a flaw, or reports code that is safe, is a false negative or a false positive of that rule: report it in public with the [bug report form](https://github.com/gundogduali/assay/issues/new?template=bug_report.yml), unless the report itself would show how to attack a project.

## What to include

- the package and its version (`assay version`, the version of `assay_lints` in `pubspec.lock`, or the version of the agent plugin), and the versions of Dart and, where it matters, Flutter;
- the operating system, and where it happens: the editor, `dart analyze`, a command of `assay`, CI or the agent plugin;
- what an attacker can do, and what they need to have or control to do it;
- the steps to reproduce it, with the smallest project, configuration or input that shows it;
- a fix or a way around it, if you have one.

## What to expect

- The report is acknowledged within seven days.
- You are told whether it is accepted as a vulnerability, and kept informed while the fix is prepared.
- The fix is released in a new version, and a security advisory is published with it, crediting you unless you would rather not be named.
- Please keep the vulnerability private until the fix is released and the advisory is published.
