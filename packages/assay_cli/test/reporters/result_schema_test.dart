import 'dart:convert';

import 'package:assay_cli/assay_cli.dart';
import 'package:assay_cli/src/changes/new_lines.dart';
import 'package:assay_cli/src/coverage/gate_coverage.dart';
import 'package:assay_cli/src/result/condition_outcome.dart';
import 'package:test/test.dart';

import '../support/gate_inputs.dart';
import '../support/json_schema.dart';
import '../support/json_values.dart';
import '../support/metric_reports.dart';
import '../support/results.dart';
import '../support/violations.dart';

/// The fields of result schema version 3: those of version 2, with the
/// way in which a judgement fails by a condition of the gate among the
/// values of `failedBecause`, the related places of a violation, the code
/// lines, the duplicated code and the cognitive complexity of each function
/// of the metric report, with the values whose violation another limit rule
/// takes over, and the command
/// `project-files` with the source of its results, their count and what
/// its run says of itself. Version 2 held
/// those of version 1, as the spec gave them, those added for a caller
/// that composes what to say of a result of the gate by itself, and the
/// line coverage and the new coverage-ignore comments. Each is given by its
/// place, with its type or its allowed values. See [describedFields] for
/// the notation; a field that only a result of the gate has is optional in
/// it, as every other result leaves it out, and
/// [_requiredOfAResultOfTheGate] names those that a result of the gate may
/// not leave out.
///
/// This table is frozen. A field may be added to the description of the
/// schema, and then to this table. No entry of this table is removed or
/// changed: that takes a new schema version, with a description and a table
/// of its own.
const Map<String, String> _fieldsOfVersion3 = {
  'schema': '="assay.result/3"',
  'tool': 'object',
  'tool.name': '="assay"',
  'tool.version': 'string',
  'command': 'check | gate | cross-file | metrics | assets | project-files',
  'scope': 'project | changed | paths',
  'verdict': 'pass | fail',
  'failedBecause': 'array',
  'failedBecause[]':
      'blocking_violation | advisory_violation | compile_error | '
      'baseline_growth | configuration_error | gate_condition',
  'config': 'object',
  'config.optionsFile': 'string',
  'config.preset': 'core | recommended | strict | null',
  'config.packagesNotFetched': 'boolean',
  'config.rulesOff': 'array',
  'config.rulesOff[]': 'string',
  'config.errors': 'array',
  'config.errors[].file': 'string',
  'config.errors[].key': 'string | null',
  'config.errors[].message': 'string',
  'summary': 'object',
  'summary.filesJudged': 'integer >= 0',
  'summary.filesNotJudged': 'integer >= 0',
  'summary.blocking': 'integer >= 0',
  'summary.advisory': 'integer >= 0',
  'summary.newSuppressions': 'integer >= 0',
  'summary.newCoverageIgnores': 'integer >= 0',
  'summary.inBaseline': 'integer >= 0',
  'summary.crossFile': 'integer >= 0',
  'summary.projectFile': 'integer >= 0',
  'files': 'array',
  'files[].path': 'string',
  'files[].changed': 'boolean',
  'files[].status': 'judged | not_judged',
  'files[].notJudgedBecause': 'array',
  'files[].notJudgedBecause[]': 'string',
  'compileErrors': 'array',
  'compileErrors[].file': 'string',
  'compileErrors[].range': 'object',
  'compileErrors[].range.startLine': 'integer >= 1',
  'compileErrors[].range.startColumn': 'integer >= 1',
  'compileErrors[].range.endLine': 'integer >= 1',
  'compileErrors[].range.endColumn': 'integer >= 1',
  'compileErrors[].code': 'string',
  'compileErrors[].message': 'string',
  'violations': 'array',
  'violations[].rule': 'string',
  'violations[].source': 'assay | sdk | cross_file | assets | project_file',
  'violations[].tier': 'blocking | advisory',
  'violations[].file': 'string',
  'violations[].range': 'object',
  'violations[].range.startLine': 'integer >= 1',
  'violations[].range.startColumn': 'integer >= 1',
  'violations[].range.endLine': 'integer >= 1',
  'violations[].range.endColumn': 'integer >= 1',
  'violations[].relatedLocations': 'optional array',
  'violations[].relatedLocations[].file': 'string',
  'violations[].relatedLocations[].range': 'object',
  'violations[].relatedLocations[].range.startLine': 'integer >= 1',
  'violations[].relatedLocations[].range.startColumn': 'integer >= 1',
  'violations[].relatedLocations[].range.endLine': 'integer >= 1',
  'violations[].relatedLocations[].range.endColumn': 'integer >= 1',
  'violations[].message': 'string',
  'violations[].howToFix': 'string',
  'violations[].fingerprint': r'string ~ ^[0-9a-f]{64}$',
  'violations[].baseline': 'new | known | null',
  'violations[].inBaseline': 'boolean',
  'violations[].inMark': 'optional boolean',
  'violations[].fixAvailable': 'boolean',
  'suppressions': 'array',
  'suppressions[].file': 'string',
  'suppressions[].line': 'integer >= 1',
  'suppressions[].scope': 'line | file',
  'suppressions[].codes': 'array',
  'suppressions[].codes[]': 'string',
  'suppressions[].justified': 'boolean',
  'suppressions[].new': 'boolean',
  'configurationChanges': 'array',
  'configurationChanges[].key': 'string',
  'configurationChanges[].before': 'any',
  'configurationChanges[].after': 'any',
  'baseline': 'optional object',
  'baseline.file': 'string',
  'baseline.size': 'integer >= 0',
  'baseline.removedNow': 'integer >= 0',
  'baseline.growth': 'array',
  'baseline.growth[].seq': 'integer >= 1',
  'baseline.growth[].at': 'string',
  'baseline.growth[].added': 'integer >= 0',
  'report': 'optional object',
  'report.path': 'string',
  'projectFileChecks': 'optional object',
  'projectFileChecks.checks': 'array',
  'projectFileChecks.checks[].name': 'string',
  'projectFileChecks.checks[].status': 'ran | off | failed',
  'projectFileChecks.checks[].failure': 'optional string',
  'projectFileChecks.filesRead': 'integer >= 0',
  'projectFileChecks.milliseconds': 'integer >= 0',
  ..._gateFields,
  'metrics': 'optional object',
  'metrics.limits': 'array',
  'metrics.limits[].metric': _metric,
  'metrics.limits[].unit': 'function | class | file',
  'metrics.limits[].rule': 'string | null',
  'metrics.limits[].max': 'integer | null >= 0',
  'metrics.limits[].exclude': 'array',
  'metrics.limits[].exclude[]': 'string',
  'metrics.summaries': 'array',
  'metrics.summaries[].metric': _metric,
  'metrics.summaries[].measured': 'integer >= 0',
  'metrics.summaries[].highest': 'object | null',
  'metrics.summaries[].highest.file': 'string',
  'metrics.summaries[].highest.name': 'string | null',
  'metrics.summaries[].highest.line': 'integer >= 1',
  'metrics.summaries[].highest.column': 'integer >= 1',
  'metrics.summaries[].highest.value': 'integer >= 0',
  'metrics.summaries[].overLimit': 'integer >= 0',
  'metrics.summaries[].suppressed': 'integer >= 0',
  'metrics.summaries[].takenOver': 'integer >= 0',
  'metrics.files': 'array',
  'metrics.files[].path': 'string',
  'metrics.files[].limitsExcluded': 'array',
  'metrics.files[].limitsExcluded[]': _metric,
  'metrics.files[].fileLength': 'object',
  'metrics.files[].fileLength.value': 'integer >= 0',
  'metrics.files[].fileLength.limit': 'integer | null >= 0',
  'metrics.files[].fileLength.overLimit': 'boolean',
  'metrics.files[].fileLength.suppressed': 'boolean',
  'metrics.files[].codeLines': 'integer >= 0',
  'metrics.files[].classes': 'array',
  'metrics.files[].classes[].name': 'string',
  'metrics.files[].classes[].kind':
      'class | mixin | extension | enum | extension_type',
  'metrics.files[].classes[].line': 'integer >= 1',
  'metrics.files[].classes[].column': 'integer >= 1',
  'metrics.files[].classes[].methodsPerClass': 'object',
  'metrics.files[].classes[].methodsPerClass.value': 'integer >= 0',
  'metrics.files[].classes[].methodsPerClass.limit': 'integer | null >= 0',
  'metrics.files[].classes[].methodsPerClass.overLimit': 'boolean',
  'metrics.files[].classes[].methodsPerClass.suppressed': 'boolean',
  'metrics.files[].functions': 'array',
  'metrics.files[].functions[].name': 'string',
  'metrics.files[].functions[].line': 'integer >= 1',
  'metrics.files[].functions[].column': 'integer >= 1',
  'metrics.files[].functions[].cyclomaticComplexity': 'object',
  'metrics.files[].functions[].cyclomaticComplexity.value': 'integer >= 0',
  'metrics.files[].functions[].cyclomaticComplexity.limit':
      'integer | null >= 0',
  'metrics.files[].functions[].cyclomaticComplexity.overLimit': 'boolean',
  'metrics.files[].functions[].cyclomaticComplexity.suppressed': 'boolean',
  'metrics.files[].functions[].cyclomaticComplexity.takenOverBy':
      'optional string',
  'metrics.files[].functions[].cognitiveComplexity': 'object',
  'metrics.files[].functions[].cognitiveComplexity.value': 'integer >= 0',
  'metrics.files[].functions[].cognitiveComplexity.limit':
      'integer | null >= 0',
  'metrics.files[].functions[].cognitiveComplexity.overLimit': 'boolean',
  'metrics.files[].functions[].cognitiveComplexity.suppressed': 'boolean',
  'metrics.files[].functions[].functionLength': 'object',
  'metrics.files[].functions[].functionLength.value': 'integer >= 0',
  'metrics.files[].functions[].functionLength.limit': 'integer | null >= 0',
  'metrics.files[].functions[].functionLength.overLimit': 'boolean',
  'metrics.files[].functions[].functionLength.suppressed': 'boolean',
  'metrics.files[].functions[].nestingDepth': 'object',
  'metrics.files[].functions[].nestingDepth.value': 'integer >= 0',
  'metrics.files[].functions[].nestingDepth.limit': 'integer | null >= 0',
  'metrics.files[].functions[].nestingDepth.overLimit': 'boolean',
  'metrics.files[].functions[].nestingDepth.suppressed': 'boolean',
  'metrics.files[].functions[].nestingDepth.takenOverBy': 'optional string',
  'metrics.files[].functions[].parameterCount': 'object',
  'metrics.files[].functions[].parameterCount.value': 'integer >= 0',
  'metrics.files[].functions[].parameterCount.limit': 'integer | null >= 0',
  'metrics.files[].functions[].parameterCount.overLimit': 'boolean',
  'metrics.files[].functions[].parameterCount.suppressed': 'boolean',
  'metrics.coverage': 'optional object',
  'metrics.coverage.report': 'string',
  'metrics.coverage.files': 'array',
  'metrics.coverage.files[].path': 'string',
  'metrics.coverage.files[].coverableLines': 'integer >= 0',
  'metrics.coverage.files[].coveredLines': 'integer >= 0',
  'metrics.coverage.files[].ignoredLines': 'integer >= 0',
  'metrics.coverage.files[].inReport': 'boolean',
  'metrics.coverage.files[].stale': 'boolean',
  'metrics.coverage.total': 'object',
  'metrics.coverage.total.coverableLines': 'integer >= 0',
  'metrics.coverage.total.coveredLines': 'integer >= 0',
  'metrics.coverage.total.percent': 'number | null >= 0 <= 100',
  'metrics.coverage.notInReport': 'integer >= 0',
  'metrics.coverage.leftOut': 'integer >= 0',
  'metrics.coverage.outsideProject': 'integer >= 0',
  'metrics.coverage.gone': 'integer >= 0',
  'metrics.duplication': 'optional object',
  'metrics.duplication.minTokens': 'integer >= 20',
  'metrics.duplication.minLines': 'integer >= 1',
  'metrics.duplication.files': 'array',
  'metrics.duplication.files[].path': 'string',
  'metrics.duplication.files[].codeLines': 'integer >= 0',
  'metrics.duplication.files[].duplicatedLines': 'integer >= 0',
  'metrics.duplication.files[].regions': 'integer >= 0',
  'metrics.duplication.total': 'object',
  'metrics.duplication.total.codeLines': 'integer >= 0',
  'metrics.duplication.total.duplicatedLines': 'integer >= 0',
  'metrics.duplication.total.percent': 'number | null >= 0 <= 100',
  'metrics.duplication.blocks': 'integer >= 0',
};

/// The fields that a result of the gate may not leave out: every field
/// that only a result of the gate has, which the description requires of a
/// document whose `command` is `gate`. Frozen as [_fieldsOfVersion3] is.
const _requiredOfAResultOfTheGate = [
  'report',
  'change',
  'newSuppressions',
  'newCoverageIgnores',
  'conditions',
  'baselineGrowth',
  'crossFilePass',
  'notes',
  'warnings',
];

/// The fields of version 3 that only a result of the gate has, beside the
/// report.
const Map<String, String> _gateFields = {
  'change': 'optional object | null',
  'change.from': 'string',
  'change.files': 'array',
  'change.files[].path': 'string',
  'change.files[].sha256': r'string | null ~ ^[0-9a-f]{64}$',
  'change.deleted': 'array',
  'change.deleted[]': 'string',
  'change.separateRepositories': 'array',
  'change.separateRepositories[]': 'string',
  'newSuppressions': 'optional array',
  'newSuppressions[].file': 'string',
  'newSuppressions[].line': 'integer >= 1',
  'newSuppressions[].column': 'integer >= 1',
  'newSuppressions[].scope': 'line | file',
  'newSuppressions[].codes': 'array',
  'newSuppressions[].codes[]': 'string',
  'newSuppressions[].justified': 'boolean',
  'newSuppressions[].identity': 'string',
  'newCoverageIgnores': 'optional array',
  'newCoverageIgnores[].file': 'string',
  'newCoverageIgnores[].line': 'integer >= 1',
  'newCoverageIgnores[].column': 'integer >= 1',
  'newCoverageIgnores[].kind': 'line | start | end | file',
  'newCoverageIgnores[].identity': 'string',
  'conditions': 'optional array',
  'conditions[].metric': 'string',
  'conditions[].on': 'new_lines | overall',
  'conditions[].least': 'number | null >= 0 <= 100',
  'conditions[].most': 'number | null >= 0 <= 100',
  'conditions[].value': 'number | null >= 0 <= 100',
  'conditions[].status': 'passed | failed | not_judged',
  'conditions[].why': 'string | null',
  'coverage': 'optional object',
  'coverage.report': 'string',
  'coverage.files': 'array',
  'coverage.files[].path': 'string',
  'coverage.files[].coverableLines': 'integer >= 0',
  'coverage.files[].coveredLines': 'integer >= 0',
  'coverage.files[].ignoredLines': 'integer >= 0',
  'coverage.files[].inReport': 'boolean',
  'coverage.files[].stale': 'boolean',
  'coverage.files[].newCoverableLines': 'optional integer >= 0',
  'coverage.files[].newCoveredLines': 'optional integer >= 0',
  'coverage.total': 'object',
  'coverage.total.coverableLines': 'integer >= 0',
  'coverage.total.coveredLines': 'integer >= 0',
  'coverage.total.percent': 'number | null >= 0 <= 100',
  'coverage.newLines': 'optional object',
  'coverage.newLines.coverableLines': 'integer >= 0',
  'coverage.newLines.coveredLines': 'integer >= 0',
  'coverage.newLines.percent': 'number | null >= 0 <= 100',
  'coverage.notInReport': 'integer >= 0',
  'coverage.leftOut': 'integer >= 0',
  'coverage.outsideProject': 'integer >= 0',
  'coverage.gone': 'integer >= 0',
  'duplication': 'optional object',
  'duplication.minTokens': 'integer >= 20',
  'duplication.minLines': 'integer >= 1',
  'duplication.files': 'array',
  'duplication.files[].path': 'string',
  'duplication.files[].codeLines': 'integer >= 0',
  'duplication.files[].duplicatedLines': 'integer >= 0',
  'duplication.files[].regions': 'integer >= 0',
  'duplication.files[].newCodeLines': 'optional integer >= 0',
  'duplication.files[].newDuplicatedLines': 'optional integer >= 0',
  'duplication.total': 'object',
  'duplication.total.codeLines': 'integer >= 0',
  'duplication.total.duplicatedLines': 'integer >= 0',
  'duplication.total.percent': 'number | null >= 0 <= 100',
  'duplication.newLines': 'optional object',
  'duplication.newLines.codeLines': 'integer >= 0',
  'duplication.newLines.duplicatedLines': 'integer >= 0',
  'duplication.newLines.percent': 'number | null >= 0 <= 100',
  'duplication.blocks': 'integer >= 0',
  'baselineGrowth': 'optional object',
  'baselineGrowth.entries': 'array',
  'baselineGrowth.entries[].fingerprint': r'string ~ ^[0-9a-f]{64}$',
  'baselineGrowth.entries[].rule': 'string',
  'baselineGrowth.entries[].file': 'string',
  'baselineGrowth.entries[].addedIn': 'integer | null >= 1',
  'baselineGrowth.records': 'array',
  'baselineGrowth.records[].seq': 'integer >= 1',
  'baselineGrowth.records[].at': 'string',
  'baselineGrowth.records[].added': 'integer >= 0',
  'crossFilePass': 'optional ran | not_run | failed',
  'notes': 'optional array',
  'notes[]': 'string',
  'warnings': 'optional array',
  'warnings[]': 'string',
};

/// What the result schema says of a field that names a metric.
const _metric =
    'cyclomaticComplexity | cognitiveComplexity | functionLength | '
    'nestingDepth | parameterCount | methodsPerClass | fileLength';

void main() {
  final schema = readResultSchema();

  group('the description of the result schema', () {
    test('is of the version the JSON reporter writes', () {
      expect(JsonReporter.schema, 'assay.result/3');
      expect(schema['title'], JsonReporter.schema);
    });

    test('has every field of schema version 3, each with the type or the '
        'values it had when the version was fixed', () {
      final described = describedFields(schema);

      for (final MapEntry(key: field, value: said)
          in _fieldsOfVersion3.entries) {
        expect(
          described[field],
          said,
          reason:
              'The field `$field` of ${JsonReporter.schema} was removed or '
              'changed. A removal or a change of meaning takes a new schema '
              'version; within a version a field can only be added.',
        );
      }
    });
  });

  group('the comparison with the fields of schema version 3', () {
    Map<String, Object?> copyOfSchema() =>
        jsonDecode(jsonEncode(schema)) as Map<String, Object?>;

    Map<String, Object?> violationIn(Map<String, Object?> schema) {
      final properties = jsonObject(schema['properties']);
      final violations = jsonObject(properties['violations']);
      return jsonObject(violations['items']);
    }

    test('notices a description that lost a field', () {
      final changed = copyOfSchema();
      jsonObject(violationIn(changed)['properties']).remove('fixAvailable');

      expect(
        describedFields(changed),
        isNot(contains('violations[].fixAvailable')),
      );
    });

    test('notices a description in which a document may leave a field '
        'out', () {
      final changed = copyOfSchema();
      jsonList(violationIn(changed)['required']).remove('baseline');

      expect(
        describedFields(changed)['violations[].baseline'],
        'optional new | known | null',
      );
    });

    test('notices a description in which a field changed its values', () {
      final changed = copyOfSchema();
      final properties = jsonObject(violationIn(changed)['properties']);
      jsonObject(properties['tier'])['enum'] = [
        'blocking',
        'advisory',
        'informative',
      ];

      expect(
        describedFields(changed)['violations[].tier'],
        isNot(_fieldsOfVersion3['violations[].tier']),
      );
    });
  });

  group('what the JSON reporter writes', () {
    final results = {
      'a result with everything': resultWithEverything(),
      'a result with nothing': const ResultParts().result,
      'a result of a check against a baseline': resultAgainstBaseline(),
      'a result of the gate that fails': decideGate(
        InputParts(
          files: [judged('lib/a.dart'), notJudged('lib/broken.dart')],
          changedFiles: ['lib/a.dart', 'lib/broken.dart'],
          compileErrors: [compileErrorIn('lib/broken.dart')],
          violations: [violationIn('lib/a.dart'), advisoryIn('lib/a.dart')],
          baseline: baselineWith(added: 1),
          newSuppressions: [newSuppressionIn('lib/a.dart')],
          newCoverageIgnores: [newCoverageIgnoreIn('lib/a.dart')],
          configurationChanges: const [ruleSwitchedOff],
          wholeProject: WholeProjectResults(
            violations: [crossFileIn('lib/untouched.dart')],
          ),
        ).input,
      ).result,
      'a result of the gate with what its run says of itself': _gateWithRun(),
      'a result of the project judgement of the gate': decideGate(
        InputParts(
          scope: ResultScope.project,
          files: [judged('lib/a.dart')],
        ).input,
      ).result,
      'a result with violations that have related places':
          resultWithRelatedPlaces(),
      'a result of the metric report': metricReportResult(),
      'a result of the metric report with coverage': metricReportResult(
        coverage: cartCoverage(),
      ),
      'a result of the metric report with duplicated code': metricReportResult(
        duplication: cartDuplication(),
      ),
      'a result of the metric report with values taken over':
          takenOverReportResult(),
      'a result of project-files': projectFilesResult(),
      'a result of a project that passes': const ResultParts(
        preset: 'strict',
        files: [ResultFile(path: 'lib/a.dart', status: FileStatus.judged)],
      ).result,
    };

    for (final MapEntry(key: name, value: result) in results.entries) {
      test('matches the description of the schema, for $name', () {
        expect(mismatches(_written(result), schema), isEmpty);
      });
    }

    test('holds no field that the description does not have', () {
      final described = describedFields(schema).keys.toSet();

      for (final result in [
        resultWithEverything(),
        resultAgainstBaseline(),
        resultWithRelatedPlaces(),
        metricReportResult(
          coverage: cartCoverage(),
          duplication: cartDuplication(),
        ),
        takenOverReportResult(),
        projectFilesResult(),
      ]) {
        expect(
          _placesIn(_written(result)).toSet().difference(described),
          isEmpty,
        );
      }
    });

    test('holds every field of the baseline of schema version 3 when a '
        'baseline was consulted', () {
      final written = _placesIn(_written(resultAgainstBaseline())).toSet();
      final owed = {
        for (final field in _fieldsOfVersion3.keys)
          if (field.startsWith('baseline.')) field,
      };

      expect(owed, isNotEmpty);
      expect(owed.difference(written), isEmpty);
    });

    test('holds every field of the related places of a violation in a '
        'result with violations that have them', () {
      final written = _placesIn(_written(resultWithRelatedPlaces())).toSet();
      final owed = {
        for (final field in _fieldsOfVersion3.keys)
          if (field.startsWith('violations[].relatedLocations')) field,
      };

      expect(owed, hasLength(7));
      expect(owed.difference(written), isEmpty);
    });

    test('holds every field of the metric report of schema version 3 in a '
        'result of the metric report with coverage and duplicated code and '
        'one with values taken over', () {
      final written = {
        ..._placesIn(
          _written(
            metricReportResult(
              coverage: cartCoverage(),
              duplication: cartDuplication(),
            ),
          ),
        ),
        ..._placesIn(_written(takenOverReportResult())),
      };
      final owed = {
        for (final field in _fieldsOfVersion3.keys)
          if (field.startsWith('metrics.') && !field.endsWith('[]')) field,
      };

      expect(owed, contains('metrics.files[].functions[].nestingDepth.limit'));
      expect(owed, contains('metrics.coverage.total.percent'));
      expect(owed, contains('metrics.duplication.files[].regions'));
      expect(owed, contains('metrics.summaries[].takenOver'));
      expect(owed.difference(written), isEmpty);
    });

    test('holds every field of what the run of the project-file checks says '
        'of itself in a result of project-files, a check that failed '
        'among them', () {
      final document = _written(projectFilesResult());
      final run = jsonObject(document['projectFileChecks']);
      final written = {
        ..._placesIn(document),
        for (final check in jsonObjects(run['checks']))
          for (final name in check.keys) 'projectFileChecks.checks[].$name',
      };
      final owed = {
        for (final field in _fieldsOfVersion3.keys)
          if (field.startsWith('projectFileChecks')) field,
      };

      expect(owed, hasLength(7));
      expect(owed.difference(written), isEmpty);
    });

    test('holds every field that only a result of the gate has, in one '
        'whose run says everything of itself', () {
      final written = _placesIn(_written(_gateWithRun())).toSet();
      final owed = {
        for (final field in _gateFields.keys)
          if (!field.endsWith('[]')) field,
      };

      expect(owed.difference(written), isEmpty);
    });

    test('requires of a result of the gate every field that only a result '
        'of the gate has, the new coverage-ignore comments among them, and '
        'of no other result', () {
      final ofGate = _written(_gateWithRun());
      final ofProject = _written(
        decideGate(
          InputParts(
            scope: ResultScope.project,
            files: [judged('lib/a.dart')],
          ).input,
        ).result,
      );
      final ofCheck = _written(resultWithEverything());

      for (final field in _requiredOfAResultOfTheGate) {
        expect(
          mismatches(_changed(ofGate, field, remove: true), schema),
          ['\$: has no `$field`'],
          reason: 'A result of the gate without `$field` matched.',
        );
        expect(ofProject, contains(field));
        expect(ofCheck, isNot(contains(field)));
      }
      expect(ofProject['newCoverageIgnores'], isEmpty);
      expect(mismatches(ofCheck, schema), isEmpty);
    });

    test('holds every field of schema version 3 that a document may not '
        'leave out, the fields of a configuration change in a result of the '
        'gate, which alone finds one', () {
      final written = {
        ..._placesIn(_written(resultWithEverything())),
        ..._placesIn(
          _written(
            decideGate(
              const InputParts(configurationChanges: [ruleSwitchedOff]).input,
            ).result,
          ),
        ),
      };
      final owed = {
        for (final MapEntry(key: field, value: said)
            in _fieldsOfVersion3.entries)
          if (!said.startsWith('optional ') &&
              !_isUnderOptional(field) &&
              !field.endsWith('[]'))
            field,
      };

      expect(owed, contains('configurationChanges[].key'));
      expect(owed.difference(written), isEmpty);
    });
  });

  group('the schema test', () {
    final written = _written(resultWithEverything());
    final againstBaseline = _written(resultAgainstBaseline());
    final withRelated = _written(resultWithRelatedPlaces());
    final ofMetrics = _written(metricReportResult(coverage: cartCoverage()));
    final ofGate = _written(_gateWithRun());
    // Every field of a result that has everything, every field of the
    // baseline, of a related place of a violation and of the metric
    // report, which a document may leave out as a whole, as may the metric
    // report its coverage, and every field that only a result of the gate
    // has, which it may not leave out.
    final fields = [
      ..._placesWith(written, (_) => true),
      ..._placesWith(againstBaseline, (place) => place.startsWith('baseline.')),
      ..._placesWith(
        withRelated,
        (place) => place.startsWith('violations[].relatedLocations[]'),
      ),
      ..._placesWith(
        ofMetrics,
        (place) => place.startsWith('metrics.') && place != 'metrics.coverage',
      ),
      ..._placesWith(ofGate, _isOfAResultOfTheGate),
    ];

    test('checks the fields of the baseline as well', () {
      expect(
        [for (final (_, place) in fields) place],
        containsAll(<String>[
          'baseline.file',
          'baseline.size',
          'baseline.removedNow',
          'baseline.growth',
          'baseline.growth[].seq',
          'baseline.growth[].at',
          'baseline.growth[].added',
        ]),
      );
    });

    test('fails when a field is removed', () {
      for (final (document, place) in fields) {
        final without = _changed(document, place, remove: true);

        expect(
          mismatches(without, schema),
          isNotEmpty,
          reason: 'A result without `$place` matched.',
        );
      }
    });

    test('fails when a field changes its type', () {
      for (final (document, place) in fields) {
        final changed = _changed(document, place, remove: false);

        expect(
          mismatches(changed, schema),
          isNotEmpty,
          reason: 'A result whose `$place` is a fraction matched.',
        );
      }
    });

    test('fails when a field takes a value the schema does not name', () {
      Map<String, Object?> violationIn(Map<String, Object?> result) =>
          jsonObject(jsonList(result['violations']).first);
      final changes = <void Function(Map<String, Object?> result)>[
        (result) => result['schema'] = 'assay.result/2',
        (result) => result['verdict'] = 'passed',
        (result) => result['scope'] = 'everything',
        (result) => result['command'] = 'inspect',
        (result) => jsonList(result['failedBecause']).add('bad_luck'),
        (result) => jsonObject(result['tool'])['name'] = 'other',
        (result) => violationIn(result)['tier'] = 'warning',
        (result) => violationIn(result)['source'] = 'plugin',
        (result) => violationIn(result)['baseline'] = 'old',
        (result) => violationIn(result)['fingerprint'] = 'a867da13',
        (result) => jsonObject(violationIn(result)['range'])['startLine'] = 0,
      ];

      for (final (index, change) in changes.indexed) {
        final changed = _written(resultWithEverything());
        change(changed);

        expect(
          mismatches(changed, schema),
          hasLength(1),
          reason: 'Change $index was not noticed.',
        );
      }
    });

    test('takes a judgement that fails by a condition of the gate', () {
      final changed = _written(_gateWithRun());
      jsonList(changed['failedBecause']).add('gate_condition');

      expect(mismatches(changed, schema), isEmpty);
    });

    test('takes a judgement that fails by an advisory violation, as the '
        'gate decides it where assay.gate.fail_on_advisory is true, in '
        'either judgement', () {
      for (final scope in const [ResultScope.changed, ResultScope.project]) {
        final written = _written(
          decideGate(
            InputParts(
              scope: scope,
              files: [judged('lib/a.dart')],
              changedFiles: ['lib/a.dart'],
              violations: [violationIn('lib/a.dart'), advisoryIn('lib/a.dart')],
              failsOnAdvisory: true,
            ).input,
          ).result,
        );

        expect(written['failedBecause'], [
          'blocking_violation',
          'advisory_violation',
        ], reason: scope.key);
        expect(mismatches(written, schema), isEmpty, reason: scope.key);
      }
    });

    test('fails when a new coverage-ignore comment is of a kind the schema '
        'does not name', () {
      final changed = _written(_gateWithRun());
      jsonObject(jsonList(changed['newCoverageIgnores']).first)['kind'] =
          'region';

      expect(mismatches(changed, schema), hasLength(1));
    });

    test('fails when a violation has related places but none of them, or '
        'more than ten', () {
      Map<String, Object?> withRelated(int count) {
        final changed = _written(resultWithRelatedPlaces());
        final violation = jsonObject(jsonList(changed['violations']).first);
        final place = jsonList(violation['relatedLocations']).first;
        violation['relatedLocations'] = List.filled(count, place);
        return changed;
      }

      expect(mismatches(withRelated(10), schema), isEmpty);
      expect(mismatches(withRelated(0), schema), [
        r'$.violations[0].relatedLocations: has fewer than 1 elements',
      ]);
      expect(mismatches(withRelated(11), schema), [
        r'$.violations[0].relatedLocations: has more than 10 elements',
      ]);
    });

    test('fails when a share of the coverage is over a whole', () {
      final changed = _written(metricReportResult(coverage: cartCoverage()));
      final coverage = jsonObject(jsonObject(changed['metrics'])['coverage']);
      jsonObject(coverage['total'])['percent'] = 100.5;

      expect(mismatches(changed, schema), [
        r'$.metrics.coverage.total.percent: is more than 100',
      ]);
    });

    test('allows a field that is added within the version', () {
      final added = _written(resultWithEverything());
      added['elapsedMilliseconds'] = 12;
      jsonObject(jsonList(added['violations']).first)['documentation'] =
          'https://assay-docs.vercel.app/rules/avoid_dynamic';

      expect(mismatches(added, schema), isEmpty);
    });

    test('applies what `then` says only to a document that matches what '
        '`if` says', () {
      const conditional = <String, Object?>{
        'if': {
          'properties': {
            'command': {'const': 'gate'},
          },
        },
        'then': {
          'required': ['report'],
        },
      };

      expect(mismatches({'command': 'gate'}, conditional), [
        r'$: has no `report`',
      ]);
      expect(mismatches({'command': 'check'}, conditional), isEmpty);
      expect(
        mismatches({
          'command': 'gate',
          'report': <String, Object?>{},
        }, conditional),
        isEmpty,
      );
    });

    test('refuses a condition with a number as both its least and its most, '
        'or as neither, and takes one of a ceiling', () {
      Map<String, Object?> withBounds(Object? least, Object? most) {
        final changed = jsonDecode(jsonEncode(ofGate)) as Map<String, Object?>;
        jsonObject(jsonList(changed['conditions']).first)
          ..['least'] = least
          ..['most'] = most;
        return changed;
      }

      expect(mismatches(withBounds(80, 3), schema), [
        r'$.conditions[0].most: is not of type null',
      ]);
      expect(mismatches(withBounds(null, null), schema), [
        r'$.conditions[0].most: is not of type number',
      ]);
      expect(mismatches(withBounds(null, 3), schema), isEmpty);
    });

    test('refuses a description with a keyword it does not check', () {
      expect(
        () => mismatches(<String, Object?>{}, {'maxProperties': 3}),
        throwsUnsupportedError,
      );
    });
  });
}

/// A result of the gate that fails, with a new suppression, a new
/// coverage-ignore comment, an entry added to the baseline, a result of a
/// cross-file check, a failed condition on the new lines, of a threshold
/// that is no whole number, one that was not judged, two ceilings on
/// duplication that failed, the coverage and the duplication of its new
/// lines, whose run says of itself what a run can: the change, the pass, a
/// note and a warning.
AssayResult _gateWithRun() {
  final decided = decideGate(
    InputParts(
      files: [judged('lib/a.dart')],
      changedFiles: ['lib/a.dart'],
      violations: [violationIn('lib/a.dart')],
      baseline: baselineWith(added: 1),
      newSuppressions: [newSuppressionIn('lib/a.dart')],
      newCoverageIgnores: [newCoverageIgnoreIn('lib/a.dart')],
      wholeProject: WholeProjectResults(
        violations: [crossFileIn('lib/untouched.dart')],
      ),
      conditions: [
        conditionOn(
          ConditionTarget.newLines,
          least: 72.5,
          status: ConditionStatus.failed,
          lines: (covered: 10, coverable: 16),
        ),
        notJudgedOn(
          ConditionTarget.overall,
          'the coverage report is older than lib/cart.dart',
          least: 70,
        ),
        ...failedDuplicationConditions(),
      ],
      duplication: changedDuplication(),
      coverage: GateCoverage(
        cartCoverage(),
        newLines: {
          'lib/broken.dart': const AllLinesNew(),
          'lib/cart.dart': SomeLinesNew(const [1, 2, 3]),
        },
      ),
    ).input,
  ).result;
  final gate = decided.gate ?? (throw StateError('No result of the gate.'));
  return decided.withGate(
    gate.withRun(
      GateRunFacts(
        change: ChangeRecord(
          from: 'from git, compared with the commit 0123456789ab',
          files: {'lib/a.dart': 'a' * 64, 'lib/gone_soon.dart': null},
          deleted: const ['lib/b.dart'],
          separateRepositories: const ['packages/vendored'],
        ),
        crossFilePass: CrossFilePassStatus.ran,
        notes: const ['Changed files: from git. 1 changed file, 1 judged.'],
        warnings: const ['The changed files do not come from git.'],
      ),
    ),
  );
}

/// What the JSON reporter writes for [result], decoded.
Map<String, Object?> _written(AssayResult result) =>
    jsonDecode(const JsonReporter().report(result)) as Map<String, Object?>;

/// The place of every field in [document], in the notation of
/// [describedFields]. Of a list, the first element stands for all.
Iterable<String> _placesIn(Object? document, [String place = '']) sync* {
  switch (document) {
    case final Map<String, Object?> map:
      for (final MapEntry(key: name, :value) in map.entries) {
        final field = place.isEmpty ? name : '$place.$name';
        yield field;
        yield* _placesIn(value, field);
      }
    case [final first, ...]:
      if (first is Map) {
        yield* _placesIn(first, '$place[]');
      }
  }
}

/// Each place in [document] of a field that [takes], with [document].
List<(Map<String, Object?>, String)> _placesWith(
  Map<String, Object?> document,
  bool Function(String place) takes,
) => [
  for (final place in _placesIn(document))
    if (takes(place)) (document, place),
];

/// Whether [place] is that of a field that only a result of the gate has,
/// or inside one.
bool _isOfAResultOfTheGate(String place) => _requiredOfAResultOfTheGate.any(
  (field) =>
      place == field ||
      place.startsWith('$field.') ||
      place.startsWith('$field[]'),
);

/// Whether [field] is inside a field that a document may leave out.
bool _isUnderOptional(String field) => _fieldsOfVersion3.entries.any(
  (entry) =>
      entry.value.startsWith('optional ') &&
      field.startsWith(entry.key) &&
      field != entry.key,
);

/// A copy of [document] in which the field at [place] is removed, or is a
/// fraction, which is a value of no other field of the schema than one of
/// a fraction, which becomes a text.
Map<String, Object?> _changed(
  Map<String, Object?> document,
  String place, {
  required bool remove,
}) {
  final copy = jsonDecode(jsonEncode(document)) as Map<String, Object?>;
  final names = place.split('.');
  var holder = copy;
  for (final name in names.take(names.length - 1)) {
    holder = _step(holder, name);
  }
  final last = names.last;
  expect(holder, contains(last));
  if (remove) {
    holder.remove(last);
  } else {
    holder[last] = holder[last] is double ? 'a fraction' : 3.5;
  }
  return copy;
}

/// The object that [holder] has under [name], where `name[]` stands for the
/// first element of the list under `name`.
Map<String, Object?> _step(Map<String, Object?> holder, String name) {
  if (!name.endsWith('[]')) return jsonObject(holder[name]);
  final list = jsonList(holder[name.substring(0, name.length - 2)]);
  return jsonObject(list.first);
}
