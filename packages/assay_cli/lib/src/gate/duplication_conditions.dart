/// The judgement of the gate conditions on duplication: what the duplicated
/// code the gate measured makes of each ceiling the configuration writes
/// under `assay.gate.duplication`.
library;

import 'package:assay/assay.dart';
import 'package:assay_cli/src/duplication/gate_duplication.dart';
import 'package:assay_cli/src/duplication/project_duplication.dart';
import 'package:assay_cli/src/gate/condition_arithmetic.dart';
import 'package:assay_cli/src/result/condition_outcome.dart';
import 'package:assay_cli/src/result/verdict.dart';

/// The name of the metric of the conditions on duplication, as the result
/// schema writes it.
const duplicationMetric = 'duplication';

/// What [duplication] makes of each condition on duplication of
/// [conditions], for a judgement of [scope]: one outcome for each ceiling
/// the configuration writes, the one on the new lines first. It is pure:
/// it reads no file.
///
/// Each is not judged, and fails nothing, for the reason [whyNot] where it
/// is given, as where the gate was not asked to judge duplication or the
/// check `duplicated_code` did not run; [duplication] is read only where
/// it is not. Else the one on the new lines is not judged in the project
/// judgement, which judges no change, where the change has no new code
/// line, and where it has fewer than the small change; the one on all code
/// lines is not judged where no file the check read has a code line.
///
/// A condition passes where the duplicated lines, times 100, are at most
/// its ceiling times the code lines, so that no rounding decides it.
List<ConditionOutcome> judgeDuplicationConditions(
  GateConditionsConfiguration conditions, {
  required ResultScope scope,
  GateDuplication? duplication,
  String? whyNot,
}) => [
  if (conditions.maxDuplicationOnNewLines.value.most case final most?)
    switch ((whyNot, duplication)) {
      (final String why, _) => _Outcome(ConditionTarget.newLines, why: why),
      _ when scope == ResultScope.project => const _Outcome(
        ConditionTarget.newLines,
        why:
            'the project judgement judges no change; the gate on a change '
            'judges it',
      ),
      (_, final duplication) => _onNewLines(
        duplication?.newLines,
        smallChange: conditions.duplicationSmallChange.value,
      ),
    }.of(most),
  if (conditions.maxDuplicationOverall.value.most case final most?)
    switch ((whyNot, duplication)) {
      (final String why, _) => _Outcome(ConditionTarget.overall, why: why),
      (_, final duplication) => _overall(duplication?.project.total),
    }.of(most),
];

_Outcome _onNewLines(DuplicationCount? newLines, {required int smallChange}) {
  final count =
      newLines ?? const DuplicationCount(codeLines: 0, duplicatedLines: 0);
  return _Outcome(
    ConditionTarget.newLines,
    count: count,
    why: switch (count.codeLines) {
      0 => 'the change has no new code line',
      final lines when lines < smallChange =>
        'the change has ${lines == 1 ? '1 new code line' : '$lines new code lines'}, '
            'fewer than the small change of $smallChange',
      _ => null,
    },
  );
}

_Outcome _overall(DuplicationCount? total) {
  final count =
      total ?? const DuplicationCount(codeLines: 0, duplicatedLines: 0);
  return _Outcome(
    ConditionTarget.overall,
    count: count,
    why: count.codeLines == 0 ? 'no file under lib/ has a code line' : null,
  );
}

/// What a condition comes to before its ceiling is known: what it counts,
/// what was counted, and why it is not judged, where it is not.
final class _Outcome {
  const _Outcome(this.on, {this.count, this.why});

  final ConditionTarget on;
  final DuplicationCount? count;
  final String? why;

  /// The outcome of the condition whose ceiling is [most]: not judged
  /// where there is a reason, and else passed or failed by the count.
  ConditionOutcome of(num most) {
    final count = this.count;
    return ConditionOutcome(
      metric: duplicationMetric,
      on: on,
      bound: ConditionBound.most,
      threshold: most,
      status: switch (count) {
        _ when why != null => ConditionStatus.notJudged,
        final count?
            when staysWithinShare(
              count.duplicatedLines,
              count.codeLines,
              most,
            ) =>
          ConditionStatus.passed,
        _ => ConditionStatus.failed,
      },
      value: count == null
          ? null
          : shownShare(
              count.duplicatedLines,
              count.codeLines,
              decimals: shownDecimalsOf(most),
              up: true,
            ),
      decimals: shownDecimalsOf(most),
      linesToChange: count == null
          ? null
          : linesOverShare(count.duplicatedLines, count.codeLines, most),
      why: why,
    );
  }
}
