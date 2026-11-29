/// What the message of the gate says of one thing in one line, shown
/// without a character a terminal would act on.
library;

import 'dart:convert';

import 'package:assay_agent/src/printable.dart';
import 'package:assay_agent/src/result/result_items.dart';
import 'package:assay_agent/src/result/result_kinds.dart';

/// What is said of a violation in a changed file that is in the baseline
/// and fails the gate, a blocking one, or an advisory one where the
/// project's `assay.gate.fail_on_advisory` asks: the baseline does not
/// apply to a changed file.
const inBaselineOfChangedFile =
    'in the baseline; blocks because its file was changed';

/// What the part of the new suppressions says after its count where they
/// block the turn end of an agent session.
const suppressionsBlockNote =
    'they block the turn end, justified or not. Fix what each one hides '
    'and delete it; do not add suppressions to pass the gate. If the '
    'person asked for a suppression, tell the person so and leave it';

/// What the part of the new coverage-ignore comments says after its count
/// where they block the turn end of an agent session.
const coverageIgnoresBlockNote =
    'they block the turn end. Cover the code each one hides with a test and '
    'delete it; do not add coverage-ignore comments to pass a coverage '
    'condition. If the person asked for one, tell the person so and leave it';

/// What is said of a violation that a fix removes.
const fixAvailable = 'fix available';

/// The line the project judgement closes with: the two judgements of the
/// gate differ by design.
const projectJudgementClosing =
    'Files that no turn touched are judged only here, in the project '
    'judgement: the gate at turn end judges the changed files.';

/// [count] of what [one] names, as `1 file` or `3 files`; [many] is the
/// plural where it is not [one] with an s.
String countOf(int count, String one, [String? many]) =>
    count == 1 ? '1 $one' : '$count ${many ?? '${one}s'}';

/// [suppression] in one line: the line it is on, its form, the codes it
/// names and whether it has a justification.
String suppressionText(NewSuppression suppression) {
  final form = switch (suppression.scope) {
    SuppressionScope.line => 'ignore',
    SuppressionScope.file => 'ignore_for_file',
  };
  final justified = suppression.justified ? 'justified' : 'no justification';
  return printable(
    '${suppression.line} $form: ${suppression.codes.join(', ')} - $justified',
  );
}

/// [comment], a new coverage-ignore comment, in one line: the line it is
/// on and its form.
String coverageIgnoreText(NewCoverageIgnore comment) =>
    printable('${comment.line} coverage:ignore-${comment.kind.key}');

/// [change] in one line: its key, and its value before and after.
String configurationChangeText(ConfigurationChange change) => printable(
  '${change.key}: ${_valueOf(change.before)} -> ${_valueOf(change.after)}',
);

String _valueOf(Object? value) =>
    value == null ? '(not set)' : jsonEncode(value);

/// [entry], an entry added to the baseline, in one line.
String growthEntryText(GrowthEntry entry) =>
    printable('${entry.file}: ${entry.rule}');

/// The [entries] added to the baseline, each under the line of its growth
/// record: those of [records] first, then the records an entry names and
/// none was given for, and last the entries without a stamp. The entries
/// of one record stay in the order given.
List<({String record, List<GrowthEntry> entries})> growthByRecord(
  List<GrowthEntry> entries,
  List<GrowthRecord> records,
) {
  final given = {for (final record in records) record.seq: record};
  final stamped = <int, List<GrowthEntry>>{};
  final unstamped = <GrowthEntry>[];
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
      'growth record $seq of ${_toTheSecond(record.at)}, '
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

/// The time [at] in UTC to the second, as the baseline file writes the time
/// of a growth record: `2026-11-20T12:00:00Z`.
String _toTheSecond(DateTime at) {
  const seconds = 19;
  return '${at.toUtc().toIso8601String().substring(0, seconds)}Z';
}
