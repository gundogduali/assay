/// What the gate says in the same words wherever it says it in the console
/// report. Each text is one line, shown without a character a terminal
/// would act on.
library;

import 'dart:convert';

import 'package:assay/assay.dart';
import 'package:assay_cli/src/coverage/coverage_ignores.dart';
import 'package:assay_cli/src/printable.dart';
import 'package:assay_cli/src/result/gate_details.dart';
import 'package:assay_cli/src/result/result_baseline.dart';

/// What is said of a blocking violation in a changed file that is in the
/// baseline: the baseline does not apply to a changed file.
const inBaselineOfChangedFile =
    'in the baseline; blocks because its file was changed';

/// What is said of a violation that the baseline knows, where the baseline
/// applies.
const inBaseline = 'in the baseline';

/// What is said of a violation that a fix removes.
const fixAvailable = 'fix available';

/// The line the project judgement closes with: the two judgements of the
/// gate differ by design.
const projectJudgementClosing =
    'Files that no change touched are judged only here, in the project '
    'judgement: the gate on a change judges the changed files.';

/// [suppression] in one line: the line it is on, its form, the codes it
/// names and whether it has a justification.
String suppressionText(Suppression suppression) {
  final form = switch (suppression.scope) {
    SuppressionScope.line => 'ignore',
    SuppressionScope.file => 'ignore_for_file',
  };
  final justified = suppression.isJustified ? 'justified' : 'no justification';
  return printable(
    '${suppression.line} $form: ${suppression.codes.join(', ')} - $justified',
  );
}

/// [ignore], a coverage-ignore comment, in one line: the line it is on and
/// its form.
String coverageIgnoreText(CoverageIgnore ignore) =>
    '${ignore.line} coverage:ignore-${ignore.kind.name}';

/// [change] in one line: its key, and its value before and after with
/// [arrow] between them.
String configurationChangeText(
  ConfigurationChange change, {
  String arrow = '->',
}) => printable(
  '${change.key}: ${_valueOf(change.before)} $arrow ${_valueOf(change.after)}',
);

String _valueOf(Object? value) =>
    value == null ? '(not set)' : jsonEncode(value);

/// [entry], an entry added to the baseline, in one line.
String growthEntryText(BaselineGrowthEntry entry) =>
    printable('${entry.file}: ${entry.rule}');

/// The [entries] added to the baseline, each under the line of its growth
/// record: those of [records] first, then the records an entry names and
/// none was given for, and last the entries without a stamp. The entries
/// of one record stay in the order given.
List<({String record, List<BaselineGrowthEntry> entries})> growthByRecord(
  List<BaselineGrowthEntry> entries,
  List<BaselineGrowthRecord> records,
) {
  final given = {for (final record in records) record.seq: record};
  final stamped = <int, List<BaselineGrowthEntry>>{};
  final unstamped = <BaselineGrowthEntry>[];
  for (final entry in entries) {
    switch (entry.addedIn) {
      case final seq?:
        (stamped[seq] ??= []).add(entry);
      case null:
        unstamped.add(entry);
    }
  }
  String lineOf(int seq) => switch (given[seq]) {
    final record? =>
      'growth record $seq of ${record.at.toUtc().toIso8601String()}, '
          '${record.added == 1 ? '1 entry' : '${record.added} entries'} added',
    null => 'growth record $seq',
  };
  final order = [
    ...stamped.keys.where(given.containsKey).toList()..sort(),
    ...stamped.keys.where((seq) => !given.containsKey(seq)).toList()..sort(),
  ];
  return [
    for (final seq in order)
      (record: lineOf(seq), entries: stamped[seq] ?? const []),
    if (unstamped.isNotEmpty) (record: 'no growth record', entries: unstamped),
  ];
}
