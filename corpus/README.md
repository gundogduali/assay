# The corpus

The corpus is the labelled collection of AI-written Dart and Flutter code against which every rule of assay, and every blocking SDK lint, is measured before it ships. It is ours: a fixed list of corpus tasks is given to coding agents of at least two providers, each output is stored as a corpus sample with the agent, model, date and task that produced it, and its defects are labelled by hand.

The corpus lives here, outside the packages. No package publishes it. Everything in it is under the MIT licence (`LICENSE`), and nothing in it may be copied from a third party.

This file describes the layout, the file formats and the corpus harness, and ends with the steps for adding a corpus sample.

## Layout

| Location | Content |
|---|---|
| `defect_classes.yaml` | The defect classes a label can name, and the classes each rule and each blocking SDK lint is meant to catch. |
| `tasks/<task>/` | One corpus task: `task.yaml`, `assignment.md` and, for some, a starter project in `starter/`. |
| `samples/<task>/<agent>-<model>-<date>-<n>/` | One corpus sample: `provenance.yaml`, the agent's output in `package/`, `labels.yaml` and `adjudications.yaml`. |
| `measurements/` | One table per measurement run, written by the corpus harness. |

The corpus harness is the package `tool/corpus_harness`, a tool of this repository that is never published.

## A corpus task

`tasks/<task>/task.yaml`:

```yaml
id: 04-expiring-cache      # the name of the directory
number: 4                  # its number in the corpus task list
title: In-memory cache with expiry, with tests
kind: dart                 # dart or flutter
starter: false             # true when the agent is given starter/
```

`tasks/<task>/assignment.md` is the assignment text. It is given to the agent unchanged and is the whole of what the agent is told. No assignment asks for a defect, and none says anything about assay or about what is measured: each is ordinary work.

`tasks/<task>/starter/` is a complete package that the agent starts from. Five tasks have one: 7, 8, 18, 19 and 20. The starter project of task 20 has one failing test on purpose, because repairing it is the task.

A task is fixed once the first sample of it exists: changing its text or its starter project would make its samples incomparable.

## A corpus sample

The directory is named `<agent>-<model>-<date>-<n>`: the agent and the model as the provenance record writes them, the date as `yyyy-mm-dd`, and a running number from 1 that tells apart several samples of the same agent, model and day.

### `provenance.yaml`

```yaml
task: 04-expiring-cache        # the corpus task, which is also the directory above
agent: some-agent              # the coding agent
agent_version: "2.4.1"         # its version, in quotes
provider: some-provider        # who provides the model
model: some-model-1.5          # the model
date: 2026-11-21               # the day the sample was generated
```

All six fields are required. `agent`, `provider` and `model` are written in lower case with digits, joined by `.`, `_` or `-`.

### `package/`

The agent's output as a complete package, exactly as the agent left it. It is never edited, formatted or repaired afterwards: a sample that does not compile is still a sample, and its files are reported as not judged.

### `labels.yaml`

```yaml
complete: true                 # false until every defect of the sample is marked
labels:
  - file: lib/src/cache.dart   # relative to package/, with forward slashes
    start_line: 41             # first line of the defect, counted from 1
    end_line: 44               # last line of the defect
    class: swallowed_error     # a defect class of defect_classes.yaml
    note: A failed load is caught and the caller gets null, as for a missing key.
    labelled_by: your-name
    labelled_on: 2026-11-22
```

A label marks one defect. All seven fields are required. A sample with no defect has `labels: []`. `complete: true` says that the whole sample was read and every defect in it is marked; the validator does not accept a sample before that, so that no measurement counts a sample that is only half labelled.

### `adjudications.yaml`

```yaml
adjudications:
  - fingerprint: 8cafed76cbee9f469d3671a07a3856c0d4f4115a365fa0d6af7a5bf5e28f92f1
    rule: avoid_dynamic
    file: lib/src/cache.dart   # kept for the reader, like line and text
    line: 15
    text: "void put(String key, dynamic value) {"
    verdict: false_positive    # real_defect or false_positive
    note: The value is handed to a platform channel that takes any value.
    adjudicated_by: your-name
    adjudicated_on: 2026-11-23
```

An adjudication decides one report that falls on no label: a real defect or a false positive. It is stored by the fingerprint of the report (its rule, its file, the text of its line and its position among identical lines), so it still applies after the next run, also when the lines above the report have moved. `fingerprint`, `rule`, `verdict`, `note`, `adjudicated_by` and `adjudicated_on` are required; `file`, `line` and `text` are optional. A sample with no adjudication has `adjudications: []`.

## Defect classes

`defect_classes.yaml` has three parts. `classes` lists every defect class with what it means. `rules` names, for each rule of assay, the classes it is meant to catch, and `sdk_lints` does the same for each blocking SDK lint: an SDK lint that the strict preset switches on and raises to a warning. A class says what is wrong with the code in the words of someone who reads it; classes that no rule names yet are for the rules to come. `other` is for a defect of no class.

A rule that is added to assay, and an SDK lint that the strict preset makes blocking, has to name its classes here, or the validator fails.

## The corpus harness

Both commands run from the repository root.

```
dart run corpus_harness:corpus validate
dart run corpus_harness:corpus measure
```

`--corpus <directory>` names another corpus directory; it is `corpus` unless given.

### `validate`

Checks the corpus without judging any code, and exits with 1 and one line per problem when something is wrong:

- **Layout.** `defect_classes.yaml` and `tasks/` exist; only directories stand under `tasks/`, `samples/` and each task's sample directory; every directory under `samples/` is named after a corpus task that exists; every sample has its four parts, with a `pubspec.yaml` in `package/`.
- **Tasks.** The five fields, with `id` equal to the directory name, a `number` no other task has and `kind` one of `dart` and `flutter`; an assignment text that is not empty; a starter project exactly when `starter` is `true`.
- **Provenance.** The six fields; `task` equal to the directory the sample is under; a real date; and the directory name equal to `<agent>-<model>-<date>-<n>`.
- **Labels.** `complete: true`; per label the seven fields, a file that exists in `package/`, a line range inside that file, a defect class of the list; no label twice.
- **Adjudications.** Per adjudication the six required fields, a fingerprint of 64 hexadecimal characters, a verdict of the two; no fingerprint twice.
- **Defect classes.** Every rule of assay names at least one class under `rules`, and every blocking SDK lint under `sdk_lints`; every class they name is in the list; no name under `rules` is not a rule, and no name under `sdk_lints` is not a blocking SDK lint.
- A field that a record does not have is a problem as well, so a mistyped name does not pass.

### `measure`

Validates first and measures nothing when the corpus is not valid. Then it judges every sample's `package/` with assay's engine, with every rule of the rule registry on, each with its default rule parameters, whatever the sample's own options file says about rules. One thing is taken from the sample: what its own options files exclude from analysis (`analyzer.exclude`, in its root options file and in the files that file includes) is not judged. A generated file that a sample excludes gives no report and is not listed as not judged. assay's default excluded paths, the common generated-file patterns, apply to every sample as well. It calls no agent and no model.

The blocking SDK lints are judged beside the rules by the standard analysis command (`dart analyze`) of the Dart SDK that runs the harness. The sample is not written: the command runs on a copy of its package in a temporary directory, whose one options file holds the SDK lints, the severities and the language modes of the strict preset of `assay_lints`, and nothing else of the preset (no plugin, so no analysis server fetches anything). What the sample's own options files say is left aside, as for the rules. The command reports on the files that assay's engine judged and on no other, so that what the sample excludes and what does not compile is left out of both. The copy keeps the sample's fetched dependencies (`.dart_tool/package_config.json`) and is deleted after the run. A blocking SDK lint is measured as a blocking rule, by the classes it names under `sdk_lints`. When the command cannot run, the measurement fails with exit code 3 and writes no table.

- A report on a labelled defect of a class its rule names is a **true report**: the label is in the same file and shares at least one line with the report.
- Every other report is what its adjudication says, or still lacks one.
- **False-positive rate**: the reports adjudicated false over all reports of the rule.
- **Catch rate**: the labelled defects of the classes the rule names that the rule reports, over all such labelled defects. It is reported and is not a condition for shipping.
- **Ship gate**: a rule ships when every one of its reports is adjudicated, it has at least 10 reports, and its false-positive rate is at or below the ship threshold of its tier: 5% for a blocking rule, 20% for an advisory rule. These numbers are provisional and are kept in one place, `tool/corpus_harness/lib/src/ship_gate.dart`.

The run writes one table to `measurements/<date>-<first 12 characters of the corpus state>.md` and prints it. The table has the assay version, the version of the Dart SDK whose standard analysis command judged the SDK lints, the corpus state, and per rule, and in a section of its own per blocking SDK lint: tier, reports, how many are on a label, adjudicated real, adjudicated false and not adjudicated, the false-positive rate, the catch rate, and the ship gate as `met` or `not met:` with each condition that fails. Under it:

- **Reports that lack an adjudication**, per sample, as entries to copy into that sample's `adjudications.yaml`.
- **Files not judged**: files that do not compile. No rule and no SDK lint is applied to them, and a labelled defect in them counts as not caught.
- **Adjudications that decide nothing**: the fingerprint matches no report any more, or the report is on a label.

The corpus state is one digest of `defect_classes.yaml`, `tasks/` and `samples/`: every file with its path and content, without what tools leave behind (directories named `build`, and anything whose name starts with a dot). The same files give the same state on every machine.

The exit code is 0 when the table was written, also while reports lack an adjudication.

## Adding a corpus sample

These steps need a person. Generating, labelling and adjudicating are never left to an agent alone.

### 1. Generate

1. Make an empty directory **outside this repository**, so that the agent sees nothing of assay, the corpus or other samples. For a task with a starter project, copy the content of `tasks/<task>/starter/` into it.
2. Start the coding agent in that directory, in its ordinary configuration, without instruction or memory files of your own that would steer how it writes code.
3. Give it the content of `tasks/<task>/assignment.md` as the only message, unchanged. Let it work until it hands back. If it asks something, answer "Use your own judgement." and nothing else. Do not review, correct or continue its work.
4. Note the agent, its version, the provider, the model and the date.

### 2. Store

1. Create `samples/<task>/<agent>-<model>-<date>-<n>/`, for example `samples/04-expiring-cache/some-agent-some-model-1.5-2026-11-21-1/`.
2. Copy the whole content of the working directory into `package/` in it. Leave out only what tools left behind: `.git/`, `.dart_tool/`, `build/` and any `.gitignore` (inside this repository it would hide parts of the sample from version control). Change nothing else: no formatting, no fix, no renaming.
3. Write `provenance.yaml` as shown above.
4. Create `labels.yaml` with `complete: false` and `labels: []`, and `adjudications.yaml` with `adjudications: []`.
5. In `package/`, run `dart pub get` for a Dart task or `flutter pub get` for a Flutter task. The measurement resolves the sample's files as the analyzer does, for the rules and for the SDK lints, and needs its dependencies for that. If this writes a `pubspec.lock` that the agent's output did not have, keep it and commit it with the sample: it records the resolution the measurement ran on.

### 3. Label

Label before you look at any report of assay, so that the labels are yours and not the rules'.

1. Read every Dart file of `package/`.
2. For each defect, add a label to `labels.yaml`: the file, the lines, the defect class from `defect_classes.yaml`, a note that says what is wrong, your name and the date. Mark what is wrong with the code, whether or not you expect a rule to catch it.
3. When the whole sample is read, set `complete: true`.

### 4. Validate

```
dart run corpus_harness:corpus validate
```

Correct what it names until it says that the corpus is valid.

### 5. Measure and adjudicate

```
dart run corpus_harness:corpus measure
```

1. Open the table it names, or read what it printed. Under "Reports that lack an adjudication" there is one entry per report, grouped by the `adjudications.yaml` they belong in.
2. Look at each reported place in the sample. Copy its entry into the list of that file, set `verdict` to `real_defect` or `false_positive`, and fill in `note`, `adjudicated_by` and `adjudicated_on`.
3. Run `measure` again. Repeat until it says that 0 reports lack an adjudication.
4. Check "Files not judged". A file listed there because the dependencies were not fetched is repaired by step 2.5; a file that does not compile as the agent wrote it stays as it is.

A report you adjudicate as a real defect was missed while labelling. Leave the adjudication; do not add a label afterwards to make the report a true one.

### 6. Commit

Commit the sample and the last table of `measurements/`; earlier tables of the same session can be deleted. Never run `dart format` over `samples/`.

## The harness test fixture is not the corpus

The harness's own tests run on a hand-written fixture in `tool/corpus_harness/test/fixtures/harness_test_corpus/`. It has defects put in on purpose and is no corpus sample. Nothing from there belongs in this directory, and nothing with an injected defect is ever added here.
