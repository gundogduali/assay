/// What the gate says in the same words wherever it says it in the console
/// report. Each text is one line, shown without a character a terminal
/// would act on.
library;

import 'dart:convert';

import 'package:assay/assay.dart';
import 'package:assay_cli/src/baseline/baseline.dart' show growthTimeText;
import 'package:assay_cli/src/coverage/coverage_ignores.dart';
import 'package:assay_cli/src/printable.dart';
import 'package:assay_cli/src/result/result_baseline.dart';

/// What is said of a violation in a changed file that is in the baseline
/// and fails the gate, a blocking one, or an advisory one where the gate
/// fails on advisory violations: the baseline does not apply to a changed
/// file.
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
String suppressionText(Suppression suppression) => printable(
  '${suppression.line} ${suppressionFormText(suppression)}: '
  '${suppression.codes.join(', ')} - ${justificationText(suppression)}',
);

/// The form of [suppression]: `ignore` or `ignore_for_file`.
String suppressionFormText(Suppression suppression) =>
    switch (suppression.scope) {
      SuppressionScope.line => 'ignore',
      SuppressionScope.file => 'ignore_for_file',
    };

/// Whether [suppression] has a justification, in words.
String justificationText(Suppression suppression) =>
    suppression.isJustified ? 'justified' : 'no justification';

/// [ignore], a coverage-ignore comment, in one line: the line it is on and
/// its form.
String coverageIgnoreText(CoverageIgnore ignore) =>
    '${ignore.line} coverage:ignore-${ignore.kind.name}';

/// [value], the value of a key of the configuration before or after a
/// change, as JSON writes it, or `(not set)` for a key that has none.
String configurationValueText(Object? value) =>
    value == null ? '(not set)' : jsonEncode(value);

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
      'growth record $seq of ${growthTimeText(record.at)}, '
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
