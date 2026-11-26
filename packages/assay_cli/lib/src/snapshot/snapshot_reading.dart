/// The reading of a snapshot from the JSON object of its record, which
/// refuses what is not a record of `assay.snapshot/1` and says why.
library;

import 'package:assay_cli/src/coverage/file_coverage.dart';
import 'package:assay_cli/src/duplication/project_duplication.dart';
import 'package:assay_cli/src/gate/gate.dart';
import 'package:assay_cli/src/metrics/metric_collection.dart';
import 'package:assay_cli/src/result/condition_outcome.dart';
import 'package:assay_cli/src/result/metric_values.dart';
import 'package:assay_cli/src/result/result_violation.dart';
import 'package:assay_cli/src/result/verdict.dart';
import 'package:assay_cli/src/snapshot/snapshot.dart';
import 'package:assay_cli/src/snapshot/snapshot_counts.dart';
import 'package:assay_cli/src/snapshot/snapshot_json.dart';
import 'package:assay_cli/src/snapshot/snapshot_place.dart';
import 'package:meta/meta.dart';

/// A JSON value is no record of a snapshot that this version of assay
/// reads.
@immutable
final class SnapshotFormatException implements Exception {
  /// Creates the exception; [why] says what is wrong, as the end of a
  /// sentence, [namesNoSnapshot] whether the value is no record of a
  /// snapshot of any version, and [newerSchema] the newer version of the
  /// record that it is of, if it is.
  const SnapshotFormatException(
    this.why, {
    this.namesNoSnapshot = false,
    this.newerSchema,
  });

  /// What is wrong with the value.
  final String why;

  /// The schema of the newer version of the record that the value is of,
  /// such as `assay.snapshot/2`, or `null` where it is of none.
  final String? newerSchema;

  /// Whether the value is no record of a snapshot at all, of this version
  /// or another: it is no JSON object, or names no schema of a snapshot. A
  /// record of a newer version, or of this one that lacks a field, is a
  /// record of a snapshot all the same.
  final bool namesNoSnapshot;

  @override
  String toString() => why;
}

/// The snapshot that [json], the JSON object of a record, holds. A field it
/// does not know is passed by, and a field that may be `null` may be left
/// out.
///
/// Throws a [SnapshotFormatException] when [json] is no object, names
/// another schema or a newer version of this one, or lacks a field that a
/// record of this version holds or holds it in another form.
Snapshot snapshotOfJson(Object? json) {
  if (json is! Map<String, Object?>) {
    throw const SnapshotFormatException(
      'it is no JSON object',
      namesNoSnapshot: true,
    );
  }
  _checkSchema(json['schema']);
  final record = _Fields(json, '');
  final measured = _measuredParts(record);
  return Snapshot(
    command: record.keyed('command', const {
      Gate.command: Gate.command,
      MetricCollection.command: MetricCollection.command,
    }),
    place: _placeOf(record),
    configuration: _configurationOf(record.part('configuration')),
    files: measured.files,
    gate: switch (record.partOrNull('gate')) {
      final gate? => _gateOf(gate),
      null => null,
    },
    violations: measured.violations,
    baseline: measured.baseline,
    metrics: measured.metrics,
    coverage: measured.coverage,
    duplication: measured.duplication,
  );
}

/// Refuses a record whose [schema] is not `assay.snapshot/1`.
void _checkSchema(Object? schema) {
  switch (schema) {
    case Snapshot.schema:
      return;
    case final String named when _isNewer(named):
      throw SnapshotFormatException(
        'it is of `$named`, a newer version than `${Snapshot.schema}`, '
        'which a later version of assay reads',
        newerSchema: named,
      );
    case final String named:
      throw SnapshotFormatException(
        'it is of the schema `$named`, not `${Snapshot.schema}`',
        namesNoSnapshot: !named.startsWith('${Snapshot.name}/'),
      );
    default:
      throw const SnapshotFormatException(
        'it names no schema',
        namesNoSnapshot: true,
      );
  }
}

/// Whether [schema] names a later version of the record.
bool _isNewer(String schema) {
  const prefix = '${Snapshot.name}/';
  if (!schema.startsWith(prefix)) return false;
  final version = int.tryParse(schema.substring(prefix.length));
  return version != null && version > Snapshot.version;
}

SnapshotPlace _placeOf(_Fields record) {
  final versions = record.part('versions');
  return SnapshotPlace(
    at: record.time('at'),
    commit: switch (record.partOrNull('commit')) {
      final commit? => SnapshotCommit(
        id: commit.text('id'),
        committedAt: commit.time('committedAt'),
        branch: commit.textOrNull('branch'),
      ),
      null => null,
    },
    versions: SnapshotVersions(
      assay: versions.text('assay'),
      assayLints: versions.textOrNull('assayLints'),
    ),
    package: record.textOrNull('package'),
  );
}

SnapshotConfiguration _configurationOf(_Fields configuration) =>
    SnapshotConfiguration(
      preset: configuration.textOrNull('preset'),
      rulesOn: configuration.count('rulesOn'),
      rules: configuration.text('rules'),
      errors: configuration.count('errors'),
    );

/// The parts of [record] that are counted, each `null` where the record
/// leaves it out.
({
  SnapshotFiles? files,
  SnapshotViolations? violations,
  SnapshotBaseline? baseline,
  SnapshotMetrics? metrics,
  CoverageCount? coverage,
  DuplicationCount? duplication,
})
_measuredParts(_Fields record) => (
  files: record
      .partOrNull('files')
      ?.into(
        (files) => SnapshotFiles(
          judged: files.count('judged'),
          notJudged: files.count('notJudged'),
        ),
      ),
  violations: record.partOrNull('violations')?.into(_violationsOf),
  baseline: record
      .partOrNull('baseline')
      ?.into(
        (baseline) => SnapshotBaseline(
          size: baseline.count('size'),
          growthRecords: baseline.count('growthRecords'),
          addedSincePreviousCommit: baseline.countOrNull(
            'addedSincePreviousCommit',
          ),
        ),
      ),
  metrics: record.partOrNull('metrics')?.into(_metricsOf),
  coverage: record
      .partOrNull('coverage')
      ?.into(
        (coverage) => CoverageCount(
          coverable: coverage.count('coverableLines'),
          covered: coverage.count('coveredLines'),
        ),
      ),
  duplication: record
      .partOrNull('duplication')
      ?.into(
        (duplication) => DuplicationCount(
          codeLines: duplication.count('codeLines'),
          duplicatedLines: duplication.count('duplicatedLines'),
        ),
      ),
);

SnapshotGate _gateOf(_Fields gate) => SnapshotGate(
  verdict: gate.keyed('verdict', const {
    'pass': Verdict.pass,
    'fail': Verdict.fail,
  }),
  failedBecause: [
    for (final reason in gate.listOf('failedBecause'))
      reason.keyedValue({
        for (final reason in FailureReason.values) reason.key: reason,
      }),
  ],
  conditions: [
    for (final condition in gate.listOf('conditions'))
      condition.object.into(
        (condition) => SnapshotCondition(
          metric: condition.text('metric'),
          on: condition.keyed('on', {
            for (final target in ConditionTarget.values) target.key: target,
          }),
          bound: condition.keyed('bound', {
            for (final bound in ConditionBound.values) bound.key: bound,
          }),
          threshold: condition.number('threshold'),
          value: condition.numberOrNull('value')?.toDouble(),
          status: condition.keyed('status', {
            for (final status in ConditionStatus.values) status.key: status,
          }),
        ),
      ),
  ],
);

SnapshotViolations _violationsOf(_Fields violations) => SnapshotViolations(
  blocking: _countOf(violations.part('blocking')),
  advisory: _countOf(violations.part('advisory')),
  byRule: [
    for (final rule in violations.listOf('byRule'))
      rule.object.into(
        (rule) => SnapshotRuleCount(
          rule: rule.text('rule'),
          source: rule.keyed('source', {
            for (final source in ViolationSource.values) source.key: source,
          }),
          tier: rule.keyed('tier', {
            for (final MapEntry(:key, :value) in tierKeys.entries) value: key,
          }),
          count: _countOf(rule),
        ),
      ),
  ],
  suppressions: violations.count('suppressions'),
);

SnapshotCount _countOf(_Fields count) =>
    SnapshotCount(added: count.count('new'), known: count.count('known'));

SnapshotMetrics _metricsOf(_Fields metrics) {
  final byMetric = metrics.part('byMetric');
  return SnapshotMetrics(
    codeLines: metrics.count('codeLines'),
    byMetric: {
      for (final metric in Metric.values)
        metric: byMetric
            .part(metric.name)
            .into(
              (aggregate) => SnapshotMetric(
                limit: aggregate.countOrNull('limit'),
                measured: aggregate.count('measured'),
                sum: aggregate.count('sum'),
                highest: aggregate.countOrNull('highest'),
                overLimit: aggregate.count('overLimit'),
                suppressed: aggregate.count('suppressed'),
                takenOver: aggregate.count('takenOver'),
              ),
            ),
    },
  );
}

/// One JSON object of a record that is read, at its place in the record,
/// such as `violations.blocking`: each of its fields is read in the form a
/// record of this version holds it, or refused.
final class _Fields {
  _Fields(this._json, this._place);

  final Map<String, Object?> _json;
  final String _place;

  /// What [read] makes of these fields.
  T into<T>(T Function(_Fields fields) read) => read(this);

  String _placeOf(String name) => _place.isEmpty ? name : '$_place.$name';

  Never _refused(String name, String form) => throw SnapshotFormatException(
    'the field `${_placeOf(name)}` is missing or is not $form',
  );

  int count(String name) => countOrNull(name) ?? _refused(name, 'a count');

  int? countOrNull(String name) => switch (_json[name]) {
    null => null,
    final int count when count >= 0 => count,
    _ => _refused(name, 'a count'),
  };

  num number(String name) => numberOrNull(name) ?? _refused(name, 'a number');

  num? numberOrNull(String name) => switch (_json[name]) {
    null => null,
    final num number => number,
    _ => _refused(name, 'a number'),
  };

  String text(String name) => textOrNull(name) ?? _refused(name, 'a text');

  String? textOrNull(String name) => switch (_json[name]) {
    null => null,
    final String text => text,
    _ => _refused(name, 'a text'),
  };

  /// The time [name], which names its zone: `Z` or its offset from UTC. A
  /// time without one would be read as the time of the machine that reads
  /// it, and is refused, as the description of the record refuses it.
  DateTime time(String name) => switch (text(name)) {
    final written when !_withZone.hasMatch(written) => _refused(
      name,
      'a time with its zone',
    ),
    final written => switch (DateTime.tryParse(written)) {
      final moment? => toTheSecond(moment),
      null => _refused(name, 'a time with its zone'),
    },
  };

  /// A time with its zone.
  static final _withZone = RegExp(
    r'^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(\.\d+)?(Z|[+-]\d{2}:\d{2})$',
  );

  T keyed<T>(String name, Map<String, T> byKey) =>
      byKey[_json[name]] ?? _refused(name, 'one of ${byKey.keys.join(', ')}');

  _Fields part(String name) => partOrNull(name) ?? _refused(name, 'an object');

  _Fields? partOrNull(String name) => switch (_json[name]) {
    null => null,
    final Map<String, Object?> part => _Fields(part, _placeOf(name)),
    _ => _refused(name, 'an object'),
  };

  List<_Element> listOf(String name) => switch (_json[name]) {
    final List<Object?> elements => [
      for (final (index, element) in elements.indexed)
        _Element(element, '${_placeOf(name)}[$index]'),
    ],
    _ => _refused(name, 'a list'),
  };
}

/// One element of a list of a record that is read, at its place.
final class _Element {
  _Element(this._json, this._place);

  final Object? _json;
  final String _place;

  /// The element as an object.
  _Fields get object => switch (_json) {
    final Map<String, Object?> object => _Fields(object, _place),
    _ => throw SnapshotFormatException('`$_place` is not an object'),
  };

  /// The value that [byKey] gives the element.
  T keyedValue<T>(Map<String, T> byKey) =>
      byKey[_json] ??
      (throw SnapshotFormatException(
        '`$_place` is none of ${byKey.keys.join(', ')}',
      ));
}
