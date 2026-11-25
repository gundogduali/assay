/// The judgement of the gate conditions: what the coverage the gate was
/// given makes of each condition the configuration writes under
/// `assay.gate`.
library;

import 'package:assay/assay.dart';
import 'package:assay_cli/src/coverage/file_coverage.dart';
import 'package:assay_cli/src/coverage/gate_coverage.dart';
import 'package:assay_cli/src/gate/condition_arithmetic.dart';
import 'package:assay_cli/src/result/condition_outcome.dart';
import 'package:assay_cli/src/result/verdict.dart';

/// The name of the metric of the conditions on coverage, as the result
/// schema writes it.
const coverageMetric = 'coverage';

/// What [coverage] makes of each condition of [conditions], for a judgement
/// of [scope]: one outcome for each condition the configuration writes, the
/// one on the new lines first. It is pure: it reads no file.
///
/// The condition on all coverable lines is judged in both judgements, and
/// the one on the new lines only on a change: the project judgement judges
/// no change. A condition passes where the covered lines, times 100, are at
/// least its threshold times the coverable ones, so that no rounding
/// decides it.
///
/// A condition is not judged, and fails nothing, where [coverage] is
/// `null`, as the gate was given no coverage report; where the report is
/// older than a file it counts, a stale file, and the one on all coverable
/// lines where the report lists a file under `lib/` that is no longer
/// there, as it is older than the change that deleted or moved it; where
/// it counts no coverable line; and the one on the new lines where the
/// change has fewer new coverable lines than the small change.
List<ConditionOutcome> judgeConditions(
  GateConditionsConfiguration conditions, {
  required ResultScope scope,
  GateCoverage? coverage,
}) => [
  if (conditions.minOnNewLines.value.least case final least?)
    if (scope == ResultScope.changed)
      _onNewLines(least, coverage, smallChange: conditions.smallChange.value)
    else
      const _Outcome(
        ConditionTarget.newLines,
        why:
            'the project judgement judges no change; the gate on a change '
            'judges it',
      ).of(least),
  if (conditions.minOverall.value.least case final least?)
    _overall(least, coverage),
];

/// How many more of the coverable lines of [count] would have to run for
/// it to reach [least] percent: none where it reaches it.
int linesShortOf(CoverageCount count, num least) =>
    linesShortOfShare(count.covered, count.coverable, least);

ConditionOutcome _onNewLines(
  num least,
  GateCoverage? coverage, {
  required int smallChange,
}) {
  const on = ConditionTarget.newLines;
  if (coverage == null) return const _Outcome(on, why: _noReport).of(least);
  final stale = coverage.staleChangedFiles;
  if (stale.isNotEmpty) return _Outcome(on, why: _olderThan(stale)).of(least);
  final count =
      coverage.newLines ?? const CoverageCount(coverable: 0, covered: 0);
  final why = switch (count.coverable) {
    0 => 'the change has no new coverable line',
    final lines when lines < smallChange =>
      'the change has ${_lines(lines)}, fewer than the small change of '
          '$smallChange',
    _ => null,
  };
  return _Outcome(on, count: count, why: why).of(least);
}

ConditionOutcome _overall(num least, GateCoverage? coverage) {
  const on = ConditionTarget.overall;
  if (coverage == null) return const _Outcome(on, why: _noReport).of(least);
  final stale = coverage.staleFiles;
  if (stale.isNotEmpty) return _Outcome(on, why: _olderThan(stale)).of(least);
  final gone = coverage.project.goneMeasured;
  if (gone.isNotEmpty) return _Outcome(on, why: _listsGone(gone)).of(least);
  final count = coverage.project.total;
  return _Outcome(
    on,
    count: count,
    why: count.coverable == 0
        ? 'no file under lib/ has a coverable line'
        : null,
  ).of(least);
}

/// What a condition comes to before its threshold is known: what it
/// counts, what was counted, and why it is not judged, where it is not.
final class _Outcome {
  const _Outcome(this.on, {this.count, this.why});

  final ConditionTarget on;
  final CoverageCount? count;
  final String? why;

  /// The outcome of the condition whose threshold is [least]: not judged
  /// where there is a reason, and else passed or failed by the count.
  ConditionOutcome of(num least) {
    final count = this.count;
    return ConditionOutcome(
      metric: coverageMetric,
      on: on,
      bound: ConditionBound.least,
      threshold: least,
      status: switch (count) {
        _ when why != null => ConditionStatus.notJudged,
        final count? when reachesShare(count.covered, count.coverable, least) =>
          ConditionStatus.passed,
        _ => ConditionStatus.failed,
      },
      value: count == null
          ? null
          : shownShare(
              count.covered,
              count.coverable,
              decimals: shownDecimalsOf(least),
              up: false,
            ),
      decimals: shownDecimalsOf(least),
      linesToChange: count == null ? null : linesShortOf(count, least),
      why: why,
    );
  }
}

/// Why a condition is not judged where the gate was given no coverage
/// report.
const _noReport = 'no coverage report was given (`--coverage`)';

/// Why a condition is not judged where the report is older than the files
/// [stale].
String _olderThan(List<String> stale) =>
    'the coverage report is older than '
    '${stale.length == 1 ? stale.single : '${stale.length} files: ${namedFiles(stale)}'}';

/// Why a condition is not judged where the report lists the files [gone]
/// under `lib/`, which are no longer there.
String _listsGone(List<String> gone) =>
    'the coverage report lists '
    '${gone.length == 1 ? '${gone.single}, which is' : '${gone.length} files that are'} '
    'no longer there${gone.length == 1 ? '' : ': ${namedFiles(gone)}'}';

/// [files], paths of files, as a sentence names them: three at most, and
/// how many more there are.
String namedFiles(List<String> files) {
  const named = 3;
  return switch (files) {
    [final one] => one,
    _ when files.length <= named =>
      '${files.take(files.length - 1).join(', ')} and ${files.last}',
    _ => '${files.take(named).join(', ')} and ${files.length - named} more',
  };
}

/// [count] new coverable lines, as `1 new coverable line` or `3 new
/// coverable lines`.
String _lines(int count) =>
    count == 1 ? '1 new coverable line' : '$count new coverable lines';
