import 'package:assay_cli/src/coverage/file_coverage.dart';
import 'package:assay_cli/src/duplication/project_duplication.dart';
import 'package:assay_cli/src/result/condition_outcome.dart';
import 'package:assay_cli/src/result/verdict.dart';
import 'package:assay_cli/src/snapshot/snapshot_counts.dart';
import 'package:assay_cli/src/snapshot/snapshot_place.dart';
import 'package:meta/meta.dart';

/// One record of one run of `gate` or of `metrics` on the whole project,
/// written only where `--snapshot` asks for it: when and where the run
/// was, the configuration, and what the run judged or measured, as counts.
///
/// It is not the baseline, which is a committed record of the violations a
/// project already had. assay keeps no snapshot itself and reads one only
/// where it is named.
///
/// The gate records its judgement: the verdict, the violations by tier and
/// by rule, the suppressions and the baseline. `metrics` records its
/// measurement: the code lines and the aggregates of each metric. Either
/// records the line coverage and the duplicated code where its result
/// holds them. Under a configuration error, where nothing is judged or
/// measured, a record holds the configuration, the gate's verdict and why
/// it fails, and none of the parts that are counted.
@immutable
final class Snapshot {
  /// Creates the record of a run of [command] at [place] under
  /// [configuration], with the parts its result holds.
  const Snapshot({
    required this.command,
    required this.place,
    required this.configuration,
    this.files,
    this.gate,
    this.violations,
    this.baseline,
    this.metrics,
    this.coverage,
    this.duplication,
  });

  /// The name of the record, which it holds under `schema` with its
  /// version: `assay.snapshot/1`.
  static const name = 'assay.snapshot';

  /// The version of the record. A field may be added within it, and a
  /// reader passes by a field it does not know; a field removed, or one
  /// that changes what it means, takes a new version.
  static const version = 1;

  /// The name and the version of the record, as it holds them.
  static const schema = '$name/$version';

  /// The command that ran: `gate` or `metrics`.
  final String command;

  /// When and where the run was.
  final SnapshotPlace place;

  /// The configuration the run was made under.
  final SnapshotConfiguration configuration;

  /// How many files were judged, or measured, and how many not; `null`
  /// under a configuration error.
  final SnapshotFiles? files;

  /// What the gate decided; `null` in a record of `metrics`.
  final SnapshotGate? gate;

  /// The violations the gate found; `null` in a record of `metrics` and
  /// under a configuration error.
  final SnapshotViolations? violations;

  /// The baseline after the run of the gate; `null` in a record of
  /// `metrics`, under a configuration error and where the project has no
  /// baseline file.
  final SnapshotBaseline? baseline;

  /// The aggregates of the metrics; `null` in a record of the gate and
  /// under a configuration error.
  final SnapshotMetrics? metrics;

  /// The line coverage of the project, where the run was given a coverage
  /// report.
  final CoverageCount? coverage;

  /// The duplicated code of the project, where the gate was asked to judge
  /// it, or where `duplicated_code` is on for `metrics`.
  final DuplicationCount? duplication;
}

/// The configuration a snapshot was taken under.
@immutable
final class SnapshotConfiguration {
  /// Creates the record of a configuration.
  const SnapshotConfiguration({
    required this.rulesOn,
    required this.rules,
    required this.errors,
    this.preset,
  });

  /// The name of the preset the project adopts, or `null` where the rule
  /// map in effect is not one of a preset.
  final String? preset;

  /// How many of assay's rules are on. The SDK lints a preset enables are
  /// not counted: a change of them shows as a change of the version of the
  /// preset.
  final int rulesOn;

  /// The digest of the names of the rules that are on: the first 16
  /// hexadecimal digits of the SHA-256 of the names in sorted order, each
  /// on a line of its own. Two snapshots with the same digest were taken
  /// with the same rules on.
  final String rules;

  /// How many configuration errors there are. With one, nothing is judged
  /// and nothing is measured.
  final int errors;
}

/// How many files a run judged, or measured, and how many it did not
/// because they do not compile.
@immutable
final class SnapshotFiles {
  /// Creates the count of [judged] and [notJudged] files.
  const SnapshotFiles({required this.judged, required this.notJudged});

  /// How many files were judged, or measured.
  final int judged;

  /// How many files were not, because they do not compile.
  final int notJudged;
}

/// What the gate decided in a run that a snapshot records.
@immutable
final class SnapshotGate {
  /// Creates the record of [verdict], with the reasons it fails and the
  /// conditions of the gate.
  SnapshotGate({
    required this.verdict,
    required Iterable<FailureReason> failedBecause,
    required Iterable<SnapshotCondition> conditions,
  }) : failedBecause = List.unmodifiable(failedBecause),
       conditions = List.unmodifiable(conditions);

  /// Whether the gate passed.
  final Verdict verdict;

  /// The ways in which it failed, in the order of the result; empty where
  /// it passed.
  final List<FailureReason> failedBecause;

  /// What became of each gate condition the configuration writes, in the
  /// order of the conditions.
  final List<SnapshotCondition> conditions;
}

/// What became of one condition of the gate in a run that a snapshot
/// records.
@immutable
final class SnapshotCondition {
  /// Creates the record of the condition on [metric] over [on].
  const SnapshotCondition({
    required this.metric,
    required this.on,
    required this.bound,
    required this.threshold,
    required this.status,
    this.value,
  });

  /// The metric the condition is on, as the result schema names it, such
  /// as `coverage`.
  final String metric;

  /// What the condition counts.
  final ConditionTarget on;

  /// Whether [threshold] is a floor or a ceiling.
  final ConditionBound bound;

  /// The threshold, in percent, as the configuration writes it.
  final num threshold;

  /// The share that was measured, in percent, as the result shows it;
  /// `null` where nothing was counted.
  final double? value;

  /// What became of the condition.
  final ConditionStatus status;
}
