import 'package:assay_cli/src/coverage/file_coverage.dart';
import 'package:assay_cli/src/duplication/project_duplication.dart';
import 'package:assay_cli/src/gate/gate.dart';
import 'package:assay_cli/src/metrics/metric_collection.dart';
import 'package:assay_cli/src/result/condition_outcome.dart';
import 'package:assay_cli/src/result/verdict.dart';
import 'package:assay_cli/src/snapshot/snapshot.dart';
import 'package:assay_cli/src/snapshot/snapshot_counts.dart';
import 'package:assay_cli/src/snapshot/snapshot_json.dart';
import 'package:assay_cli/src/snapshot/snapshot_place.dart';
import 'package:assay_cli/src/trend/snapshots_passed_by.dart';
import 'package:assay_cli/src/trend/trend_events.dart';
import 'package:assay_cli/src/trend/trend_series.dart';
import 'package:meta/meta.dart';

/// How the snapshots of one package moved: one point for each commit they
/// were taken at, in time order, the series of what each point holds and
/// the events between the points.
///
/// A trend judges nothing. It reads what the records say, and a part a
/// record leaves out is a gap in its series, never a zero.
@immutable
final class Trend {
  Trend._({
    required this.points,
    required this.snapshots,
    required this.passedBy,
    required this.package,
  }) : events = List.unmodifiable(eventsOf(points));

  /// The trend of [snapshots], the records of one package in the order
  /// they were read, beside which a reading passed by what [passedBy]
  /// says.
  ///
  /// The snapshots of one commit are one point: the latest record of the
  /// gate and the latest record of `metrics` taken at it, by the moment of
  /// each, and of two at one moment the one read later. A snapshot taken
  /// at no commit is a point alone. The time of a point is that of its
  /// commit, else the moment of its record, and the points are in the
  /// order of their times.
  factory Trend.of(
    Iterable<Snapshot> snapshots, {
    SnapshotsPassedBy? passedBy,
  }) {
    final all = snapshots.toList();
    final byCommit = <String, List<Snapshot>>{};
    final alone = <List<Snapshot>>[];
    for (final snapshot in all) {
      switch (snapshot.place.commit) {
        case final commit?:
          (byCommit[commit.id] ??= []).add(snapshot);
        case null:
          alone.add([snapshot]);
      }
    }
    return Trend._(
      points: List.unmodifiable(
        <TrendPoint>[
          for (final records in [...byCommit.values, ...alone])
            TrendPoint._of(records),
        ]..sort(_inTimeOrder),
      ),
      snapshots: all.length,
      passedBy: passedBy ?? SnapshotsPassedBy(),
      package: all.firstOrNull?.place.package,
    );
  }

  /// The points, in time order.
  final List<TrendPoint> points;

  /// How many snapshots were read, those among them that a later one of
  /// the same commit and command takes the place of.
  final int snapshots;

  /// What the reading passed by: the records of other packages, those it
  /// does not read, and the files that hold no snapshot.
  final SnapshotsPassedBy passedBy;

  /// How many files the reading passed by because they hold no snapshot.
  int get filesSkipped => passedBy.filesSkipped;

  /// The name of the package the snapshots are of, or `null` where its
  /// pubspec states none.
  final String? package;

  /// What changed between the points, in their order: see [eventsOf].
  final List<TrendEvent> events;

  /// The series of the trend, in their order: see [TrendSeries.all].
  List<TrendSeries> get series => TrendSeries.all;

  /// The branches the points were taken on, each once, in the order of
  /// the first point taken on it.
  List<String> get branches =>
      {for (final point in points) ?point.commit?.branch}.toList();
}

/// One point of a trend: what the snapshots of one commit, or one snapshot
/// taken at no commit, say.
@immutable
final class TrendPoint {
  const TrendPoint._({
    required this.at,
    required this.latest,
    required this.versions,
    required bool versionsSaid,
    this.commit,
    this.gate,
    this.metrics,
  }) : _versionsSaid = versionsSaid;

  /// The point that [records], the snapshots of one commit in the order
  /// they were read, make.
  factory TrendPoint._of(List<Snapshot> records) {
    final gate = _latestOf(records, Gate.command);
    final metrics = _latestOf(records, MetricCollection.command);
    final latest = _latestOf(records, null) ?? records.last;
    final commit = latest.place.commit;
    final naming = _latestOf([
      for (final record in records)
        if (record.place.versions.assayLints != null) record,
    ], null);
    return TrendPoint._(
      at: commit?.committedAt ?? latest.place.at,
      latest: latest,
      versions: (naming ?? latest).place.versions,
      versionsSaid:
          naming != null ||
          records.any((record) => record.configuration.errors == 0),
      commit: commit,
      gate: gate,
      metrics: metrics,
    );
  }

  /// The time of the point: when its commit was made, or, at no commit,
  /// when its record was taken.
  final DateTime at;

  /// The commit the point was taken at, or `null` where it was taken at
  /// none.
  final SnapshotCommit? commit;

  /// The latest snapshot of the gate at the point, or `null` where there
  /// is none.
  final Snapshot? gate;

  /// The latest snapshot of `metrics` at the point, or `null` where there
  /// is none.
  final Snapshot? metrics;

  /// The latest snapshot of the point, whichever command took it.
  final Snapshot latest;

  /// The day of the point, as `2026-11-26`.
  String get day => timeText(at).substring(0, _dayLength);

  /// The first seven characters of the name of its commit, or `null` at no
  /// commit.
  String? get shortCommit => switch (commit?.id) {
    final id? when id.length > _shortCommitLength => id.substring(
      0,
      _shortCommitLength,
    ),
    final id => id,
  };

  /// How a sentence refers to the point: by its commit, as `at 9f8e7d6`,
  /// or by its day where it has none, as `on 2026-11-26`.
  String get reference => switch (shortCommit) {
    final commit? => 'at $commit',
    null => 'on $day',
  };

  /// The versions of assay: those of the latest snapshot that names the
  /// version of assay_lints, else those of the latest snapshot. A snapshot
  /// taken under a configuration error may not have found the version of
  /// assay_lints, which it then leaves out.
  final SnapshotVersions versions;

  /// Whether [versions] say what the versions were: a snapshot of the
  /// point names the version of assay_lints, or was taken under a
  /// configuration without errors.
  final bool _versionsSaid;

  /// The versions of assay where they say what they were, or `null` where
  /// every snapshot of the point was taken under a configuration error and
  /// none names the version of assay_lints, so that what it left out is no
  /// change of the version.
  SnapshotVersions? get versionsSaid => _versionsSaid ? versions : null;

  /// The configuration of the latest snapshot that was taken under one
  /// without errors, or `null` where every snapshot of the point was taken
  /// under a configuration in error, which judged and measured nothing.
  SnapshotConfiguration? get configuration => _latestOf([
    for (final snapshot in [?gate, ?metrics])
      if (snapshot.configuration.errors == 0) snapshot,
  ], null)?.configuration;

  /// What the gate decided, or `null` where the point has no snapshot of
  /// the gate.
  SnapshotGate? get decision => gate?.gate;

  /// The verdict of the gate, or `null` where the point has no snapshot of
  /// the gate.
  Verdict? get verdict => decision?.verdict;

  /// The violations the gate found, or `null` where it judged nothing.
  SnapshotViolations? get violations => gate?.violations;

  /// How many entries the baseline held, or `null` where the gate judged
  /// nothing: a snapshot of the gate that judged and holds no baseline was
  /// taken in a project without a baseline file, which holds none.
  int? get baselineSize => switch (gate) {
    Snapshot(files: _?, :final baseline) => baseline?.size ?? 0,
    _ => null,
  };

  /// The line coverage: that of the gate, which its conditions judged,
  /// else that of `metrics`; `null` where neither holds one.
  CoverageCount? get coverage => gate?.coverage ?? metrics?.coverage;

  /// The duplicated code: that of the gate, which its conditions judged,
  /// else that of `metrics`; `null` where neither holds it.
  DuplicationCount? get duplication =>
      gate?.duplication ?? metrics?.duplication;

  /// The aggregates of the metrics, or `null` where the point has no
  /// snapshot of `metrics` that measured.
  SnapshotMetrics? get measured => metrics?.metrics;

  /// The gate conditions that were judged, passed or failed, in their
  /// order; none where the point has no snapshot of the gate.
  List<SnapshotCondition> get conditionsJudged => [
    for (final condition in decision?.conditions ?? const <SnapshotCondition>[])
      if (condition.status != ConditionStatus.notJudged) condition,
  ];

  /// The characters of a time up to its day.
  static const _dayLength = 10;

  /// How many characters of the name of a commit a point is shown by.
  static const _shortCommitLength = 7;
}

/// The latest of [records] of [command], or of any command where it is
/// `null`: the one of the latest moment, and of two at one moment the
/// later in [records].
Snapshot? _latestOf(List<Snapshot> records, String? command) {
  Snapshot? latest;
  for (final record in records) {
    if (command != null && record.command != command) continue;
    if (latest == null || !record.place.at.isBefore(latest.place.at)) {
      latest = record;
    }
  }
  return latest;
}

/// The order of [a] and [b] in a trend: by their times, then by the
/// moments of their latest snapshots, then by the names of their commits.
int _inTimeOrder(TrendPoint a, TrendPoint b) {
  final byTime = a.at.compareTo(b.at);
  if (byTime != 0) return byTime;
  final byMoment = a.latest.place.at.compareTo(b.latest.place.at);
  if (byMoment != 0) return byMoment;
  return (a.commit?.id ?? '').compareTo(b.commit?.id ?? '');
}
