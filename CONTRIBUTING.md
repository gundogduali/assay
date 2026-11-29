# Contributing to assay

Thank you for helping with assay. There are several ways to do it:

- **Report a problem**, with the [bug report form](https://github.com/gundogduali/assay/issues/new?template=bug_report.yml). A rule that reports correct code (a false positive) or misses a defect (a false negative) is a bug as well: see [Reporting a false positive or a false negative](#reporting-a-false-positive-or-a-false-negative).
- **Propose a rule**, with the [rule proposal form](https://github.com/gundogduali/assay/issues/new?template=rule_proposal.yml).
- **Ask for a feature** of the commands, the reports, the configuration, the CI integration or the agent plugin, with the [feature request form](https://github.com/gundogduali/assay/issues/new?template=feature_request.yml).
- **Send a pull request.** For anything larger than a small fix, and for every new rule, open an issue first, so that the approach is agreed before you build it.

A security vulnerability is never reported in public: follow the [security policy](SECURITY.md).

The documentation at [assay-docs.vercel.app](https://assay-docs.vercel.app) is not kept in this repository, so its pages cannot be changed by a pull request here. Report an error in a page as an issue: a bug report where assay does something other than the page says, or a feature request under *Documentation* where a page is missing or unclear.

Everyone who takes part is expected to follow the [code of conduct](CODE_OF_CONDUCT.md).

## Setting up

You need:

- the **Dart SDK 3.11 or later**: every pubspec of the repository asks for `sdk: ^3.11.0`, and CI runs on Dart 3.11 and on the latest stable release. CI checks the formatting with Dart 3.11 alone, as the formatter of a later SDK can format differently, so format with 3.11;
- **git**, which some tests use to make repositories of their own;
- a **network connection** for the end-to-end tests, which activate the program and let the analysis server fetch the packages it needs.

No Flutter SDK is needed: the tests that judge Flutter code resolve it against stand-in packages.

Clone the repository and resolve its dependencies once, at the root:

```sh
git clone https://github.com/gundogduali/assay.git
cd assay
dart pub get
```

The repository is a pub workspace, so that one `dart pub get` resolves every package in it. The program of the agent plugin, in `plugins/assay-agent/dart/`, is outside the workspace and needs nothing but the SDK.

To try a change on a project of your own, adopt assay from your checkout by path, as the [readme](README.md#quick-start) shows: `assay_lints` as a path dependency, the development variant of a preset in `analysis_options.yaml`, and the program activated with `dart pub global activate --source path packages/assay_cli`.

## The repository

| Directory | What it holds |
|---|---|
| `packages/assay` | The analyzer plugin: the rule core (`lib/src/rule_core/`), the rules (`lib/src/rules/`), the rule registry (`lib/src/rule_registry.dart`), the metrics, the configuration reader and the suppressions. |
| `packages/assay_cli` | The program `assay`: its own engine, the commands, the gate, the baseline, the reporters, the fixes and the cross-file, asset and project-file checks. |
| `packages/assay_lints` | The presets `core.yaml`, `recommended.yaml` and `strict.yaml`, which a project includes. It holds no code. |
| `plugins/assay-agent/` | The agent plugin for Claude Code and Codex. Its tests are in `tool/assay_agent_test/`. |
| `development_variants/` | The presets with the plugin loaded from this checkout, for the repository's own source and its test fixtures. |
| `corpus/` | The labelled corpus that every rule is measured against before it ships, and `defect_classes.yaml`, which names the defects each rule is meant to catch. |
| `tool/` | The leg, the release checks, the check of assay's own source, the tests of the agent plugin and the corpus harness. |

## Running the checks

Each package with Dart source has its own tests, run in its directory:

```sh
cd packages/assay                         # or packages/assay_cli, tool/assay_agent_test, tool/corpus_harness
dart test                                 # every test of the package
dart test --exclude-tags slow             # the quick run, without the tests that start the real analysis
dart test test/rules/avoid_late_analyzer_host_test.dart   # one file
```

The `dart_test.yaml` of each package names its tags and what its quick run leaves out. The end-to-end tests of `packages/assay_cli` and `tool/assay_agent_test` run the real program and the real analysis command, and are tagged `end_to_end`: `dart test --tags end_to_end` runs them alone.

At the root:

```sh
dart format packages tool                 # the corpus is never formatted: its samples stay as they were written
dart analyze --fatal-infos
dart tool/judge_own_source.dart           # assay's own source, judged with its own strict preset
dart run corpus_harness:corpus validate
dart tool/release_checks.dart --skip-provenance   # the provenance check needs names that only CI holds
```

assay's own source is held to its own `strict` preset: a violation of either tier in it fails `dart tool/judge_own_source.dart`, and CI.

**`dart tool/leg.dart` runs what CI runs**, with the Dart SDK on your path, all but the provenance check and the advisory job of the agent plugin on Windows: it resolves the dependencies, checks the formatting, runs the analysis, judges assay's own source, runs the tests of every package and the end-to-end tests, validates the corpus and runs the release checks. It prints what each step took, and exits with 0 only when every step passed. A whole leg takes some ten to fifteen minutes on a recent laptop and keeps several analyzers in memory at once, so leave other heavy work aside while it runs. `dart tool/leg.dart --only tests-assay,tests-cli` runs some groups of its steps alone; the groups are `static`, `tests-assay`, `tests-cli`, `tests-plugin-and-harness`, `e2e-cli` and `e2e-plugin`. Run the whole leg before you ask for a review.

A change of any file under `plugins/assay-agent/` raises the version of the plugin, as Claude Code and Codex refresh an installed plugin only when its version changes. Run `dart tool/plugin_version.dart --bump <version>` last, once everything else of the change is in place; the release checks fail where the plugin's files changed and its version did not.

## How a rule is built

A rule is written once and runs in both hosts: the analyzer plugin, in the editor and in `dart analyze`, and the program's own engine, in `assay check`, `assay gate` and CI. A new rule takes these steps.

1. **The rule class.** A file `packages/assay/lib/src/rules/<rule_name>.dart` holds a `final class` that extends `Rule` (`lib/src/rule_core/rule.dart`), with a `const` constructor and no state. It declares:
   - `name`: the rule's name, in lower case with underscores, the same as its file's;
   - `tier`: `Tier.blocking`, whose violations fail the gate, or `Tier.advisory`, whose violations are reported and fail it only where the project sets `assay.gate.fail_on_advisory`. The tier is fixed in the rule; no preset and no project changes it;
   - `scope`: `RuleScope.dart` for any Dart code, or `RuleScope.flutter` for code that uses Flutter;
   - `message` and `howToFix`: one line each, what is wrong at a violation and how to fix it;
   - `violationsIn(unit, parameters)`: it walks the resolved syntax tree of the file and returns the violations, built with `violationAt` or `violationBetween` at the place of each.

   A rule can also declare rule parameters (`parameterSchema`), which a project sets under `assay: rules: <rule_name>:` in its options file; a fix (`fix`, a `RuleFix`: a mechanical edit that stays within the file and never removes behaviour); its lowest preset (`lowestPreset`, below); the rules whose violations it takes over at the same place (`takesOver`); the SDK diagnostic that reports its defect as well (`reportedBySdk`); and, for a rule of security, its security class (`security`). The doc comment of the class says exactly what the rule reports and what it leaves out.
2. **The export.** `packages/assay/lib/assay.dart` exports the rule's file.
3. **The registration.** The rule is added to `ruleRegistry` in `packages/assay/lib/src/rule_registry.dart`, the one place both hosts take their rules from. The rules for any Dart code come first and the rules for Flutter code after them, and in each of the two the blocking rules come before the advisory ones.
4. **The tier and the lowest preset.** A blocking rule is in `core` and every preset after it, an advisory rule in `recommended` and `strict`, unless the rule overrides `lowestPreset`: a blocking rule whose false-positive rate is not measured yet waits in `recommended`, and an advisory rule on a matter of reading rather than of defects waits in `strict`.
5. **The presets.** The rule is switched on, `<rule_name>: true`, in the `diagnostics` map of its lowest preset and of every preset after it, in `packages/assay_lints/lib/`, in the order of the registry, together with any setting the rule needs there under `assay: rules:`. The same change goes into `development_variants/`: a test holds each development variant identical to its preset but for where the plugin comes from.
6. **The tests.**
   - `packages/assay_cli/test/rules/<rule_name>_test.dart` tests the rule in the program's engine, through the rule harness of `test/support/`: what the rule declares, every form of the defect it reports, at its exact place, the code that only looks like it and stays silent, its parameters and its fix.
   - `packages/assay/test/rules/<rule_name>_analyzer_host_test.dart` tests it in the analyzer plugin, on a part of those places.
   - `packages/assay/test/rule_registry_test.dart` lists every rule with its tier, scope and lowest preset, and counts the rules; other tests count them as well, among them those of the presets, and fail with the number to change.
   - The end-to-end fixture `packages/assay_cli/test/fixtures/matrix_application/` holds one violation of every rule, at a place that `test/end_to_end/matrix_application_test.dart` lists: add the new rule's.
7. **The corpus.** `corpus/defect_classes.yaml` names, under `rules`, the defect classes each rule is meant to catch; the new rule names at least one, or the corpus validation fails. Before a rule ships, its false-positive rate is measured on the corpus, as `corpus/README.md` describes.
8. **The documentation.** Every rule has a page on the documentation site, at `https://assay-docs.vercel.app/rules/<rule_name>/`, which the maintainers write. Say in the pull request what the rule reports and what it leaves out, as its doc comment does. The same holds for a change to what an existing rule reports, to its tier or to its presets.

## Reporting a false positive or a false negative

A rule that reports wrongly is a bug, and is reported with the [bug report form](https://github.com/gundogduali/assay/issues/new?template=bug_report.yml), with the rule's name in its *Rule* field.

1. Read the rule's page, `https://assay-docs.vercel.app/rules/<rule>/`: it says what the rule reports and what it leaves out on purpose. A report that follows the page may still be worth raising, but say that the page describes it.
2. Cut the code down to the smallest that still shows the problem.
3. Run `assay check <file>` on that file, and paste its whole output, with the project's `analysis_options.yaml` and the output of `assay version`.

Until it is fixed, a wrong report can be suppressed at its place with `// ignore: assay/<rule>`, under a comment on the line above it that gives the reason, as [Suppressions](https://assay-docs.vercel.app/suppressions/) describes.

## Commit messages

Each commit message is one line: a type prefix, then what the change does, in plain words.

- The prefixes are `feat:` for a new capability, `fix:` for a correction, `docs:`, `test:`, `build:` for the build, the pubspecs and the tooling, `ci:`, `refactor:`, `perf:` and `chore:`.
- The line names what it touches, such as the rule, the command or the file, and says what changes and, where it is not plain, why. A fix of a rule says which code it reported wrongly or missed.
- A change of the agent plugin says the version it raises the plugin to.

For example:

```text
fix: avoid_late leaves out a late field of a mixin on State whose own initState assigns it
```

## License

assay is released under the [MIT License](LICENSE). By contributing, you agree that your contributions are released under the same license.
