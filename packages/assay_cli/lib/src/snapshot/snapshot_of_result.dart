import 'dart:convert';

import 'package:assay/assay.dart';
import 'package:assay_cli/src/coverage/file_coverage.dart';
import 'package:assay_cli/src/duplication/project_duplication.dart';
import 'package:assay_cli/src/result/gate_details.dart';
import 'package:assay_cli/src/result/metric_report.dart';
import 'package:assay_cli/src/result/result.dart';
import 'package:assay_cli/src/result/result_baseline.dart';
import 'package:assay_cli/src/result/result_configuration.dart';
import 'package:assay_cli/src/result/result_violation.dart';
import 'package:assay_cli/src/result/verdict.dart';
import 'package:assay_cli/src/snapshot/snapshot.dart';
import 'package:assay_cli/src/snapshot/snapshot_counts.dart';
import 'package:assay_cli/src/snapshot/snapshot_place.dart';
import 'package:crypto/crypto.dart';

/// The snapshot of [result], the result of the gate on the whole project
/// or of `metrics`, of a run at [place].
///
/// The gate's part, its violations and its baseline come from what only
/// the gate knows, the metrics from the metric report, and the line
/// coverage and the duplicated code from whichever of them holds them.
/// Under a configuration error the snapshot holds the configuration and
/// the gate's decision alone: nothing was judged or measured, and no part
/// that is counted is taken for zero.
///
/// Of a judgement of a change, which no snapshot is written of and which a
/// comparison with a snapshot takes as one all the same, it leaves out the
/// violations and the suppressions, which are of the changed files: what
/// it holds of the files besides the gate's decision is of the whole
/// project, the baseline, the line coverage and the duplicated code.
Snapshot snapshotOf(AssayResult result, SnapshotPlace place) {
  final gate = result.gate;
  final measured = _measuredOf(result);
  return Snapshot(
    command: result.command,
    place: place,
    configuration: _configurationOf(result.configuration),
    files: measured?.files,
    gate: gate == null ? null : _gateOf(result, gate),
    violations: measured?.violations,
    baseline: measured?.baseline,
    metrics: measured?.metrics,
    coverage: measured?.coverage,
    duplication: measured?.duplication,
  );
}

/// The parts of a snapshot that are counted.
typedef _Measured = ({
  SnapshotFiles files,
  SnapshotViolations? violations,
  SnapshotBaseline? baseline,
  SnapshotMetrics? metrics,
  CoverageCount? coverage,
  DuplicationCount? duplication,
});

/// The parts of the snapshot of [result] that are counted, or `null` under
/// a configuration error, where nothing was judged or measured: the
/// violations of the gate, the baseline where the gate consulted one, the
/// metrics of the metric report, and the coverage and the duplication of
/// whichever of them holds them.
_Measured? _measuredOf(AssayResult result) {
  if (result.configuration.errors.isNotEmpty) return null;
  final gate = result.gate;
  final metrics = result.metrics;
  return (
    files: SnapshotFiles(
      judged: result.filesJudged,
      notJudged: result.filesNotJudged,
    ),
    violations: gate == null || result.scope == ResultScope.changed
        ? null
        : _violationsOf(result),
    baseline: switch (result.baseline) {
      final baseline? => _baselineOf(baseline),
      null => null,
    },
    metrics: metrics == null ? null : _metricsOf(metrics),
    coverage: gate?.coverage?.project.total ?? metrics?.coverage?.total,
    duplication:
        gate?.duplication?.project.total ?? metrics?.duplication?.total,
  );
}

/// The digest of the rules named [rules]: the first 16 hexadecimal digits
/// of the SHA-256 of their names in sorted order, each on a line of its
/// own.
String rulesDigestOf(Iterable<String> rules) {
  final lines = [
    for (final rule in [...rules]..sort()) '$rule\n',
  ].join();
  return '${sha256.convert(utf8.encode(lines))}'.substring(0, _digestLength);
}

/// How many hexadecimal digits of the SHA-256 the digest of the rules
/// keeps.
const _digestLength = 16;

SnapshotConfiguration _configurationOf(ResultConfiguration configuration) =>
    SnapshotConfiguration(
      preset: configuration.preset,
      rulesOn: configuration.rulesOn.length,
      rules: rulesDigestOf(configuration.rulesOn),
      errors: configuration.errors.length,
    );

SnapshotGate _gateOf(AssayResult result, GateDetails gate) => SnapshotGate(
  verdict: result.verdict,
  failedBecause: result.failedBecause,
  conditions: [
    for (final condition in gate.conditions)
      SnapshotCondition(
        metric: condition.metric,
        on: condition.on,
        bound: condition.bound,
        threshold: condition.threshold,
        value: condition.value,
        status: condition.status,
      ),
  ],
);

/// The violations of [result] counted by tier and by rule, each new or
/// known as the baseline says, with the suppressions of the judged files.
SnapshotViolations _violationsOf(AssayResult result) {
  final byRule = <(String, ViolationSource, Tier), _Tally>{};
  final byTier = {for (final tier in Tier.values) tier: _Tally()};
  for (final violation in result.violations) {
    final known = result.inBaseline.contains(violation.fingerprint);
    byRule
        .putIfAbsent((
          violation.rule,
          violation.source,
          violation.tier,
        ), _Tally.new)
        .add(known: known);
    byTier[violation.tier]?.add(known: known);
  }
  final rules = byRule.keys.toList()
    ..sort((a, b) {
      final byName = a.$1.compareTo(b.$1);
      return byName != 0 ? byName : a.$2.key.compareTo(b.$2.key);
    });
  return SnapshotViolations(
    blocking: _countOf(byTier[Tier.blocking]),
    advisory: _countOf(byTier[Tier.advisory]),
    byRule: [
      for (final key in rules)
        SnapshotRuleCount(
          rule: key.$1,
          source: key.$2,
          tier: key.$3,
          count: _countOf(byRule[key]),
        ),
    ],
    suppressions: result.suppressions.length,
  );
}

SnapshotCount _countOf(_Tally? tally) =>
    SnapshotCount(added: tally?.added ?? 0, known: tally?.known ?? 0);

/// How many violations were counted so far, new and known.
final class _Tally {
  int added = 0;
  int known = 0;

  void add({required bool known}) {
    if (known) {
      this.known++;
    } else {
      added++;
    }
  }
}

SnapshotBaseline _baselineOf(ResultBaseline baseline) => SnapshotBaseline(
  size: baseline.size,
  growthRecords: baseline.growth.length,
  addedSincePreviousCommit: baseline.sincePreviousCommit?.added,
);

SnapshotMetrics _metricsOf(MetricReport report) => SnapshotMetrics(
  codeLines: report.files.fold(0, (sum, file) => sum + file.codeLines),
  byMetric: {
    for (final summary in report.summaries)
      summary.metric: SnapshotMetric(
        limit: report.limitOf(summary.metric).max.max,
        measured: summary.measured,
        sum: report
            .itemsOf(summary.metric)
            .fold(0, (sum, item) => sum + item.value.value),
        highest: summary.highest?.value.value,
        overLimit: summary.overLimit,
        suppressed: summary.suppressed,
        takenOver: summary.takenOver,
      ),
  },
);
