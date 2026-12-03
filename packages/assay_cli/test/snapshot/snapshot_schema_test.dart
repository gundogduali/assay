/// The description of the snapshot record `assay.snapshot/1` that
/// `assay_cli` ships, and the records of results built by hand against it.
library;

import 'package:assay_cli/assay_cli.dart';
import 'package:assay_cli/src/coverage/gate_coverage.dart';
import 'package:assay_cli/src/duplication/gate_duplication.dart';
import 'package:assay_cli/src/result/condition_outcome.dart';
import 'package:assay_cli/src/snapshot/snapshot.dart';
import 'package:assay_cli/src/snapshot/snapshot_json.dart';
import 'package:assay_cli/src/snapshot/snapshot_of_result.dart';
import 'package:assay_cli/src/snapshot/snapshot_place.dart';
import 'package:test/test.dart';

import '../support/gate_inputs.dart';
import '../support/json_schema.dart';
import '../support/metric_reports.dart';
import '../support/violations.dart';

/// The pattern of a moment in UTC to the second.
const _moment = r'^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$';

/// The keys of the seven metrics.
const _metrics = [
  'cyclomaticComplexity',
  'cognitiveComplexity',
  'functionLength',
  'nestingDepth',
  'parameterCount',
  'methodsPerClass',
  'fileLength',
];

/// The fields of version 1 of the snapshot record, each by its place with
/// its type or its allowed values (see [describedFields] for the notation).
/// A part that only some records hold is optional.
///
/// This table is frozen. A field may be added to the description, and then
/// to this table; no entry is removed or changed: that takes a new version
/// of the record, with a description and a table of its own.
final Map<String, String> _fieldsOfVersion1 = {
  'schema': '="assay.snapshot/1"',
  'command': 'gate | metrics',
  'at': 'string ~ $_moment',
  'commit': 'object | null',
  'commit.id': 'string',
  'commit.committedAt': 'string ~ $_moment',
  'commit.branch': 'string | null',
  'versions': 'object',
  'versions.assay': 'string',
  'versions.assayLints': 'string | null',
  'package': 'string | null',
  'configuration': 'object',
  'configuration.preset': 'core | recommended | strict | null',
  'configuration.rulesOn': 'integer >= 0',
  'configuration.rules': r'string ~ ^[0-9a-f]{16}$',
  'configuration.errors': 'integer >= 0',
  'files': 'optional object',
  'files.judged': 'integer >= 0',
  'files.notJudged': 'integer >= 0',
  'gate': 'optional object',
  'gate.verdict': 'pass | fail',
  'gate.failedBecause': 'array',
  'gate.failedBecause[]':
      'blocking_violation | advisory_violation | compile_error | '
      'baseline_growth | configuration_error | gate_condition',
  'gate.conditions': 'array',
  'gate.conditions[].metric': 'string',
  'gate.conditions[].on': 'new_lines | overall',
  'gate.conditions[].bound': 'least | most',
  'gate.conditions[].threshold': 'number',
  'gate.conditions[].value': 'number | null',
  'gate.conditions[].status': 'passed | failed | not_judged',
  'violations': 'optional object',
  for (final tier in ['blocking', 'advisory']) ...{
    'violations.$tier': 'object',
    'violations.$tier.new': 'integer >= 0',
    'violations.$tier.known': 'integer >= 0',
  },
  'violations.byRule': 'array',
  'violations.byRule[].rule': 'string',
  'violations.byRule[].source':
      'assay | sdk | cross_file | assets | project_file',
  'violations.byRule[].tier': 'blocking | advisory',
  'violations.byRule[].new': 'integer >= 0',
  'violations.byRule[].known': 'integer >= 0',
  'violations.suppressions': 'integer >= 0',
  'baseline': 'optional object',
  'baseline.size': 'integer >= 0',
  'baseline.growthRecords': 'integer >= 0',
  'baseline.addedSincePreviousCommit': 'integer | null >= 0',
  'metrics': 'optional object',
  'metrics.codeLines': 'integer >= 0',
  'metrics.byMetric': 'object',
  for (final metric in _metrics) ...{
    'metrics.byMetric.$metric': 'object',
    'metrics.byMetric.$metric.limit': 'integer | null >= 0',
    'metrics.byMetric.$metric.measured': 'integer >= 0',
    'metrics.byMetric.$metric.sum': 'integer >= 0',
    'metrics.byMetric.$metric.highest': 'integer | null >= 0',
    'metrics.byMetric.$metric.overLimit': 'integer >= 0',
    'metrics.byMetric.$metric.suppressed': 'integer >= 0',
    'metrics.byMetric.$metric.takenOver': 'integer >= 0',
  },
  'coverage': 'optional object',
  'coverage.coverableLines': 'integer >= 0',
  'coverage.coveredLines': 'integer >= 0',
  'coverage.percent': 'number | null',
  'duplication': 'optional object',
  'duplication.codeLines': 'integer >= 0',
  'duplication.duplicatedLines': 'integer >= 0',
  'duplication.percent': 'number | null',
};

/// A run at a commit of the branch `main`.
final _atACommit = SnapshotPlace(
  at: DateTime.utc(2026, 11, 26, 10),
  commit: SnapshotCommit(
    id: '3f1c2ab4d5e6f708192a3b4c5d6e7f8091a2b3c4',
    committedAt: DateTime.utc(2026, 11, 26, 9, 58, 12),
    branch: 'main',
  ),
  versions: const SnapshotVersions(assay: '0.1.0', assayLints: '0.1.0'),
  package: 'gift_list',
);

/// A run at no commit, in a checkout of nothing else.
final _atNoCommit = SnapshotPlace(
  at: DateTime.utc(2026, 11, 26, 10),
  versions: const SnapshotVersions(assay: '0.1.0'),
);

/// The project judgement of the gate with a condition on coverage and one
/// on duplication, with the line coverage and the duplicated code.
AssayResult _gateWithShares() => decideGate(
  InputParts(
    scope: ResultScope.project,
    conditions: [
      conditionOn(ConditionTarget.overall, lines: (covered: 30, coverable: 44)),
      notJudgedOn(ConditionTarget.newLines, 'the project judgement'),
      ...failedDuplicationConditions(),
    ],
    coverage: GateCoverage(cartCoverage()),
    duplication: GateDuplication(cartDuplication()),
  ).input,
).result;

/// The records of results built by hand, by what they are.
Map<String, Map<String, Object?>> _records() => {
  'the project judgement of the gate against a baseline': snapshotJson(
    snapshotOf(gateResultAgainstBaseline(ResultScope.project), _atACommit),
  ),
  'the gate with its conditions, the coverage and the duplication':
      snapshotJson(snapshotOf(_gateWithShares(), _atNoCommit)),
  'the gate that fails on an advisory violation': snapshotJson(
    snapshotOf(
      decideGate(
        InputParts(
          scope: ResultScope.project,
          files: [judged('lib/a.dart')],
          violations: [advisoryIn('lib/a.dart')],
          failsOnAdvisory: true,
        ).input,
      ).result,
      _atACommit,
    ),
  ),
  'the gate under a configuration error': snapshotJson(
    snapshotOf(
      decideGate(
        const InputParts(
          scope: ResultScope.project,
          configurationErrors: [configurationError],
        ).input,
      ).result,
      _atACommit,
    ),
  ),
  'the metric report with the coverage and the duplication': snapshotJson(
    snapshotOf(
      metricReportResult(
        coverage: cartCoverage(),
        duplication: cartDuplication(),
      ),
      _atACommit,
    ),
  ),
  'the metric report with values taken over': snapshotJson(
    snapshotOf(takenOverReportResult(), _atNoCommit),
  ),
  'the metric report under a configuration error': snapshotJson(
    snapshotOf(
      metricResultOf(
        MetricReport(limits: strictLimits, files: const []),
        configurationErrors: const [configurationError],
      ),
      _atACommit,
    ),
  ),
};

/// Every field below [document], which stands at [place], by its place as
/// [describedFields] writes one: an element of a list as `[]`, and only
/// the fields of an element that is an object.
Set<String> _placesIn(Object? document, String place) => switch (document) {
  final Map<String, Object?> object => {
    for (final MapEntry(:key, :value) in object.entries)
      ..._placesAt(value, place.isEmpty ? key : '$place.$key'),
  },
  final List<Object?> elements => {
    for (final element in elements)
      if (element is Map) ..._placesIn(element, '$place[]') else '$place[]',
  },
  _ => const {},
};

/// [place], the place of [value], with every field below it.
Set<String> _placesAt(Object? value, String place) => {
  place,
  ..._placesIn(value, place),
};

void main() {
  final schema = readSnapshotSchema();

  group('The description of the snapshot record', () {
    test('is of the version the record is written in', () {
      expect(Snapshot.schema, 'assay.snapshot/1');
      expect(schema['title'], Snapshot.schema);
    });

    test('has every field of version 1, each with the type or the values it '
        'had when the version was fixed', () {
      final described = describedFields(schema);

      for (final MapEntry(key: field, value: said)
          in _fieldsOfVersion1.entries) {
        expect(
          described[field],
          said,
          reason:
              'The field `$field` of ${Snapshot.schema} was removed or '
              'changed. That takes a new version of the record; within a '
              'version a field can only be added.',
        );
      }
    });
  });

  group('A record', () {
    for (final MapEntry(key: name, value: record) in _records().entries) {
      test('matches the description, for $name', () {
        expect(mismatches(record, schema), isEmpty);
      });
    }

    test('holds no field that the description does not have, and the '
        'records together hold every field it has', () {
      final described = describedFields(schema).keys.toSet();
      final written = {
        for (final record in _records().values) ..._placesIn(record, ''),
      };

      expect(written.difference(described), isEmpty);
      expect(described.difference(written), isEmpty);
    });

    test('of the gate is refused without its decision, and every record '
        'without the time of its run', () {
      final records = _records();
      final gate = {
        ...?records['the project judgement of the gate against a baseline'],
      };
      final metrics = {...?records['the metric report with values taken over']};

      expect(mismatches({...gate}..remove('gate'), schema), [
        r'$: has no `gate`',
      ]);
      expect(mismatches({...metrics}..remove('at'), schema), [
        r'$: has no `at`',
      ]);
      expect(mismatches({...metrics, 'command': 'check'}, schema), [
        r'$.command: is none of ["gate","metrics"]',
      ]);
    });
  });
}
