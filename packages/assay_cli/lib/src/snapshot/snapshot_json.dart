/// The JSON form of a snapshot: one object, as the record
/// `assay.snapshot/1` writes it and as its description in
/// `lib/schema/assay_snapshot_1.schema.json` says.
library;

import 'package:assay/assay.dart';
import 'package:assay_cli/src/coverage/file_coverage.dart';
import 'package:assay_cli/src/duplication/project_duplication.dart';
import 'package:assay_cli/src/result/verdict.dart';
import 'package:assay_cli/src/snapshot/snapshot.dart';
import 'package:assay_cli/src/snapshot/snapshot_counts.dart';
import 'package:assay_cli/src/snapshot/snapshot_place.dart';

/// [snapshot] as the JSON object the record is: the fields that say when
/// and where the run was and under which configuration, in every record,
/// and the parts that are counted where the snapshot holds them, left out
/// where it does not.
Map<String, Object?> snapshotJson(Snapshot snapshot) => {
  'schema': Snapshot.schema,
  'command': snapshot.command,
  'at': timeText(snapshot.place.at),
  'commit': switch (snapshot.place.commit) {
    final commit? => _commit(commit),
    null => null,
  },
  'versions': {
    'assay': snapshot.place.versions.assay,
    'assayLints': snapshot.place.versions.assayLints,
  },
  'package': snapshot.place.package,
  'configuration': _configuration(snapshot.configuration),
  if (snapshot.files case final files?)
    'files': {'judged': files.judged, 'notJudged': files.notJudged},
  if (snapshot.gate case final gate?) 'gate': _gate(gate),
  if (snapshot.violations case final violations?)
    'violations': _violations(violations),
  if (snapshot.baseline case final baseline?) 'baseline': _baseline(baseline),
  if (snapshot.metrics case final metrics?) 'metrics': _metrics(metrics),
  if (snapshot.coverage case final coverage?) 'coverage': _coverage(coverage),
  if (snapshot.duplication case final duplication?)
    'duplication': _duplication(duplication),
};

/// [moment], a moment in UTC to the second, as the record writes a time:
/// `2026-11-26T10:00:00Z`.
String timeText(DateTime moment) =>
    '${moment.toUtc().toIso8601String().substring(0, _toTheSecond)}Z';

/// The characters of an ISO 8601 time up to its seconds.
const _toTheSecond = 19;

Map<String, Object?> _commit(SnapshotCommit commit) => {
  'id': commit.id,
  'committedAt': timeText(commit.committedAt),
  'branch': commit.branch,
};

Map<String, Object?> _configuration(SnapshotConfiguration configuration) => {
  'preset': configuration.preset,
  'rulesOn': configuration.rulesOn,
  'rules': configuration.rules,
  'errors': configuration.errors,
};

Map<String, Object?> _gate(SnapshotGate gate) => {
  'verdict': switch (gate.verdict) {
    Verdict.pass => 'pass',
    Verdict.fail => 'fail',
  },
  'failedBecause': [for (final reason in gate.failedBecause) reason.key],
  'conditions': [
    for (final condition in gate.conditions)
      {
        'metric': condition.metric,
        'on': condition.on.key,
        'bound': condition.bound.key,
        'threshold': condition.threshold,
        'value': condition.value,
        'status': condition.status.key,
      },
  ],
};

Map<String, Object?> _violations(SnapshotViolations violations) => {
  'blocking': _count(violations.blocking),
  'advisory': _count(violations.advisory),
  'byRule': [
    for (final rule in violations.byRule)
      {
        'rule': rule.rule,
        'source': rule.source.key,
        'tier': tierKeys[rule.tier],
        ..._count(rule.count),
      },
  ],
  'suppressions': violations.suppressions,
};

Map<String, Object?> _count(SnapshotCount count) => {
  'new': count.added,
  'known': count.known,
};

Map<String, Object?> _baseline(SnapshotBaseline baseline) => {
  'size': baseline.size,
  'growthRecords': baseline.growthRecords,
  'addedSincePreviousCommit': baseline.addedSincePreviousCommit,
};

Map<String, Object?> _metrics(SnapshotMetrics metrics) => {
  'codeLines': metrics.codeLines,
  'byMetric': {
    for (final MapEntry(key: metric, value: aggregate)
        in metrics.byMetric.entries)
      metric.name: {
        'limit': aggregate.limit,
        'measured': aggregate.measured,
        'sum': aggregate.sum,
        'highest': aggregate.highest,
        'overLimit': aggregate.overLimit,
        'suppressed': aggregate.suppressed,
        'takenOver': aggregate.takenOver,
      },
  },
};

Map<String, Object?> _coverage(CoverageCount count) => {
  'coverableLines': count.coverable,
  'coveredLines': count.covered,
  'percent': count.percent,
};

Map<String, Object?> _duplication(DuplicationCount count) => {
  'codeLines': count.codeLines,
  'duplicatedLines': count.duplicatedLines,
  'percent': count.percent,
};

/// The key the record gives each tier.
const Map<Tier, String> tierKeys = {
  Tier.blocking: 'blocking',
  Tier.advisory: 'advisory',
};
