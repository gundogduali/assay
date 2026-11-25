/// The judgement of the gate conditions: what the coverage the gate was
/// given makes of each condition the configuration writes under
/// `assay.gate`.
library;

import 'package:assay/assay.dart';
import 'package:assay_cli/src/coverage/file_coverage.dart';
import 'package:assay_cli/src/coverage/gate_coverage.dart';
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
    scope == ResultScope.changed
        ? _onNewLines(
            least,
            coverage,
            smallChange: conditions.smallChange.value,
          )
        : const _Outcome(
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
int linesShortOf(CoverageCount count, num least) {
  final (:numerator, :denominator) = _exactly(least);
  // The fewest covered lines that reach it, rounded up.
  final hundredths = denominator * BigInt.from(_whole);
  final needed =
      (numerator * BigInt.from(count.coverable) + hundredths - BigInt.one) ~/
      hundredths;
  final short = needed.toInt() - count.covered;
  return short > 0 ? short : 0;
}

/// Whether [count] reaches [least] percent: covered×100 ≥ least×coverable,
/// computed exactly.
bool _reaches(CoverageCount count, num least) {
  final (:numerator, :denominator) = _exactly(least);
  return BigInt.from(count.covered) * BigInt.from(_whole) * denominator >=
      numerator * BigInt.from(count.coverable);
}

/// A whole in percent.
const _whole = 100;

/// [least], a number from 0 to 100, as the fraction its decimal form
/// writes: 69.9 is 699/10, which no double holds.
({BigInt numerator, BigInt denominator}) _exactly(num least) {
  if (least is int) {
    return (numerator: BigInt.from(least), denominator: BigInt.one);
  }
  final [mantissa, ...exponent] = least.toString().split('e');
  final [whole, ...fraction] = mantissa.split('.');
  final digits = fraction.isEmpty ? '' : fraction.single;
  final scale =
      digits.length - (exponent.isEmpty ? 0 : int.parse(exponent.single));
  final numerator = BigInt.parse('$whole$digits');
  return scale >= 0
      ? (numerator: numerator, denominator: _ten.pow(scale))
      : (numerator: numerator * _ten.pow(-scale), denominator: BigInt.one);
}

/// The base of the decimal form of a number.
final _ten = BigInt.from(_decimal);

const _decimal = 10;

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
      least: least,
      status: switch (count) {
        _ when why != null => ConditionStatus.notJudged,
        final count? when _reaches(count, least) => ConditionStatus.passed,
        _ => ConditionStatus.failed,
      },
      count: count,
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
