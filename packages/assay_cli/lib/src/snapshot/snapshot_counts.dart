/// The counted parts of a snapshot: the violations of the gate, its
/// baseline, and the aggregates of the metrics.
library;

import 'package:assay/assay.dart';
import 'package:assay_cli/src/result/metric_values.dart';
import 'package:assay_cli/src/result/result_violation.dart';
import 'package:meta/meta.dart';

/// How many violations the baseline holds, and how many it does not.
@immutable
final class SnapshotCount {
  /// Creates the count of [added] violations the baseline does not hold
  /// and [known] ones it holds.
  const SnapshotCount({required this.added, required this.known});

  /// How many violations the baseline does not hold: the new ones. Without
  /// a baseline file every violation is new.
  final int added;

  /// How many violations the baseline holds.
  final int known;

  /// Both together.
  int get total => added + known;
}

/// How many violations of one rule the gate found.
@immutable
final class SnapshotRuleCount {
  /// Creates the count of the violations of [rule], of [tier], from
  /// [source].
  const SnapshotRuleCount({
    required this.rule,
    required this.source,
    required this.tier,
    required this.count,
  });

  /// The name of the rule, or of the SDK lint or the check.
  final String rule;

  /// Where its violations come from.
  final ViolationSource source;

  /// The tier of the rule.
  final Tier tier;

  /// How many of its violations are new and how many known.
  final SnapshotCount count;
}

/// The violations the gate found, as counts: by tier and by rule, with the
/// suppressions of the judged files. A violation that a suppression hides
/// is not counted.
@immutable
final class SnapshotViolations {
  /// Creates the counts of the violations.
  SnapshotViolations({
    required this.blocking,
    required this.advisory,
    required Iterable<SnapshotRuleCount> byRule,
    required this.suppressions,
  }) : byRule = List.unmodifiable(byRule);

  /// The violations of blocking rules.
  final SnapshotCount blocking;

  /// The violations of advisory rules.
  final SnapshotCount advisory;

  /// The violations of each rule that has any, in the order of the names
  /// of the rules, and of their sources for one name.
  final List<SnapshotRuleCount> byRule;

  /// How many suppressions the judged files hold.
  final int suppressions;
}

/// The baseline after the run of the gate.
@immutable
final class SnapshotBaseline {
  /// Creates the record of a baseline of [size] entries.
  const SnapshotBaseline({
    required this.size,
    required this.growthRecords,
    this.addedSincePreviousCommit,
  });

  /// How many entries the baseline holds.
  final int size;

  /// How many growth records the baseline file holds.
  final int growthRecords;

  /// How many entries the baseline holds that it did not hold at the
  /// commit before the one that was checked out, or `null` where there is
  /// no such commit to read it at.
  final int? addedSincePreviousCommit;
}

/// The aggregates of the metrics of the project.
@immutable
final class SnapshotMetrics {
  /// Creates the aggregates of the metrics of [codeLines] code lines.
  SnapshotMetrics({
    required this.codeLines,
    required Map<Metric, SnapshotMetric> byMetric,
  }) : byMetric = Map.unmodifiable(byMetric);

  /// How many code lines the files measured hold.
  final int codeLines;

  /// The aggregate of each metric, in the order of the metrics.
  final Map<Metric, SnapshotMetric> byMetric;
}

/// The aggregate of one metric over the project.
@immutable
final class SnapshotMetric {
  /// Creates the aggregate of a metric measured [measured] times.
  const SnapshotMetric({
    required this.measured,
    required this.sum,
    required this.overLimit,
    required this.suppressed,
    required this.takenOver,
    this.limit,
    this.highest,
  });

  /// The limit the configuration sets, or `null` where it sets none: no
  /// rule limits the metric, its rule is not on, or it has no number.
  final int? limit;

  /// How many functions, classes or files were measured.
  final int measured;

  /// The sum of the values: with [measured], their mean.
  final int sum;

  /// The highest value, or `null` where nothing was measured.
  final int? highest;

  /// How many values are over their limit, suppressed, taken over or not.
  final int overLimit;

  /// How many of those a suppression silences.
  final int suppressed;

  /// How many of those the violation of another limit rule takes over.
  final int takenOver;
}
