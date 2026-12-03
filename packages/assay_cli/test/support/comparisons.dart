/// A run of the gate and the snapshots it is compared with, built by hand,
/// for the tests of the comparison and of the Markdown summary that shows
/// it.
library;

import 'package:assay_cli/assay_cli.dart';
import 'package:assay_cli/src/changes/new_lines.dart';
import 'package:assay_cli/src/coverage/gate_coverage.dart';
import 'package:assay_cli/src/coverage/project_coverage.dart';
import 'package:assay_cli/src/duplication/gate_duplication.dart';
import 'package:assay_cli/src/duplication/reported_duplication.dart';
import 'package:assay_cli/src/result/condition_outcome.dart';
import 'package:assay_cli/src/snapshot/snapshot_comparison.dart';
import 'package:assay_cli/src/snapshot/snapshot_place.dart';
import 'package:assay_cli/src/trend/trend.dart';

import 'gate_inputs.dart';
import 'metric_reports.dart';
import 'snapshots.dart';
import 'violations.dart';

/// The latest point of the snapshots that [records] hold, as
/// `--compare-with` takes it.
TrendPoint latestPointOf(List<Map<String, Object?>> records) =>
    Trend.of(snapshotsOf(records)).points.last;

/// Where the run that is compared was: on 26 November 2026, at no commit,
/// with the versions of [gateRecord], of the package `gift_list`.
final comparedRunPlace = SnapshotPlace(
  at: DateTime.utc(2026, 11, 26, 10),
  versions: const SnapshotVersions(assay: '0.1.0', assayLints: '0.1.0'),
  package: 'gift_list',
);

/// A result of the gate in [scope], under core with one rule on, to compare
/// with [gateRecord]: in `lib/b.dart` a blocking violation the baseline
/// knows, in `lib/a.dart`, the changed file, a blocking and an advisory one
/// it does not and a suppression; a baseline of 40 entries; 68 of 100
/// coverable lines covered, under a condition on coverage overall of at
/// least 70%, which fails; and 57 of 1,000 code lines duplicated.
AssayResult resultToCompare(ResultScope scope) {
  final known = violationIn('lib/b.dart', line: 3);
  final newLines = scope == ResultScope.changed
      ? const {'lib/a.dart': AllLinesNew()}
      : null;
  return decideGate(
    InputParts(
      scope: scope,
      files: [judged('lib/a.dart'), judged('lib/b.dart')],
      changedFiles: const ['lib/a.dart'],
      violations: [
        known,
        violationIn('lib/a.dart', line: 4),
        advisoryIn('lib/a.dart'),
      ],
      suppressions: [recorded(newSuppressionIn('lib/a.dart'))],
      baseline: baselineWith(known: [known]),
      conditions: [
        conditionOn(
          ConditionTarget.overall,
          lines: (covered: 68, coverable: 100),
          least: 70,
          status: ConditionStatus.failed,
        ),
      ],
      coverage: GateCoverage(
        ProjectCoverage(
          report: 'coverage/lcov.info',
          files: [
            fileCoverage('lib/a.dart', coverable: 40, covered: 20),
            fileCoverage('lib/b.dart', coverable: 60, covered: 48),
          ],
          leftOut: 0,
          outsideProject: 0,
        ),
        newLines: newLines,
      ),
      duplication: GateDuplication(
        ReportedDuplication(
          settings: defaultCloneSettings,
          files: {
            'lib/a.dart': fileDuplication(codeLines: 400, duplicated: 12),
            'lib/b.dart': fileDuplication(
              codeLines: 600,
              duplicated: 45,
              regions: 2,
            ),
          },
          blocks: 2,
        ),
        newLines: newLines,
      ),
    ).input,
  ).result.withBaseline(
    ResultBaseline(
      file: 'assay_baseline.json',
      size: 40,
      removedNow: 0,
      growth: const [],
      known: [known.fingerprint],
    ),
  );
}

/// [result] with its comparison with [then], the point compared with, made
/// as the gate makes it after the run, at [comparedRunPlace].
AssayResult comparedWith(AssayResult result, TrendPoint then) => withComparison(
  result,
  SnapshotComparison.of(then, result, comparedRunPlace),
);

/// [result], a result of the gate, with [comparison] as what it says of
/// the snapshots it was compared with.
AssayResult withComparison(AssayResult result, GateComparison comparison) {
  final gate = result.gate;
  if (gate == null) throw StateError('The result is no result of the gate.');
  return result.withGate(gate.withComparison(comparison));
}
