/// The events of a trend: what changed between two of its points that a
/// series does not say by itself.
library;

import 'package:assay_cli/src/result/condition_outcome.dart';
import 'package:assay_cli/src/result/metric_values.dart';
import 'package:assay_cli/src/result/verdict.dart';
import 'package:assay_cli/src/snapshot/snapshot.dart';
import 'package:assay_cli/src/snapshot/snapshot_counts.dart';
import 'package:assay_cli/src/snapshot/snapshot_place.dart';
import 'package:assay_cli/src/trend/trend.dart';
import 'package:meta/meta.dart';

/// One event of a trend: something that changed at [point] since
/// [earlier], the last point before it that holds what changed.
///
/// The kinds are a closed list, in this order at one point: the preset
/// changed, the version of assay or of assay_lints changed, the rules on
/// changed, the limit of a metric changed, the baseline grew, the gate's
/// verdict changed, and a gate condition went from passed to failed or
/// back. A baseline that shrinks and a share that moves without crossing a
/// condition are in the series and are no event.
@immutable
sealed class TrendEvent {
  /// Creates the event at [point] since [earlier].
  const TrendEvent(this.point, this.earlier);

  /// The point the event is at.
  final TrendPoint point;

  /// The last point before [point] that holds what changed.
  final TrendPoint earlier;

  /// What changed, as one sentence, with [arrow] between what was and what
  /// is, such as `The preset changed: recommended -> strict.` The text of
  /// the records stands in it as it is, to be shown as its form shows it.
  String sentence({required String arrow});
}

/// The preset the project adopts changed.
final class PresetChanged extends TrendEvent {
  /// Creates the event of the preset [before] that is [after] at [point].
  const PresetChanged(super.point, super.earlier, this.before, this.after);

  /// The preset before, or `null` where the rule map was none of a preset.
  final String? before;

  /// The preset after.
  final String? after;

  @override
  String sentence({required String arrow}) =>
      'The preset changed: ${before ?? 'none'} $arrow ${after ?? 'none'}.';
}

/// The version of assay's program or of assay_lints changed.
final class VersionChanged extends TrendEvent {
  /// Creates the event of the versions [before] that are [after] at
  /// [point].
  const VersionChanged(super.point, super.earlier, this.before, this.after);

  /// The versions before.
  final SnapshotVersions before;

  /// The versions after.
  final SnapshotVersions after;

  @override
  String sentence({required String arrow}) {
    final changes = [
      if (before.assay != after.assay)
        ('assay', '${before.assay} $arrow ${after.assay}'),
      if (before.assayLints != after.assayLints)
        (
          'assay_lints',
          '${before.assayLints ?? 'none'} $arrow ${after.assayLints ?? 'none'}',
        ),
    ];
    return switch (changes) {
      [(final name, final change)] => 'The version of $name changed: $change.',
      _ =>
        'The versions changed: '
            '${[for (final (name, change) in changes) '$name $change'].join(', ')}.',
    };
  }
}

/// The rules that are on changed: their digest differs.
final class RulesChanged extends TrendEvent {
  /// Creates the event of the rules on under [before] that are those of
  /// [after] at [point].
  const RulesChanged(super.point, super.earlier, this.before, this.after);

  /// The configuration before.
  final SnapshotConfiguration before;

  /// The configuration after.
  final SnapshotConfiguration after;

  @override
  String sentence({required String arrow}) {
    final counts =
        'The rules on changed: ${before.rulesOn} $arrow '
        '${after.rulesOn}';
    return before.rulesOn == after.rulesOn
        ? '$counts, not all the same ones.'
        : '$counts.';
  }
}

/// The limit of a metric changed.
final class LimitChanged extends TrendEvent {
  /// Creates the event of the [limits] of [metric], before and at [point].
  const LimitChanged(
    super.point,
    super.earlier,
    this.metric, {
    required this.limits,
  });

  /// The metric whose limit changed.
  final Metric metric;

  /// The limit before and after, `null` for none.
  final ({int? before, int? after}) limits;

  @override
  String sentence({required String arrow}) =>
      'The limit of ${metric.label} changed: ${limits.before ?? 'none'} '
      '$arrow ${limits.after ?? 'none'}.';
}

/// The baseline holds more entries than before.
final class BaselineGrew extends TrendEvent {
  /// Creates the event of the baseline of [before] entries that holds
  /// [after] at [point].
  const BaselineGrew(super.point, super.earlier, this.before, this.after);

  /// How many entries it held before.
  final int before;

  /// How many it holds after.
  final int after;

  @override
  String sentence({required String arrow}) {
    final grown = after - before;
    return 'The baseline grew by ${grown == 1 ? '1 entry' : '$grown entries'}: '
        '$before $arrow $after.';
  }
}

/// The gate passed where it failed before, or failed where it passed.
final class GateChanged extends TrendEvent {
  /// Creates the event of the gate's [decision] at [point], which differs
  /// from its verdict at [earlier].
  const GateChanged(super.point, super.earlier, this.decision);

  /// What the gate decided at [point].
  final SnapshotGate decision;

  @override
  String sentence({required String arrow}) => switch (decision.verdict) {
    Verdict.pass => 'The gate passed; it failed ${earlier.reference}.',
    Verdict.fail =>
      'The gate failed (${decision.failedBecause.map((reason) => reason.key).join(', ')}); '
          'it passed ${earlier.reference}.',
  };
}

/// A gate condition passed where it failed before, or failed where it
/// passed.
final class ConditionChanged extends TrendEvent {
  /// Creates the event of [condition], judged at [point] otherwise than at
  /// [earlier].
  const ConditionChanged(super.point, super.earlier, this.condition);

  /// The condition as it was judged at [point].
  final SnapshotCondition condition;

  @override
  String sentence({required String arrow}) {
    final name = switch (condition.on) {
      ConditionTarget.newLines => '${condition.metric} on the new lines',
      ConditionTarget.overall => '${condition.metric} overall',
    };
    final bound = switch (condition.bound) {
      ConditionBound.least => 'at least',
      ConditionBound.most => 'at most',
    };
    final (now, then) = condition.status == ConditionStatus.passed
        ? ('passed', 'failed')
        : ('failed', 'passed');
    return 'The condition on $name ($bound ${condition.threshold}%) $now; '
        'it $then ${earlier.reference}.';
  }
}

/// The events between [points], the points of a trend in time order: each
/// between a point and the last earlier point that holds what it is about.
///
/// The preset and the rules are compared between points taken under a
/// configuration without errors, the versions between all points whose
/// versions say what they were (see [TrendPoint.versionsSaid]), a limit
/// between points that measured the metrics, the baseline between points
/// where the gate judged, the verdict between points of the gate, and a
/// condition, told by its metric, what it counts and its bound, between
/// points where it was judged.
List<TrendEvent> eventsOf(List<TrendPoint> points) {
  final watches = _watches();
  final conditions = _ConditionWatches();
  return [
    for (final point in points) ...[
      for (final watch in watches) ?watch.at(point),
      ...conditions.at(point),
    ],
  ];
}

/// The parts of the points that the events of every kind but those of a
/// gate condition are about, in the order of the kinds.
List<_Watch<Object>> _watches() => [
  _Watch<SnapshotConfiguration>(
    (point, earlier, before, after) => before.preset == after.preset
        ? null
        : PresetChanged(point, earlier, before.preset, after.preset),
    (point) => point.configuration,
  ),
  _Watch<SnapshotVersions>(
    (point, earlier, before, after) =>
        before.assay == after.assay && before.assayLints == after.assayLints
        ? null
        : VersionChanged(point, earlier, before, after),
    (point) => point.versionsSaid,
  ),
  _Watch<SnapshotConfiguration>(
    (point, earlier, before, after) => before.rules == after.rules
        ? null
        : RulesChanged(point, earlier, before, after),
    (point) => point.configuration,
  ),
  for (final metric in Metric.values) _limitWatch(metric),
  _Watch<int>(
    (point, earlier, before, after) =>
        after > before ? BaselineGrew(point, earlier, before, after) : null,
    (point) => point.baselineSize,
  ),
  _Watch<SnapshotGate>(
    (point, earlier, before, after) => before.verdict == after.verdict
        ? null
        : GateChanged(point, earlier, after),
    (point) => point.decision,
  ),
];

_Watch<SnapshotMetric> _limitWatch(Metric metric) => _Watch(
  (point, earlier, before, after) => before.limit == after.limit
      ? null
      : LimitChanged(
          point,
          earlier,
          metric,
          limits: (before: before.limit, after: after.limit),
        ),
  (point) => point.measured?.byMetric[metric],
);

/// What makes an event of [point] and [earlier], whose parts are [before]
/// and [after], or `null` where they differ in nothing it is about.
typedef _EventOf<T> =
    TrendEvent? Function(
      TrendPoint point,
      TrendPoint earlier,
      T before,
      T after,
    );

/// One part of the points that an event is about, with the last point
/// seen that holds it.
final class _Watch<T extends Object> {
  _Watch(this._eventOf, [this._partOf]);

  final _EventOf<T> _eventOf;
  final T? Function(TrendPoint point)? _partOf;
  (TrendPoint, T)? _last;

  /// The event at [point], the next point in time order, or `null` where
  /// it holds no such part or nothing changed since the last that did.
  TrendEvent? at(TrendPoint point) => switch (_partOf?.call(point)) {
    final part? => seen(point, part),
    null => null,
  };

  /// The event at [point], the next point in time order, which holds
  /// [part], or `null` where nothing changed since the last that held one.
  TrendEvent? seen(TrendPoint point, T part) {
    final last = _last;
    _last = (point, part);
    if (last == null) return null;
    final (earlier, before) = last;
    return _eventOf(point, earlier, before, part);
  }
}

/// The gate conditions of the points, each told by its metric, what it
/// counts and its bound, with the last point seen that judged it.
final class _ConditionWatches {
  final _watches =
      <(String, ConditionTarget, ConditionBound), _Watch<SnapshotCondition>>{};

  /// The events of the conditions judged at [point], the next point in time
  /// order, in their order.
  List<TrendEvent> at(TrendPoint point) => [
    for (final condition in point.conditionsJudged)
      ?_watches
          .putIfAbsent(
            (condition.metric, condition.on, condition.bound),
            () => _Watch(
              (point, earlier, before, after) => before.status == after.status
                  ? null
                  : ConditionChanged(point, earlier, after),
            ),
          )
          .seen(point, condition),
  ];
}
