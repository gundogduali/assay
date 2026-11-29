<!--
Thank you for contributing to assay. CONTRIBUTING.md says how to set up, how
to run the checks and how a rule is built. For anything larger than a small
fix, open an issue first, so that the approach is agreed before you build it.
-->

## What and why

<!--
What the change does, and why. For a rule: what it reports now that it did
not, or what it no longer reports.
-->

## Issue

<!-- The issue this closes, as "Closes #123", or "none". -->

Closes #

## How it was tested

<!--
The tests you added or changed, and what you ran. For a rule: the code it
reports and the code it leaves alone.
-->

## Changelog

<!--
One line for the users of the package that changes (assay, assay_cli or
assay_lints), if they see the change: what is different for them. Say so if
it breaks something they rely on, such as a rule that reports more, an
option, an output format or an exit code. The maintainers add it to the
package's CHANGELOG.md under the next version. Write "none" for a change
users do not see.
-->

## Checklist

- [ ] Tests are added or changed for what the change does; for a rule, in both `packages/assay_cli/test/rules/` and `packages/assay/test/rules/`.
- [ ] `dart format packages tool`, with Dart 3.11, changes nothing, and `dart analyze --fatal-infos` at the root reports nothing.
- [ ] `dart tool/leg.dart` passes: the formatting, the analysis, assay's own source judged with its own strict preset, the tests of every package, the end-to-end tests, the corpus validation and the release checks, which CI runs as well. It takes some ten to fifteen minutes on a recent laptop.
- [ ] The changelog line above is filled in, or says "none".
- [ ] Each commit message is one line in the repository's style: a type prefix such as `feat:`, `fix:`, `docs:`, `test:` or `build:`, then what the change does in plain words.
- [ ] A change to what a rule reports, its tier or its presets is described above, since the rule's documentation page changes with it; the maintainers update the documentation site.
- [ ] A change under `plugins/assay-agent/` raises the plugin's version with `dart tool/plugin_version.dart --bump <version>`, run last.
